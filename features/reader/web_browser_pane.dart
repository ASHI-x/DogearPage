import 'dart:async';
import 'dart:convert';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/web_bookmark_repository.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/web/readable_web_page.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// 分窗里的真实浏览器：内嵌 WebView 打开网页，长按选中文字后在面板底部出现
/// 「翻译 / 加入笔记本」操作条。
///
/// - 首次进入：优先 [initialUrl]；为空时接着用本次会话上次访问的地址；仍没有
///   则读 [SettingsKeys.browserHomePage] 的主页；主页为空时停在输入引导态。
/// - 地址栏默认收起成一条细栏，点一下展开为「返回 + 输入框 + 前往 + 收起」；
///   提交后自动收起并收起键盘。
/// - 颜色：外层面板用 [backgroundColor]，地址栏的填充、描边、次要文字与图标
///   全由 [foregroundColor] 的透明度推导，不取主题的 bgSunken/bgElev。
/// - 安卓/iOS 用真实 WebView；其它平台由调用方退回纯正文抓取的 [BrowserPane]。
class WebBrowserPane extends StatefulWidget {
  const WebBrowserPane({
    this.onTranslate,
    this.onAddToNotebook,
    this.tokens,
    this.textStyle,
    this.initialUrl = '',
    this.openExternal = false,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  });

  final ValueChanged<String>? onTranslate;
  final void Function(String text, {String? title, String? url})?
  onAddToNotebook;
  final AppTokens? tokens;
  final TextStyle? textStyle;
  final String initialUrl;

  /// true 时不在应用内打开：提交网址后交给系统默认浏览器。
  final bool openExternal;

  /// 外层面板底色；为空取主题背景色。
  final Color? backgroundColor;

  /// 前景色：地址栏填充（8%）、描边（25%）、次要文字（60%）与图标都由它推导。
  final Color? foregroundColor;

  /// 仅供测试隔离「本次会话上次地址」，业务不调用。
  static void resetSessionStateForTesting() {
    _lastVisitedUrl = null;
  }

  /// 仅供测试核对记录的上次地址。
  static String? get lastVisitedUrlForTesting => _lastVisitedUrl;

  static String? _lastVisitedUrl;

  @override
  State<WebBrowserPane> createState() => _WebBrowserPaneState();
}

/// 浏览器面板的前景派生色，避免使用主题的 bgSunken/bgElev 等底色。
class _WebPalette {
  const _WebPalette({required this.background, required this.foreground});

  final Color background;
  final Color foreground;

  /// 地址栏填充：前景 8%。
  Color get fill => foreground.withValues(alpha: 0.08);

  /// 描边：前景 25%。
  Color get stroke => foreground.withValues(alpha: 0.25);

  /// 次要文字：前景 60%。
  Color get secondary => foreground.withValues(alpha: 0.60);
}

