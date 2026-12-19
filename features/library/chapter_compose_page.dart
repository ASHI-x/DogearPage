import 'dart:async';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 章节时间在界面上的统一格式：本地时区，精确到分钟。
///
/// 编辑页与创作台共用，避免一处带秒、一处不带秒，看起来像两个时间。
String chapterTimestamp(DateTime time) {
  final DateTime local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// 创作台：一屏只写一章。
///
/// 与「编辑本章」对话框的区别：正文占满整页、键盘不挡字、随时看字数与
/// 时间，还能保存后直接跳到上一章 / 下一章 / 阅读本章。
///
/// 输入停顿 1.5 秒后自动落库（静默，不弹提示，保存按钮旁短暂出现一个对勾）；
/// 切章、阅读、返回仍先保存，应用切到后台（inactive / paused）时也会立即保存。
/// 自动保存失败时保留未保存状态并只提示一次，用户继续输入会再次尝试。
class ChapterComposePage extends StatefulWidget {
  const ChapterComposePage({
    super.key,
    required this.bookId,
    required this.chapterId,
    this.repository,
  });

  final String bookId;
  final String chapterId;

  /// 测试可注入；正常走 `AppScope`。
  final BookRepository? repository;

  @override
  State<ChapterComposePage> createState() => _ChapterComposePageState();
}

/// 返回时的选择：保存后离开，或直接丢弃改动离开。
enum _UnsavedChoice { save, discard }

/// 创作台「⋯」菜单里的低频动作。
enum _ComposeMenuAction { read, switchChapter, undo }

/// AppBar 保存成功对勾的视觉尺寸；AppSizes 暂无 iconSmall，先在本文件具名。
const double _savedTickSize = 16;

class _ChapterComposePageState extends State<ChapterComposePage>
    with WidgetsBindingObserver {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final ScrollController _contentScroll = ScrollController();

  /// 正文的撤销栈：撤销入口收在「⋯」菜单里，仍用输入框自带的编辑历史。
  ///
  /// 切章时整体换一个新控制器，避免撤销跨章回写上一章的正文。
  UndoHistoryController _undoController = UndoHistoryController();

  /// 输入停顿多久后自动落库。
  static const Duration autoSaveDelay = Duration(milliseconds: 1500);

  /// 保存成功后对勾停留多久。
  static const Duration savedTickDuration = Duration(seconds: 2);

  BookRepository? _repository;
  List<Chapter> _chapters = const <Chapter>[];
  List<int> _chapterWords = const <int>[];
  Chapter? _chapter;
  int _chapterIndex = 0;
  bool _started = false;
  bool _loading = true;
  bool _saving = false;
  bool _handlingBack = false;
  String? _error;

  /// 保存令牌：切章 / 切换后旧保存的结果晚到，用它判断并丢弃。
  int _saveToken = 0;

  /// 最近一次落库（或载入）的标题 / 正文，用来判断是否有未保存改动。
  String _baseTitle = '';
  String _baseContent = '';

  /// 防抖计时器：每次输入重置，只有停顿满 [autoSaveDelay] 才真正落库。
  Timer? _autoSaveTimer;

  /// 保存成功后短暂显示的对勾。
  Timer? _savedTickTimer;
  bool _showSavedTick = false;

  /// 程序化替换输入框内容（载入 / 切章）时不再触发自动保存。
  bool _suppressAutoSave = false;

  /// 本轮未保存状态已经提示过失败，避免每次重试都弹一遍。
  bool _autoSaveFailureReported = false;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onEdited);
    _contentController.addListener(_onEdited);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = widget.repository ?? AppScope.of(context).books;
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // 系统随时可能杀掉进程，切后台不再等防抖，立刻落库。
      unawaited(_flushPendingSave());
      return;
    }
    if (state == AppLifecycleState.resumed && _isDirty) {
      // 后台保存失败过就趁回到前台再试一次。
      _scheduleAutoSave();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSaveTimer?.cancel();
    _savedTickTimer?.cancel();
    _titleController.dispose();
    _contentController.dispose();
    _contentScroll.dispose();
    _undoController.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _chapter != null &&
      (_titleController.text != _baseTitle ||
          _contentController.text != _baseContent);

  /// 实时字数与目录、入库共用 `countChars` 口径（去掉空白）。
  int get _liveWordCount =>
      _repository?.countChars(_contentController.text) ?? 0;

  /// 输入时重建信息行（字数）与返回拦截状态，正文由输入框自己维护；同时重置
  /// 自动保存的防抖计时。
  void _onEdited() {
    if (!mounted) {
      return;
    }
    if (!_suppressAutoSave) {
      _scheduleAutoSave();
    }
    setState(() {});
  }

  /// 重置防抖计时器；没有未保存改动时只是取消计时。
  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    if (!_isDirty) {
      return;
    }
    _autoSaveTimer = Timer(autoSaveDelay, () {
      _autoSaveTimer = null;
      unawaited(_autoSave());
    });
  }

  /// 防抖到点后的自动保存：静默落库、闪一下对勾；失败只提示一次。
  Future<void> _autoSave() async {
    if (!mounted || _saving || !_isDirty) {
      return;
    }
    final bool ok = await _saveCurrent(
      notify: false,
      reportFailure: !_autoSaveFailureReported,
    );
    if (!mounted) {
      return;
    }
    _autoSaveFailureReported = !ok;
  }

  /// 切后台 / 返回前把待保存内容立即写掉，不再等防抖。
  Future<void> _flushPendingSave() async {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    if (!_isDirty || _saving) {
      return;
    }
    await _saveCurrent(notify: false, reportFailure: false);
  }

  /// 保存成功后闪一下对勾，两秒后自动消失。
  void _markSaved() {
    _savedTickTimer?.cancel();
    _savedTickTimer = Timer(savedTickDuration, () {
      if (!mounted) {
        return;
      }
      setState(() => _showSavedTick = false);
    });
  }

  Future<void> _load() async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).readerLoadFailed;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final Book? book = await repository.findBook(widget.bookId);
      if (book == null) {
        if (!mounted) {
          return;
        }
        setState(() {
          _loading = false;
          _error = AppLocalizations.of(context).readerBookMissing;
        });
        return;
      }
      final List<Chapter> chapters = await repository.chaptersOf(book.id);
      if (chapters.isEmpty) {
        if (!mounted) {
          return;
        }
        setState(() {
          _loading = false;
          _error = AppLocalizations.of(context).readerLoadFailed;
        });
        return;
      }
      final int index = chapters.indexWhere(
        (Chapter item) => item.id == widget.chapterId,
      );
      if (index < 0) {
        // 章节可能已被删除：显示错误并停下，不能静默拿第 0 章顶替，
        // 否则用户会把别的章节内容写进错误的 target。
        if (!mounted) {
          return;
        }
        setState(() {
          _loading = false;
          _error = AppLocalizations.of(context).readerLoadFailed;
        });
        return;
      }
      final Chapter chapter = chapters[index];
      final String text = await repository.readChapterText(chapter);
      if (!mounted) {
        return;
      }
      _saveToken++;
      _suppressAutoSave = true;
      _titleController.text = chapter.title ?? '';
      _contentController.text = text;
      _suppressAutoSave = false;
      _resetUndoHistory();
      setState(() {
        _chapters = chapters;
        _chapterWords = repository.chapterWordCounts(
          chapters,
          bookWordCount: book.wordCount,
        );
        _chapter = chapter;
        _chapterIndex = index;
        _baseTitle = _titleController.text;
        _baseContent = text;
        _loading = false;
        _error = null;
        _autoSaveFailureReported = false;
      });
      _resetViewport();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).readerLoadFailed;
      });
    }
  }

  /// 把当前章节的标题与正文写库，返回是否成功。
  ///
  /// [force] 为 false 时没改动就直接返回成功，切章不会无谓刷新 `updated_at`；
  /// [notify] 控制是否弹「已保存」，切章与阅读前静默保存；[reportFailure] 为
  /// false 时失败不弹提示（自动保存只提示一次、切后台不打扰）。
  Future<bool> _saveCurrent({
    bool force = false,
    bool notify = true,
    bool reportFailure = true,
  }) async {
    final BookRepository? repository = _repository;
    final Chapter? chapter = _chapter;
    if (repository == null || chapter == null || _saving) {
      return false;
    }
    // 手动 / 切章 / 切后台保存时，挂着的防抖计时没有意义了。
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    if (!force && !_isDirty) {
      return true;
    }
    // 落库是异步的：先固定这一份快照，保存期间新输入的字不会被误判为已保存。
    final String title = _titleController.text;
    final String content = _contentController.text;
    final String chapterId = chapter.id;
    final int token = ++_saveToken;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await repository.updateChapter(chapter, title: title, content: content);
      final List<Chapter> chapters = await repository.chaptersOf(
        chapter.bookId,
      );
      final Book? book = await repository.findBook(chapter.bookId);
      if (!mounted) {
        return true;
      }
      // 保存窗口内已经切章 / 又发起了新保存：这份结果属于旧快照，整块丢弃，
      // 否则会把 _chapter 拉回旧章、把基线填成新章的正文。
      if (token != _saveToken || _chapter?.id != chapterId) {
        if (mounted && _saving) {
          setState(() => _saving = false);
        }
        return true;
      }
      final int index = chapters.indexWhere(
        (Chapter item) => item.id == chapterId,
      );
      setState(() {
        _chapters = chapters;
        if (book != null) {
          _chapterWords = repository.chapterWordCounts(
            chapters,
            bookWordCount: book.wordCount,
          );
        }
        if (index >= 0) {
          _chapter = chapters[index];
          _chapterIndex = index;
        }
        // 基线用保存前的快照回填，而不是完成时的 controller：保存期间新增的
        // 文字仍应算未保存。
        _baseTitle = title;
        _baseContent = content;
        _saving = false;
        _showSavedTick = true;
      });
      _markSaved();
      _autoSaveFailureReported = false;
      if (_isDirty) {
        // 保存期间又写了内容：接着排下一次自动保存，不丢字。
        _scheduleAutoSave();
      }
      if (notify) {
        showMessage(context, l10n.chapterSaved);
      }
      return true;
    } catch (_) {
      if (!mounted) {
        return false;
      }
      if (token != _saveToken) {
        if (mounted && _saving) {
          setState(() => _saving = false);
        }
        return false;
      }
      setState(() => _saving = false);
      if (reportFailure) {
        showMessage(context, l10n.chapterEditFailed);
      }
      return false;
    }
  }

  /// 换到另一章：替换标题与正文、滚动回顶部，且不主动弹键盘。
  Future<void> _openChapter(Chapter chapter) async {
    final BookRepository? repository = _repository;
    if (repository == null || _saving) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    String text;
    try {
      text = await repository.readChapterText(chapter);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.chapterEditFailed);
      }
      return;
    }
    if (!mounted || _saving) {
      return;
    }
    final int index = _chapters.indexWhere(
      (Chapter item) => item.id == chapter.id,
    );
    _saveToken++;
    _suppressAutoSave = true;
    _titleController.text = chapter.title ?? '';
    _contentController.text = text;
    _suppressAutoSave = false;
    _resetUndoHistory();
    setState(() {
      _chapter = chapter;
      if (index >= 0) {
        _chapterIndex = index;
      }
      _baseTitle = _titleController.text;
      _baseContent = text;
      _showSavedTick = false;
      _autoSaveFailureReported = false;
    });
    _resetViewport();
  }

  /// 换章 / 重新载入后清空撤销历史：换控制器即可，旧控制器等这一帧的
  /// TextField 重新挂载后再释放。
  void _resetUndoHistory() {
    final UndoHistoryController previous = _undoController;
    _undoController = UndoHistoryController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previous.dispose();
    });
  }

  void _resetViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (_contentScroll.hasClients) {
        _contentScroll.jumpTo(0);
      }
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  /// 上一章 / 下一章：先保存当前内容，再换章。
  Future<void> _goRelative(int delta) async {
    if (_saving) {
      return;
    }
    final int target = _chapterIndex + delta;
    if (target < 0 || target >= _chapters.length) {
      return;
    }
    if (!await _saveCurrent(notify: false) || !mounted) {
      return;
    }
    if (_saving) {
      return;
    }
    final int index = _chapterIndex + delta;
    if (index < 0 || index >= _chapters.length) {
      return;
    }
    await _openChapter(_chapters[index]);
  }

  void _openReader() {
    final Chapter? chapter = _chapter;
    if (chapter == null || _saving) {
      return;
    }
    unawaited(_saveAndRead(chapter));
  }

  Future<void> _saveAndRead(Chapter chapter) async {
    if (_saving) {
      return;
    }
    if (!await _saveCurrent(notify: false) || !mounted) {
      return;
    }
    if (_saving) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderPage(
          bookId: chapter.bookId,
          initialChapterId: chapter.id,
          initialOffset: 0,
        ),
      ),
    );
  }

  Future<void> _showSwitchSheet() async {
    if (_saving) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (_chapters.isEmpty) {
      return;
    }
    if (!await _saveCurrent(notify: false) || !mounted) {
      return;
    }
    if (_saving) {
      return;
    }
    final List<Chapter> chapters = _chapters;
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        final AppTokens tokens = sheetContext.tokens;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x4,
                  AppSpacing.x2,
                  AppSpacing.x4,
                  AppSpacing.x2,
                ),
                child: Text(
                  l10n.composeSwitch,
                  style: tokens.typography.subtitle.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (int i = 0; i < chapters.length; i++)
                _buildSwitchRow(tokens, l10n, chapters[i], i),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted || picked == _chapter?.id) {
      return;
    }
    final int index = chapters.indexWhere(
      (Chapter chapter) => chapter.id == picked,
    );
    if (index < 0) {
      return;
    }
    await _openChapter(chapters[index]);
  }

  Widget _buildSwitchRow(
    AppTokens tokens,
    AppLocalizations l10n,
    Chapter chapter,
    int position,
  ) {
    final int words = position < _chapterWords.length
        ? _chapterWords[position]
        : 0;
    final bool current = chapter.id == _chapter?.id;
    return InkWell(
      key: Key('composeSwitchItem-${chapter.id}'),
      onTap: () => Navigator.of(context).pop(chapter.id),
      child: SizedBox(
        height: AppSizes.listItemTwoLine,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x4,
            vertical: AppSpacing.x2,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      chapter.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.body,
                    ),
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      '${l10n.chapterWords(words)} · '
                      '${l10n.chapterUpdated} '
                      '${chapterTimestamp(chapter.updatedAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (current)
                Icon(
                  LucideIcons.check,
                  size: AppSizes.iconVisual,
                  color: tokens.colors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handlePop(bool didPop, Object? result) async {
    if (didPop || _handlingBack) {
      return;
    }
    _handlingBack = true;
    try {
      final _UnsavedChoice? choice = await _askUnsaved();
      if (choice == null || !mounted) {
        return;
      }
      if (choice == _UnsavedChoice.save) {
        final bool saved = await _saveCurrent(notify: false);
        if (!saved || !mounted) {
          return;
        }
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _handlingBack = false;
    }
  }

  /// 未保存改动的确认框。
  ///
  /// 文案用现有 ARB 没有直接命中，这里按界面语言给两组固定文案（不新增 l10n
  /// 键）：「本章未保存」+ 取消 / 不保存（danger）/ 保存。
  Future<_UnsavedChoice?> _askUnsaved() {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool english = Localizations.localeOf(context).languageCode == 'en';
    final Chapter? chapter = _chapter;
    return showDialog<_UnsavedChoice>(
      context: context,
      builder: (BuildContext dialogContext) {
        final AppTokens tokens = dialogContext.tokens;
        return AlertDialog(
          title: Text(english ? 'Chapter not saved' : '本章未保存'),
          content: Text(
            _titleController.text.trim().isEmpty
                ? (chapter?.displayTitle ?? '')
                : _titleController.text.trim(),
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('composeUnsavedCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              key: const Key('composeUnsavedDiscard'),
              style: TextButton.styleFrom(
                foregroundColor: tokens.colors.danger,
              ),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_UnsavedChoice.discard),
              child: Text(english ? "Don't save" : '不保存'),
            ),
            TextButton(
              key: const Key('composeUnsavedSave'),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_UnsavedChoice.save),
              child: Text(l10n.chapterSave),
            ),
          ],
        );
      },
    );
  }

  Widget _appBarAction({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final AppTokens tokens = context.tokens;
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(
        icon,
        size: AppSizes.iconVisual,
        color: onPressed == null
            ? tokens.colors.textTertiary
            : tokens.colors.textSecondary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Chapter? chapter = _chapter;

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: _handlePop,
      child: Scaffold(
        backgroundColor: tokens.colors.bg,
        appBar: AppBar(
          backgroundColor: tokens.colors.bg,
          // 动作较多，标题不再额外留左侧空白；360dp 下仍给「创作台」留出宽度。
          titleSpacing: 0,
          leading: IconButton(
            key: const Key('composeBack'),
            tooltip: l10n.commonBack,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              LucideIcons.arrowLeft,
              size: AppSizes.iconVisual,
              color: tokens.colors.textSecondary,
            ),
          ),
          // 标题不再局部覆盖字号，沿用主题的页面标题（20）。
          title: Text(l10n.composeTitle),
          bottom: chapter == null
              ? null
              : PreferredSize(
                  key: const Key('composeInfoBar'),
                  preferredSize: const Size.fromHeight(36),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.x4,
                      0,
                      AppSpacing.x4,
                      AppSpacing.x1,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${l10n.chapterUpdated} '
                            '${chapterTimestamp(chapter.updatedAt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typography.caption2.copyWith(
                              color: tokens.colors.textTertiary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        Text(
                          l10n.chapterWords(_liveWordCount),
                          style: tokens.typography.caption2.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          actions: chapter == null
              ? null
              : <Widget>[
                  _appBarAction(
                    key: const Key('composePrev'),
                    icon: LucideIcons.chevronLeft,
                    tooltip: l10n.readerPreviousChapter,
                    onPressed: _saving || _chapterIndex <= 0
                        ? null
                        : () => _goRelative(-1),
                  ),
                  _appBarAction(
                    key: const Key('composeNext'),
                    icon: LucideIcons.chevronRight,
                    tooltip: l10n.readerNextChapter,
                    onPressed: _saving || _chapterIndex >= _chapters.length - 1
                        ? null
                        : () => _goRelative(1),
                  ),
                  PopupMenuButton<_ComposeMenuAction>(
                    key: const Key('composeMenu'),
                    enabled: !_saving,
                    tooltip: l10n.notebookActions,
                    iconSize: AppSizes.iconVisual,
                    icon: Icon(
                      LucideIcons.moreHorizontal,
                      color: tokens.colors.textSecondary,
                    ),
                    onSelected: (_ComposeMenuAction action) {
                      switch (action) {
                        case _ComposeMenuAction.read:
                          _openReader();
                        case _ComposeMenuAction.switchChapter:
                          _showSwitchSheet();
                        case _ComposeMenuAction.undo:
                          _undoController.undo();
                      }
                    },
                    itemBuilder: (BuildContext menuContext) =>
                        <PopupMenuEntry<_ComposeMenuAction>>[
                          PopupMenuItem<_ComposeMenuAction>(
                            key: const Key('composeRead'),
                            value: _ComposeMenuAction.read,
                            child: Text(l10n.chapterRead),
                          ),
                          PopupMenuItem<_ComposeMenuAction>(
                            key: const Key('composeSwitch'),
                            value: _ComposeMenuAction.switchChapter,
                            enabled: !_saving && _chapters.isNotEmpty,
                            child: Text(l10n.composeSwitch),
                          ),
                          PopupMenuItem<_ComposeMenuAction>(
                            key: const Key('composeUndo'),
                            value: _ComposeMenuAction.undo,
                            enabled: _undoController.value.canUndo,
                            child: Text(l10n.notebookUndo),
                          ),
                        ],
                  ),
                  if (_saving)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                      ),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          key: const Key('composeSaving'),
                          strokeWidth: 2,
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                    ),
                  // 自动保存成功后的短暂对勾：贴着保存按钮，不弹 SnackBar。
                  if (_showSavedTick && !_saving)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                      ),
                      child: Tooltip(
                        message: l10n.chapterSaved,
                        child: Icon(
                          LucideIcons.check,
                          key: const Key('composeSavedTick'),
                          size: _savedTickSize,
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                    ),
                  TextButton(
                    key: const Key('composeSave'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                      ),
                    ),
                    onPressed: _saving ? null : () => _saveCurrent(force: true),
                    child: Text(l10n.chapterSave),
                  ),
                ],
        ),
        body: SafeArea(
          top: false,
          child: _error != null
              ? Center(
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
                        const SizedBox(height: AppSpacing.x3),
                        TextButton(
                          key: const Key('composeRetry'),
                          onPressed: () => _load(),
                          child: Text(l10n.commonRetry),
                        ),
                      ],
                    ),
                  ),
                )
              : _loading || chapter == null
              ? Center(
                  child: SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(
                      minHeight: AppStroke.progressBar,
                      backgroundColor: tokens.colors.line,
                      color: tokens.colors.accent,
                    ),
                  ),
                )
              : Padding(
                  // 全站页面内容顶部从 16 起，标题输入框不再贴着 AppBar。
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                    AppSpacing.x4,
                    AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                    0,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: ReaderDefaults.maxLineWidthLatin,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          TextField(
                            key: const Key('composeTitleField'),
                            controller: _titleController,
                            style: tokens.typography.title,
                            textAlignVertical: TextAlignVertical.center,
                            decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              hintText: l10n.chapterTitleLabel,
                              hintStyle: tokens.typography.title.copyWith(
                                color: tokens.colors.textTertiary,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.x1),
                          Divider(
                            height: AppStroke.regular,
                            thickness: AppStroke.regular,
                            color: tokens.colors.line,
                          ),
                          Expanded(
                            child: TextField(
                              key: const Key('composeContentField'),
                              controller: _contentController,
                              scrollController: _contentScroll,
                              undoController: _undoController,
                              expands: true,
                              minLines: null,
                              maxLines: null,
                              textAlignVertical: TextAlignVertical.top,
                              keyboardType: TextInputType.multiline,
                              style: tokens.typography.body.copyWith(
                                height: ReaderDefaults.lineHeight,
                                color: tokens.colors.text,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                hintText: l10n.chapterContentLabel,
                                hintStyle: tokens.typography.body.copyWith(
                                  height: ReaderDefaults.lineHeight,
                                  color: tokens.colors.textTertiary,
                                ),
                              ),
                            ),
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
}
