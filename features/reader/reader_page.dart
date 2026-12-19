import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/dict/dict_entry.dart';
import 'package:dogearpage/core/dict/dict_provider.dart';
import 'package:dogearpage/core/dict/lookup_repository.dart';
import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/library/bookmark_repository.dart';
import 'package:dogearpage/core/library/vocab_repository.dart';
import 'package:dogearpage/core/reader_surface/reader_surface.dart';
import 'package:dogearpage/core/stats/reading_stats_repository.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/core/translate/translator.dart';
import 'package:dogearpage/core/utils/app_log.dart';
import 'package:dogearpage/core/utils/text_anchor.dart';
import 'package:dogearpage/design/tokens/app_colors.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/library/book_settings_page.dart';
import 'package:dogearpage/features/notebook/notebook_picker.dart';
import 'package:dogearpage/features/reader/browser_pane.dart';
import 'package:dogearpage/features/reader/reader_look.dart';
import 'package:dogearpage/features/reader/split_pane.dart';
import 'package:dogearpage/features/reader/text_surface.dart';
import 'package:dogearpage/features/reader/web_browser_pane.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 行内备注字号范围：与设置页滑杆一致，读取端再夹一次防坏值。
const double _noteInlineSizeMin = 11;
const double _noteInlineSizeMax = 18;

/// 测试用：强制分窗浏览器走内嵌 [WebBrowserPane] 分支。
///
/// Windows 单测里 `Platform.isAndroid/iOS` 恒为 false，无法验证 WebView 面板
/// 在方向/悬浮切换时由 GlobalKey 保住 State；只做 State 保留测试时不会提交
/// 网址，因此不会真正创建平台 WebView 控制器。
@visibleForTesting
bool? debugReaderForceEmbeddedBrowser;

/// 阅读页。
///
/// 本版实现横排滚动、目录、进度保存，以及长按选区 → 自绘菜单 → 划线 / 备注，
/// 标注自动进入同名笔记本。翻页模式与翻译气泡在后续版本接入。
class ReaderPage extends StatefulWidget {
  const ReaderPage({
    super.key,
    required this.bookId,
    this.repository,
    this.annotationRepository,
    this.initialChapterId,
    this.initialOffset,
  });

  final String bookId;

  /// 测试注入点；为空时取 `AppScope` 里的书库。
  final BookRepository? repository;
  final AnnotationRepository? annotationRepository;

  /// 从笔记 / 书签跳转时指定的位置，优先于上次阅读位置。
  final String? initialChapterId;
  final int? initialOffset;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  late BookRepository _repository;
  late AnnotationRepository _annotations;
  VocabRepository? _vocab;
  DictProvider? _dict;
  LookupRepository? _lookups;
  BookmarkRepository? _bookmarks;
  TranslateService? _translate;
  SettingsRepository? _settings;
  ReadingFlow _flow = ReadingFlow.scroll;

  /// 阅读统计：上次保存时的偏移与章 id，用来算"这次读了多少字"。
  ReadingStatsRepository? _stats;
  int? _lastStatOffset;
  String? _lastStatChapter;
  Size? _viewport;

  // 翻页模式：一页 = 一屏高，PageView 横向滑动。
  final PageController _pageController = PageController();
  double _pageHeight = 0;
  int _pageTopsRevision = -1;
  double _pageTopsHeight = -1;

  /// 翻页模式下正文整体下移的量（工具栏可见时 = 工具栏高度），浮层定位要补上。
  double _pageInsetTop = 0;

  /// 翻页模式当前页首对应的字符偏移；页高变化时靠它回到原位置。
  int _lastPagedOffset = 0;
  int _pageIndex = 0;
  int _pageCount = 1;
  List<double> _pageTops = const <double>[0];

  /// 手柄拖动时的正文坐标（null 表示没在拖）。
  Offset? _dragPoint;

  /// 当前视口顶端在正文里的 y（滚动模式取滚动量，翻页模式取页首）。
  ///
  /// 分窗时主窗固定走滚动排版，翻页模式的页首表不参与，所以直接取滚动量。
  double get _viewTop {
    if (_splitOpen || _flow != ReadingFlow.page) {
      return _scrollController.hasClients ? _scrollController.offset : 0;
    }
    if (_pageTops.isEmpty) {
      return 0;
    }
    final int index = _pageIndex.clamp(0, _pageTops.length - 1);
    return _pageTops[index];
  }

  final FlutterTextSurface _surface = FlutterTextSurface();

  Book? _book;
  List<Chapter> _chapters = const <Chapter>[];
  int _chapterIndex = 0;
  String _chapterText = '';
  String? _error;

  // ---------- 分窗对照 ----------
  //
  // 主窗永远是当前阅读位置，副窗可选笔记、同一篇文章或另一篇文章；
  // 副窗只读，不接受选区，避免两套选区状态互相打架。
  bool _splitOpen = false;
  bool _splitCollapsed = false;
  bool _splitSwapped = false;

  /// 悬浮窗布局：第三个方向选项，只存在 State 里，不落盘。
  bool _splitFloating = false;
  Offset? _floatingPos;
  Size? _floatingSize;

  /// 浏览器副窗的 State 钥匙：方向/悬浮切换会换父节点，靠它把页面留住。
  final GlobalKey _webBrowserKey = GlobalKey();
  final GlobalKey _browserKey = GlobalKey();

  // 悬浮窗与普通分窗互斥；方向仍是左右/上下，悬浮时忽略。
  SplitDirection _splitDirection = SplitDirection.side;
  SplitContent _splitContent = SplitContent.chapter;
  SplitDisplay _splitDisplay = SplitDisplay.original;
  SplitScroll _splitScroll = SplitScroll.paragraph;
  SplitGranularity _splitGranularity = SplitGranularity.paragraph;
  SplitPairLayout _splitPair = SplitPairLayout.stacked;

  /// 本书覆盖的设置项（键 → 编码值），读一次缓存，排版与翻译共用。
  Map<String, String> _bookOverrides = const <String, String>{};
  double _splitFraction = 0.5;

  /// 副窗「其他文章」指向的章节；在全部书里按 id 反查。
  String _splitChapterId = '';

  String _splitTitle = '';
  String _splitText = '';
  String _splitLoadedKey = '';
  List<String> _splitParagraphs = const <String>[];

  /// 副窗实际绘制的段落序号 → 原文段落序号（对照模式下 1 段变 2 段）。
  List<int> _splitParaMap = const <int>[];

  final FlutterTextSurface _splitSurface = FlutterTextSurface();
  final ScrollController _splitController = ScrollController();

  /// 译文以原文段落/句子文本为键：换粒度不会丢已有译文。
  final Map<String, String> _splitTranslations = <String, String>{};
  final Set<String> _splitPending = <String>{};

  /// 已经失败过的翻译单元（原文段 + 粒度 + 文本）。自动重试不会再碰它们，
  /// 只有用户点重试才清空；否则一次网络失败会在每帧 build 后重新打接口。
  final Set<String> _splitFailed = <String>{};
  bool _splitHinted = false;
  bool _splitTranslateFailed = false;
  bool _syncing = false;

  /// 副窗在整页坐标里的原点与主窗尺寸，浮层定位要用。
  Offset _paneOrigin = Offset.zero;
  Size? _paneSize;
  ReaderStyle? _lastLayoutStyle;
  Size? _lastLayoutViewport;
  Size _splitSize = Size.zero;

  List<Annotation> _chapterAnnotations = const <Annotation>[];

  /// 本章已翻过的词句区间，用于正文标记。
  List<TranslationMark> _chapterMarks = const <TranslationMark>[];

  /// 标注对应的绘制颜色。只在标注列表或主题变化时重算一次，
  /// 绘制器每帧直接引用，避免每次 build 都 map().toList()。
  List<Color> _annotationColors = const <Color>[];
  List<Annotation>? _annotationColorsSource;
  AppTokens? _annotationColorsTokens;

  /// 绘制器缓存：输入（surface 版本、标注、选区、窗口等）没变时复用同一个
  /// painter 实例，备注角标的 TextPainter 缓存才能跨帧存活。
  /// 键里都是引用/值比较，容量有上限，避免翻页时无界增长。
  final Map<_SurfacePainterKey, ReaderSurfacePainter> _surfacePainters =
      <_SurfacePainterKey, ReaderSurfacePainter>{};
  static const int _surfacePainterCacheMax = 6;

  /// 查词/翻译气泡。null 表示没有气泡。
  _BubbleData? _bubble;

  /// 单击划线后贴在段落底部的笔记小字；null 表示没有浮层。
  Annotation? _inlineNote;

  /// 行内笔记挂在第几个原始段落之后（按 `\n` 计数）；-1 表示没有。
  int _inlineNoteParagraph = -1;

  /// 排版重排后为保持阅读位置而主动 jumpTo 时，不要把它当成用户滚动而收起笔记。
  bool _suppressInlineNoteClose = false;

  /// 上一次排版时给行内笔记预留的段落与高度，用来判断是否需要重排。
  int _lastLayoutNoteParagraph = -1;
  double _lastLayoutNoteHeight = 0;

  /// 角标注释的弹窗卡片（与划线行内笔记分开）。
  Annotation? _badgePopup;

  /// 最近一次主窗排版结果，行内备注取它的正文宽度与段落底。
  ReaderLayout? _lastLayout;

  final ScrollController _scrollController = ScrollController();
  bool _barsVisible = false;
  double _chapterFraction = 0;
  Timer? _saveDebounce;
  bool _restored = false;
  int? _pendingRestoreOff;
  bool _started = false;

  /// 桌面端工具栏参与 Column 布局，翻页页高不该再扣一次工具栏高度。
  bool _barsInLayout = false;

  // 选区：锚点 + 端点，渲染时取 min/max。
  int? _selectionAnchor;
  int? _selectionExtent;
  bool _menuOpen = false;

  bool get _hasSelection =>
      _selectionAnchor != null && _selectionExtent != null;

  int get _selectionStart => (_selectionAnchor ?? 0) < (_selectionExtent ?? 0)
      ? _selectionAnchor!
      : _selectionExtent!;