class _WebBrowserPaneState extends State<WebBrowserPane> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocusNode = FocusNode();
  WebViewController? _controller;

  bool _loading = false;
  bool _failed = false;
  bool _canGoBack = false;
  bool _expanded = false;
  String? _title;
  String _currentUrl = '';
  String _selectedText = '';
  String _selectedTitle = '';
  String _selectedUrl = '';
  bool _externalOpened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final String initial = widget.initialUrl.trim();
      final String last = WebBrowserPane._lastVisitedUrl?.trim() ?? '';
      final String home = AppScope.of(context).settings
          .get(SettingsKeys.browserHomePage)
          .trim();
      final String target = initial.isNotEmpty
          ? initial
          : (last.isNotEmpty ? last : home);
      if (target.isNotEmpty) {
        unawaited(_open(target));
      }
    });
  }

  @override
  void didUpdateWidget(covariant WebBrowserPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backgroundColor != widget.backgroundColor ||
        oldWidget.tokens != widget.tokens) {
      final WebViewController? controller = _controller;
      if (controller != null) {
        final AppTokens tokens = widget.tokens ?? AppTokens.of(context);
        final Color background = widget.backgroundColor ?? tokens.colors.bg;
        unawaited(_setControllerBackground(controller, background));
      }
    }
  }

  Future<void> _setControllerBackground(
    WebViewController controller,
    Color background,
  ) async {
    try {
      await controller.setBackgroundColor(background);
    } catch (_) {
      // 切换底色失败不影响页面继续浏览。
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocusNode.dispose();
    super.dispose();
  }

  _WebPalette _paletteOf(BuildContext context, AppTokens tokens) {
    return _WebPalette(
      background: widget.backgroundColor ?? tokens.colors.bg,
      foreground: widget.foregroundColor ?? tokens.colors.text,
    );
  }

  void _expand() {
    if (_expanded) {
      return;
    }
    setState(() => _expanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _urlFocusNode.requestFocus();
      }
    });
  }

  void _collapse() {
    _urlFocusNode.unfocus();
    if (!_expanded) {
      return;
    }
    setState(() => _expanded = false);
  }

  Future<void> _openHome() async {
    final String home = AppScope.of(context).settings
        .get(SettingsKeys.browserHomePage)
        .trim();
    if (home.isEmpty) {
      // 没有配置主页：展开地址栏引导用户输入，不动当前页面。
      _expand();
      return;
    }
    await _open(home);
  }

  Future<void> _open(String raw) async {
    final String input = raw.trim();
    if (input.isEmpty) {
      return;
    }
    _urlFocusNode.unfocus();
    Uri uri;
    try {
      uri = normalizeReadableUrl(input);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
          _expanded = false;
        });
      }
      return;
    }
    WebBrowserPane._lastVisitedUrl = uri.toString();
    if (widget.openExternal) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = false;
          _expanded = false;
          _selectedText = '';
        });
      }
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _externalOpened = launched;
        _currentUrl = uri.toString();
        _title = null;
      });
      return;
    }
    _urlController.text = uri.toString();
    final AppTokens tokens = widget.tokens ?? context.tokens;
    final Color background = _paletteOf(context, tokens).background;
    final WebViewController controller = _controller ??= _createController(
      background,
    );
    setState(() {
      _loading = true;
      _failed = false;
      _externalOpened = false;
      _expanded = false;
      _selectedText = '';
      _title = null;
      _currentUrl = uri.toString();
    });
    await controller.loadRequest(uri);
  }

  WebViewController _createController(Color background) {
    final WebViewController controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(background)
      ..addJavaScriptChannel(
        'DogearSelection',
        onMessageReceived: _onSelectionMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                _loading = true;
                _failed = false;
                _selectedText = '';
                _title = null;
                if (url.isNotEmpty && url != 'about:blank') {
                  _currentUrl = url;
                  WebBrowserPane._lastVisitedUrl = url;
                }
              });
            }
          },
          onPageFinished: (String url) {
            if (!mounted) {
              return;
            }
            setState(() {
              _loading = false;
              _failed = false;
            });
            unawaited(_syncNavigationState());
            unawaited(_injectSelectionListener());
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted || error.isForMainFrame == false) {
              return;
            }
            setState(() {
              _loading = false;
              _failed = true;
            });
          },
        ),
      );
    unawaited(_configureZoomAndScroll(controller));
    return controller;
  }

  /// 启用双指缩放与横向滚动。
  ///
  /// 优先走 webview_flutter 控制器 API：基类 [WebViewController.enableZoom]
  /// 在安卓上分派到 AndroidWebViewController 的 `setSupportZoom(true)`，
  /// `setHorizontalScrollBarEnabled(true)` 同样是安卓控制器实现的能力；
  /// iOS 不支持的调用会被吞掉，由页面脚本（viewport / touch-action / overflow-x）
  /// 兜底保证可缩放和横滑。
  Future<void> _configureZoomAndScroll(WebViewController controller) async {
    try {
      await controller.enableZoom(true);
    } catch (_) {
      // 平台不支持时留给注入脚本兜底。
    }
    try {
      await controller.setHorizontalScrollBarEnabled(true);
    } catch (_) {
      // 同上。
    }
  }

  Future<void> _syncNavigationState() async {
    final WebViewController? controller = _controller;
    if (controller == null) {
      return;
    }
    try {
      final bool canBack = await controller.canGoBack();
      final String? title = await controller.getTitle();
      final String url = await controller.currentUrl() ?? '';
      if (!mounted) {
        return;
      }
      setState(() {
        _canGoBack = canBack;
        _title = title;
        if (url.isNotEmpty && url != 'about:blank') {
          _currentUrl = url;
          WebBrowserPane._lastVisitedUrl = url;
          if (!_expanded || !_urlFocusNode.hasFocus) {
            _urlController.text = url;
          }
        }
      });
    } catch (_) {
      // 页面导航中的查询失败不影响浏览。
    }
  }

  Future<void> _injectSelectionListener() async {
    final WebViewController? controller = _controller;
    if (controller == null) {
      return;
    }
    const String script = r'''
(function(){
  function ensureZoomLayout() {
    try {
      var meta = document.querySelector('meta[name="viewport"]');
      if (!meta) {
        meta = document.createElement('meta');
        meta.setAttribute('name', 'viewport');
        (document.head || document.documentElement).appendChild(meta);
        meta.setAttribute('content', 'width=device-width, initial-scale=1.0, maximum-scale=5.0, user-scalable=yes');
      } else {
        var content = meta.getAttribute('content') || '';
        if (/user-scalable\s*=\s*no/i.test(content)) {
          content = content.replace(/user-scalable\s*=\s*no/ig, 'user-scalable=yes');
        } else if (content.indexOf('user-scalable') < 0) {
          content += ', user-scalable=yes';
        }
        if (/maximum-scale\s*=\s*(0?\.\d+|1(?:\.0+)?)\b/i.test(content)) {
          content = content.replace(/maximum-scale\s*=\s*[^,\s]+/ig, 'maximum-scale=5.0');
        } else if (content.indexOf('maximum-scale') < 0) {
          content += ', maximum-scale=5.0';
        }
        meta.setAttribute('content', content);
      }
      var root = document.documentElement;
      if (root) {
        root.style.overflowX = 'auto';
        root.style.touchAction = 'pan-x pan-y pinch-zoom';
      }
      if (document.body) {
        document.body.style.overflowX = 'auto';
        document.body.style.touchAction = 'pan-x pan-y pinch-zoom';
      }
    } catch (e) {}
  }
  ensureZoomLayout();
  if (window.__dogearSelInstalled) { return; }
  window.__dogearSelInstalled = true;
  function send() {
    try {
      var s = window.getSelection();
      var t = s ? String(s).trim() : '';
      window.DogearSelection.postMessage(JSON.stringify({
        text: t,
        title: document.title || '',
        url: location.href || ''
      }));
    } catch (e) {}
  }
  document.addEventListener('selectionchange', send);
  document.addEventListener('mouseup', function(){ setTimeout(send, 40); }, true);
  document.addEventListener('touchend', function(){ setTimeout(send, 120); }, true);
  send();
})();
''';
    try {
      await controller.runJavaScript(script);
    } catch (_) {
      // 注入失败只是没有快捷操作条，网页本身仍可正常浏览。
    }
  }

  void _onSelectionMessage(JavaScriptMessage message) {
    final String text;
    final String title;
    final String url;
    try {
      final Object? decoded = jsonDecode(message.message);
      if (decoded is! Map) {
        return;
      }
      text = ((decoded['text'] ?? '') as Object).toString().trim();
      title = ((decoded['title'] ?? '') as Object).toString();
      url = ((decoded['url'] ?? '') as Object).toString();
    } catch (_) {
      return;
    }
    if (!mounted) {
      return;
    }
    if (text == _selectedText &&
        title == _selectedTitle &&
        url == _selectedUrl) {
      return;
    }
    setState(() {
      _selectedText = text;
      _selectedTitle = title;
      _selectedUrl = url;
    });
  }

  Future<void> _clearSelection() async {
    setState(() => _selectedText = '');
    final WebViewController? controller = _controller;
    if (controller != null) {
      try {
        await controller.runJavaScript(
          'window.getSelection().removeAllRanges();',
        );
      } catch (_) {
        // 忽略：清掉本地操作条就够了。
      }
    }
  }

  Future<void> _goBack() async {
    final WebViewController? controller = _controller;
    if (controller == null) {
      return;
    }
    _urlFocusNode.unfocus();
    if (_expanded) {
      setState(() => _expanded = false);
    }
    if (await controller.canGoBack()) {
      await controller.goBack();
    }
  }

  Future<void> _reload() async {
    final WebViewController? controller = _controller;
    if (controller == null) {
      return;
    }
    _urlFocusNode.unfocus();
    setState(() {
      _failed = false;
      _loading = true;
      _expanded = false;
      _selectedText = '';
    });
    await controller.reload();
  }

  Future<void> _openBookmarks() async {
    final WebBookmarkRepository? repository = AppScope.of(context).webBookmarks;
    if (repository == null) {
      return;
    }
    _urlFocusNode.unfocus();
    if (_expanded) {
      setState(() => _expanded = false);
    }
    final AppTokens tokens = widget.tokens ?? context.tokens;
    final _WebPalette palette = _paletteOf(context, tokens);
    final String pageUrl = _currentUrl.trim().isNotEmpty
        ? _currentUrl.trim()
        : _urlController.text.trim();
    final String title = (_title ?? '').trim();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.background,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SafeArea(
            top: false,
            child: _WebBookmarksSheet(
              repository: repository,
              palette: palette,
              tokens: tokens,
              pageTitle: title,
              pageUrl: pageUrl.startsWith('about:') ? '' : pageUrl,
              onOpen: (String url) {
                Navigator.of(sheetContext).pop();
                unawaited(_open(url));
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = widget.tokens ?? context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _WebPalette palette = _paletteOf(context, tokens);
    final WebBookmarkRepository? bookmarks = AppScope.of(context).webBookmarks;
    final Widget browser = Stack(
      children: <Widget>[
        Positioned.fill(
          child: _controller == null
              ? const SizedBox.shrink()
              : WebViewWidget(
                  key: const ValueKey<String>('web-browser-webview'),
                  controller: _controller!,
                ),
        ),
        if (_selectedText.isNotEmpty)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: _buildSelectionBar(tokens, palette, l10n),
          ),
      ],
    );
    return ColoredBox(
      color: palette.background,
      child: Column(
        children: <Widget>[
          _buildBar(context, tokens, palette, l10n, bookmarks),
          if (_loading)
            SizedBox(
              height: AppStroke.progressBar,
              child: LinearProgressIndicator(
                minHeight: AppStroke.progressBar,
                color: palette.foreground,
                backgroundColor: palette.stroke,
              ),
            ),
          Expanded(
            child: _externalOpened
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x4),
                      child: Text(
                        l10n.browserOpenedExternal,
                        textAlign: TextAlign.center,
                        style: tokens.typography.caption.copyWith(
                          color: palette.secondary,
                        ),
                      ),
                    ),
                  )
                : _failed
                ? AppErrorState(
                    reason: l10n.browserLoadFailed,
                    onRetry: () => unawaited(_open(_urlController.text)),
                  )
                : _controller == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x4),
                      child: Text(
                        widget.openExternal
                            ? l10n.browserOpenExternal
                            : l10n.browserUrlHint,
                        textAlign: TextAlign.center,
                        style: tokens.typography.caption.copyWith(
                          color: palette.secondary,
                        ),
                      ),
                    ),
                  )
                : browser,
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionBar(
    AppTokens tokens,
    _WebPalette palette,
    AppLocalizations l10n,
  ) {
    final String text = _selectedText;
    final ButtonStyle textButtonStyle = TextButton.styleFrom(
      foregroundColor: palette.foreground,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Material(
      color: palette.background,
      borderRadius: AppRadius.borderPanel,
      elevation: 2,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          borderRadius: AppRadius.borderPanel,
          border: Border.all(color: palette.stroke, width: AppStroke.regular),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.caption.copyWith(
                  color: palette.secondary,
                ),
              ),
            ),
            if (widget.onTranslate != null)
              TextButton(
                style: textButtonStyle,
                onPressed: () {
                  final ValueChanged<String>? callback = widget.onTranslate;
                  unawaited(_clearSelection());
                  callback?.call(text);
                },
                child: Text(l10n.browserTranslate),
              ),
            if (widget.onAddToNotebook != null)
              TextButton(
                style: textButtonStyle,
                onPressed: () {
                  final void Function(String, {String? title, String? url})?
                  callback = widget.onAddToNotebook;
                  unawaited(_clearSelection());
                  callback?.call(
                    text,
                    title: _selectedTitle.isEmpty ? _title : _selectedTitle,
                    url: _selectedUrl.isEmpty ? null : _selectedUrl,
                  );
                },
                child: Text(l10n.browserAddNote),
              ),
          ],
        ),
      ),
    );
  }

  Widget _iconButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required _WebPalette palette,
    VoidCallback? onPressed,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      iconSize: 18,
      color: palette.foreground,
      disabledColor: palette.stroke,
      icon: Icon(icon),
    );
  }

  String _compactLabel(AppLocalizations l10n) {
    final String title = (_title ?? '').trim();
    if (title.isNotEmpty) {
      return title;
    }
    if (_currentUrl.isNotEmpty) {
      return _currentUrl;
    }
    final String typed = _urlController.text.trim();
    return typed.isNotEmpty ? typed : l10n.browserUrlHint;
  }

  Widget _buildBar(
    BuildContext context,
    AppTokens tokens,
    _WebPalette palette,
    AppLocalizations l10n,
    WebBookmarkRepository? bookmarks,
  ) {
    if (!_expanded) {
      final String label = _compactLabel(l10n);
      final bool hasPage =
          (_title ?? '').trim().isNotEmpty || _currentUrl.isNotEmpty;
      return Material(
        color: palette.fill,
        child: InkWell(
          key: const ValueKey<String>('web-browser-compact-bar'),
          onTap: _expand,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: palette.stroke,
                  width: AppStroke.regular,
                ),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: <Widget>[
                _iconButton(
                  key: const ValueKey<String>('web-browser-home-button'),
                  icon: LucideIcons.house,
                  tooltip: l10n.browserHome,
                  palette: palette,
                  onPressed: () => unawaited(_openHome()),
                ),
                Expanded(
                  child: Text(
                    label,
                    key: const ValueKey<String>('web-browser-compact-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.caption.copyWith(
                      fontSize: 13,
                      color: hasPage ? palette.foreground : palette.secondary,
                    ),
                  ),
                ),
                _iconButton(
                  key: const ValueKey<String>('web-browser-bookmark-button'),
                  icon: LucideIcons.star,
                  tooltip: l10n.browserBookmarks,
                  palette: palette,
                  onPressed: bookmarks == null
                      ? null
                      : () => unawaited(_openBookmarks()),
                ),
                _iconButton(
                  key: const ValueKey<String>('web-browser-refresh-button'),
                  icon: LucideIcons.refreshCw,
                  tooltip: l10n.browserRefresh,
                  palette: palette,
                  onPressed: _controller == null
                      ? null
                      : () => unawaited(_reload()),
                ),
                _iconButton(
                  key: const ValueKey<String>('web-browser-expand-button'),
                  icon: LucideIcons.chevronsUpDown,
                  tooltip: l10n.browserExpand,
                  palette: palette,
                  onPressed: _expand,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final OutlineInputBorder baseBorder = OutlineInputBorder(
      borderRadius: AppRadius.borderPanel,
      borderSide: BorderSide(color: palette.stroke, width: AppStroke.regular),
    );
    return Container(
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(
          bottom: BorderSide(color: palette.stroke, width: AppStroke.regular),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        children: <Widget>[
          _iconButton(
            key: const ValueKey<String>('web-browser-back-button'),
            icon: LucideIcons.chevronLeft,
            tooltip: l10n.commonBack,
            palette: palette,
            onPressed: _canGoBack ? () => unawaited(_goBack()) : null,
          ),
          Expanded(
            child: TextField(
              key: const ValueKey<String>('web-browser-url-field'),
              controller: _urlController,
              focusNode: _urlFocusNode,
              enabled: !widget.openExternal || !_externalOpened,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              style: tokens.typography.caption.copyWith(
                fontSize: 13,
                color: palette.foreground,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: palette.fill,
                hintText: widget.openExternal
                    ? l10n.browserOpenExternal
                    : l10n.browserUrlHint,
                hintStyle: tokens.typography.caption.copyWith(
                  color: palette.secondary,
                ),
                prefixIcon: Icon(
                  LucideIcons.globe,
                  size: 16,
                  color: palette.secondary,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                border: baseBorder,
                enabledBorder: baseBorder,
                disabledBorder: baseBorder,
                focusedBorder: baseBorder.copyWith(
                  borderSide: BorderSide(
                    color: palette.foreground,
                    width: AppStroke.focused,
                  ),
                ),
              ),
              onSubmitted: (String value) => unawaited(_open(value)),
            ),
          ),
          _iconButton(
            key: const ValueKey<String>('web-browser-go-button'),
            icon: widget.openExternal
                ? LucideIcons.externalLink
                : LucideIcons.arrowRight,
            tooltip: l10n.browserGo,
            palette: palette,
            onPressed: () => unawaited(_open(_urlController.text)),
          ),
          _iconButton(
            key: const ValueKey<String>('web-browser-bookmark-button'),
            icon: LucideIcons.star,
            tooltip: l10n.browserBookmarks,
            palette: palette,
            onPressed: bookmarks == null
                ? null
                : () => unawaited(_openBookmarks()),
          ),
          _iconButton(
            key: const ValueKey<String>('web-browser-collapse-button'),
            icon: LucideIcons.chevronUp,
            tooltip: l10n.browserCollapse,
            palette: palette,
            onPressed: _collapse,
          ),
        ],
      ),
    );
  }
}

/// 收藏夹底部面板：收藏当前页（选已有文件夹或直接输入新文件夹名）+ 按文件夹
/// 分组的收藏列表。
class _WebBookmarksSheet extends StatefulWidget {
  const _WebBookmarksSheet({
    required this.repository,
    required this.palette,
    required this.tokens,
    required this.pageTitle,
    required this.pageUrl,
    required this.onOpen,
  });

  final WebBookmarkRepository repository;
  final _WebPalette palette;
  final AppTokens tokens;
  final String pageTitle;
  final String pageUrl;
  final ValueChanged<String> onOpen;

  @override
  State<_WebBookmarksSheet> createState() => _WebBookmarksSheetState();
}

class _WebBookmarksSheetState extends State<_WebBookmarksSheet> {
  final TextEditingController _newFolderController = TextEditingController();
  List<WebBookmarkGroup> _groups = const <WebBookmarkGroup>[];
  List<String> _folders = const <String>[];
  bool _loading = true;
  bool _busy = false;
  String _selectedFolder = '';
  String _newFolderText = '';
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  @override
  void dispose() {
    _newFolderController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final int token = ++_loadToken;
    try {
      final List<WebBookmarkGroup> groups = await widget.repository.grouped();
      final List<String> folders = await widget.repository.folders();
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _groups = groups;
        _folders = folders;
        _loading = false;
        if (_selectedFolder.isNotEmpty && !folders.contains(_selectedFolder)) {
          _selectedFolder = '';
        }
      });
    } catch (_) {
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() => _loading = false);
    }
  }

  Future<void> _addCurrent() async {
    final String url = widget.pageUrl.trim();
    if (url.isEmpty || _busy) {
      return;
    }
    final String newFolder = _newFolderController.text.trim();
    final String folder = newFolder.isNotEmpty ? newFolder : _selectedFolder;
    setState(() => _busy = true);
    try {
      await widget.repository.add(
        title: widget.pageTitle,
        url: url,
        folder: folder,
      );
      if (!mounted) {
        return;
      }
      _newFolderController.clear();
      _newFolderText = '';
      _selectedFolder = folder;
      await _reload();
    } catch (_) {
      // 保存失败保留当前输入，用户可重试。
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _renameFolder(String oldName) async {
    String draft = oldName;
    final String? next = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: widget.palette.background,
          title: Text(
            AppLocalizations.of(dialogContext).browserBookmarkFolderRename,
            style: widget.tokens.typography.title.copyWith(
              color: widget.palette.foreground,
            ),
          ),
          content: TextFormField(
            key: const ValueKey<String>('web-bookmark-rename-field'),
            initialValue: oldName,
            autofocus: true,
            style: widget.tokens.typography.body.copyWith(
              color: widget.palette.foreground,
            ),
            decoration: InputDecoration(
              hintText: AppLocalizations.of(dialogContext)
                  .browserBookmarkFolderName,
              hintStyle: TextStyle(color: widget.palette.secondary),
            ),
            onChanged: (String value) => draft = value,
            onFieldSubmitted: (String value) {
              Navigator.of(dialogContext).pop(value.trim());
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: TextButton.styleFrom(
                foregroundColor: widget.palette.foreground,
              ),
              child: Text(AppLocalizations.of(dialogContext).commonCancel),
            ),
            FilledButton(
              key: const ValueKey<String>('web-bookmark-rename-save'),
              style: FilledButton.styleFrom(
                backgroundColor: widget.palette.foreground,
                foregroundColor: widget.palette.background,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(draft.trim());
              },
              child: Text(AppLocalizations.of(dialogContext).browserSave),
            ),
          ],
        );
      },
    );
    if (next == null || next.isEmpty || next == oldName || !mounted) {
      return;
    }
    await widget.repository.renameFolder(oldName, next);
    if (!mounted) {
      return;
    }
    setState(() {
      if (_selectedFolder == oldName) {
        _selectedFolder = next;
      }
    });
    await _reload();
  }

  Future<bool> _confirm({
    required String title,
    String? body,
    required String confirmLabel,
    required Key confirmKey,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: widget.palette.background,
          title: Text(
            title,
            style: widget.tokens.typography.title.copyWith(
              color: widget.palette.foreground,
            ),
          ),
          content: body == null
              ? null
              : Text(
                  body,
                  style: widget.tokens.typography.body.copyWith(
                    color: widget.palette.secondary,
                  ),
                ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: widget.palette.foreground,
              ),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              key: confirmKey,
              style: FilledButton.styleFrom(
                backgroundColor: widget.tokens.colors.danger,
                foregroundColor: widget.palette.background,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _confirmDeleteFolder(WebBookmarkGroup group) async {
    if (group.folder.isEmpty) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await _confirm(
      title: l10n.browserBookmarkFolderDelete,
      body: l10n.browserBookmarkFolderDeleteBody,
      confirmLabel: l10n.commonDelete,
      confirmKey: const ValueKey<String>('web-bookmark-confirm-delete-folder'),
    );
    if (!ok || !mounted) {
      return;
    }
    await widget.repository.deleteFolder(group.folder);
    if (mounted) {
      await _reload();
    }
  }

  Future<void> _confirmRemoveBookmark(WebBookmark bookmark) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await _confirm(
      title: l10n.browserBookmarkRemoveConfirm,
      confirmLabel: l10n.commonDelete,
      confirmKey: const ValueKey<String>('web-bookmark-confirm-remove'),
    );
    if (!ok || !mounted) {
      return;
    }
    await widget.repository.remove(bookmark.id);
    if (mounted) {
      await _reload();
    }
  }

  Widget _folderChip(String label, String folder, {Key? key}) {
    final bool selected =
        _newFolderText.trim().isEmpty && _selectedFolder == folder;
    return InkWell(
      key: key,
      borderRadius: AppRadius.borderLarge,
      onTap: () {
        setState(() {
          _selectedFolder = folder;
          _newFolderController.clear();
          _newFolderText = '';
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? widget.palette.fill : Colors.transparent,
          border: Border.all(
            color: selected ? widget.palette.foreground : widget.palette.stroke,
            width: AppStroke.regular,
          ),
          borderRadius: AppRadius.borderLarge,
        ),
        child: Text(
          label,
          style: widget.tokens.typography.caption.copyWith(
            color: selected
                ? widget.palette.foreground
                : widget.palette.secondary,
          ),
        ),
      ),
    );
  }

  Widget _buildAddCurrent(AppLocalizations l10n) {
    final String displayTitle = widget.pageTitle.isNotEmpty
        ? widget.pageTitle
        : widget.pageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.browserBookmarkCurrent,
          style: widget.tokens.typography.caption.copyWith(
            color: widget.palette.secondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: widget.tokens.typography.body.copyWith(
            color: widget.palette.foreground,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (widget.pageTitle.isNotEmpty && widget.pageUrl != widget.pageTitle)
          Text(
            widget.pageUrl,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: widget.tokens.typography.caption.copyWith(
              color: widget.palette.secondary,
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            _folderChip(
              l10n.browserBookmarkFolderNone,
              '',
              key: const ValueKey<String>('web-bookmark-folder-chip-none'),
            ),
            for (final String folder in _folders)
              _folderChip(
                folder,
                folder,
                key: ValueKey<String>('web-bookmark-folder-chip-$folder'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Icon(
              LucideIcons.folderPlus,
              size: 16,
              color: widget.palette.secondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: const ValueKey<String>('web-bookmark-new-folder-field'),
                controller: _newFolderController,
                style: widget.tokens.typography.caption.copyWith(
                  color: widget.palette.foreground,
                ),
                onChanged: (String value) {
                  setState(() => _newFolderText = value);
                },
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: widget.palette.fill,
                  hintText: l10n.browserBookmarkFolderName,
                  hintStyle: widget.tokens.typography.caption.copyWith(
                    color: widget.palette.secondary,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppRadius.borderLarge,
                    borderSide: BorderSide(
                      color: widget.palette.stroke,
                      width: AppStroke.regular,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppRadius.borderLarge,
                    borderSide: BorderSide(
                      color: widget.palette.foreground,
                      width: AppStroke.focused,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const ValueKey<String>('web-bookmark-save-button'),
            style: FilledButton.styleFrom(
              backgroundColor: widget.palette.foreground,
              foregroundColor: widget.palette.background,
              disabledBackgroundColor: widget.palette.stroke,
              disabledForegroundColor: widget.palette.secondary,
              minimumSize: const Size(0, AppSizes.buttonSmall),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x4),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadius.borderLarge,
              ),
            ),
            onPressed: _busy ? null : () => unawaited(_addCurrent()),
            child: Text(l10n.browserBookmarkSave),
          ),
        ),
      ],
    );
  }

  Widget _buildGroup(WebBookmarkGroup group, AppLocalizations l10n) {
    final String label = group.folder.isEmpty
        ? l10n.browserBookmarkFolderNone
        : group.folder;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                group.folder.isEmpty
                    ? LucideIcons.bookmark
                    : LucideIcons.folder,
                size: 15,
                color: widget.palette.secondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  key: ValueKey<String>(
                    'web-bookmark-folder-header-${group.folder}',
                  ),
                  onLongPress: group.folder.isEmpty
                      ? null
                      : () => unawaited(_confirmDeleteFolder(group)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: widget.tokens.typography.caption.copyWith(
                        color: widget.palette.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              if (group.folder.isNotEmpty) ...<Widget>[
                IconButton(
                  key: ValueKey<String>(
                    'web-bookmark-folder-rename-${group.folder}',
                  ),
                  tooltip: l10n.browserBookmarkFolderRename,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  iconSize: 15,
                  color: widget.palette.secondary,
                  onPressed: () => unawaited(_renameFolder(group.folder)),
                  icon: const Icon(LucideIcons.pencil),
                ),
                IconButton(
                  key: ValueKey<String>(
                    'web-bookmark-folder-delete-${group.folder}',
                  ),
                  tooltip: l10n.browserBookmarkFolderDelete,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  iconSize: 15,
                  color: widget.palette.secondary,
                  onPressed: () => unawaited(_confirmDeleteFolder(group)),
                  icon: const Icon(LucideIcons.trash2),
                ),
              ],
            ],
          ),
          for (final WebBookmark bookmark in group.bookmarks)
            InkWell(
              key: ValueKey<String>('web-bookmark-item-${bookmark.id}'),
              onTap: () => widget.onOpen(bookmark.url),
              onLongPress: () => unawaited(_confirmRemoveBookmark(bookmark)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            bookmark.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: widget.tokens.typography.body.copyWith(
                              color: widget.palette.foreground,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bookmark.url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: widget.tokens.typography.caption.copyWith(
                              color: widget.palette.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey<String>(
                        'web-bookmark-delete-${bookmark.id}',
                      ),
                      tooltip: l10n.browserBookmarkRemove,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      iconSize: 16,
                      color: widget.palette.secondary,
                      onPressed: () =>
                          unawaited(_confirmRemoveBookmark(bookmark)),
                      icon: const Icon(LucideIcons.trash2),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x3,
          AppSpacing.x4,
          AppSpacing.x4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.browserBookmarks,
                    style: widget.tokens.typography.title.copyWith(
                      color: widget.palette.foreground,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey<String>('web-bookmark-close-button'),
                  tooltip: l10n.browserClose,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  iconSize: 18,
                  color: widget.palette.foreground,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x),
                ),
              ],
            ),
            if (widget.pageUrl.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: widget.palette.fill,
                  borderRadius: AppRadius.borderPanel,
                  border: Border.all(
                    color: widget.palette.stroke,
                    width: AppStroke.regular,
                  ),
                ),
                child: _buildAddCurrent(l10n),
              ),
            ],
            const SizedBox(height: 8),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(
                  minHeight: AppStroke.progressBar,
                  color: widget.palette.foreground,
                  backgroundColor: widget.palette.stroke,
                ),
              )
            else if (_groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  l10n.browserBookmarkEmpty,
                  textAlign: TextAlign.center,
                  style: widget.tokens.typography.caption.copyWith(
                    color: widget.palette.secondary,
                  ),
                ),
              )
            else
              for (final WebBookmarkGroup group in _groups)
                _buildGroup(group, l10n),
          ],
        ),
      ),
    );
  }
}
