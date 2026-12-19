import 'dart:async';

import 'package:dogearpage/core/web/readable_web_page.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 浏览器内容面板：输入网址、抓取纯 HTML 正文、按段可选并触发翻译 / 加入笔记本。
///
/// 不执行 JavaScript，也不内嵌 WebView；正文是 [loadReadablePage] 提取出的
/// 纯文本段落，因此只能阅读与选词，不能交互网页里的按钮或表单。
/// [onTranslate] 与 [onAddToNotebook] 为空时，选区菜单里对应的按钮不出现。
class BrowserPane extends StatefulWidget {
  const BrowserPane({
    this.onTranslate,
    this.onAddToNotebook,
    this.tokens,
    this.textStyle,
    this.initialUrl = '',
    this.loader,
    super.key,
  });

  /// 点「翻译」时回调，拿到的是去除首尾空白后的选中文本。
  final ValueChanged<String>? onTranslate;

  /// 点「加入笔记本」时回调，拿到选中文本以及当前页面的标题、网址。
  final void Function(String text, {String? title, String? url})?
  onAddToNotebook;

  /// 可选的 token 覆盖；阅读页想沿用阅读主题时传入，不传取 [context.tokens]。
  final AppTokens? tokens;

  /// 可选的正文样式覆盖（字体、字号、颜色、行高）；标题与工具条仍取 tokens。
  final TextStyle? textStyle;

  /// 首次进入时自动打开的网址；为空则停在引导态等用户输入。
  final String initialUrl;

  /// 抓取实现，默认 [loadReadablePage]；测试可注入假实现避免联网。
  final Future<ReadableWebPage> Function(String url)? loader;

  @override
  State<BrowserPane> createState() => _BrowserPaneState();
}

class _BrowserPaneState extends State<BrowserPane> {
  final TextEditingController _urlController = TextEditingController();

  ReadableWebPage? _page;
  bool _loading = false;
  bool _failed = false;

  /// 已访问地址：用来支持面板内的「返回」，不落盘。
  final List<String> _history = <String>[];
  int _historyIndex = -1;

  /// 请求序号：只接受最新一次请求的结果，避免慢响应覆盖新地址。
  int _requestId = 0;

  bool get _canGoBack => _historyIndex > 0;

  void _remember(String url) {
    if (_historyIndex >= 0 && _history[_historyIndex] == url) {
      return;
    }
    if (_historyIndex + 1 < _history.length) {
      _history.removeRange(_historyIndex + 1, _history.length);
    }
    _history.add(url);
    _historyIndex = _history.length - 1;
  }