  int get _selectionEnd => (_selectionAnchor ?? 0) < (_selectionExtent ?? 0)
      ? _selectionExtent!
      : _selectionAnchor!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    final services = AppScope.of(context);
    final BookRepository? repository = widget.repository ?? services.books;
    if (repository == null) {
      _error = AppLocalizations.of(context).readerLoadFailed;
      return;
    }
    _repository = repository;
    final AnnotationRepository? annotations =
        widget.annotationRepository ?? services.annotations;
    if (annotations == null) {
      _error = AppLocalizations.of(context).readerLoadFailed;
      return;
    }
    _annotations = annotations;
    _vocab = services.vocab;
    _dict = services.dict;
    _lookups = services.lookups;
    _bookmarks = services.bookmarks;
    _translate = services.translate;
    _settings = services.settings;
    // 设置页改字号（尤其行内备注字号）时，阅读页若还挂在栈里也要跟着重画。
    _settings?.addListener(_handleSettingsChanged);
    _stats = services.stats;
    _flow = _settings!.get(SettingsKeys.readerFlow);
    _restoreSplitPrefs();
    // 桌面端用鼠标：工具栏常显，避免"要点中间才出来"这一步没人能猜到。
    if (context.tokens.isDesktop) {
      _barsVisible = true;
    }
    WidgetsBinding.instance.addObserver(this);
    _scrollController.addListener(_handleScroll);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_saveProgress());
    }
  }

  /// 全局设置变化：排版与行内备注字号都可能变，直接重建一次。
  void _handleSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings?.removeListener(_handleSettingsChanged);
    _saveDebounce?.cancel();
    unawaited(_saveProgress());
    _pageController.dispose();
    _scrollController.dispose();
    _splitController.removeListener(_handleSplitScroll);
    _splitController.dispose();
    // 页面销毁时统一释放角标 TextPainter；绘制过程中不 dispose。
    for (final ReaderSurfacePainter painter in _surfacePainters.values) {
      painter.disposeMarkerCache();
    }
    _surfacePainters.clear();
    _splitSurface.dispose();
    _surface.dispose();
    super.dispose();
  }

  void _restoreSplitPrefs() {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return;
    }
    _splitDirection = settings.get(SettingsKeys.readerSplitDirection);
    _splitContent = settings.get(SettingsKeys.readerSplitContent);
    _splitDisplay = settings.get(SettingsKeys.readerSplitDisplay);
    _splitScroll = settings.get(SettingsKeys.readerSplitScroll);
    _splitGranularity = settings.get(SettingsKeys.readerSplitGranularity);
    _splitPair = settings.get(SettingsKeys.readerSplitPair);
    _splitChapterId = settings.get(SettingsKeys.readerSplitChapter);
    _splitFraction = settings
        .get(SettingsKeys.readerSplitFraction)
        .clamp(0.25, 0.75);
    _splitOpen = settings.get(SettingsKeys.readerSplitOpen);
    _splitController.addListener(_handleSplitScroll);
  }

  void _saveSplitSetting<T>(SettingKey<T> key, T value) {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return;
    }
    unawaited(settings.set(key, value));
  }

  /// 读取本书覆盖表；失败按“没有覆盖”处理，不阻塞阅读。
  Future<Map<String, String>> _loadBookOverrides() async {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return const <String, String>{};
    }
    try {
      return await settings.bookOverrides(widget.bookId);
    } catch (_) {
      return const <String, String>{};
    }
  }

  /// 单书覆盖优先，其次全局设置。
  T _value<T>(SettingKey<T> key) {
    final String? raw = _bookOverrides[key.id];
    if (raw != null) {
      return key.codec.decode(raw);
    }
    return _settings?.get(key) ?? key.defaultValue;
  }

  /// 本书的翻译目标语言（单书覆盖 > 全局）。
  String get _bookTargetLang => _value(SettingsKeys.translateTarget).code;

  Future<void> _reloadBookOverrides() async {
    // 切阅读方式（翻页 ↔ 滚动）会换一套坐标，先记字符位置再恢复。
    final int anchor = _currentOffset();
    final ReadingFlow previousFlow = _flow;
    final Map<String, String> overrides = await _loadBookOverrides();
    if (!mounted) {
      return;
    }
    setState(() {
      _bookOverrides = overrides;
      _flow = _value(SettingsKeys.readerFlow);
    });
    if (_flow != previousFlow) {
      _restored = false;
      _pendingRestoreOff = anchor;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _restoreTo(anchor, force: true);
        }
      });
    }
  }

  Future<void> _load() async {
    try {
      final Book? book = await _repository.findBook(widget.bookId);
      if (book == null) {
        setState(() => _error = AppLocalizations.of(context).readerBookMissing);
        return;
      }
      final List<Chapter> chapters = await _repository.chaptersOf(
        widget.bookId,
      );
      final ReadingPosition? position = await _repository.lastPosition(
        widget.bookId,
      );
      // 单书覆盖：读一次缓存起来，排版与翻译都从这里取值。
      final Map<String, String> overrides = await _loadBookOverrides();
      if (!mounted) {
        return;
      }
      setState(() {
        _bookOverrides = overrides;
        _flow = _value(SettingsKeys.readerFlow);
      });

      int index = 0;
      final String? preferredChapter =
          widget.initialChapterId ?? position?.chapterId;
      if (preferredChapter != null) {
        final int found = chapters.indexWhere(
          (Chapter c) => c.id == preferredChapter,
        );
        if (found >= 0) {
          index = found;
        }
      }
      final String text = chapters.isEmpty
          ? ''
          : await _repository.readChapterText(chapters[index]);
      final List<Annotation> annotations = chapters.isEmpty
          ? const <Annotation>[]
          : await _annotations.annotationsOfChapter(
              book.id,
              chapters[index].id,
            );

      if (!mounted) {
        return;
      }
      setState(() {
        _book = book;
        _chapters = chapters;
        _chapterIndex = index;
        _chapterText = text;
        _chapterAnnotations = annotations;
        _error = null;
      });
      final int? restoreOffset = widget.initialOffset ?? position?.charOffset;
      _pendingRestoreOff = restoreOffset;
      if (_splitOpen) {
        unawaited(_reloadSplitContent(force: true));
      }
      if (restoreOffset != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _restoreTo(restoreOffset);
          }
        });
      } else {
        _restored = true;
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = AppLocalizations.of(context).readerLoadFailed);
    }
  }

  void _restoreTo(int charOffset, {bool force = false}) {
    if (_restored && !force) {
      return;
    }
    if (_flow == ReadingFlow.page && !_splitOpen) {
      // 翻页模式没有滚动控制器，位置要等第一帧拿到页高之后再对。
      if (_pageHeight <= 0 || !_pageController.hasClients) {
        return;
      }
      _pageIndex = _pageIndexForOffset(charOffset);
      _lastPagedOffset = charOffset;
      _pageController.jumpToPage(_pageIndex);
      _restored = true;
      return;
    }
    if (!_scrollController.hasClients) {
      return;
    }
    final double y = _surface.offsetToY(charOffset) - 16;
    final double max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(y.clamp(0, max));
    _restored = true;
  }

  /// 字符偏移落在第几页。恢复位置与页高变化后守恒都用这一处。
  int _pageIndexForOffset(int charOffset) {
    if (_pageTops.isEmpty) {
      return 0;
    }
    final double y = _surface.offsetToY(charOffset);
    int page = 0;
    for (int i = 0; i < _pageTops.length; i++) {
      if (_pageTops[i] <= y + 1) {
        page = i;
      } else {
        break;
      }
    }
    return page.clamp(0, _pageCount - 1);
  }

  Future<void> _openChapter(int index) async {
    if (index < 0 || index >= _chapters.length || index == _chapterIndex) {
      return;
    }
    await _saveProgress();
    final String text = await _repository.readChapterText(_chapters[index]);
    final List<Annotation> annotations = await _annotations
        .annotationsOfChapter(widget.bookId, _chapters[index].id);
    final List<TranslationMark> marks = await _marksOf(_chapters[index].id);
    if (!mounted) {
      return;
    }
    _clearSelection();
    setState(() {
      _chapterIndex = index;
      _chapterText = text;
      _chapterAnnotations = annotations;
      _chapterMarks = marks;
      _bubble = null;
      _inlineNote = null;
      _inlineNoteParagraph = -1;
      _badgePopup = null;
      _chapterFraction = 0;
    });
    _surface.dispose();
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    // 换章后翻页模式必须从头开始，否则 PageController 会停在新章的旧页号上。
    _pageIndex = 0;
    _lastPagedOffset = 0;
    _pageCount = 1;
    _pageTops = const <double>[0];
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
    if (_splitOpen && _splitContent == SplitContent.chapter) {
      unawaited(_reloadSplitContent(force: true));
    }
    unawaited(_saveProgress());
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    _syncSecondary();
    final double max = _scrollController.position.maxScrollExtent;
    final double fraction = max <= 0
        ? 0
        : (_scrollController.offset / max).clamp(0.0, 1.0);
    if ((fraction - _chapterFraction).abs() > 0.002) {
      setState(() => _chapterFraction = fraction);
    }
    // 选区不清：菜单与手柄都按正文坐标定位，会跟着正文一起走；
    // 早先「一滚就清」导致长句拖到边缘自动滚动时选区立刻消失。
    if (_bubble != null) {
      _closeBubble();
    }
    // 备注小字/角标弹窗依附于段落位置，滚动后就不再对得上，直接收起。
    // 排版层为保持位置主动 jumpTo 时不算用户滚动，否则展开即被收起。
    if (_inlineNote != null && !_suppressInlineNoteClose) {
      _closeInlineNote();
    }
    if (_badgePopup != null) {
      _closeBadgePopup();
    }
    _saveDebounce?.cancel();
    _saveDebounce = Timer(
      const Duration(milliseconds: 800),
      () => unawaited(_saveProgress()),
    );
  }

  /// 全书进度。
  ///
  /// 章节长度差别很大时按章序平均会失真（第一章占 5% 却算成 33%），
  /// 所以优先用导入时写入的累计字符偏移：`(本章起点 + 章内比例 × 本章长度) / 全书字数`。
  /// 旧库 `char_offset` 全是 0，这时回落到按章序估算，不至于算不出来。
  double _bookFraction() {
    if (_chapters.isEmpty) {
      return 0;
    }
    final int total = _book?.wordCount ?? 0;
    final bool hasOffsets = _chapters.any((Chapter c) => c.charOffset > 0);
    if (hasOffsets && total > 0) {
      final int start = _chapters[_chapterIndex].charOffset;
      final int end = _chapterIndex + 1 < _chapters.length
          ? _chapters[_chapterIndex + 1].charOffset
          : total;
      final int span = end > start ? end - start : 0;
      final double within = span > 0 ? _chapterFraction * span : 0;
      return ((start + within) / total).clamp(0.0, 1.0);
    }
    return ((_chapterIndex + _chapterFraction) / _chapters.length).clamp(
      0.0,
      1.0,
    );
  }

  Future<void> _saveProgress() async {
    final Book? book = _book;
    if (book == null || _chapters.isEmpty) {
      return;
    }
    // 位置还没恢复或翻页页表还没算出来时不要写库：
    // 这时保存的 0 会把上一次的正确位置覆盖掉。
    if (!_restored && _pendingRestoreOff != null) {
      return;
    }
    if (_flow == ReadingFlow.page && !_splitOpen && _pageHeight <= 0) {
      return;
    }
    final Chapter chapter = _chapters[_chapterIndex];
    final int offset = _currentOffset();
    final double bookPercent = _bookFraction();
    // 同一章内进度前进了多少字，就记多少；换章或回退不记。
    final int? previous = _lastStatOffset;
    if (_value(SettingsKeys.statisticsEnabled) &&
        previous != null &&
        _lastStatChapter == chapter.id &&
        offset > previous) {
      await _stats?.addRead(offset - previous);
    }
    _lastStatOffset = offset;
    _lastStatChapter = chapter.id;
    try {
      await _repository.savePosition(
        bookId: book.id,
        chapterId: chapter.id,
        charOffset: offset,
        chapterText: _chapterText,
        percent: bookPercent,
      );
    } catch (_) {
      // 进度保存失败不打断阅读。
    }
  }

  // ---------- 分窗对照 ----------

  /// 载入副窗正文。笔记模式不读文件，直接用本章标注。
  Future<void> _reloadSplitContent({bool force = false}) async {
    if (!_splitOpen || _splitCollapsed) {
      return;
    }
    if (_splitContent == SplitContent.notes) {
      _splitLoadedKey = 'notes';
      return;
    }
    final String chapterId = _splitContent == SplitContent.chapter
        ? (_chapters.isEmpty ? '' : _chapters[_chapterIndex].id)
        : _splitChapterId.trim();
    if (chapterId.isEmpty) {
      if (mounted) {
        setState(() {
          _splitLoadedKey = 'empty';
          _splitTitle = '';
          _splitText = '';
          _splitParagraphs = const <String>[];
        });
      }
      return;
    }
    final String key = '$chapterId|${_splitDisplay.name}';
    if (!force && _splitLoadedKey == key) {
      return;
    }
    for (final Chapter chapter in _chapters) {
      if (chapter.id == chapterId) {
        final String title = _splitContent == SplitContent.chapter
            ? (_chapters[_chapterIndex].displayTitle)
            : '${_book?.title ?? ''} · ${chapter.displayTitle}';
        await _applySplitChapter(chapter, title, key);
        return;
      }
    }
    final BookRepository repository = _repository;
    try {
      final List<Book> books = await repository.listBooks();
      for (final Book book in books) {
        final List<Chapter> chapters = await repository.chaptersOf(book.id);
        for (final Chapter chapter in chapters) {
          if (chapter.id == chapterId) {
            await _applySplitChapter(
              chapter,
              '${book.title} · ${chapter.displayTitle}',
              key,
            );
            return;
          }
        }
      }
    } catch (_) {
      // 找不到就当作空，不打断阅读。
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _splitLoadedKey = 'missing';
      _splitTitle = '';
      _splitText = '';
      _splitParagraphs = const <String>[];
    });
  }

  Future<void> _applySplitChapter(
    Chapter chapter,
    String title,
    String key,
  ) async {
    final String text = await _repository.readChapterText(chapter);
    if (!mounted) {
      return;
    }
    setState(() {
      _splitLoadedKey = key;
      _splitTitle = title;
      _splitText = text;
      _splitParagraphs = splitParagraphs(text);
      _splitTranslations.clear();
      _splitPending.clear();
      _splitFailed.clear();
      _splitHinted = false;
      _splitTranslateFailed = false;
    });
    _splitSurface.dispose();
    if (_splitController.hasClients) {
      _splitController.jumpTo(0);
    }
  }

  /// 副窗要绘制的文本与「绘制段落 → 原文段落」映射。
  (String, List<int>) _splitDisplayData() {
    // 对照里选「译文替换」时只显示译文，仍是同一种对照布局。
    final SplitDisplay effective =
        _splitDisplay == SplitDisplay.paired &&
            _splitPair == SplitPairLayout.replace
        ? SplitDisplay.translated
        : _splitDisplay;
    return buildSplitDisplay(
      source: _splitText,
      paragraphs: _splitParagraphs,
      translations: _splitTranslations,
      display: effective,
      granularity: _splitGranularity,
    );
  }

  /// 段落是否需要翻译：至少含一个字母或汉字，且不是纯符号。
  bool _translatable(String text) {
    return RegExp(r'[A-Za-z\u4e00-\u9fff]').hasMatch(text);
  }

  /// 可见段落按需取译文：每次最多发起 6 个请求，避免一次性打满接口。
  void _ensureVisibleTranslations() {
    if (!_splitOpen ||
        _splitCollapsed ||
        _splitDisplay == SplitDisplay.original ||
        _splitParagraphs.isEmpty) {
      return;
    }
    final TranslateService? service = _translate;
    final SettingsRepository? settings = _settings;
    if (service == null ||
        settings == null ||
        !settings.get(SettingsKeys.translateOnline)) {
      if (!_splitHinted) {
        _splitHinted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showMessage(
              context,
              AppLocalizations.of(context).readerSplitTranslateOff,
            );
          }
        });
      }
      return;
    }
    final double top = _splitController.hasClients
        ? _splitController.offset
        : 0;
    final double height = _splitSize.height <= 0 ? 600 : _splitSize.height;
    final double bottom = top + height;
    final List<LaidOutParagraph> laid = _splitSurface.paragraphs;
    int started = 0;
    for (int i = 0; i < laid.length && started < 6; i++) {
      final LaidOutParagraph paragraph = laid[i];
      if (paragraph.bottom < top - 240 || paragraph.top > bottom + 240) {
        continue;
      }
      final int source = i < _splitParaMap.length ? _splitParaMap[i] : i;
      if (source >= _splitParagraphs.length) {
        continue;
      }
      final String raw = _splitParagraphs[source];
      final List<String> units = _splitGranularity == SplitGranularity.sentence
          ? splitSentences(raw)
          : <String>[raw];
      for (final String unit in units) {
        final String unitKey = _splitUnitKey(source, unit);
        if (_splitTranslations.containsKey(unit) ||
            _splitPending.contains(unitKey) ||
            _splitFailed.contains(unitKey)) {
          continue;
        }
        if (!_translatable(unit)) {
          continue;
        }
        _splitPending.add(unitKey);
        started++;
        unawaited(_translateUnit(unit, unitKey));
        if (started >= 6) {
          break;
        }
      }
    }
  }

  /// 翻译失败状态的键：同一段文本在不同段落/粒度下分别是独立单元，
  /// 一段失败不能把另一段（或另一种切分）也标记成失败。
  String _splitUnitKey(int paragraph, String unit) =>
      '${_splitGranularity.name}|$paragraph|$unit';

  /// 翻译一段或一句；结果以源文本为键写回，换粒度也能复用。
  Future<void> _translateUnit(String text, String unitKey) async {
    final TranslateService? service = _translate;
    try {
      final String translated = await _translateChunked(service!, text);
      if (!mounted) {
        return;
      }
      setState(() {
        _splitTranslations[text] = translated;
        _splitPending.remove(unitKey);
        _splitFailed.remove(unitKey);
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _splitPending.remove(unitKey);
        _splitFailed.add(unitKey);
      });
      // 每个失败单元只留一条日志；失败后不会被自动重试，不会反复刷屏。
      AppLog.warn('分窗译文失败（$unitKey）：$error');
      if (!_splitTranslateFailed) {
        _splitTranslateFailed = true;
        showMessageAction(
          context,
          AppLocalizations.of(context).readerSplitTranslateFailed,
          actionLabel: AppLocalizations.of(context).commonRetry,
          onAction: _retrySplitTranslations,
        );
      }
    }
  }

  /// 用户主动重试：清掉失败标记并重新取当前可见段落，不自动无限重试。
  void _retrySplitTranslations() {
    if (!mounted || _splitFailed.isEmpty) {
      return;
    }
    setState(() {
      _splitFailed.clear();
      _splitTranslateFailed = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _ensureVisibleTranslations();
      }
    });
  }

  /// 单次请求上限约 500 字符：长段落按句切开逐段翻，再拼回去。
  Future<String> _translateChunked(
    TranslateService service,
    String text,
  ) async {
    if (text.length <= 420) {
      final TranslationResult result = await service.sentence(
        text,
        targetLang: _bookTargetLang,
      );
      return result.text;
    }
    final List<String> chunks = <String>[];
    final StringBuffer current = StringBuffer();
    for (final String sentence in text.split(RegExp(r'(?<=[。！？.!?])'))) {
      if (sentence.isEmpty) {
        continue;
      }
      if (current.length + sentence.length > 420 && current.length > 0) {
        chunks.add(current.toString());
        current.clear();
      }
      current.write(sentence);
    }
    if (current.length > 0) {
      chunks.add(current.toString());
    }
    final List<String> parts = <String>[];
    for (final String chunk in chunks) {
      final TranslationResult result = await service.sentence(
        chunk,
        targetLang: _bookTargetLang,
      );
      parts.add(result.text);
    }
    return parts.join(' ');
  }

  /// 主窗滚动 → 副窗。
  void _syncSecondary() {
    if (!_splitOpen ||
        _splitCollapsed ||
        _splitScroll == SplitScroll.independent ||
        _splitContent == SplitContent.notes ||
        _syncing) {
      return;
    }
    if (!_splitController.hasClients || _splitSurface.paragraphs.isEmpty) {
      return;
    }
    final double max = _splitController.position.maxScrollExtent;
    double target;
    if (_splitScroll == SplitScroll.ratio) {
      final double maxPrimary = _scrollController.position.maxScrollExtent;
      final double fraction = maxPrimary <= 0
          ? 0
          : _scrollController.offset / maxPrimary;
      target = fraction * max;
    } else {
      final int sourceIndex = _primaryParagraphIndex();
      target = _secondaryYForParagraph(sourceIndex);
    }
    _syncing = true;
    try {
      _splitController.jumpTo(target.clamp(0.0, max));
    } finally {
      _syncing = false;
    }
  }

  /// 副窗滚动 → 主窗。
  void _handleSplitScroll() {
    if (!_splitOpen ||
        _splitCollapsed ||
        _splitScroll == SplitScroll.independent ||
        _splitContent == SplitContent.notes ||
        _syncing) {
      return;
    }
    _syncPrimaryFromSplit();
  }

  void _syncPrimaryFromSplit() {
    if (!_scrollController.hasClients || _splitSurface.paragraphs.isEmpty) {
      return;
    }
    final double max = _scrollController.position.maxScrollExtent;
    double target;
    if (_splitScroll == SplitScroll.ratio) {
      final double maxSecondary = _splitController.hasClients
          ? _splitController.position.maxScrollExtent
          : 0;
      final double fraction = maxSecondary <= 0
          ? 0
          : _splitController.offset / maxSecondary;
      target = fraction * max;
    } else {
      final int displayed = _splitParagraphIndexAt(_splitController.offset);
      final int source = displayed < _splitParaMap.length
          ? _splitParaMap[displayed]
          : displayed;
      target = _primaryYForParagraph(source);
    }
    _syncing = true;
    try {
      _scrollController.jumpTo(target.clamp(0.0, max));
    } finally {
      _syncing = false;
    }
  }

  /// 主窗视口顶端所在的段落序号。
  int _primaryParagraphIndex() {
    final double top = _scrollController.hasClients
        ? _scrollController.offset
        : 0;
    final List<LaidOutParagraph> paragraphs = _surface.paragraphs;
    for (int i = 0; i < paragraphs.length; i++) {
      if (paragraphs[i].bottom >= top) {
        return i;
      }
    }
    return paragraphs.isEmpty ? 0 : paragraphs.length - 1;
  }

  int _splitParagraphIndexAt(double y) {
    final List<LaidOutParagraph> paragraphs = _splitSurface.paragraphs;
    for (int i = 0; i < paragraphs.length; i++) {
      if (paragraphs[i].bottom >= y) {
        return i;
      }
    }
    return paragraphs.isEmpty ? 0 : paragraphs.length - 1;
  }

  double _secondaryYForParagraph(int sourceIndex) {
    final List<LaidOutParagraph> paragraphs = _splitSurface.paragraphs;
    if (paragraphs.isEmpty) {
      return 0;
    }
    for (int i = 0; i < paragraphs.length; i++) {
      final int source = i < _splitParaMap.length ? _splitParaMap[i] : i;
      if (source >= sourceIndex) {
        return paragraphs[i].top;
      }
    }
    return paragraphs.last.top;
  }

  double _primaryYForParagraph(int sourceIndex) {
    final List<LaidOutParagraph> paragraphs = _surface.paragraphs;
    if (paragraphs.isEmpty) {
      return 0;
    }
    final int index = sourceIndex.clamp(0, paragraphs.length - 1);
    return _surface.offsetToY(paragraphs[index].startOffset);
  }

  /// 关闭分窗：把当前滚动位置同步给翻页状态，再退出分窗。
  ///
  /// 只复位 `_splitOpen` 不更新 `_lastPagedOffset` 时，下一帧
  /// `_buildPagedBody` 会按旧页首把读者拽回分窗前那一页。
  void _closeSplit() {
    if (!_splitOpen) {
      return;
    }
    final int pos = _currentOffset();
    final int page = _pageIndexForOffset(pos);
    setState(() {
      _splitOpen = false;
      _splitCollapsed = false;
      _splitFloating = false;
      _lastPagedOffset = pos;
      _pageIndex = page;
    });
    _saveSplitSetting(SettingsKeys.readerSplitOpen, false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _splitOpen) {
        return;
      }
      final int target = _pageIndexForOffset(pos);
      _lastPagedOffset = pos;
      _pageIndex = target;
      if (_flow == ReadingFlow.page && _pageController.hasClients) {
        _pageController.jumpToPage(target);
      }
      setState(() {});
    });
  }

  Future<void> _showSplitSheet() async {
    unawaited(_saveProgress());
    // 打开分窗会把正文从翻页切成滚动排版，先记住字符位置再恢复，
    // 否则控制器重新 attach 后回到本章开头。
    final int? anchor = _splitOpen ? null : _currentOffset();
    setState(() => _splitOpen = true);
    _saveSplitSetting(SettingsKeys.readerSplitOpen, true);
    if (anchor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _scrollToOffset(anchor);
        }
      });
    }
    if (_splitContent != SplitContent.notes) {
      unawaited(_reloadSplitContent(force: true));
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => SplitSheet(
        initial: SplitViewState(
          direction: _splitDirection,
          fraction: _splitFraction,
          content: _splitContent,
          display: _splitDisplay,
          scroll: _splitScroll,
          granularity: _splitGranularity,
          pair: _splitPair,
          floating: _splitFloating,
        ),
        onDirection: (SplitDirection value) {
          setState(() {
            _splitDirection = value;
            _splitFloating = false;
            _splitCollapsed = false;
          });
          _saveSplitSetting(SettingsKeys.readerSplitDirection, value);
        },
        onFloating: (bool value) {
          setState(() {
            _splitFloating = value;
            _splitCollapsed = false;
          });
        },
        onContent: (SplitContent value) {
          setState(() {
            _splitContent = value;
            _splitLoadedKey = '';
          });
          _saveSplitSetting(SettingsKeys.readerSplitContent, value);
          unawaited(_reloadSplitContent(force: true));
        },
        onDisplay: (SplitDisplay value) {
          setState(() {
            _splitDisplay = value;
            _splitLoadedKey = '';
          });
          _saveSplitSetting(SettingsKeys.readerSplitDisplay, value);
          unawaited(_reloadSplitContent(force: true));
        },
        onScroll: (SplitScroll value) {
          setState(() => _splitScroll = value);
          _saveSplitSetting(SettingsKeys.readerSplitScroll, value);
        },
        onPair: (SplitPairLayout value) {
          setState(() => _splitPair = value);
          _saveSplitSetting(SettingsKeys.readerSplitPair, value);
        },
        onGranularity: (SplitGranularity value) {
          setState(() {
            _splitGranularity = value;
            // 换粒度后旧单元的失败标记不再适用，允许按新切分重新取。
            _splitFailed.clear();
            _splitTranslateFailed = false;
          });
          _saveSplitSetting(SettingsKeys.readerSplitGranularity, value);
        },
        onFraction: (double value) {
          setState(() => _splitFraction = value);
          _saveSplitSetting(SettingsKeys.readerSplitFraction, value);
        },
        onSwap: () => setState(() => _splitSwapped = !_splitSwapped),
        onCollapse: () => setState(() => _splitCollapsed = true),
        onClose: _closeSplit,
        onPickOther: () => unawaited(_pickOtherChapter()),
      ),
    );
    if (!mounted) {
      return;
    }
    // 关闭面板后补一次：方向、比例可能刚改过，副窗要按新宽度重排。
    if (_splitOpen) {
      unawaited(_reloadSplitContent());
    }
  }

  Future<void> _pickOtherChapter() async {
    final BookRepository repository = _repository;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final List<Book> books = await repository.listBooks();
    if (!mounted) {
      return;
    }
    if (books.isEmpty) {
      showMessage(context, l10n.readerSplitEmpty);
      return;
    }
    final Book? book = await showModalBottomSheet<Book>(
      context: context,
      backgroundColor: tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Text(
                l10n.readerSplitPickBook,
                style: tokens.typography.title,
              ),
            ),
            for (final Book item in books)
              ListTile(
                title: Text(item.title, style: tokens.typography.body),
                onTap: () => Navigator.of(sheetContext).pop(item),
              ),
          ],
        ),
      ),
    );
    if (book == null || !mounted) {
      return;
    }
    final List<Chapter> chapters = await repository.chaptersOf(book.id);
    if (!mounted) {
      return;
    }
    final Chapter? chapter = await showModalBottomSheet<Chapter>(
      context: context,
      backgroundColor: tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: chapters.length + 1,
          itemBuilder: (BuildContext context, int index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Text(
                  l10n.readerSplitPick,
                  style: tokens.typography.title,
                ),
              );
            }
            final Chapter item = chapters[index - 1];
            return ListTile(
              title: Text(item.displayTitle, style: tokens.typography.body),
              onTap: () => Navigator.of(sheetContext).pop(item),
            );
          },
        ),
      ),
    );
    if (chapter == null || !mounted) {
      return;
    }
    setState(() {
      _splitContent = SplitContent.other;
      _splitChapterId = chapter.id;
      _splitLoadedKey = '';
    });
    _saveSplitSetting(SettingsKeys.readerSplitContent, SplitContent.other);
    _saveSplitSetting(SettingsKeys.readerSplitChapter, chapter.id);
    unawaited(_reloadSplitContent(force: true));
  }

  // ---------- 书签 ----------

  int _currentOffset() {
    if (_flow == ReadingFlow.page && !_splitOpen) {
      return _surface.yToOffset(_viewTop);
    }
    return _scrollController.hasClients
        ? _surface.yToOffset(_scrollController.offset)
        : 0;
  }

  /// 在当前阅读位置加一条书签。允许在同一本书里存多条。
  Future<void> _addBookmark() async {
    final BookmarkRepository? repository = _bookmarks;
    final Book? book = _book;
    if (repository == null || book == null || _chapters.isEmpty) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Chapter chapter = _chapters[_chapterIndex];
    final int offset = _currentOffset();
    try {
      final (int sentenceStart, int sentenceEnd) = _sentenceAround(
        offset.clamp(0, _chapterText.isEmpty ? 0 : _chapterText.length - 1),
        offset.clamp(0, _chapterText.isEmpty ? 0 : _chapterText.length - 1),
      );
      final String sentence = _chapterText.isEmpty
          ? ''
          : _chapterText.substring(sentenceStart, sentenceEnd).trim();
      await repository.add(
        bookId: book.id,
        chapterId: chapter.id,
        charOffset: offset,
        textHash: TextAnchor.hashText(
          _chapterText.isEmpty
              ? ''
              : _chapterText.substring(
                  offset.clamp(0, _chapterText.length),
                  (offset + 32).clamp(0, _chapterText.length),
                ),
        ),
        firstSentence: sentence,
      );
      if (mounted) {
        showMessage(context, l10n.readerBookmarkAdded);
      }
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.readerAnnotationFailed);
      }
    }
  }

  Future<void> _showBookmarkSheet() async {
    unawaited(_saveProgress());
    final BookmarkRepository? repository = _bookmarks;
    final Book? book = _book;
    if (repository == null || book == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    List<Bookmark> marks;
    try {
      marks = await repository.listOf(book.id);
    } catch (_) {
      marks = const <Bookmark>[];
    }
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setSheetState) {
          Future<void> reload() async {
            final List<Bookmark> next = await repository.listOf(book.id);
            if (sheetContext.mounted) {
              setSheetState(() => marks = next);
            }
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x4,
                    AppSpacing.x4,
                    AppSpacing.x2,
                    AppSpacing.x2,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.bookmarkSheetTitle,
                          style: tokens.typography.title,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await _addBookmark();
                          await reload();
                        },
                        child: Text(l10n.bookmarkAdd),
                      ),
                    ],
                  ),
                ),
                if (marks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.x6),
                    child: Text(
                      l10n.bookmarkEmpty,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textTertiary,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: marks.length,
                      itemBuilder: (BuildContext context, int index) {
                        final Bookmark mark = marks[index];
                        String chapterTitle = '';
                        for (final Chapter item in _chapters) {
                          if (item.id == mark.chapterId) {
                            chapterTitle = item.displayTitle;
                            break;
                          }
                        }
                        return ListTile(
                          title: Text(
                            mark.preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typography.body,
                          ),
                          subtitle: chapterTitle.isEmpty
                              ? null
                              : Text(
                                  chapterTitle,
                                  style: tokens.typography.caption.copyWith(
                                    color: tokens.colors.textSecondary,
                                  ),
                                ),
                          trailing: IconButton(
                            tooltip: l10n.bookmarkDeleted,
                            onPressed: () async {
                              await repository.remove(mark.id);
                              await reload();
                            },
                            icon: const Icon(LucideIcons.trash2, size: 18),
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            unawaited(_jumpToBookmark(mark));
                          },
                        );
                      },
                    ),
                  ),
                const SizedBox(height: AppSpacing.x2),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _jumpToBookmark(Bookmark mark) async {
    final int index = _chapters.indexWhere(
      (Chapter c) => c.id == mark.chapterId,
    );
    if (index < 0) {
      return;
    }
    if (index != _chapterIndex) {
      await _openChapter(index);
    }
    if (!mounted) {
      return;
    }
    _restored = false;
    _pendingRestoreOff = mark.charOffset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _restoreTo(mark.charOffset);
      }
    });
  }

  /// 把主窗移到某个字符偏移（笔记、书签共用）。
  void _scrollToOffset(int offset) {
    if (_flow == ReadingFlow.page && !_splitOpen) {
      if (!_pageController.hasClients) {
        return;
      }
      final double y = _surface.offsetToY(offset);
      int page = 0;
      for (int i = 0; i < _pageTops.length; i++) {
        if (_pageTops[i] <= y + 1) {
          page = i;
        } else {
          break;
        }
      }
      _pageIndex = page.clamp(0, _pageCount - 1);
      _pageController.jumpToPage(_pageIndex);
      return;
    }
    if (!_scrollController.hasClients) {
      return;
    }
    final double max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo((_surface.offsetToY(offset) - 16).clamp(0.0, max));
  }

  // ---------- 选区 ----------

  /// 长按正文：先角标、再划线，最后才是原来的选字。
  ///
  /// 角标命中时直接进入注释编辑；长按划线文字仍走选区菜单（翻译/复制等），
  /// 只有按在横线上才算「编辑这条划线的笔记」。行内笔记展开时长按空白只负责收起。
  void _handleSurfaceLongPress(Offset local, ReaderLayout layout) {
    final Annotation? marker = _noteNear(local, layout);
    if (marker != null) {
      _openAnnotationEditor(marker);
      return;
    }
    final Annotation? highlight = _highlightNear(local, layout);
    if (highlight != null) {
      // 按在横线上是编辑；按在字上是选中，保留翻译/复制等菜单。
      if (_pressNearUnderline(local, highlight)) {
        _openAnnotationEditor(highlight);
      } else {
        _selectAnnotation(highlight);
      }
      return;
    }
    if (_badgePopup != null) {
      _closeBadgePopup();
      return;
    }
    if (_inlineNote != null) {
      _closeInlineNote();
      return;
    }
    _startSelection(local, layout);
  }

  /// 长按是否落在划线的下划线上（底边 10px 内）。
  bool _pressNearUnderline(Offset local, Annotation annotation) {
    for (final Rect rect in _surface.boxesForRange(
      annotation.startOffset,
      annotation.endOffset,
    )) {
      if (local.dx >= rect.left - 6 &&
          local.dx <= rect.right + 6 &&
          local.dy >= rect.bottom - 2 &&
          local.dy <= rect.bottom + 10) {
        return true;
      }
    }
    return false;
  }

  /// 选中一条已有标注，唤起常规选区菜单（翻译/复制/划线等）。
  void _selectAnnotation(Annotation annotation) {
    _closeInlineNote();
    _closeBadgePopup();
    HapticFeedback.selectionClick();
    setState(() {
      _selectionAnchor = annotation.startOffset;
      _selectionExtent = annotation.endOffset;
      _menuOpen = true;
    });
  }

  /// 原长按选字：命中位置扩到词边界。
  void _startSelection(Offset localPosition, ReaderLayout layout) {
    _closeInlineNote();
    final ReaderHit? hit = _surface.hitTest(layout, localPosition);
    if (hit == null) {
      return;
    }
    final (int start, int end) = _surface.wordBoundsAt(
      hit.offset,
      _chapterText,
    );
    HapticFeedback.selectionClick();
    setState(() {
      _selectionAnchor = start;
      _selectionExtent = end;
      _menuOpen = true;
    });
  }

  /// 单击划线：把它的笔记贴在段落底部。
  ///
  /// 调用方已经确认 [annotation] 有笔记内容；这里只负责收起别的浮层，
  /// 不再走卡片/对话框。笔记所在段落记下来，排版层据此给该段预留高度。
  void _showInlineNote(Annotation annotation) {
    _closeBubble();
    _clearSelection();
    setState(() {
      _inlineNote = annotation;
      _inlineNoteParagraph = _paragraphIndexAt(
        _chapterText,
        annotation.endOffset,
      );
    });
  }

  void _closeInlineNote() {
    if (_inlineNote == null) {
      return;
    }
    setState(() {
      _inlineNote = null;
      _inlineNoteParagraph = -1;
    });
  }

  /// 偏移落在按 `\n` 切分的第几个原始段落（空段也计数）。
  ///
  /// 只在展开行内笔记时调用一次，不放进每帧 build。
  int _paragraphIndexAt(String text, int offset) {
    final int end = offset.clamp(0, text.length);
    int index = 0;
    for (int i = 0; i < end; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        index++;
      }
    }
    return index;
  }

  /// 行内笔记正文在给定宽度下的高度；与 [Text] 用同一套字号、行高与缩放。
  double _inlineNoteTextHeight(
    AppTokens tokens,
    ReaderStyle style,
    double width,
  ) {
    final Annotation? note = _inlineNote;
    if (note == null) {
      return 0;
    }
    final String text = note.noteText?.isNotEmpty == true
        ? note.noteText!
        : note.text;
    final double noteSize = _value(SettingsKeys.readerNoteInlineSize)
        .clamp(_noteInlineSizeMin, _noteInlineSizeMax);
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: tokens.typography.caption.copyWith(
          fontSize: noteSize,
          height: 1.5,
        ),
      ),
      maxLines: 6,
      textDirection: TextDirection.ltr,
      textScaler: style.textScaler,
    )..layout(maxWidth: width);
    final double height = painter.height;
    painter.dispose();
    return height;
  }

  /// 单击角标：在角标旁弹出注释卡片。
  void _showBadgePopup(Annotation annotation) {
    _closeInlineNote();
    _closeBubble();
    _clearSelection();
    setState(() => _badgePopup = annotation);
  }

  void _closeBadgePopup() {
    if (_badgePopup == null) {
      return;
    }
    setState(() => _badgePopup = null);
  }

  /// 长按角标/横线：打开标注面板；注释只改文字，划线仍可改色/写笔记。
  void _openAnnotationEditor(Annotation annotation) {
    _closeInlineNote();
    _closeBadgePopup();
    _clearSelection();
    unawaited(_showAnnotationSheet(annotation));
  }

  void _extendSelection(Offset localPosition, ReaderLayout layout) {
    final ReaderHit? hit = _surface.hitTest(layout, localPosition);
    if (hit == null || _selectionAnchor == null) {
      return;
    }
    // 拖到视口上下边缘时自动滚动，长句才选得动。
    _autoScrollNearEdge(localPosition);
    final (int start, int end) = _surface.wordBoundsAt(
      hit.offset,
      _chapterText,
    );
    final int anchor = _selectionAnchor!;
    setState(() {
      _selectionExtent = hit.offset < anchor ? start : end;
      _menuOpen = true;
    });
  }

  /// 选区拖到屏幕上下边缘时自动滚动（只在滚动模式有意义）。
  void _autoScrollNearEdge(Offset localPosition) {
    if ((_flow == ReadingFlow.page && !_splitOpen) ||
        !_scrollController.hasClients) {
      return;
    }
    final double height = _viewport?.height ?? 0;
    if (height <= 0) {
      return;
    }
    const double edge = 64;
    final double screenY = localPosition.dy - _scrollController.offset;
    double delta = 0;
    if (screenY < edge) {
      delta = -(edge - screenY) * 0.25;
    } else if (screenY > height - edge) {
      delta = (screenY - (height - edge)) * 0.25;
    }
    if (delta == 0) {
      return;
    }
    final double max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(
      (_scrollController.offset + delta).clamp(0.0, max),
    );
  }

  void _clearSelection() {
    if (!_hasSelection && _bubble == null) {
      return;
    }
    setState(() {
      _selectionAnchor = null;
      _selectionExtent = null;
      _menuOpen = false;
      _bubble = null;
    });
  }

  /// 统一的点击判定：
  /// - 行内备注展开时，任意点击只负责收起；
  /// - 角标优先，其次划线，最后才是左右翻页与显隐工具栏。
  /// 翻页区在正文 Padding 之外时，补一层整屏点击：保证屏幕中下部也能翻页/显隐工具栏。
  void _handlePaneGapTap(Offset local) {
    final ReaderLayout? layout = _lastLayout;
    if (layout == null) {
      return;
    }
    final Size screen = MediaQuery.sizeOf(context);
    final double paddingTop = MediaQuery.paddingOf(context).top;
    final double localY = local.dy - paddingTop - _paneOrigin.dy;
    double contentY;
    if (_flow == ReadingFlow.page && !_splitOpen) {
      if (_pageTops.isEmpty) {
        return;
      }
      final double pageTop =
          _pageTops[_pageIndex.clamp(0, _pageTops.length - 1)];
      contentY =
          pageTop +
          (localY - _pageInsetTop).clamp(0.0, math.max(0.0, _pageHeight));
    } else {
      contentY =
          (_scrollController.hasClients ? _scrollController.offset : 0) +
          localY;
    }
    _handleSurfaceTap(
      // 补层坐标是整屏坐标，先还原成主窗内的 x，再让它统一按整屏比例判定。
      Offset(local.dx - _paneOrigin.dx, contentY),
      Size(
        _paneSize?.width ?? screen.width,
        _paneSize?.height ?? screen.height,
      ),
      layout,
    );
  }

  void _handleSurfaceTap(Offset local, Size viewport, ReaderLayout layout) {
    if (_badgePopup != null) {
      _closeBadgePopup();
      return;
    }
    if (_inlineNote != null) {
      _closeInlineNote();
      return;
    }
    final Annotation? marker = _noteNear(local, layout);
    if (marker != null) {
      // 角标备注用弹窗卡片，与划线行内备注分开。
      _showBadgePopup(marker);
      return;
    }
    final Annotation? highlight = _highlightNear(local, layout);
    if (highlight != null) {
      // 划线有笔记就贴着段落读，没有笔记才回到面板补一条。
      if (highlight.noteText?.isNotEmpty == true) {
        _showInlineNote(highlight);
      } else {
        _openAnnotationEditor(highlight);
      }
      return;
    }
    // 分窗/悬浮时主窗宽度不等于整屏：左右翻页与显隐工具栏要按整屏坐标分区，
    // 否则点左右分窗正中会落到主窗 75% 之后，被误判成翻页。
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final double screenX = _paneOrigin.dx + local.dx;
    final double x = screenWidth <= 0 ? 0.5 : screenX / screenWidth;
    if (x < 0.25) {
      _turnPage(-1);
      return;
    }
    if (x > 0.75) {
      _turnPage(1);
      return;
    }
    _handleTap(local, viewport);
  }

  void _handleTap(Offset position, Size viewport) {
    if (_bubble != null) {
      _closeBubble();
      return;
    }
    if (_hasSelection) {
      _clearSelection();
      return;
    }
    setState(() => _barsVisible = !_barsVisible);
  }

  /// 翻一页：翻页模式横向滑到相邻页，滚动模式按屏滚动。
  void _turnPage(int direction) {
    if (_flow == ReadingFlow.page && !_splitOpen) {
      if (!_pageController.hasClients) {
        return;
      }
      final int target = (_pageIndex + direction).clamp(0, _pageCount - 1);
      if (target == _pageIndex) {
        // 到头了：往后翻进下一章，往前翻回上一章；再没有就提示。
        if (direction > 0) {
          if (_chapterIndex + 1 < _chapters.length) {
            unawaited(_openChapter(_chapterIndex + 1));
          } else {
            showMessage(
              context,
              AppLocalizations.of(context).readerLastChapter,
            );
          }
        } else {
          if (_chapterIndex > 0) {
            unawaited(_openChapter(_chapterIndex - 1));
          } else {
            showMessage(
              context,
              AppLocalizations.of(context).readerFirstChapter,
            );
          }
        }
        return;
      }
      unawaited(
        _pageController.animateToPage(
          target,
          duration: AppMotion.respectingSystem(context, AppMotion.base),
          curve: AppMotion.standard,
        ),
      );
      return;
    }
    _scrollByViewport(direction);
  }

  void _scrollByViewport(int direction) {
    if (!_scrollController.hasClients) {
      return;
    }
    final double max = _scrollController.position.maxScrollExtent;
    final double height =
        _viewport?.height ?? MediaQuery.sizeOf(context).height * 0.85;
    double target;
    if (_flow == ReadingFlow.page && !_splitOpen) {
      // 翻页模式按行对齐：先算目标 y，再落到那一行的行首，
      // 步长扣掉一行高度，避免行被页底切断。
      final double lineHeight = _chapterText.isEmpty
          ? 18
          : _surface.lineHeightAt(0);
      final double step = (height - lineHeight).clamp(lineHeight, height);
      final double rawY = (_scrollController.offset + direction * step).clamp(
        0.0,
        max + height,
      );
      final int offset = _surface.yToOffset(rawY);
      target = _surface.offsetToY(offset).clamp(0.0, max);
    } else {
      final bool atEnd = _scrollController.offset >= max - 8 && direction > 0;
      final bool atStart = _scrollController.offset <= 8 && direction < 0;
      if (atEnd) {
        if (_chapterIndex + 1 < _chapters.length) {
          unawaited(_openChapter(_chapterIndex + 1));
        } else {
          showMessage(context, AppLocalizations.of(context).readerLastChapter);
        }
        return;
      }
      if (atStart) {
        if (_chapterIndex > 0) {
          unawaited(_openChapter(_chapterIndex - 1));
        } else {
          showMessage(context, AppLocalizations.of(context).readerFirstChapter);
        }
        return;
      }
      target = (_scrollController.offset + direction * height).clamp(0.0, max);
    }
    _scrollController.animateTo(
      target,
      duration: AppMotion.respectingSystem(context, AppMotion.base),
      curve: AppMotion.standard,
    );
  }

  // ---------- 标注 ----------

  Future<void> _copySelection() async {
    final String text = _selectedText();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    showMessage(context, AppLocalizations.of(context).readerCopied);
    _clearSelection();
  }

  String _selectedText() {
    if (!_hasSelection) {
      return '';
    }
    final int start = _selectionStart.clamp(0, _chapterText.length);
    final int end = _selectionEnd.clamp(start, _chapterText.length);
    return _chapterText.substring(start, end);
  }

  Future<void> _createHighlight(HighlightColor color) async {
    final Book? book = _book;
    final AnnotationRepository annotations = _annotations;
    if (book == null || !_hasSelection) {
      return;
    }
    // 划线时选择归属：现有笔记本、新建，或不加入任何笔记本。
    final NotebookPickResult? picked = await showNotebookPicker(
      context,
      annotations,
      bookId: book.id,
    );
    if (picked == null || !mounted) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      await annotations.createAnnotation(
        book: book,
        chapterId: _chapters[_chapterIndex].id,
        chapterText: _chapterText,
        startOffset: _selectionStart,
        endOffset: _selectionEnd,
        color: color,
        notebookId: picked.notebookId,
        addToNotebook: !picked.isNone,
      );
      await _reloadAnnotations();
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.readerHighlightAdded);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.readerAnnotationFailed);
      }
    }
    _clearSelection();
  }

  Future<void> _createNote(HighlightColor color) async {
    final Book? book = _book;
    if (book == null || !_hasSelection) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? note = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _NoteDialog(selection: _selectedText()),
    );
    if (note == null || !mounted) {
      return;
    }
    try {
      await _annotations.createAnnotation(
        book: book,
        chapterId: _chapters[_chapterIndex].id,
        chapterText: _chapterText,
        startOffset: _selectionStart,
        endOffset: _selectionEnd,
        color: color,
        type: AnnotationType.note,
        noteText: note.isEmpty ? null : note,
      );
      await _reloadAnnotations();
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.readerNoteAdded);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.readerAnnotationFailed);
      }
    }
    _clearSelection();
  }

  /// 加入生词库：先让用户补一句释义，再连同出处句子一起落库。
  Future<void> _addToVocab() async {
    final VocabRepository? repository = _vocab;
    final Book? book = _book;
    if (repository == null || book == null || !_hasSelection) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String term = _selectedText().trim();
    if (term.isEmpty) {
      return;
    }
    final String? meaning = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => _VocabSheet(
        term: term,
        initialMeaning: _bubble?.lookup?.entry?.brief,
      ),
    );
    if (!mounted || meaning == null) {
      return;
    }

    final (int sentenceStart, int sentenceEnd) = _sentenceAround(
      _selectionStart,
      _selectionEnd,
    );
    try {
      await repository.addVocab(
        term: term,
        meaning: meaning.trim().isEmpty ? null : meaning.trim(),
        bookId: book.id,
        chapterId: _chapters[_chapterIndex].id,
        sentence: _chapterText.substring(sentenceStart, sentenceEnd).trim(),
        startOffset: _selectionStart,
        endOffset: _selectionEnd,
      );
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.vocabSaved);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.readerAnnotationFailed);
      }
    }
    _clearSelection();
  }

  /// 取选区所在的句子（到 。！？.!? 或换行为止），用于生词出处。
  (int, int) _sentenceAround(int start, int end) {
    const String terminators = '。！？!?.\n';
    int left = start;
    while (left > 0 && !terminators.contains(_chapterText[left - 1])) {
      left--;
    }
    int right = end;
    while (right < _chapterText.length &&
        !terminators.contains(_chapterText[right])) {
      right++;
    }
    if (right < _chapterText.length) {
      right++; // 包含句末标点
    }
    return (left, right);
  }

  /// 点到已有划线时返回它。注释不画线，只能通过角标命中。
  Annotation? _highlightNear(Offset local, ReaderLayout layout) {
    Annotation? fallback;
    for (final Annotation annotation in _chapterAnnotations) {
      if (!annotationDrawsHighlightLine(annotation)) {
        continue;
      }
      for (final Rect rect in _surface.boxesForRange(
        annotation.startOffset,
        annotation.endOffset,
      )) {
        if (rect.inflate(6).contains(local)) {
          // 重叠时优先有备注的那条，否则点划线只能进空面板。
          if (annotation.noteText?.isNotEmpty == true) {
            return annotation;
          }
          fallback ??= annotation;
        }
      }
    }
    return fallback;
  }

  Future<void> _showAnnotationSheet(Annotation annotation) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // 标注面板的色点与选区菜单共用同一套「按阅读底色推导」的划线色。
    final Color background = _readerBackground(context.tokens);
    final bool? changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => _AnnotationSheet(
        annotation: annotation,
        background: background,
        onColor: (HighlightColor color) =>
            _annotations.updateColor(annotation.id, color),
        onNote: (String note) => _annotations.updateNote(annotation.id, note),
        onDelete: () => _annotations.deleteAnnotation(annotation.id),
      ),
    );
    if (!mounted) {
      return;
    }
    // 颜色是即时写库的：无论用户确认还是取消，都重读一次，
    // 避免正文停在旧颜色、重启后又变成新颜色。
    await _reloadAnnotations();
    if (changed == true && mounted) {
      showMessage(context, l10n.readerAnnotationUpdated);
    }
  }

  // ---------- 查词与翻译气泡 ----------

  static final RegExp _wordPattern = RegExp(
    r"[A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ'’\-]*",
  );

  Future<List<TranslationMark>> _marksOf(String chapterId) async {
    final LookupRepository? repository = _lookups;
    if (repository == null) {
      return const <TranslationMark>[];
    }
    try {
      return await repository.marksOfChapter(chapterId);
    } catch (_) {
      return const <TranslationMark>[];
    }
  }

  /// 双击：只服务单词，落点取更近的那个词（见《策划书》6.2）。
  void _handleDoubleTap(Offset local, ReaderLayout layout) {
    if (_chapters.isEmpty) {
      return;
    }
    _closeInlineNote();
    final ReaderHit? hit = _surface.hitTest(layout, local);
    if (hit == null) {
      return;
    }
    final (int start, int end) = _surface.wordBoundsAt(
      hit.offset,
      _chapterText,
    );
    if (end <= start) {
      return;
    }
    final String word = _chapterText.substring(start, end).trim();
    // 空白、标点、纯数字不触发；双击这些位置当作普通点击。
    if (!_wordPattern.hasMatch(word)) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _selectionAnchor = start;
      _selectionExtent = end;
      _menuOpen = false;
    });
    unawaited(_lookupWord(word, start, end));
  }

  /// 查一个词并把结果放进气泡。
  Future<void> _lookupWord(String word, int start, int end) async {
    final DictProvider? dict = _dict;
    if (dict == null || _chapters.isEmpty) {
      return;
    }
    final String chapterId = _chapters[_chapterIndex].id;
    setState(() {
      _bubble = _BubbleData(
        scope: 'word',
        start: start,
        end: end,
        query: word,
        loading: true,
      );
    });

    DictLookup lookup;
    try {
      lookup = await dict.lookup(word);
    } catch (_) {
      lookup = DictLookup.miss(word);
    }
    if (!mounted) {
      return;
    }

    bool cached = false;
    final LookupRepository? lookups = _lookups;
    if (lookups != null) {
      final String key = word.toLowerCase();
      try {
        cached = await lookups.cached('word', key) != null;
        if (lookup.found) {
          await lookups.putCache(
            scope: 'word',
            key: key,
            source: 'dict',
            body: lookup.entry!.translation,
          );
          await lookups.addMark(
            bookId: widget.bookId,
            chapterId: chapterId,
            scope: 'word',
            startOffset: start,
            endOffset: end,
          );
          final List<TranslationMark> marks = await _marksOf(chapterId);
          if (mounted) {
            setState(() => _chapterMarks = marks);
          }
        }
      } catch (_) {
        // 缓存与标记是增强项，失败不影响查词本身。
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _bubble = _BubbleData(
        scope: 'word',
        start: start,
        end: end,
        query: word,
        lookup: lookup,
        cached: cached,
      );
    });
  }

  /// 选区「翻译」入口：单词走词典，句子走翻译（本版仅英文词典，
  /// 未装模型时明确提示，而不是静默失败）。
  Future<void> _translateSelection() async {
    if (!_hasSelection || _chapters.isEmpty) {
      return;
    }
    final String text = _selectedText().trim();
    if (text.isEmpty) {
      return;
    }
    final int start = _selectionStart;
    final int end = _selectionEnd;
    setState(() => _menuOpen = false);
    if (!text.contains(RegExp(r'\s')) && _wordPattern.hasMatch(text)) {
      await _lookupWord(text, start, end);
      return;
    }
    setState(() {
      _bubble = _BubbleData(
        scope: 'sentence',
        start: start,
        end: end,
        query: text,
        sentenceOnly: true,
      );
    });
    await _translateSentence(text, start, end);
  }

  /// 句子翻译：先看有没有可用的来源，再决定联网还是给提示。
  Future<void> _translateSentence(String text, int start, int end) async {
    final TranslateService? service = _translate;
    final SettingsRepository? settings = _settings;
    if (service == null) {
      setState(() {
        _bubble = _BubbleData(
          scope: 'sentence',
          start: start,
          end: end,
          query: text,
          sentenceOnly: true,
          notice: AppLocalizations.of(context).readerTranslateNoModel,
        );
      });
      return;
    }
    if (settings == null || !settings.get(SettingsKeys.translateOnline)) {
      setState(() {
        _bubble = _BubbleData(
          scope: 'sentence',
          start: start,
          end: end,
          query: text,
          sentenceOnly: true,
          noticeKind: _NoticeKind.disabled,
        );
      });
      return;
    }

    setState(() {
      _bubble = _BubbleData(
        scope: 'sentence',
        start: start,
        end: end,
        query: text,
        sentenceOnly: true,
        translateLoading: true,
      );
    });
    try {
      final TranslationResult result = await service.sentence(
        text,
        targetLang: _bookTargetLang,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _bubble = _BubbleData(
          scope: 'sentence',
          start: start,
          end: end,
          query: text,
          sentenceOnly: true,
          translation: result.text,
          translationSource: result.source,
          cached: result.cached,
        );
      });
      final LookupRepository? lookups = _lookups;
      if (lookups != null && _chapters.isNotEmpty) {
        final String chapterId = _chapters[_chapterIndex].id;
        try {
          await lookups.addMark(
            bookId: widget.bookId,
            chapterId: chapterId,
            scope: 'sentence',
            startOffset: start,
            endOffset: end,
          );
          final List<TranslationMark> marks = await _marksOf(chapterId);
          if (mounted) {
            setState(() => _chapterMarks = marks);
          }
        } catch (_) {
          // 标记是增强项，失败不影响译文展示。
        }
      }
    } on TranslationException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bubble = _BubbleData(
          scope: 'sentence',
          start: start,
          end: end,
          query: text,
          sentenceOnly: true,
          noticeKind: switch (error.kind) {
            TranslationErrorKind.quota => _NoticeKind.quota,
            TranslationErrorKind.notConfigured => _NoticeKind.notConfigured,
            _ => _NoticeKind.failed,
          },
        );
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bubble = _BubbleData(
          scope: 'sentence',
          start: start,
          end: end,
          query: text,
          sentenceOnly: true,
          noticeKind: _NoticeKind.failed,
        );
      });
    }
  }

  void _closeBubble() {
    if (_bubble == null) {
      return;
    }
    setState(() {
      _bubble = null;
      _selectionAnchor = null;
      _selectionExtent = null;
    });
  }

  Future<void> _reloadAnnotations() async {
    if (_chapters.isEmpty) {
      return;
    }
    final List<Annotation> list = await _annotations.annotationsOfChapter(
      widget.bookId,
      _chapters[_chapterIndex].id,
    );
    final List<TranslationMark> marks = await _marksOf(
      _chapters[_chapterIndex].id,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _chapterAnnotations = list;
      _chapterMarks = marks;
      // 标注内容可能已经变了，旧的行内备注直接收起。
      _inlineNote = null;
      _inlineNoteParagraph = -1;
    });
  }

  // ---------- 排版样式 ----------

  ReaderStyle _styleFor(AppTokens tokens) {
    // 字体：内置宋体（GB2312 覆盖）或内置 Inter；装了字体包时包只补缺字。
    final ReaderFontSetting fontChoice = _value(SettingsKeys.readerFont);
    final bool useSerif = fontChoice == ReaderFontSetting.serif;
    // 设置行可能被写坏（解析失败回落 0），读取端统一夹到合法范围，
    // 否则字号 0 会让正文直接消失。
    double clamp(double value, double min, double max) => value.clamp(min, max);
    return ReaderStyle(
      fontFamily: useSerif ? 'DogearSerif' : AppFonts.serif,
      fontFamilyFallback: useSerif ? <String>['Inter'] : AppFonts.serifFallback,
      fontSize: clamp(
        _value(SettingsKeys.readerFontSize),
        ReaderDefaults.fontSizeMin,
        ReaderDefaults.fontSizeMax,
      ),
      lineHeight: clamp(
        _value(SettingsKeys.readerLineHeight),
        ReaderDefaults.lineHeightMin,
        ReaderDefaults.lineHeightMax,
      ),
      paragraphSpacingEm: clamp(
        _value(SettingsKeys.readerParagraphSpacing),
        ReaderDefaults.paragraphSpacingEmMin,
        ReaderDefaults.paragraphSpacingEmMax,
      ),
      // 页边距桌面与移动同一份设置；行宽上限由排版层负责。
      horizontalMargin: clamp(
        _value(SettingsKeys.readerMargin),
        ReaderDefaults.marginMin,
        ReaderDefaults.marginMax,
      ),
      verticalMargin: ReaderDefaults.marginVertical,
      firstLineIndent: _value(SettingsKeys.readerFirstLineIndent)
          ? ReaderDefaults.firstLineIndentZhEm
          : 0,
      color: _readerTextColor(tokens),
      textAlign: ReaderDefaults.textAlign,
      // 正文跟随系统字号；界面已把缩放夹在 1.0–1.3，这里再夹一次防异常值。
      textScaler: _readerTextScaler(context),
    );
  }

  // ---------- 阅读背景 ----------

  /// 当前背景色：跟随主题或用户选的预设/自定义色（与预览共用一套换算）。
  Color _readerBackground(AppTokens tokens) {
    final ReaderBackgroundSetting choice =
        _settings?.get(SettingsKeys.readerBackground) ??
        ReaderBackgroundSetting.theme;
    return ReaderLook.backgroundFor(
      tokens.colors,
      choice,
      _settings?.get(SettingsKeys.readerBackgroundColor) ?? 0xFFFAF7F0,
    );
  }

  /// 背景图路径；空串表示不用图片。
  String get _backgroundImage =>
      _settings?.get(SettingsKeys.readerBackgroundImage) ?? '';

  /// 是否使用了非主题背景；非主题背景时工具栏也跟随背景配色。
  bool get _customBackground =>
      (_settings?.get(SettingsKeys.readerBackground) ??
          ReaderBackgroundSetting.theme) !=
      ReaderBackgroundSetting.theme;

  Color _chromeSurface(AppTokens tokens) =>
      _customBackground ? _readerBackground(tokens) : tokens.colors.bgElev;

  Color _chromeText(AppTokens tokens) =>
      _customBackground ? _readerTextColor(tokens) : tokens.colors.text;

  Color _chromeSecondary(AppTokens tokens) => _customBackground
      ? _readerTextColor(tokens).withValues(alpha: 0.65)
      : tokens.colors.textSecondary;

  Color _chromeLine(AppTokens tokens) => _customBackground
      ? _readerTextColor(tokens).withValues(alpha: 0.18)
      : tokens.colors.line;

  /// 正文颜色：与背景对比度最高的墨色。
  Color _readerTextColor(AppTokens tokens) =>
      ReaderLook.inkFor(_readerBackground(tokens));

  /// 背景层：纯色 → 纸纹 → 背景图（叠半透明遮罩）。
  Widget _buildReaderBackground(AppTokens tokens) {
    final Color color = _readerBackground(tokens);
    final String imagePath = _backgroundImage;
    final Widget base = Container(color: color);
    final bool hasImage = imagePath.isNotEmpty;
    Widget layer = base;
    if (hasImage) {
      // 大图按屏宽降采样解码：4000×3000 全尺寸解码约 48MB，低端机会 OOM。
      final int cacheWidth =
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .clamp(320, 2048)
              .round();
      layer = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          base,
          Image.file(
            File(imagePath),
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
                base,
          ),
          // 遮罩按背景明暗分档：深底压重、浅底压轻，保证压字可读。
          Container(
            color: color.withValues(alpha: ReaderLook.imageScrimFor(color)),
          ),
        ],
      );
    }
    final ReaderTextureSetting texture =
        _settings?.get(SettingsKeys.readerTexture) ?? ReaderTextureSetting.none;
    if (texture == ReaderTextureSetting.paper) {
      layer = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          layer,
          IgnorePointer(
            child: CustomPaint(
              painter: _PaperTexturePainter(color: _readerTextColor(tokens)),
            ),
          ),
        ],
      );
    }
    return layer;
  }

  /// 正文缩放：跟随系统但限制在 1.0–1.3，避免排版被极端值挤散。
  TextScaler _readerTextScaler(BuildContext context) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final double factor = scaler.scale(14) / 14;
    return TextScaler.linear(factor.clamp(1.0, 1.3));
  }

  Color _colorFor(HighlightColor color, AppTokens tokens) {
    final AppColors c = tokens.colors;
    final Color base = switch (color) {
      HighlightColor.defaultColor => c.markerDefault,
      HighlightColor.emphasis => c.markerEmphasis,
      HighlightColor.good => c.markerGood,
      HighlightColor.vocab => c.markerVocab,
    };
    // 主题色相在米黄/深灰等阅读背景上会掉到 2:1，按背景推导一次。
    return ReaderLook.markerOn(base, _readerBackground(tokens));
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);

    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.readerTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.x6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: tokens.typography.body,
                ),
                const SizedBox(height: AppSpacing.x6),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.commonBack),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final Book? book = _book;
    if (book == null) {
      return Scaffold(
        backgroundColor: tokens.colors.bg,
        body: Center(
          child: SizedBox(
            width: 160,
            child: LinearProgressIndicator(
              minHeight: AppStroke.progressBar,
              backgroundColor: tokens.colors.line,
              color: tokens.colors.accent,
            ),
          ),
        ),
      );
    }

    final Chapter? chapter = _chapters.isEmpty
        ? null
        : _chapters[_chapterIndex];

    // 桌面端用布局式工具栏：正常 Row/Column 排布，不叠浮层，鼠标点到的一定是按钮。
    _barsInLayout = tokens.isDesktop;
    if (tokens.isDesktop) {
      return _buildDesktopReader(tokens, l10n, book, chapter);
    }

    // 分层返回：先收气泡，再清选区，再关分窗，最后才退出阅读页。
    final bool canPop = _bubble == null && !_hasSelection && !_splitOpen;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        if (_bubble != null) {
          _closeBubble();
        } else if (_hasSelection) {
          _clearSelection();
        } else if (_splitOpen) {
          _closeSplit();
        }
      },
      child: Scaffold(
        backgroundColor: _readerBackground(tokens),
        body: Stack(
          children: <Widget>[
            Positioned.fill(child: _buildReaderBackground(tokens)),
            // 正文 Padding 之外的空白也接受翻页点击（中下部不再点不到）。
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: (TapUpDetails details) =>
                    _handlePaneGapTap(details.localPosition),
              ),
            ),
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: _buildPaneArea(tokens, l10n),
              ),
            ),
            _buildTopBar(tokens, l10n, book, chapter),
            _buildBottomProgress(tokens, l10n),
            if (_barsVisible) _buildBottomActions(tokens, l10n),
            if (_splitOpen && _splitCollapsed)
              _buildCollapsedPill(tokens, l10n),
            // 浮层最后画，避免被顶栏/底栏盖住；顶栏可见时也要能点到菜单。
            if (_menuOpen && _hasSelection) _buildMenu(tokens, l10n),
            if (_bubble != null) _buildBubble(tokens, l10n),
            if (_inlineNote != null) _buildInlineNote(tokens),
            if (_badgePopup != null) _buildBadgePopup(tokens),
          ],
        ),
      ),
    );
  }

  /// 副窗收起后的浮条：贴在下栏上方，展开或直接关闭。
  Widget _buildCollapsedPill(AppTokens tokens, AppLocalizations l10n) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: MediaQuery.paddingOf(context).bottom + 92,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x2,
            vertical: AppSpacing.x1,
          ),
          decoration: BoxDecoration(
            color: tokens.colors.bgElev,
            borderRadius: AppRadius.borderLarge,
            border: Border.all(
              color: tokens.colors.line,
              width: AppStroke.regular,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                tooltip: l10n.readerSplitExpand,
                onPressed: () => setState(() => _splitCollapsed = false),
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.panelTopOpen),
              ),
              Text(
                _splitTitle.isEmpty ? l10n.readerSplitTitle : _splitTitle,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: l10n.readerSplitClose,
                onPressed: _closeSplit,
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.x),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 单窗与分窗的共同入口：先定各自尺寸，再交给正文排版。
  ///
  /// 分窗时主窗固定走滚动排版：翻页的页首表只对整幅宽度成立，
  /// 半幅宽度下再算一套会与选区、气泡坐标脱节。
  Widget _buildPaneArea(AppTokens tokens, AppLocalizations l10n) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // 分窗时工具栏压在两窗之上会盖住副窗标题条与首行；
        // 单窗保持原来的「正文可滑到工具栏底下」，不额外让位。
        final double inset = _splitOpen && _barsVisible
            ? AppSizes.readerBar
            : 0;
        final Size area = Size(
          constraints.maxWidth,
          constraints.maxHeight - inset,
        );
        final Widget body = _buildPanes(tokens, l10n, area, inset);
        if (inset == 0) {
          return body;
        }
        return Padding(
          padding: EdgeInsets.only(top: inset),
          child: body,
        );
      },
    );
  }

  Widget _buildPanes(
    AppTokens tokens,
    AppLocalizations l10n,
    Size area,
    double inset,
  ) {
    if (!_splitOpen) {
      return _buildPrimaryPane(tokens, area, origin: Offset(0, inset));
    }
    if (_splitFloating) {
      // 悬浮窗：主窗占满阅读区，副窗变成可拖动/缩放的小窗叠在上面。
      if (_splitCollapsed) {
        return _buildPrimaryPane(tokens, area, origin: Offset(0, inset));
      }
      final Size floatingSize = _floatingWindowSize(area);
      final Offset floatingPos = _floatingWindowOffset(area, floatingSize);
      return SizedBox(
        width: area.width,
        height: area.height,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: _buildPrimaryPane(tokens, area, origin: Offset(0, inset)),
            ),
            _buildFloatingPane(tokens, l10n, area, floatingPos, floatingSize),
          ],
        ),
      );
    }
    final Axis axis = _splitDirection == SplitDirection.side
        ? Axis.horizontal
        : Axis.vertical;
    final double total = axis == Axis.horizontal ? area.width : area.height;
    const double handle = 24;
    // 两条窗都留不出最小可读尺寸时只画主窗（竖分窗遇到很矮的视口、
    // 桌面窗口被拖到极限等）。否则副窗会被压成 0 高，内部 Column/Row
    // 直接溢出，和历史上那类白屏是同一类问题。
    const double minPane = 72;
    if (total - handle < minPane * 2) {
      return _buildPrimaryPane(tokens, area, origin: Offset(0, inset));
    }
    // 先算合法区间再 clamp：窗口偏窄时旧的上下界会颠倒（120 > 上界），
    // clamp 抛 ArgumentError 整页白屏；这里让主窗优先保住 120dp。
    final double secondaryUpper = math.max(minPane, total - 120.0 - handle);
    final double secondary = (total * _splitFraction).clamp(
      math.min(120.0, secondaryUpper),
      secondaryUpper,
    );
    final double primary = math.max(0.0, total - secondary - handle);

    if (_splitCollapsed) {
      return _buildPrimaryPane(tokens, area, origin: Offset(0, inset));
    }

    final Size secondarySize = axis == Axis.horizontal
        ? Size(secondary, area.height)
        : Size(area.width, secondary);
    final Size primarySize = axis == Axis.horizontal
        ? Size(primary, area.height)
        : Size(area.width, primary);

    final Widget primaryPane = SizedBox(
      width: primarySize.width,
      height: primarySize.height,
      child: _buildPrimaryPane(
        tokens,
        primarySize,
        origin:
            (_splitSwapped
                ? (axis == Axis.horizontal
                      ? Offset(secondary + handle, 0)
                      : Offset(0, secondary + handle))
                : Offset.zero) +
            Offset(0, inset),
      ),
    );
    final Widget secondaryPane = SizedBox(
      width: secondarySize.width,
      height: secondarySize.height,
      child: _buildSplitPane(tokens, secondarySize, l10n),
    );
    final Widget divider = SplitHandle(
      axis: axis,
      color: _readerTextColor(tokens).withValues(alpha: 0.35),
      // 分隔条朝哪边拖，副窗就变大还是变小：未交换时反向，交换后同向。
      onDelta: (double delta) =>
          _resizeSplit(_splitSwapped ? delta : -delta, total),
      onEnd: () =>
          _saveSplitSetting(SettingsKeys.readerSplitFraction, _splitFraction),
    );

    final List<Widget> panes = _splitSwapped
        ? <Widget>[secondaryPane, divider, primaryPane]
        : <Widget>[primaryPane, divider, secondaryPane];
    return axis == Axis.horizontal
        ? Row(children: panes)
        : Column(children: panes);
  }

  /// 悬浮浏览器地址栏在极窄宽度下放不下：浏览器内容的最小宽度略高于通用下限。
  double get _floatingMinWidth =>
      _splitContent == SplitContent.browser ? 176.0 : splitFloatingMinWidth;

  /// 悬浮副窗尺寸：默认约占阅读区七成宽、四成高，并始终收在阅读区内。
  Size _floatingWindowSize(Size area) {
    final double availW = math.max(0.0, area.width);
    final double availH = math.max(0.0, area.height);
    final double minW = math.min(_floatingMinWidth, availW);
    final double minH = math.min(splitFloatingMinHeight, availH);
    final double defaultW = math.min(300.0, math.max(minW, availW * 0.72));
    final double defaultH = math.min(340.0, math.max(minH, availH * 0.42));
    final double width = (_floatingSize?.width ?? defaultW).clamp(
      minW,
      math.max(minW, availW),
    );
    final double height = (_floatingSize?.height ?? defaultH).clamp(
      minH,
      math.max(minH, availH),
    );
    return Size(width, height);
  }

  /// 悬浮副窗位置：默认贴右上，拖动或旋转后同样夹在阅读区内。
  Offset _floatingWindowOffset(Size area, Size size) {
    final double maxX = math.max(0.0, area.width - size.width);
    final double maxY = math.max(0.0, area.height - size.height);
    final Offset fallback = Offset(
      math.max(0.0, maxX - 12.0),
      math.min(16.0, maxY),
    );
    final Offset raw = _floatingPos ?? fallback;
    return Offset(raw.dx.clamp(0.0, maxX), raw.dy.clamp(0.0, maxY));
  }

  void _moveFloating(Offset delta, Size area, Size size, Offset current) {
    final double maxX = math.max(0.0, area.width - size.width);
    final double maxY = math.max(0.0, area.height - size.height);
    setState(() {
      _floatingPos = Offset(
        (current.dx + delta.dx).clamp(0.0, maxX),
        (current.dy + delta.dy).clamp(0.0, maxY),
      );
    });
  }

  void _resizeFloating(Offset delta, Size area, Offset pos, Size current) {
    final double availW = math.max(0.0, area.width);
    final double availH = math.max(0.0, area.height);
    final double minW = math.min(_floatingMinWidth, availW);
    final double minH = math.min(splitFloatingMinHeight, availH);
    final double maxW = math.max(minW, availW - pos.dx);
    final double maxH = math.max(minH, availH - pos.dy);
    setState(() {
      _floatingSize = Size(
        (current.width + delta.dx).clamp(minW, maxW),
        (current.height + delta.dy).clamp(minH, maxH),
      );
    });
  }

  Widget _buildFloatingPane(
    AppTokens tokens,
    AppLocalizations l10n,
    Size area,
    Offset pos,
    Size size,
  ) {
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: size.width,
      height: size.height,
      child: Container(
        key: const ValueKey<String>('reader-floating-pane'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _readerBackground(tokens),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: tokens.colors.line, width: 1),
          boxShadow: tokens.shadow2,
        ),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: _buildSplitPane(
                tokens,
                size,
                l10n,
                floating: true,
                onDragDelta: (Offset delta) =>
                    _moveFloating(delta, area, size, pos),
              ),
            ),
            // 右下角拖拽调整大小：热区 28，命中后按位移更新尺寸并受阅读区限制。
            Positioned(
              right: 0,
              bottom: 0,
              width: 28,
              height: 28,
              child: Tooltip(
                message: splitFloatingResizeHint,
                child: GestureDetector(
                  key: const ValueKey<String>('reader-floating-resize'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (DragUpdateDetails details) =>
                      _resizeFloating(details.delta, area, pos, size),
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        LucideIcons.moveDiagonal2,
                        size: 14,
                        color: tokens.colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryPane(
    AppTokens tokens,
    Size viewport, {
    Offset origin = Offset.zero,
  }) {
    _paneOrigin = origin;
    _paneSize = viewport;
    _viewport = viewport;
    return _buildReadingBody(tokens, viewport);
  }

  Widget _buildReadingBody(AppTokens tokens, Size viewport) {
    final ReaderStyle baseStyle = _styleFor(tokens);
    // 行内笔记参与排版：先量出笔记正文高度，再把「段后额外下边距」交给
    // 排版层，下一段会整体下移，笔记就画在预留空白里而不是压在字上。
    final int noteParagraph = _inlineNote == null ? -1 : _inlineNoteParagraph;
    final double noteTextHeight = noteParagraph >= 0
        ? _inlineNoteTextHeight(
            tokens,
            baseStyle,
            _surface.contentWidthFor(baseStyle, viewport),
          )
        : 0;
    final double noteHeight = noteTextHeight > 0 ? noteTextHeight + 8 : 0;
    final ReaderStyle style = noteParagraph >= 0
        ? ReaderNoteStyle.from(
            baseStyle,
            inlineNoteParagraph: noteParagraph,
            inlineNoteHeight: noteHeight,
          )
        : baseStyle;
    // 字号、字体、页边距或窗口尺寸变化时，用字符偏移把当前位置钉住，
    // 不能只依赖像素滚动量，否则重排后看起来像跳回开头。
    final bool relayout =
        _lastLayoutStyle != style ||
        _lastLayoutViewport != viewport ||
        _lastLayoutNoteParagraph != noteParagraph ||
        _lastLayoutNoteHeight != noteHeight;
    final int? anchor = relayout && _scrollController.hasClients
        ? _surface.yToOffset(_scrollController.offset)
        : null;
    final ReaderLayout layout = _surface.layout(
      _chapterText,
      style,
      viewport,
      // 章名交给排版层做标题样式，只影响字形不影响偏移。
      headingText: _chapters.isEmpty ? null : _chapters[_chapterIndex].title,
    );
    _lastLayout = layout;
    _lastLayoutStyle = style;
    _lastLayoutViewport = viewport;
    _lastLayoutNoteParagraph = noteParagraph;
    _lastLayoutNoteHeight = noteHeight;
    if (anchor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) {
          return;
        }
        final double max = _scrollController.position.maxScrollExtent;
        final double target = _surface.offsetToY(anchor).clamp(0.0, max);
        // 位置没变就不要 jump：滚动监听会收起刚展开的行内笔记。
        if ((target - _scrollController.offset).abs() < 1) {
          return;
        }
        _suppressInlineNoteClose = true;
        _scrollController.jumpTo(target);
        _suppressInlineNoteClose = false;
      });
    }
    if (_flow == ReadingFlow.page && !_splitOpen) {
      return _buildPagedBody(layout, viewport, tokens);
    }
    return _buildScrollBody(layout, viewport, tokens);
  }

  /// 副窗：标题条 + 内容。内容只有笔记与正文两种形态。
  /// 浏览器面板里选中的文字：翻译后弹窗显示原文与译文。
  Future<void> _translateWebText(String text) async {
    final String clean = text.trim();
    if (clean.isEmpty) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TranslateService? service = _translate;
    if (service == null) {
      showMessage(context, l10n.readerTranslateNoModel);
      return;
    }
    String? translated;
    try {
      final TranslationResult result = await service.sentence(clean);
      translated = result.text.trim();
    } catch (error, stackTrace) {
      AppLog.error('浏览器选区翻译失败', error, stackTrace);
    }
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.browserTranslate),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SelectableText(
                clean,
                style: dialogContext.tokens.typography.body,
              ),
              const SizedBox(height: AppSpacing.x3),
              Divider(
                height: AppStroke.regular,
                color: dialogContext.tokens.colors.line,
              ),
              const SizedBox(height: AppSpacing.x3),
              SelectableText(
                translated == null || translated.isEmpty
                    ? l10n.readerTranslateFailed
                    : translated,
                style: dialogContext.tokens.typography.body,
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
  }

  /// 浏览器选区加入笔记本：选目标本（可新建/不加入），作为独立摘录保存。
  Future<void> _clipWebText(String text, {String? title, String? url}) async {
    final Book? book = _book;
    final AnnotationRepository annotations = _annotations;
    final String clean = text.trim();
    if (book == null || _chapters.isEmpty) {
      return;
    }
    if (clean.isEmpty) {
      return;
    }
    final NotebookPickResult? picked = await showNotebookPicker(
      context,
      annotations,
      bookId: book.id,
    );
    if (picked == null ||
        picked.isNone ||
        picked.notebookId == null ||
        !mounted) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String source = <String>[
      if (title != null && title.trim().isNotEmpty) title.trim(),
      if (url != null && url.trim().isNotEmpty) url.trim(),
    ].join('\n');
    try {
      await annotations.addClippedEntry(
        notebookId: picked.notebookId!,
        chapterId: _chapters[_chapterIndex].id,
        text: clean,
        note: source.isEmpty ? null : source,
      );
      if (mounted) {
        showMessage(context, l10n.browserClipAdded);
      }
    } catch (error, stackTrace) {
      AppLog.error('浏览器选区加入笔记本失败', error, stackTrace);
      if (mounted) {
        showMessage(context, l10n.readerAnnotationFailed);
      }
    }
  }

  Widget _buildSplitPane(
    AppTokens tokens,
    Size size,
    AppLocalizations l10n, {
    bool floating = false,
    ValueChanged<Offset>? onDragDelta,
  }) {
    final Widget body;
    if (_splitContent == SplitContent.notes) {
      body = SplitNotesPane(
        entries: _chapterAnnotations,
        emptyText: l10n.readerSplitNotesEmpty,
        onTap: (Annotation annotation) {
          _clearSelection();
          _scrollToOffset(annotation.startOffset);
        },
      );
    } else if (_splitContent == SplitContent.browser) {
      final TextStyle webStyle = tokens.typography.body.copyWith(
        color: _readerTextColor(tokens),
        height: 1.6,
      );
      // 手机用真实内嵌 WebView；桌面与测试退回纯正文抓取。
      final bool canEmbed =
          debugReaderForceEmbeddedBrowser ??
          (!tokens.isDesktop && (Platform.isAndroid || Platform.isIOS));
      final bool useExternal =
          _settings?.get(SettingsKeys.browserOpenMode) ==
          BrowserOpenMode.external;
      body = canEmbed
          ? WebBrowserPane(
              // 换方向/悬浮会换父节点：用 State 持有的 GlobalKey 保留同一
              // WebView 控制器与已打开的页面，不重新加载。
              key: _webBrowserKey,
              tokens: tokens,
              textStyle: webStyle,
              backgroundColor: _readerBackground(tokens),
              foregroundColor: _readerTextColor(tokens),
              openExternal: useExternal,
              onTranslate: _translateWebText,
              onAddToNotebook: _clipWebText,
            )
          : BrowserPane(
              key: _browserKey,
              tokens: tokens,
              textStyle: webStyle,
              onTranslate: _translateWebText,
              onAddToNotebook: _clipWebText,
            );
    } else if (_splitParagraphs.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Text(
            l10n.readerSplitEmpty,
            textAlign: TextAlign.center,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
        ),
      );
    } else {
      body = _buildSplitTextBody(tokens, size);
    }
    return Column(
      children: <Widget>[
        _buildSplitHeader(
          tokens,
          size,
          l10n,
          floating: floating,
          onDragDelta: onDragDelta,
        ),
        Expanded(child: body),
      ],
    );
  }

  Widget _buildSplitHeader(
    AppTokens tokens,
    Size size,
    AppLocalizations l10n, {
    bool floating = false,
    ValueChanged<Offset>? onDragDelta,
  }) {
    final String title = switch (_splitContent) {
      SplitContent.notes => l10n.readerSplitNotes,
      SplitContent.chapter => l10n.readerSplitChapter,
      SplitContent.other =>
        _splitTitle.isEmpty ? l10n.readerSplitOther : _splitTitle,
      SplitContent.browser => l10n.browserTitle,
    };
    final Color ink = _readerTextColor(tokens);
    final Widget header = Container(
      height: 32,
      padding: const EdgeInsets.only(left: AppSpacing.x3, right: AppSpacing.x1),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: ink.withValues(alpha: 0.18),
            width: AppStroke.regular,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _splitContent == SplitContent.other
                  ? () => unawaited(_pickOtherChapter())
                  : null,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.caption.copyWith(
                  color: ink.withValues(alpha: 0.65),
                ),
              ),
            ),
          ),
          if (floating)
            Tooltip(
              message: splitFloatingDragHint,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Icon(
                  LucideIcons.gripHorizontal,
                  size: 15,
                  color: ink.withValues(alpha: 0.55),
                ),
              ),
            ),
          if (_splitFailed.isNotEmpty && _splitDisplay != SplitDisplay.original)
            _SplitIconButton(
              color: tokens.colors.danger,
              tooltip: l10n.commonRetry,
              icon: LucideIcons.refreshCw,
              onPressed: _retrySplitTranslations,
            ),
          if (!floating)
            _SplitIconButton(
              color: ink,
              tooltip: l10n.readerSplitSwap,
              icon: LucideIcons.arrowLeftRight,
              onPressed: () => setState(() => _splitSwapped = !_splitSwapped),
            ),
          _SplitIconButton(
            color: ink,
            tooltip: l10n.readerSplitCollapse,
            icon: floating ? LucideIcons.minus : LucideIcons.panelBottomClose,
            onPressed: () => setState(() => _splitCollapsed = true),
          ),
          if (floating)
            _SplitIconButton(
              color: tokens.colors.danger,
              tooltip: l10n.readerSplitClose,
              icon: LucideIcons.x,
              onPressed: _closeSplit,
            ),
        ],
      ),
    );
    if (!floating || onDragDelta == null) {
      return header;
    }
    // 悬浮窗整个标题条都能拖，按钮点击仍优先由各自的手势识别器处理。
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanUpdate: (DragUpdateDetails details) => onDragDelta(details.delta),
      child: header,
    );
  }

  Widget _buildSplitTextBody(AppTokens tokens, Size viewport) {
    final (String text, List<int> map) = _splitDisplayData();
    _splitParaMap = map;
    _splitSize = viewport;
    final ReaderStyle style = _splitStyle(tokens, viewport);
    final ReaderLayout layout = _splitSurface.layout(text, style, viewport);
    if (_splitDisplay != SplitDisplay.original) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _ensureVisibleTranslations();
        }
      });
    }
    return SingleChildScrollView(
      controller: _splitController,
      child: SizedBox(
        height: layout.contentHeight,
        width: viewport.width,
        child: CustomPaint(
          painter: _surfacePainter(tokens, surface: _splitSurface, plain: true),
        ),
      ),
    );
  }

  ReaderStyle _splitStyle(AppTokens tokens, Size viewport) {
    final ReaderStyle base = _styleFor(tokens);
    return ReaderStyle(
      fontFamily: base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
      fontSize: base.fontSize * (viewport.width < 320 ? 0.8 : 0.9),
      lineHeight: base.lineHeight,
      paragraphSpacingEm: base.paragraphSpacingEm,
      horizontalMargin: viewport.width < 360 ? 10 : 16,
      verticalMargin: 12,
      firstLineIndent: base.firstLineIndent,
      color: _readerTextColor(tokens),
      textAlign: base.textAlign,
      textScaler: base.textScaler,
    );
  }

  void _resizeSplit(double delta, double total) {
    if (total <= 0) {
      return;
    }
    final double next = (_splitFraction + delta / total).clamp(0.25, 0.75);
    if ((next - _splitFraction).abs() < 0.001) {
      return;
    }
    setState(() => _splitFraction = next);
  }

  /// 注释角标的点击区域。只有 note 类型有角标，划线笔记不参与命中。
  Annotation? _noteNear(Offset local, ReaderLayout layout) {
    for (final Annotation annotation in _chapterAnnotations) {
      if (!annotationShowsNoteMarker(annotation)) {
        continue;
      }
      if (noteMarkerHitRect(_surface, annotation).contains(local)) {
        return annotation;
      }
    }
    return null;
  }

  /// 选区两端手柄。
  ///
  /// 坐标全部用正文坐标系：`windowTop` 是当前视口顶端在正文里的 y
  /// （滚动模式为滚动量，翻页模式为页首），手柄按 `caret - windowTop` 摆到屏幕上。
  /// 拖动用 `details.delta` 累加，不依赖 RenderBox 的全局坐标，两种模式共用一套。
  List<Widget> _buildHandles(
    ReaderLayout layout,
    AppTokens tokens, {
    double windowTop = 0,
  }) {
    final double lineHeight = _surface.lineHeightAt(_selectionEnd);

    Widget handle(int offset, {required bool isStart}) {
      final Offset caret = _surface.caretTopLeft(offset);
      final Offset anchor = Offset(
        caret.dx,
        caret.dy + (isStart ? 0 : lineHeight),
      );
      return Positioned(
        left: caret.dx - 10,
        top: anchor.dy - windowTop,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (DragStartDetails details) => _dragPoint = anchor,
          onPanUpdate: (DragUpdateDetails details) {
            // 选区可能在拖动途中被清掉（点工具栏、换章），这里直接忽略后续位移。
            if (!_hasSelection) {
              return;
            }
            final Offset point = (_dragPoint ?? anchor) + details.delta;
            _dragPoint = point;
            final ReaderHit? hit = _surface.hitTest(layout, point);
            if (hit == null) {
              return;
            }
            final (int wordStart, int wordEnd) = _surface.wordBoundsAt(
              hit.offset,
              _chapterText,
            );
            setState(() {
              if (isStart) {
                _selectionAnchor = hit.offset <= _selectionExtent!
                    ? wordStart
                    : wordEnd;
              } else {
                _selectionExtent = hit.offset >= _selectionAnchor!
                    ? wordEnd
                    : wordStart;
              }
            });
          },
          onPanEnd: (DragEndDetails details) => _dragPoint = null,
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: tokens.colors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.colors.bg, width: 2),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return <Widget>[
      handle(_selectionStart, isStart: true),
      handle(_selectionEnd, isStart: false),
    ];
  }

  Widget _buildMenu(AppTokens tokens, AppLocalizations l10n) {
    final Size pane = _paneSize ?? MediaQuery.sizeOf(context);
    // 翻页模式正文被整体下移过（工具栏高度），浮层要跟着补。
    final double pageInset = (_flow == ReadingFlow.page && !_splitOpen)
        ? _pageInsetTop
        : 0;
    final double paneTop =
        _paneOrigin.dy + MediaQuery.paddingOf(context).top + pageInset;
    final double paneLeft = _paneOrigin.dx;
    final double scroll = _viewTop;
    // 选区上下沿换算成屏幕坐标。
    final double startTop =
        _surface.caretTopLeft(_selectionStart).dy - scroll + paneTop;
    final double endBottom =
        _surface.caretTopLeft(_selectionEnd).dy -
        scroll +
        paneTop +
        _surface.lineHeightAt(_selectionEnd);
    const double barHeight = 44;
    // 优先放到选区上方；上方放不下才放下面，避免压住正在选的那几行。
    // 判据要算上状态栏：顶栏覆盖区是「状态栏 + 工具栏」，不是只有工具栏。
    final double topChrome = MediaQuery.paddingOf(context).top;
    final bool above = startTop - paneTop > barHeight + 12 + topChrome;
    // clamp 的上下界必须先排好序：分窗后主窗可能比最小菜单还窄，
    // 直接 clamp 会抛 ArgumentError，整页白屏。
    // 菜单按屏幕宽度排布（窄窗时允许跨过窗缝），但居中尽量落在主窗上。
    final double screenWidth = MediaQuery.sizeOf(context).width;
    // 菜单左右各留 4：320dp 屏上 304 的内容 + 1px 边框 * 2 也放得下。
    final double maxWidth = math.max(140.0, screenWidth - 8);
    final double width = math.min(320.0, maxWidth);
    const double leftLo = 4.0;
    final double leftHi = math.max(leftLo, screenWidth - width - 4);
    final double left = (paneLeft + (pane.width - width) / 2).clamp(
      leftLo,
      leftHi,
    );
    final double topLo = paneTop + 4;
    final double topHi = math.max(topLo, paneTop + pane.height - barHeight - 8);

    return Positioned(
      left: left,
      width: width,
      top: above ? null : (endBottom + 8).clamp(topLo, topHi),
      bottom: above
          ? math.max(8.0, pane.height - (startTop - paneTop) + 8)
          : null,
      child: _SelectionMenu(
        tokens: tokens,
        l10n: l10n,
        background: _readerBackground(tokens),
        selectedText: _selectedText(),
        onCopy: _copySelection,
        onHighlight: _createHighlight,
        onNote: _createNote,
        onTranslate: _dict == null ? null : _translateSelection,
        onVocab: _vocab == null ? null : _addToVocab,
      ),
    );
  }

  /// 单击划线后的行内笔记：贴在标注段落的最后一行下方。
  ///
  /// 不画卡片、背景或边框，只用弱一档的墨色，读起来像段落自带的一行旁注。
  /// 高度已在排版层预留（见 [ReaderNoteStyle.inlineNoteHeight]），这里只负责
  /// 把文字放进那段空白；clamp 会扣掉自身高度，页底也不会溢出。
  Widget _buildInlineNote(AppTokens tokens) {
    final Annotation note = _inlineNote!;
    final String text = note.noteText?.isNotEmpty == true
        ? note.noteText!
        : note.text;
    final Size screen = MediaQuery.sizeOf(context);
    final Size pane = _paneSize ?? screen;
    final ReaderStyle style = _lastLayoutStyle ?? _styleFor(tokens);
    final ReaderLayout? layout = _lastLayout;
    // 宽度取正文宽（排版层已按最大行宽收窄）；左右按同一套居中留白。
    final double contentWidth =
        (layout?.contentWidth ?? _surface.contentWidthFor(style, pane)).clamp(
          1.0,
          pane.width,
        );
    final double leftMargin = math.max(0.0, (pane.width - contentWidth) / 2);
    final double pageInset = (_flow == ReadingFlow.page && !_splitOpen)
        ? _pageInsetTop
        : 0;
    final double paneTop =
        _paneOrigin.dy + MediaQuery.paddingOf(context).top + pageInset;
    final double paneBottom = paneTop + pane.height;
    final double scroll = _viewTop;
    // 段落底：优先用排版后的真实段落高度，找不到时退回角标所在行。
    final Offset caret = _surface.caretTopLeft(note.endOffset);
    double anchorBottom = caret.dy + _surface.lineHeightAt(note.endOffset);
    for (final LaidOutParagraph paragraph in _surface.paragraphs) {
      if (note.endOffset >= paragraph.startOffset &&
          note.endOffset <= paragraph.startOffset + paragraph.text.length) {
        anchorBottom = paragraph.bottom;
        break;
      }
    }
    final double noteHeight = _inlineNoteTextHeight(
      tokens,
      style,
      contentWidth,
    );
    final double left = _paneOrigin.dx + leftMargin;
    // 先按段落底定位，再扣掉自身高度 clamp：页底最多贴到正文区下沿，
    // 不会把最后几行推出屏幕。
    final double top = (anchorBottom - scroll + paneTop + 4).clamp(
      paneTop + 4,
      math.max(paneTop + 4, paneBottom - 8 - noteHeight),
    );
    final double noteSize = _value(SettingsKeys.readerNoteInlineSize)
        .clamp(_noteInlineSizeMin, _noteInlineSizeMax);
    final Color background = _readerBackground(tokens);
    return Positioned(
      left: left,
      width: contentWidth,
      top: top,
      child: GestureDetector(
        key: const ValueKey<String>('reader-inline-note'),
        behavior: HitTestBehavior.opaque,
        onTap: _closeInlineNote,
        onLongPress: _closeInlineNote,
        child: Text(
          text,
          maxLines: 6,
          overflow: TextOverflow.ellipsis,
          textScaler: style.textScaler,
          style: tokens.typography.caption.copyWith(
            fontSize: noteSize,
            height: 1.5,
            color: ReaderLook.secondaryInkFor(background),
          ),
        ),
      ),
    );
  }

  /// 角标注释的弹窗卡片：标题 + 正文，以角标矩形为锚，优先贴下方。
  ///
  /// 下方真实可用空间放不下才翻到上方；卡片与角标之间留出间距，任何一侧
  /// 展开都不压住角标。宽度不超过当前主窗（分窗时不跨窗缝），位置也在主窗内
  /// clamp。卡片自己不吃单击（点内容不收起），只响应长按进编辑；点卡片外或
  /// 右上角关闭图标才收起。
  Widget _buildBadgePopup(AppTokens tokens) {
    final Annotation note = _badgePopup!;
    final String text = note.noteText?.isNotEmpty == true
        ? note.noteText!
        : note.text;
    final Size screen = MediaQuery.sizeOf(context);
    final Size pane = _paneSize ?? screen;
    final double pageInset = (_flow == ReadingFlow.page && !_splitOpen)
        ? _pageInsetTop
        : 0;
    final double paneLeft = _paneOrigin.dx;
    final double paneTop =
        _paneOrigin.dy + MediaQuery.paddingOf(context).top + pageInset;
    final double paneBottom = paneTop + pane.height;
    final double paneRight = paneLeft + pane.width;
    final double scroll = _viewTop;
    final Offset caret = _surface.caretTopLeft(note.endOffset);
    final double lineHeight = _surface.lineHeightAt(note.endOffset);
    final double anchorTop = caret.dy - scroll + paneTop;
    // 与 painter / noteMarkerHitRect 同一套字号换算，弹窗要躲开角标本身。
    final double badgeFont =
        (lineHeight / 1.75) * ReaderDefaults.noteMarkerScale;
    final double badgeTop = anchorTop - badgeFont * 0.35;
    final double badgeBottom = anchorTop + badgeFont * 0.65;

    final bool zh = Localizations.localeOf(context).languageCode == 'zh';
    // 主窗再窄也不越过窗缝：宽度按主窗算，left 以主窗左右为界。
    final double width = math.min(300.0, math.max(1.0, pane.width - 16));
    const double padding = 14;
    const double titleHeight = 44;
    const double gap = 10;
    final TextScaler scaler = _readerTextScaler(context);
    final TextStyle titleStyle = tokens.typography.body.copyWith(
      color: tokens.colors.textSecondary,
      fontWeight: FontWeight.w500,
    );
    final TextStyle bodyStyle = tokens.typography.body.copyWith(
      height: 1.5,
      color: tokens.colors.text,
    );
    // 估高只用来决定放下方还是上方：正文最多 8 行，标题行与内边距固定。
    final TextPainter measurer = TextPainter(
      text: TextSpan(text: text, style: bodyStyle),
      maxLines: 8,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: width - padding * 2);
    final double estimatedHeight =
        padding * 2 + titleHeight + 6 + measurer.height;
    measurer.dispose();

    // 以角标矩形为锚：下方从角标底边 + 间距开始，真实剩余空间说了算。
    final double belowTop = badgeBottom + gap;
    final double spaceBelow = paneBottom - 8 - belowTop;
    final double aboveBottom = badgeTop - gap;
    final double spaceAbove = aboveBottom - (paneTop + 8);
    // 优先下方；下方放不下且上方更宽裕时才翻到上方。
    final bool placeBelow =
        spaceBelow >= estimatedHeight || spaceBelow >= spaceAbove;
    final double sideSpace = math.max(
      0.0,
      placeBelow ? spaceBelow : spaceAbove,
    );
    final double top = placeBelow
        ? math.max(paneTop + 8, belowTop)
        : math.max(
            paneTop + 8,
            aboveBottom - math.min(estimatedHeight, sideSpace),
          );
    final double leftLo = paneLeft + 8;
    final double leftHi = paneRight - width - 8;
    final double left = (paneLeft + caret.dx + 8).clamp(
      leftLo,
      math.max(leftLo, leftHi),
    );

    return Positioned(
      left: left,
      width: width,
      top: top,
      child: GestureDetector(
        key: const ValueKey<String>('reader-badge-popup'),
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _openAnnotationEditor(note),
        child: Container(
          constraints: BoxConstraints(maxHeight: sideSpace),
          padding: const EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: tokens.colors.bgElev,
            borderRadius: AppRadius.borderPanel,
            border: Border.all(
              color: tokens.colors.line,
              width: AppStroke.regular,
            ),
            boxShadow: tokens.shadow2,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                height: titleHeight,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        zh ? '注释' : 'Annotation',
                        key: const ValueKey<String>('reader-badge-popup-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: zh ? '关闭' : 'Close',
                      child: GestureDetector(
                        key: const ValueKey<String>('reader-badge-popup-close'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _closeBadgePopup,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            LucideIcons.x,
                            size: 20,
                            color: tokens.colors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: Text(
                  text,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  textScaler: scaler,
                  style: bodyStyle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 查词/翻译气泡：贴在选区上方，上方放不下就翻到下方。
  ///
  /// 气泡只在正文之上浮一层，不改动正文排版参数（见《策划书》7.3）。
  Widget _buildBubble(AppTokens tokens, AppLocalizations l10n) {
    final _BubbleData bubble = _bubble!;
    final Size screen = MediaQuery.sizeOf(context);
    final Size pane = _paneSize ?? screen;
    // 翻页模式正文被整体下移过（工具栏高度），浮层要跟着补。
    final double pageInset = (_flow == ReadingFlow.page && !_splitOpen)
        ? _pageInsetTop
        : 0;
    final double paneTop =
        _paneOrigin.dy + MediaQuery.paddingOf(context).top + pageInset;
    final double scroll = _viewTop;
    final Offset caret = _surface.caretTopLeft(bubble.start);
    final double lineHeight = _surface.lineHeightAt(bubble.start);
    final double anchorTop = caret.dy - scroll + paneTop;
    final double anchorBottom = anchorTop + lineHeight;
    final double width = math.min(312.0, math.max(160.0, screen.width - 24));
    const double leftLo = 8.0;
    final double leftHi = math.max(leftLo, screen.width - width - 8);
    final double left = (caret.dx - 16 + _paneOrigin.dx).clamp(leftLo, leftHi);
    // 上方可用高度不足 120 时不再硬塞：直接翻到选区下方。
    // 上方展开时高度也不能超过「选区顶到窗顶」的距离，否则气泡会顶出屏幕。
    final double spaceAbove = math.max(0.0, anchorTop - paneTop);
    final bool above = spaceAbove >= 120;
    final double heightLimit = pane.height * 0.52;
    final double maxHeight = above
        ? math.max(0.0, math.min(heightLimit, spaceAbove - 10))
        : math.max(
            0.0,
            math.min(heightLimit, paneTop + pane.height - anchorBottom - 18),
          );
    return Positioned(
      left: left,
      width: width,
      top: above ? null : anchorBottom + 10,
      bottom: above ? math.max(8.0, pane.height - spaceAbove + 10) : null,
      child: ConstrainedBox(
        key: const ValueKey<String>('reader-lookup-bubble'),
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: _LookupBubbleView(
          tokens: tokens,
          l10n: l10n,
          data: bubble,
          onToggle: () => setState(() => bubble.expanded = !bubble.expanded),
          onAddVocab: _vocab == null ? null : () => unawaited(_addToVocab()),
          onClose: _closeBubble,
        ),
      ),
    );
  }

  /// 桌面端阅读页：上下工具栏参与布局，不覆盖正文，也不做"点中间显隐"。
  Widget _buildDesktopReader(
    AppTokens tokens,
    AppLocalizations l10n,
    Book book,
    Chapter? chapter,
  ) {
    return Scaffold(
      backgroundColor: _readerBackground(tokens),
      body: Focus(
        autofocus: true,
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is! KeyDownEvent) {
            return KeyEventResult.ignored;
          }
          switch (event.logicalKey) {
            case LogicalKeyboardKey.arrowRight:
            case LogicalKeyboardKey.pageDown:
              _turnPage(1);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowLeft:
            case LogicalKeyboardKey.pageUp:
              _turnPage(-1);
              return KeyEventResult.handled;
            case LogicalKeyboardKey.escape:
              if (_bubble != null) {
                _closeBubble();
              } else if (_hasSelection) {
                _clearSelection();
              } else {
                Navigator.of(context).maybePop();
              }
              return KeyEventResult.handled;
            default:
              return KeyEventResult.ignored;
          }
        },
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: _buildReaderBackground(tokens)),
            Column(
              children: <Widget>[
                _buildDesktopBar(
                  tokens,
                  l10n,
                  leading: IconButton(
                    tooltip: l10n.commonBack,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(LucideIcons.arrowLeft),
                  ),
                  title: book.title,
                  subtitle: chapter?.displayTitle,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        tooltip: l10n.readerSplitTitle,
                        color: _splitOpen ? tokens.colors.accent : null,
                        onPressed: _showSplitSheet,
                        icon: const Icon(LucideIcons.columns2),
                      ),
                      IconButton(
                        tooltip: l10n.readerChapters,
                        onPressed: _chapters.isEmpty ? null : _showChapterSheet,
                        icon: const Icon(LucideIcons.list),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final Size viewport = Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          _paneOrigin = Offset.zero;
                          _paneSize = viewport;
                          _viewport = viewport;
                          return Stack(
                            children: <Widget>[
                              Positioned.fill(
                                // 桌面端同样尊重持久化的分窗状态，不能静默降级成单窗。
                                child: _buildPanes(tokens, l10n, viewport, 0),
                              ),
                              if (_menuOpen && _hasSelection)
                                _buildMenu(tokens, l10n),
                              if (_bubble != null) _buildBubble(tokens, l10n),
                              if (_inlineNote != null) _buildInlineNote(tokens),
                              if (_badgePopup != null) _buildBadgePopup(tokens),
                              if (_splitOpen && _splitCollapsed)
                                _buildCollapsedPill(tokens, l10n),
                            ],
                          );
                        },
                  ),
                ),
                _buildDesktopBar(
                  tokens,
                  l10n,
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      TextButton(
                        onPressed: _chapterIndex > 0
                            ? () => _openChapter(_chapterIndex - 1)
                            : null,
                        child: Text(l10n.readerPreviousChapter),
                      ),
                      TextButton(
                        onPressed: _chapters.isEmpty ? null : _showChapterSheet,
                        child: Text(l10n.readerChapters),
                      ),
                      TextButton(
                        onPressed: _openBookSettings,
                        child: Text(l10n.readerSettings),
                      ),
                      TextButton(
                        onPressed: _bookmarks == null
                            ? null
                            : _showBookmarkSheet,
                        child: Text(l10n.readerBookmark),
                      ),
                      TextButton(
                        onPressed: _chapterIndex + 1 < _chapters.length
                            ? () => _openChapter(_chapterIndex + 1)
                            : null,
                        child: Text(l10n.readerNextChapter),
                      ),
                    ],
                  ),
                  title: null,
                  subtitle: null,
                  trailing: Text(
                    '${l10n.readerChapterProgress} '
                    '${(_chapterFraction * 100).round()}%',
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 桌面端的工具栏：普通容器，参与布局。
  Widget _buildDesktopBar(
    AppTokens tokens,
    AppLocalizations l10n, {
    required Widget leading,
    String? title,
    String? subtitle,
    required Widget trailing,
  }) {
    return Container(
      height: AppSizes.readerBar + 8,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
      decoration: BoxDecoration(
        color: tokens.colors.bgElev,
        border: Border(
          top: BorderSide(color: tokens.colors.line, width: AppStroke.regular),
          bottom: BorderSide(
            color: tokens.colors.line,
            width: AppStroke.regular,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          leading,
          if (title != null) ...<Widget>[
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.title,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ] else
            const Spacer(),
          const SizedBox(width: AppSpacing.x2),
          trailing,
        ],
      ),
    );
  }

  /// 上下滑动模式：一条可自由滚动的长画布。
  Widget _buildScrollBody(
    ReaderLayout layout,
    Size viewport,
    AppTokens tokens,
  ) {
    return SingleChildScrollView(
      controller: _scrollController,
      child: SizedBox(
        // 短章节也铺满一屏：否则滚动视图的点击层只到正文末尾，
        // 屏幕中下部会变成死区（翻页/显隐工具栏都点不到）。
        height: math.max(layout.contentHeight + 24, viewport.height),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTapDown: (TapDownDetails details) =>
                    _handleDoubleTap(details.localPosition, layout),
                onTapUp: (TapUpDetails details) =>
                    _handleSurfaceTap(details.localPosition, viewport, layout),
                onHorizontalDragEnd: (DragEndDetails details) {
                  final double velocity = details.primaryVelocity ?? 0;
                  if (velocity.abs() < 120) {
                    return;
                  }
                  _turnPage(velocity < 0 ? 1 : -1);
                },
                onLongPressStart: (LongPressStartDetails details) =>
                    _handleSurfaceLongPress(details.localPosition, layout),
                onLongPressMoveUpdate: (LongPressMoveUpdateDetails details) =>
                    _extendSelection(details.localPosition, layout),
                onLongPressEnd: (LongPressEndDetails details) =>
                    setState(() => _menuOpen = _hasSelection),
                child: RepaintBoundary(
                  // 正文整章铺开、不裁窗口：滚动只是平移图层，裁窗口会露出空白；
                  // 用独立图层把重绘限制在正文内，滚动时进度条等不跟着重画。
                  child: CustomPaint(
                    key: const ValueKey<String>('reader-surface'),
                    painter: _surfacePainter(tokens),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
            if (_hasSelection && _bubble == null)
              ..._buildHandles(layout, tokens),
          ],
        ),
      ),
    );
  }

  /// 翻页模式：一屏一页，横向滑动。
  ///
  /// 每一页画的是同一张排版画布，只是往上平移到本页页首并裁掉多余部分，
  /// 因此选区、划线、查词标记都不需要重新算坐标。
  ///
  /// 页首按行对齐：下一页的起点 = 当前页首 + 页高 - 一行高度，再落到行首，
  /// 这样一行不会被页底切断；同时给底部进度条留出高度，避免正文压在字下面。
  Widget _buildPagedBody(ReaderLayout layout, Size viewport, AppTokens tokens) {
    // 工具栏可见时让出上边缘，正文不再被压在条子底下。
    // viewport 已由外层 SafeArea 扣过状态栏，这里只补工具栏高度；
    // 底部未加 SafeArea，所以再加上系统手势条高度。
    final double topInset = _barsInLayout
        ? 0
        : (_barsVisible ? AppSizes.readerBar : 0);
    final double bottomInset = _barsInLayout
        ? 0
        : 44 +
              (_barsVisible ? AppSizes.readerBar : 0) +
              MediaQuery.paddingOf(context).bottom;
    _pageInsetTop = topInset;
    final double pageHeight = (viewport.height - topInset - bottomInset).clamp(
      120.0,
      viewport.height,
    );
    // 页高会随工具栏、旋转、字号变化；先记住当前位置，重算后落回对应页，
    // 否则页首整体平移会让读者凭空跳页。
    final int keepOffset = _lastPagedOffset;
    _pageHeight = pageHeight;
    // 页首表只跟「排版版本 + 页高」有关：拖手柄、改标注等 setState 不该重算。
    if (_pageTopsRevision != _surface.revision ||
        _pageTopsHeight != pageHeight ||
        _pageTops.isEmpty) {
      _pageTops = _computePageTops(layout, pageHeight);
      _pageTopsRevision = _surface.revision;
      _pageTopsHeight = pageHeight;
    }
    _pageCount = _pageTops.length;
    if (_pageIndex >= _pageCount) {
      _pageIndex = _pageCount - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(_pageIndex);
        }
      });
    }
    if (keepOffset > 0) {
      final int target = _pageIndexForOffset(keepOffset);
      if (target != _pageIndex) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients) {
            _pageController.jumpToPage(target);
            setState(() => _pageIndex = target);
          }
        });
      }
    }
    // 页首表是本帧布局时才算出来的，浮层与进度条要等下一帧；
    // 这里只在比例真的变了时才通知重建，避免每帧 setState。
    final double fraction = _pageCount <= 1
        ? 0
        : ((_pageIndex + 1) / _pageCount).clamp(0.0, 1.0);
    if ((fraction - _chapterFraction).abs() > 0.001) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _chapterFraction = fraction);
        }
      });
    }

    // 首帧拿到页高后再按保存的偏移对页，避免落回第一页。
    if (!_restored) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final int? offset = _pendingRestoreOff;
        if (mounted && offset != null && _pageController.hasClients) {
          _restoreTo(offset);
        }
      });
    }
    return Padding(
      padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
      child: PageView.builder(
        controller: _pageController,
        itemCount: _pageCount,
        onPageChanged: (int index) {
          setState(() {
            _pageIndex = index;
            _inlineNote = null;
            _inlineNoteParagraph = -1;
            _badgePopup = null;
            _lastPagedOffset = _surface.yToOffset(
              _pageTops[index.clamp(0, _pageTops.length - 1)],
            );
            _chapterFraction = _pageCount <= 1
                ? 0
                : ((index + 1) / _pageCount).clamp(0.0, 1.0);
          });
          _saveDebounce?.cancel();
          _saveDebounce = Timer(
            const Duration(milliseconds: 500),
            () => unawaited(_saveProgress()),
          );
        },
        itemBuilder: (BuildContext context, int index) {
          final double pageTop = _pageTops[index];
          // 只画到下一页页首：不会把行切成两半，也不会重复上一行。
          final double pageBottom = index + 1 < _pageTops.length
              ? _pageTops[index + 1]
              : layout.contentHeight + 24;
          final double sliceHeight = (pageBottom - pageTop).clamp(
            1.0,
            pageHeight,
          );
          Offset toContent(Offset local) => local + Offset(0, pageTop);
          // 手势层占满整页有效高度：短章节（一句话一章）时不能只剩一条窄缝可点。
          // 绘制层再按 sliceHeight 裁一次，保证页底不出现半个字。
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTapDown: (TapDownDetails details) =>
                _handleDoubleTap(toContent(details.localPosition), layout),
            onTapUp: (TapUpDetails details) => _handleSurfaceTap(
              toContent(details.localPosition),
              viewport,
              layout,
            ),
            onLongPressStart: (LongPressStartDetails details) =>
                _handleSurfaceLongPress(
                  toContent(details.localPosition),
                  layout,
                ),
            onLongPressMoveUpdate: (LongPressMoveUpdateDetails details) =>
                _extendSelection(toContent(details.localPosition), layout),
            onLongPressEnd: (LongPressEndDetails details) =>
                setState(() => _menuOpen = _hasSelection),
            child: Stack(
              children: <Widget>[
                Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    height: sliceHeight,
                    width: double.infinity,
                    child: ClipRect(
                      child: CustomPaint(
                        painter: _surfacePainter(tokens, windowTop: pageTop),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                if (_hasSelection && _bubble == null)
                  ..._buildHandles(layout, tokens, windowTop: pageTop),
              ],
            ),
          );
        },
      ),
    );
  }

  /// 把整章切成"按行对齐"的页首列表。
  List<double> _computePageTops(ReaderLayout layout, double pageHeight) {
    final double contentHeight = layout.contentHeight + 24;
    final double lineHeight = _chapterText.isEmpty
        ? 18
        : _surface.lineHeightAt(0);
    final List<double> tops = <double>[0];
    double top = 0;
    // 页数上限兜底，避免布局异常时空转。
    while (tops.length < 4096) {
      final double raw = top + pageHeight - lineHeight;
      if (raw >= contentHeight) {
        break;
      }
      // 找"起点不早于 raw"的下一行行首：先按 raw 取偏移，
      // 命中的行如果还在 raw 之上，就往下探几行，避免上一页的行重复出现。
      double next = _surface.offsetToY(_surface.yToOffset(raw));
      for (int guard = 1; next < raw && guard <= 8; guard++) {
        next = _surface.offsetToY(_surface.yToOffset(raw + guard * lineHeight));
      }
      if (next <= top + lineHeight * 0.5) {
        next = raw;
      }
      tops.add(next);
      top = next;
    }
    return tops;
  }

  /// 当前标注列表对应的颜色；列表或主题不变时复用同一个 List 实例。
  List<Color> _annotationColorsFor(AppTokens tokens) {
    if (identical(_chapterAnnotations, _annotationColorsSource) &&
        identical(tokens, _annotationColorsTokens)) {
      return _annotationColors;
    }
    _annotationColorsSource = _chapterAnnotations;
    _annotationColorsTokens = tokens;
    _annotationColors = _chapterAnnotations.isEmpty
        ? const <Color>[]
        : _chapterAnnotations
              .map((Annotation a) => _colorFor(a.color, tokens))
              .toList(growable: false);
    return _annotationColors;
  }

  ReaderSurfacePainter _surfacePainter(
    AppTokens tokens, {
    double windowTop = 0,
    FlutterTextSurface? surface,
    bool plain = false,
  }) {
    final FlutterTextSurface target = surface ?? _surface;
    final List<Annotation> annotations = plain
        ? const <Annotation>[]
        : _chapterAnnotations;
    final List<Color> colors = plain
        ? const <Color>[]
        : _annotationColorsFor(tokens);
    final List<TranslationMark> marks = plain
        ? const <TranslationMark>[]
        : _chapterMarks;
    final (int, int)? selection = plain || !_hasSelection
        ? null
        : (_selectionStart, _selectionEnd);
    final _SurfacePainterKey key = (
      target,
      target.revision,
      plain,
      annotations,
      colors,
      selection,
      marks,
      windowTop,
      tokens,
    );
    // 输入完全没变就复用上一个 painter：CustomPaint 收到同一个实例会直接
    // 跳过，不触发 shouldRepaint，角标缓存也不会被丢掉。
    final ReaderSurfacePainter? cached = _surfacePainters[key];
    if (cached != null) {
      return cached;
    }
    final Color background = _readerBackground(tokens);
    final ReaderSurfacePainter painter = ReaderSurfacePainter(
      surface: target,
      surfaceRevision: target.revision,
      annotations: annotations,
      colors: colors,
      selection: selection,
      selectionColor: ReaderLook.selectionFor(background),
      noteColor: ReaderLook.noteFor(background),
      markerScale: ReaderDefaults.noteMarkerScale,
      marks: marks,
      markColor: ReaderLook.markFor(background),
      windowTop: windowTop,
    );
    _surfacePainters[key] = painter;
    if (_surfacePainters.length > _surfacePainterCacheMax) {
      // 淘汰最旧的条目。这里不 dispose 角标缓存：翻页滑动时旧 painter 可能
      // 还挂在相邻页的 RenderCustomPaint 上，交给 GC 回收更安全。
      _surfacePainters.remove(_surfacePainters.keys.first);
    }
    return painter;
  }

  // ---------- 顶栏 / 底栏 ----------

  Widget _buildTopBar(
    AppTokens tokens,
    AppLocalizations l10n,
    Book book,
    Chapter? chapter,
  ) {
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: IgnorePointer(
        ignoring: !_barsVisible,
        child: AnimatedSlide(
          offset: _barsVisible ? Offset.zero : const Offset(0, -1),
          duration: AppMotion.respectingSystem(context, AppMotion.base),
          curve: AppMotion.standard,
          child: AnimatedOpacity(
            opacity: _barsVisible ? 1 : 0,
            duration: AppMotion.respectingSystem(context, AppMotion.fast),
            child: Container(
              decoration: BoxDecoration(
                color: _chromeSurface(tokens),
                border: Border(
                  bottom: BorderSide(
                    color: _chromeLine(tokens),
                    width: AppStroke.regular,
                  ),
                ),
              ),
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: SizedBox(
                height: AppSizes.readerBar,
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: l10n.commonBack,
                      color: _chromeText(tokens),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(LucideIcons.arrowLeft),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typography.title.copyWith(
                              color: _chromeText(tokens),
                            ),
                          ),
                          if (chapter != null)
                            Text(
                              chapter.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typography.caption.copyWith(
                                color: _chromeSecondary(tokens),
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.readerSplitTitle,
                      color: _chromeText(tokens),
                      onPressed: _showSplitSheet,
                      icon: const Icon(LucideIcons.columns2),
                    ),
                    IconButton(
                      tooltip: l10n.readerSettings,
                      color: _chromeText(tokens),
                      onPressed: _openBookSettings,
                      icon: const Icon(LucideIcons.slidersHorizontal),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 一条进度：轨道表示全书进度，两端只写本章与全书的百分比。
  ///
  /// 工具栏可见时进度条移到工具栏上方，避免底部同时叠两条深色横条；
  /// 背景色与文字色跟随阅读背景，不另起一套配色。
  Widget _buildBottomProgress(AppTokens tokens, AppLocalizations l10n) {
    final double bookFraction = _bookFraction();
    final Color textColor = _readerTextColor(tokens);
    final double safe = MediaQuery.paddingOf(context).bottom;
    return AnimatedPositioned(
      key: const ValueKey<String>('reader-bottom-progress'),
      left: 0,
      right: 0,
      bottom: _barsVisible ? safe + AppSizes.readerBar : 0,
      // 与工具栏同一段动效：显示/收起时进度条不再瞬移，跟着滑上去。
      duration: AppMotion.respectingSystem(context, AppMotion.base),
      curve: AppMotion.standard,
      child: Container(
        key: const ValueKey<String>('reader-bottom-progress-bar'),
        color: _readerBackground(tokens),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x1,
          AppSpacing.x4,
          _barsVisible ? AppSpacing.x1 : safe + AppSpacing.x1,
        ),
        child: Row(
          children: <Widget>[
            Text(
              '${l10n.readerChapterProgress} '
              '${(_chapterFraction * 100).round()}%',
              style: tokens.typography.caption2.copyWith(
                color: textColor.withValues(alpha: 0.72),
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: ClipRRect(
                borderRadius: AppRadius.borderSmall,
                child: LinearProgressIndicator(
                  value: bookFraction,
                  minHeight: AppStroke.progressBar,
                  backgroundColor: textColor.withValues(alpha: 0.18),
                  color: textColor.withValues(alpha: 0.72),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.x3),
            Text(
              '${l10n.readerBookProgress} '
              '${(bookFraction * 100).round()}%',
              style: tokens.typography.caption2.copyWith(
                color: textColor.withValues(alpha: 0.72),
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 底栏：一章一跳、阅读设置、书签，全部用图标，避免与顶栏的文字按钮重复。
  Widget _buildBottomActions(AppTokens tokens, AppLocalizations l10n) {
    return Positioned(
      left: 0,
      right: 0,
      // 唤出时工具栏贴底，进度条让到它上方，两种状态都不叠两条底边。
      bottom: MediaQuery.paddingOf(context).bottom,
      child: IgnorePointer(
        ignoring: !_barsVisible,
        child: AnimatedSlide(
          offset: _barsVisible ? Offset.zero : const Offset(0, 1),
          duration: AppMotion.respectingSystem(context, AppMotion.base),
          curve: AppMotion.standard,
          child: Container(
            decoration: BoxDecoration(
              color: _chromeSurface(tokens),
              border: Border(
                top: BorderSide(
                  color: _chromeLine(tokens),
                  width: AppStroke.regular,
                ),
              ),
            ),
            height: AppSizes.readerBar,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: IconButton(
                    color: _chromeText(tokens),
                    tooltip: l10n.readerPreviousChapter,
                    onPressed: _chapterIndex > 0
                        ? () => _openChapter(_chapterIndex - 1)
                        : null,
                    icon: const Icon(LucideIcons.chevronLeft),
                  ),
                ),
                Expanded(
                  child: IconButton(
                    color: _chromeText(tokens),
                    tooltip: l10n.readerChapters,
                    onPressed: _chapters.isEmpty ? null : _showChapterSheet,
                    icon: const Icon(LucideIcons.listTree),
                  ),
                ),
                Expanded(
                  child: IconButton(
                    color: _chromeText(tokens),
                    tooltip: l10n.bookmarkSheetTitle,
                    onPressed: _bookmarks == null ? null : _showBookmarkSheet,
                    icon: const Icon(LucideIcons.bookmark),
                  ),
                ),
                Expanded(
                  child: IconButton(
                    color: _chromeText(tokens),
                    tooltip: l10n.readerNextChapter,
                    onPressed: _chapterIndex + 1 < _chapters.length
                        ? () => _openChapter(_chapterIndex + 1)
                        : null,
                    icon: const Icon(LucideIcons.chevronRight),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 快速进入「本书设置」；返回后重读覆盖，字号、翻页方式立即生效。
  Future<void> _openBookSettings() async {
    unawaited(_saveProgress());
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BookSettingsPage(bookId: widget.bookId),
      ),
    );
    if (!mounted) {
      return;
    }
    await _reloadBookOverrides();
  }

  Future<void> _showChapterSheet() async {
    unawaited(_saveProgress());
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Row(
                  children: <Widget>[
                    Text(l10n.readerChapters, style: tokens.typography.title),
                  ],
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _chapters.length,
                  itemBuilder: (BuildContext context, int index) {
                    final bool current = index == _chapterIndex;
                    return ListTile(
                      title: Text(
                        _chapters[index].displayTitle,
                        style: tokens.typography.body.copyWith(
                          fontWeight: current
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _openChapter(index);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 副窗标题条上的小图标按钮：28 见方，命中区按 32 留白。
class _SplitIconButton extends StatelessWidget {
  const _SplitIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return SizedBox(
      width: 28,
      height: 28,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 15,
        onPressed: onPressed,
        color: color ?? tokens.colors.textSecondary,
        icon: Icon(icon),
      ),
    );
  }
}

/// 纸纹：每 4px 一条极淡横线，只在背景材质选「纸纹」时叠加。
class _PaperTexturePainter extends CustomPainter {
  const _PaperTexturePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (double y = 2; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_PaperTexturePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 绘制器缓存键：任何一个绘制输入变了就要换一个新的 painter。
/// 列表与 tokens 都是引用比较，内容语义由 [ReaderSurfacePainter.shouldRepaint] 兜底；
/// `revision` 覆盖同一个 surface 实例被原地重排的情况。
typedef _SurfacePainterKey = (
  FlutterTextSurface,
  int,
  bool,
  List<Annotation>,
  List<Color>,
  (int, int)?,
  List<TranslationMark>,
  double,
  AppTokens,
);

/// 角标是否绘制/可点击：只有独立「注释」（note）有角标。
///
/// 划线上的 `noteText` 是「笔记」，会同步到笔记本，但划线本身不再有角标；
/// 因此这里只看类型，不看 `noteText`，避免把划线笔记误画成注释角标。
bool annotationShowsNoteMarker(Annotation annotation) => annotation.isNote;

/// 标注是否画正文下划线：注释只显示角标，只有 highlight 仍画线。
bool annotationDrawsHighlightLine(Annotation annotation) => !annotation.isNote;

/// 注释角标在正文坐标系里的热区。绘制与命中测试共用同一份几何，
/// 避免「看得见却点不到」。
Rect noteMarkerHitRect(FlutterTextSurface surface, Annotation annotation) {
  final Offset caret = surface.caretTopLeft(annotation.endOffset);
  // 与 painter 里的绘制尺寸保持一致：字号 = 行高 / 1.75 × 角标倍率。
  final double fontSize =
      surface.lineHeightAt(annotation.endOffset) /
      1.75 *
      ReaderDefaults.noteMarkerScale;
  return Rect.fromCenter(
    center: Offset(caret.dx + fontSize * 0.35, caret.dy + fontSize * 0.15),
    width: math.max(ReaderDefaults.noteMarkerTapTarget, fontSize * 1.6),
    height: math.max(ReaderDefaults.noteMarkerTapTarget, fontSize * 1.6),
  );
}

/// 绘制正文、选区与标注。
class ReaderSurfacePainter extends CustomPainter {
  ReaderSurfacePainter({
    required this.surface,
    required this.surfaceRevision,
    required this.annotations,
    required this.colors,
    required this.selection,
    required this.selectionColor,
    required this.noteColor,
    required this.markerScale,
    this.marks = const <TranslationMark>[],
    required this.markColor,
    this.windowTop = 0,
  });

  final FlutterTextSurface surface;

  /// 构造时 surface 的排版版本；与 [surface.revision] 不同说明段落变过。
  final int surfaceRevision;

  final List<Annotation> annotations;
  final List<Color> colors;
  final (int, int)? selection;
  final Color selectionColor;
  final Color noteColor;
  final double markerScale;

  /// 已翻过的词句区间：正文里画一条淡虚线，表示"这里我查过"。
  final List<TranslationMark> marks;
  final Color markColor;

  /// 翻页模式下本页顶端在正文里的 y；绘制时整体上移这么多并靠 ClipRect 裁剪。
  final double windowTop;

  /// 备注角标缓存：同一个 painter 实例内按"标签|字号|颜色"复用 TextPainter，
  /// 不再每帧 new 一个。生命周期随 painter 实例，绘制过程中不 dispose。
  final Map<String, TextPainter> _markerCache = <String, TextPainter>{};

  TextPainter _markerOf(String label, double fontSize, Color color) {
    final String key = '$label|${fontSize.toStringAsFixed(1)}|$color';
    final TextPainter? cached = _markerCache[key];
    if (cached != null) {
      return cached;
    }
    final TextPainter marker = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: fontSize,
          height: 1,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    _markerCache[key] = marker;
    return marker;
  }

  /// 释放角标缓存。只在 painter 生命周期结束（页面销毁）时调用。
  void disposeMarkerCache() {
    for (final TextPainter marker in _markerCache.values) {
      marker.dispose();
    }
    _markerCache.clear();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (windowTop != 0) {
      canvas.save();
      canvas.translate(0, -windowTop);
    }
    final double windowBottom = windowTop + size.height;
    // 选区底色先画，文字压在上面。
    final (int, int)? range = selection;
    if (range != null) {
      // 高对比主题里 selection 是纯黑/纯白，整块铺底会把字吃掉；
      // 这里统一压到 22% 以内，任何主题下正文都保持可读。
      final Paint selectionPaint = Paint()
        ..color = selectionColor.a > 0.22
            ? selectionColor.withValues(alpha: 0.22)
            : selectionColor;
      for (final Rect rect in surface.boxesForRange(
        range.$1,
        range.$2,
        top: windowTop,
        bottom: windowBottom,
      )) {
        canvas.drawRect(rect, selectionPaint);
      }
    }

    // 只画本窗口内的段落：滚动模式是全章，翻页模式是一屏。
    surface.paintWindow(canvas, windowTop, windowBottom);

    // 查过/翻过的词句：细虚线压在字下，比划线弱，不抢注意力。
    if (marks.isNotEmpty) {
      final Paint markPaint = Paint()
        ..color = markColor.withValues(alpha: 0.42)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      for (final TranslationMark mark in marks) {
        for (final Rect rect in surface.boxesForRange(
          mark.startOffset,
          mark.endOffset,
          top: windowTop,
          bottom: windowBottom,
        )) {
          final double y = rect.bottom - 0.5;
          double x = rect.left;
          while (x < rect.right) {
            canvas.drawLine(
              Offset(x, y),
              Offset(x + 3 > rect.right ? rect.right : x + 3, y),
              markPaint,
            );
            x += 6;
          }
        }
      }
    }

    // 划线只画 highlight；独立注释只留角标。
    for (int i = 0; i < annotations.length; i++) {
      final Annotation annotation = annotations[i];
      final Color color = colors[i];
      if (annotationDrawsHighlightLine(annotation)) {
        for (final Rect rect in surface.boxesForRange(
          annotation.startOffset,
          annotation.endOffset,
          top: windowTop,
          bottom: windowBottom,
        )) {
          final Paint linePaint = Paint()
            ..color = color
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke;
          final double y = rect.bottom - 1;
          canvas.drawLine(
            Offset(rect.left, y),
            Offset(rect.right, y),
            linePaint,
          );
        }
      }
      if (annotationShowsNoteMarker(annotation)) {
        final Offset caret = surface.caretTopLeft(annotation.endOffset);
        final double fontSize =
            (surface.lineHeightAt(annotation.endOffset) / 1.75) * markerScale;
        // 老数据的注释可能没有编号：用一个小圆点占位。
        final String label = annotation.markerIndex == null
            ? '●'
            : '${annotation.markerIndex}';
        final TextPainter marker = _markerOf(label, fontSize, noteColor);
        marker.paint(canvas, Offset(caret.dx + 1, caret.dy - fontSize * 0.35));
      }
    }
    _restoreWindow(canvas);
  }

  @override
  bool shouldRepaint(ReaderSurfacePainter oldDelegate) {
    if (!identical(oldDelegate.surface, surface) ||
        oldDelegate.surfaceRevision != surfaceRevision ||
        oldDelegate.windowTop != windowTop ||
        oldDelegate.selection != selection ||
        oldDelegate.selectionColor != selectionColor ||
        oldDelegate.noteColor != noteColor ||
        oldDelegate.markColor != markColor ||
        oldDelegate.markerScale != markerScale) {
      return true;
    }
    return !_sameAnnotations(oldDelegate.annotations, annotations) ||
        !_sameColors(oldDelegate.colors, colors) ||
        !_sameMarks(oldDelegate.marks, marks);
  }

  void _restoreWindow(Canvas canvas) {
    if (windowTop != 0) {
      canvas.restore();
    }
  }
}

/// 标注内容比较：只比绘制用得到的字段。
///
/// `noteText` 也参与：注释的文字变了，重读后角标所属的数据也要重画。
bool _sameAnnotations(List<Annotation> a, List<Annotation> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    final Annotation left = a[i];
    final Annotation right = b[i];
    if (left.startOffset != right.startOffset ||
        left.endOffset != right.endOffset ||
        left.type != right.type ||
        left.color != right.color ||
        left.markerIndex != right.markerIndex ||
        left.noteText != right.noteText) {
      return false;
    }
  }
  return true;
}

/// 颜色列表比较；列表本身由 [_ReaderPageState._annotationColorsFor] 缓存。
bool _sameColors(List<Color> a, List<Color> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

/// 查词标记比较：只有区间影响虚线位置。
bool _sameMarks(List<TranslationMark> a, List<TranslationMark> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i].startOffset != b[i].startOffset ||
        a[i].endOffset != b[i].endOffset) {
      return false;
    }
  }
  return true;
}

/// 选区操作菜单：复制 / 划线（四色）/ 备注。
/// 选区操作菜单：一条紧凑工具条，固定 44 高。
///
/// 原来竖排列表要占 232×360，直接压住正文；改成横条后只占一行，
/// 并且优先放在选区上方，避开正在选的那几行。
class _SelectionMenu extends StatelessWidget {
  const _SelectionMenu({
    required this.tokens,
    required this.l10n,
    required this.background,
    required this.selectedText,
    required this.onCopy,
    required this.onHighlight,
    required this.onNote,
    this.onTranslate,
    this.onVocab,
  });

  final AppTokens tokens;
  final AppLocalizations l10n;
  final Color background;
  final String selectedText;
  final VoidCallback onCopy;
  final ValueChanged<HighlightColor> onHighlight;
  final ValueChanged<HighlightColor> onNote;

  /// 翻译选区：单词查词典，句子走翻译（未装模型时给出提示）。
  final VoidCallback? onTranslate;

  /// 加入生词库；为空时不显示该入口（例如测试没有生词仓库）。
  final VoidCallback? onVocab;

  Color _colorOf(HighlightColor color) {
    final AppColors c = tokens.colors;
    final Color base = switch (color) {
      HighlightColor.defaultColor => c.markerDefault,
      HighlightColor.emphasis => c.markerEmphasis,
      HighlightColor.good => c.markerGood,
      HighlightColor.vocab => c.markerVocab,
    };
    return ReaderLook.markerOn(base, background);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey<String>('reader-selection-menu'),
      color: tokens.colors.bgElev,
      borderRadius: AppRadius.borderPanel,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: tokens.colors.bgElev,
          borderRadius: AppRadius.borderPanel,
          border: Border.all(
            color: tokens.colors.line,
            width: AppStroke.regular,
          ),
          boxShadow: tokens.shadow2,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              if (onTranslate != null)
                _MenuIcon(
                  icon: LucideIcons.languages,
                  tooltip: l10n.readerTranslate,
                  onTap: onTranslate!,
                ),
              _MenuIcon(
                icon: LucideIcons.copy,
                tooltip: l10n.readerCopy,
                onTap: onCopy,
              ),
              // 四色划线：一个点一色，比再弹一层菜单快。
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final HighlightColor color in HighlightColor.values)
                    SizedBox(
                      width: 32,
                      height: 44,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onHighlight(color),
                        child: Center(
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: _colorOf(color),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.colors.line,
                                width: AppStroke.regular,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              _MenuIcon(
                icon: LucideIcons.messageSquare,
                tooltip: l10n.readerAddNote,
                onTap: () => onNote(HighlightColor.defaultColor),
              ),
              if (onVocab != null)
                _MenuIcon(
                  icon: LucideIcons.bookMarked,
                  tooltip: l10n.readerAddVocab,
                  onTap: onVocab!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 工具条上的单个图标按钮。
class _MenuIcon extends StatelessWidget {
  const _MenuIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderMedium,
        child: SizedBox(
          width: 40,
          height: 44,
          child: Icon(
            icon,
            size: AppSizes.iconVisual,
            color: tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _VocabSheet extends StatefulWidget {
  const _VocabSheet({required this.term, this.initialMeaning});

  final String term;

  /// 查词带过来的释义，省得用户重打一遍。
  final String? initialMeaning;

  @override
  State<_VocabSheet> createState() => _VocabSheetState();
}

class _VocabSheetState extends State<_VocabSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialMeaning ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.x4,
        right: AppSpacing.x4,
        top: AppSpacing.x4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.vocabAddTitle, style: tokens.typography.title),
          const SizedBox(height: AppSpacing.x3),
          Row(
            children: <Widget>[
              Text(
                l10n.vocabTerm,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpacing.x3),
              Text(widget.term, style: tokens.typography.title),
            ],
          ),
          const SizedBox(height: AppSpacing.x3),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(hintText: l10n.vocabMeaningHint),
            style: tokens.typography.body,
            onSubmitted: (String value) => Navigator.of(context).pop(value),
          ),
          const SizedBox(height: AppSpacing.x2),
          SizedBox(
            height: AppSizes.buttonLarge,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_controller.text),
              child: Text(l10n.commonConfirm),
            ),
          ),
        ],
      ),
    );
  }
}

/// 已有标注的编辑面板：改颜色、改备注、删除。
class _AnnotationSheet extends StatefulWidget {
  const _AnnotationSheet({
    required this.annotation,
    required this.background,
    required this.onColor,
    required this.onNote,
    required this.onDelete,
  });

  final Annotation annotation;

  /// 阅读底色：色点要按它推导，才能和选区菜单、正文划线一致。
  final Color background;
  final Future<void> Function(HighlightColor color) onColor;
  final Future<void> Function(String note) onNote;
  final Future<void> Function() onDelete;

  @override
  State<_AnnotationSheet> createState() => _AnnotationSheetState();
}

class _AnnotationSheetState extends State<_AnnotationSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.annotation.noteText ?? '',
  );
  late HighlightColor _color = widget.annotation.color;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _colorValue(HighlightColor color, AppColors c) {
    final Color base = switch (color) {
      HighlightColor.defaultColor => c.markerDefault,
      HighlightColor.emphasis => c.markerEmphasis,
      HighlightColor.good => c.markerGood,
      HighlightColor.vocab => c.markerVocab,
    };
    return ReaderLook.markerOn(base, widget.background);
  }

  /// 面板字段文案：划线上的 `note_text` 叫「笔记」，独立角标叫「注释」。
  ///
  /// l10n 目前只有旧的「备注」一套文案，而本版边界不允许改 l10n，
  /// 这里按界面语言给一份最小映射，避免两个语义共用一个词。
  (String, String) _fieldCopy(BuildContext context) {
    final bool zh = Localizations.localeOf(context).languageCode == 'zh';
    if (widget.annotation.isNote) {
      return zh ? ('注释', '写一句注释') : ('Annotation', 'Write an annotation');
    }
    return zh
        ? ('笔记', '写一句笔记，会同步到笔记本')
        : ('Note', 'Write a note; it syncs to the notebook');
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final (String fieldLabel, String fieldHint) = _fieldCopy(context);
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.x4,
        right: AppSpacing.x4,
        top: AppSpacing.x4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.annotation.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          if (!widget.annotation.isNote) ...<Widget>[
            Row(
              children: <Widget>[
                Text(
                  l10n.readerAnnotationColor,
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                for (final HighlightColor color in HighlightColor.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.x2),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () async {
                        setState(() => _color = color);
                        await widget.onColor(color);
                      },
                      child: SizedBox(
                        key: ValueKey<String>('annotation-color-${color.name}'),
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Container(
                            key: ValueKey<String>(
                              'annotation-color-swatch-${color.name}',
                            ),
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _colorValue(color, tokens.colors),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _color == color
                                    ? tokens.colors.text
                                    : tokens.colors.bgElev,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.x3),
          ],
          Text(
            fieldLabel,
            key: const ValueKey<String>('annotation-field-label'),
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
          const SizedBox(height: AppSpacing.x2),
          TextField(
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            style: tokens.typography.body,
            decoration: InputDecoration(hintText: fieldHint, isDense: true),
          ),
          const SizedBox(height: AppSpacing.x3),
          Row(
            children: <Widget>[
              TextButton(
                onPressed: () async {
                  await widget.onDelete();
                  if (context.mounted) {
                    Navigator.of(context).pop(true);
                  }
                },
                child: Text(
                  l10n.readerAnnotationDelete,
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.commonCancel),
              ),
              const SizedBox(width: AppSpacing.x2),
              FilledButton(
                onPressed: () async {
                  await widget.onNote(_controller.text);
                  if (context.mounted) {
                    Navigator.of(context).pop(true);
                  }
                },
                child: Text(l10n.readerSaveNote),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.selection});

  final String selection;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.readerNoteTitle),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.selection,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 100,
              maxLines: 3,
              decoration: InputDecoration(hintText: l10n.readerNoteHint),
              style: tokens.typography.body,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(l10n.readerSaveNote),
        ),
      ],
    );
  }
}

/// 气泡的数据快照。展开状态可变，其余字段一次定好。
class _BubbleData {
  _BubbleData({
    required this.scope,
    required this.start,
    required this.end,
    required this.query,
    this.lookup,
    this.cached = false,
    this.loading = false,
    this.sentenceOnly = false,
    this.translation,
    this.translationSource,
    this.translateLoading = false,
    this.notice,
    this.noticeKind,
  });

  /// `word` 或 `sentence`。
  final String scope;
  final int start;
  final int end;

  /// 用户点到的词或选中的句子。
  final String query;

  /// 词典结果；句子气泡为 null。
  final DictLookup? lookup;

  /// 这个词以前查过。
  final bool cached;

  /// 还在查。
  final bool loading;

  /// 句子翻译：离线模型没装，本版只给提示。
  final bool sentenceOnly;

  /// 句子译文（在线翻译或离线模型给的）。
  final String? translation;

  /// 译文来源标识，如 `mymemory`。
  final String? translationSource;

  /// 正在请求译文。
  final bool translateLoading;

  /// 直接给一句提示（例如没有可用来源）。
  final String? notice;

  /// 提示类型，界面据此换文案。
  final _NoticeKind? noticeKind;

  /// 展开态（折叠态只露一行释义）。
  bool expanded = false;
}

/// 句子翻译拿不到结果时的几种情况。
enum _NoticeKind { disabled, notConfigured, quota, failed }

/// 查词/翻译气泡的样子：折叠一行、展开全文，底部给操作。
class _LookupBubbleView extends StatelessWidget {
  const _LookupBubbleView({
    required this.tokens,
    required this.l10n,
    required this.data,
    required this.onToggle,
    required this.onAddVocab,
    required this.onClose,
  });

  final AppTokens tokens;
  final AppLocalizations l10n;
  final _BubbleData data;
  final VoidCallback onToggle;

  /// 为空时不显示"生词本"入口。
  final VoidCallback? onAddVocab;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final DictEntry? entry = data.lookup?.entry;
    final List<String> senses = entry?.senses ?? const <String>[];
    final List<String> shown = data.expanded
        ? senses
        : senses.take(1).toList(growable: false);

    return Material(
      color: tokens.colors.bgElev,
      borderRadius: AppRadius.borderPanel,
      child: Container(
        decoration: BoxDecoration(
          color: tokens.colors.bgElev,
          borderRadius: AppRadius.borderPanel,
          border: Border.all(
            color: tokens.colors.line,
            width: AppStroke.regular,
          ),
          boxShadow: tokens.shadow2,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x3,
                AppSpacing.x2,
                AppSpacing.x1,
                0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: _header(entry)),
                  IconButton(
                    onPressed: onClose,
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      LucideIcons.x,
                      color: tokens.colors.textTertiary,
                    ),
                    tooltip: l10n.readerDictClose,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x3,
                  0,
                  AppSpacing.x3,
                  AppSpacing.x2,
                ),
                child: _body(entry, shown),
              ),
            ),
            _footer(entry, senses),
          ],
        ),
      ),
    );
  }

  Widget _header(DictEntry? entry) {
    if (data.sentenceOnly) {
      return Text(
        l10n.readerTranslate,
        style: tokens.typography.subtitle.copyWith(color: tokens.colors.text),
      );
    }
    // 点的是屈折形时，标题显示用户点到的那一个（原形在下面另起一行说明），
    // 否则标题保持词典里的规范拼写。
    final bool inflected = data.lookup?.formOf != null;
    final String word = inflected
        ? data.query
        : (entry?.spelling.isNotEmpty == true ? entry!.spelling : data.query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          word,
          style: tokens.typography.subtitle.copyWith(
            color: tokens.colors.text,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (entry != null && entry.phonetic.isNotEmpty)
          Text(
            '/${entry.phonetic}/',
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
      ],
    );
  }

  Widget _body(DictEntry? entry, List<String> shown) {
    final TextStyle bodyStyle = tokens.typography.body.copyWith(
      color: tokens.colors.text,
      height: 1.45,
    );
    final TextStyle hintStyle = tokens.typography.caption.copyWith(
      color: tokens.colors.textSecondary,
      height: 1.45,
    );

    if (data.sentenceOnly) {
      final String? notice = _noticeText(l10n);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            data.query,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: hintStyle,
          ),
          const SizedBox(height: AppSpacing.x2),
          if (data.translation != null) ...<Widget>[
            Text(data.translation!, style: bodyStyle),
            const SizedBox(height: AppSpacing.x1),
            Text(
              data.translationSource == null
                  ? l10n.readerTranslate
                  : l10n.readerTranslateSource(data.translationSource!),
              style: tokens.typography.caption2.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ] else if (data.translateLoading)
            Row(
              children: <Widget>[
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Text(l10n.readerTranslateLoading, style: hintStyle),
              ],
            )
          else if (notice != null) ...<Widget>[
            Text(notice, style: bodyStyle),
            const SizedBox(height: AppSpacing.x1),
            Text(
              data.noticeKind == _NoticeKind.disabled ||
                      data.noticeKind == _NoticeKind.notConfigured
                  ? l10n.readerTranslateDisabledHint
                  : l10n.readerTranslateNoModelHint,
              style: hintStyle,
            ),
          ],
        ],
      );
    }

    if (data.loading) {
      return Text(l10n.readerDictLoading, style: hintStyle);
    }

    if (entry == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.readerDictMiss, style: bodyStyle),
          const SizedBox(height: AppSpacing.x1),
          Text(l10n.readerDictMissHint, style: hintStyle),
        ],
      );
    }

    final String? formOf = data.lookup?.formOf;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (formOf != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x1),
            child: Text(l10n.readerDictFormOf(formOf), style: hintStyle),
          ),
        for (final String sense in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x1),
            child: Text(sense, style: bodyStyle),
          ),
        if (!data.expanded && entry.senses.length > 1)
          Text(l10n.readerDictMore(entry.senses.length - 1), style: hintStyle),
      ],
    );
  }

  String? _noticeText(AppLocalizations l10n) {
    if (data.notice != null) {
      return data.notice;
    }
    return switch (data.noticeKind) {
      _NoticeKind.disabled => l10n.readerTranslateDisabled,
      _NoticeKind.notConfigured => l10n.readerTranslateNotConfigured,
      _NoticeKind.quota => l10n.readerTranslateQuota,
      _NoticeKind.failed => l10n.readerTranslateFailed,
      null => null,
    };
  }

  Widget _footer(DictEntry? entry, List<String> senses) {
    if (data.sentenceOnly) {
      if (!data.cached || data.translation == null) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.x3,
          0,
          AppSpacing.x3,
          AppSpacing.x2,
        ),
        child: Text(
          l10n.readerDictCached,
          style: tokens.typography.caption2.copyWith(
            color: tokens.colors.textTertiary,
          ),
        ),
      );
    }
    if (data.loading) {
      return const SizedBox.shrink();
    }
    final bool canExpand = senses.length > 1;
    final bool canAdd = entry != null && onAddVocab != null;
    if (!canExpand && !canAdd) {
      return const SizedBox.shrink();
    }
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: tokens.colors.line, width: AppStroke.regular),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.x2,
        vertical: AppSpacing.x1,
      ),
      child: Row(
        children: <Widget>[
          if (canExpand)
            TextButton(
              onPressed: onToggle,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
                minimumSize: const Size(0, 32),
              ),
              child: Text(
                data.expanded ? l10n.readerDictCollapse : l10n.readerDictExpand,
              ),
            ),
          const Spacer(),
          if (data.cached)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.x1),
              child: Text(
                l10n.readerDictCached,
                style: tokens.typography.caption2.copyWith(
                  color: tokens.colors.textTertiary,
                ),
              ),
            ),
          if (canAdd)
            TextButton(
              onPressed: onAddVocab,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
                minimumSize: const Size(0, 32),
              ),
              child: Text(l10n.readerAddVocab),
            ),
        ],
      ),
    );
  }
}