  @override
  void initState() {
    super.initState();
    final String initial = widget.initialUrl.trim();
    if (initial.isNotEmpty) {
      _urlController.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_open(initial));
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant BrowserPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialUrl != oldWidget.initialUrl &&
        widget.initialUrl.trim().isNotEmpty) {
      final String next = widget.initialUrl.trim();
      _urlController.text = next;
      unawaited(_open(next));
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _open(String rawUrl, {bool remember = true}) async {
    final String query = rawUrl.trim();
    final int requestId = ++_requestId;
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = false;
          _page = null;
        });
      }
      return;
    }
    if (remember) {
      _remember(query);
    }
    if (mounted) {
      FocusScope.of(context).unfocus();
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final ReadableWebPage page = await (widget.loader ?? loadReadablePage)(
        query,
      );
      if (!mounted || requestId != _requestId) {
        return;
      }
      setState(() {
        _loading = false;
        _failed = false;
        _page = page;
        if (page.url.isNotEmpty) {
          _urlController.text = page.url;
          if (_historyIndex >= 0) {
            _history[_historyIndex] = page.url;
          }
        }
      });
    } on Object {
      if (!mounted || requestId != _requestId) {
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
        _page = null;
      });
    }
  }

  void _retry() {
    unawaited(_open(_urlController.text, remember: false));
  }

  void _goBack() {
    if (!_canGoBack) {
      return;
    }
    _historyIndex--;
    final String target = _history[_historyIndex];
    _urlController.text = target;
    unawaited(_open(target, remember: false));
  }

  Widget _buildContextMenu(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingValue value = editableTextState.textEditingValue;
    final String selected = value.selection.textInside(value.text).trim();
    final ReadableWebPage? page = _page;
    final String? title = page != null && page.title.isNotEmpty
        ? page.title
        : null;
    final String? url = page != null && page.url.isNotEmpty ? page.url : null;
    final ValueChanged<String>? onTranslate = widget.onTranslate;
    final void Function(String text, {String? title, String? url})?
    onAddToNotebook = widget.onAddToNotebook;
    final List<ContextMenuButtonItem> items = <ContextMenuButtonItem>[
      ...editableTextState.contextMenuButtonItems,
      if (selected.isNotEmpty && onTranslate != null)
        ContextMenuButtonItem(
          label: l10n.browserTranslate,
          onPressed: () {
            editableTextState.hideToolbar();
            onTranslate(selected);
          },
        ),
      if (selected.isNotEmpty && onAddToNotebook != null)
        ContextMenuButtonItem(
          label: l10n.browserAddNote,
          onPressed: () {
            editableTextState.hideToolbar();
            onAddToNotebook(selected, title: title, url: url);
          },
        ),
    ];
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: items,
    );
  }

  Widget _buildToolbar(AppTokens tokens, AppLocalizations l10n) {
    final Color ink = widget.textStyle?.color ?? tokens.colors.text;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x2,
        AppSpacing.x2,
        AppSpacing.x2,
        AppSpacing.x1,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: tokens.colors.line,
            width: AppStroke.regular,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          if (_canGoBack)
            IconButton(
              key: const ValueKey<String>('browser-back-button'),
              tooltip: l10n.commonBack,
              onPressed: _goBack,
              icon: const Icon(LucideIcons.arrowLeft),
              iconSize: AppSizes.iconVisual,
              color: ink,
              padding: EdgeInsets.zero,
              constraints: BoxConstraints.tightFor(
                width: AppSizes.iconTapTarget(isDesktop: tokens.isDesktop),
                height: AppSizes.iconTapTarget(isDesktop: tokens.isDesktop),
              ),
            ),
          Expanded(
            child: TextField(
              key: const ValueKey<String>('browser-url-field'),
              controller: _urlController,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              enableSuggestions: false,
              style: tokens.typography.body.copyWith(color: ink),
              onSubmitted: (String value) {
                unawaited(_open(value));
              },
              decoration: InputDecoration(
                hintText: l10n.browserUrlHint,
                hintStyle: tokens.typography.body.copyWith(
                  color: tokens.colors.textTertiary,
                ),
                isDense: true,
                filled: true,
                fillColor: tokens.colors.bgElev,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.x3,
                  vertical: AppSpacing.x3,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.borderLarge,
                  borderSide: BorderSide(
                    color: tokens.colors.lineStrong,
                    width: AppStroke.regular,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.borderLarge,
                  borderSide: BorderSide(
                    color: tokens.colors.accent,
                    width: AppStroke.focused,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.x2),
          FilledButton(
            key: const ValueKey<String>('browser-go-button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonMedium),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3),
              backgroundColor: tokens.colors.accent,
              foregroundColor: tokens.colors.bg,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadius.borderLarge,
              ),
            ),
            onPressed: () {
              unawaited(_open(_urlController.text));
            },
            child: Text(l10n.browserGo),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppTokens tokens, AppLocalizations l10n) {
    if (_failed) {
      return AppErrorState(reason: l10n.browserLoadFailed, onRetry: _retry);
    }
    final ReadableWebPage? page = _page;
    if (page == null) {
      if (_loading) {
        return const SizedBox.shrink();
      }
      return Center(
        child: EmptyState.compact(
          icon: LucideIcons.globe,
          title: l10n.browserUrlHint,
        ),
      );
    }
    if (page.paragraphs.isEmpty) {
      return Center(
        child: EmptyState.compact(
          icon: LucideIcons.fileText,
          title: l10n.browserEmpty,
          action: TextButton(onPressed: _retry, child: Text(l10n.commonRetry)),
        ),
      );
    }
    final TextStyle base = widget.textStyle ?? tokens.typography.body;
    final Color ink = widget.textStyle?.color ?? tokens.colors.text;
    final TextStyle paragraphStyle = base.copyWith(
      color: ink,
      height: base.height ?? 1.65,
      fontFamily: base.fontFamily ?? tokens.typography.body.fontFamily,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x4,
        AppSpacing.x3,
        AppSpacing.x4,
        AppSpacing.x6,
      ),
      children: <Widget>[
        if (page.title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x3),
            child: Text(
              page.title,
              style: tokens.typography.title.copyWith(color: ink),
            ),
          ),
        for (final String paragraph in page.paragraphs)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x3),
            child: SelectableText(
              paragraph,
              style: paragraphStyle,
              cursorColor: tokens.colors.accent,
              selectionColor: tokens.colors.selection,
              contextMenuBuilder: _buildContextMenu,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = widget.tokens ?? context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      label: l10n.browserTitle,
      child: Column(
        children: <Widget>[
          _buildToolbar(tokens, l10n),
          SizedBox(
            height: AppStroke.progressBar,
            child: _loading
                ? LinearProgressIndicator(
                    minHeight: AppStroke.progressBar,
                    backgroundColor: tokens.colors.bgSunken,
                    color: tokens.colors.accent,
                  )
                : null,
          ),
          Expanded(child: _buildBody(tokens, l10n)),
        ],
      ),
    );
  }
}
