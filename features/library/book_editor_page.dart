import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/library/chapter_compose_page.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 章节编辑对话框的返回值：标题与正文。
@immutable
class ChapterEditResult {
  const ChapterEditResult({required this.title, required this.content});

  final String title;
  final String content;
}

/// 新建 / 编辑一章的对话框。
///
/// 书籍详情页目录弹层的「新增章节」仍用它快速补章；本页的逐章编辑走创作台
/// [ChapterComposePage]，正文占满整页，适合写作而不是改错。
Future<ChapterEditResult?> showChapterEditDialog(
  BuildContext context, {
  bool isNew = false,
  String initialTitle = '',
  String initialContent = '',
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final TextEditingController titleController = TextEditingController(
    text: initialTitle,
  );
  final TextEditingController contentController = TextEditingController(
    text: initialContent,
  );

  return showDialog<ChapterEditResult>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppTokens tokens = dialogContext.tokens;
      return AlertDialog(
        // 内容随键盘和小屏滚动，按钮区固定在底部，两个输入框不会把「确定」顶出屏幕。
        scrollable: true,
        title: Text(isNew ? l10n.chapterAdd : l10n.chapterEditTitle),
        content: SizedBox(
          width: AppSizes.dialogMaxWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                isNew ? l10n.chapterNewHint : l10n.chapterEditHint,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textTertiary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.x3),
              TextField(
                key: const Key('chapterDialogTitle'),
                controller: titleController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.chapterTitleLabel,
                  isDense: true,
                ),
              ),
              const SizedBox(height: AppSpacing.x3),
              TextField(
                key: const Key('chapterDialogContent'),
                controller: contentController,
                minLines: 6,
                maxLines: 12,
                decoration: InputDecoration(
                  labelText: l10n.chapterContentLabel,
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            key: const Key('chapterDialogConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(
              ChapterEditResult(
                title: titleController.text.trim(),
                content: contentController.text,
              ),
            ),
            child: Text(l10n.commonConfirm),
          ),
        ],
      );
    },
  );
}

/// 编辑一本书：改书名 / 作者，管理章节目录，一键进入创作台。
///
/// 目录是写作的入口而不只是改错：每行直接给出字数与最后编辑时间，上下移
/// 调整章序，点标题进创作台。所有改动立即落库，返回详情页由调用方重查，
/// 这里不维护"未保存"状态。
class BookEditorPage extends StatefulWidget {
  const BookEditorPage({
    super.key,
    required this.bookId,
    this.repository,
    this.annotations,
  });

  final String bookId;

  /// 测试可注入；正常走 `AppScope`。
  final BookRepository? repository;
  final AnnotationRepository? annotations;

  @override
  State<BookEditorPage> createState() => _BookEditorPageState();
}

class _BookEditorPageState extends State<BookEditorPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _authorController = TextEditingController();

  BookRepository? _repository;
  AnnotationRepository? _annotations;
  Book? _book;
  List<Chapter> _chapters = const <Chapter>[];
  List<int> _chapterWords = const <int>[];
  bool _started = false;
  bool _loading = true;
  bool _savingMeta = false;
  bool _addingChapter = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 保存按钮只在书名 / 作者真的改过时可点，输入框需要主动重建这一状态。
    _titleController.addListener(_onMetaChanged);
    _authorController.addListener(_onMetaChanged);
  }

  bool get _metaDirty {
    final Book? book = _book;
    if (book == null) {
      return false;
    }
    return _titleController.text.trim() != book.title ||
        _authorController.text.trim() != (book.author ?? '');
  }

  void _onMetaChanged() {
    if (mounted && !_loading) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = widget.repository ?? AppScope.of(context).books;
    _annotations = widget.annotations ?? AppScope.of(context).annotations;
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _load({bool syncFields = true}) async {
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
      if (!mounted) {
        return;
      }
      if (syncFields) {
        _titleController.text = book.title;
        _authorController.text = book.author ?? '';
      }
      setState(() {
        _book = book;
        _chapters = chapters;
        _chapterWords = repository.chapterWordCounts(
          chapters,
          bookWordCount: book.wordCount,
        );
        _loading = false;
        _error = null;
      });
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

  /// 保存书名与作者。自动同名的笔记本跟随新书名，用户改过名的保持不动。
  Future<void> _saveMeta() async {
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null || _savingMeta) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String newTitle = _titleController.text.trim();
    final String newAuthor = _authorController.text;
    if (newTitle.isEmpty) {
      // 空书名会让书架、笔记本名与导出文件名一起失真，先在界面上拦住。
      showMessage(context, l10n.textDraftTitleHint);
      return;
    }
    setState(() => _savingMeta = true);
    try {
      await repository.updateMeta(book.id, title: newTitle, author: newAuthor);
      if (newTitle != book.title) {
        await _annotations?.syncNotebookName(book.id, newTitle);
      }
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.bookEditSaved);
      // 保存后把仓储规整过的书名（去首尾空白）回填输入框，避免界面与库里不一致。
      await _load(syncFields: true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.textDraftFailed);
    } finally {
      if (mounted) {
        setState(() => _savingMeta = false);
      }
    }
  }

  /// 新增章节：直接建一个空章并进创作台，不用先在对话框里填标题正文。
  ///
  /// 标题留空：仓储把空串转成 null，目录回落到「第 N 章」；用户误点「新增」
  /// 又直接返回时，也不会留下一个真的叫「新增章节」的空章。
  Future<void> _addChapter() async {
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null || _addingChapter) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _addingChapter = true);
    try {
      final Chapter chapter = await repository.addChapter(
        book.id,
        title: '',
        content: '',
      );
      if (!mounted) {
        return;
      }
      await _openCompose(chapter.id);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.chapterEditFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _addingChapter = false);
      }
    }
  }

  Future<void> _openCompose(String chapterId) async {
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChapterComposePage(
          bookId: book.id,
          chapterId: chapterId,
          repository: repository,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _load(syncFields: false);
  }

  Future<void> _editChapter(Chapter chapter) async {
    await _openCompose(chapter.id);
  }

  Future<void> _moveChapter(Chapter chapter, int delta) async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    try {
      await repository.moveChapter(chapter, delta);
    } catch (_) {
      if (mounted) {
        showMessage(context, AppLocalizations.of(context).chapterEditFailed);
      }
      return;
    }
    if (!mounted) {
      return;
    }
    await _load(syncFields: false);
  }

  /// 拖拽结束后把新顺序落库：先本地重排即时反馈，再交给仓库事务重写全部 `idx`
  /// 并重算偏移；失败时回滚到拖拽前的顺序并提示。
  ///
  /// `onReorderItem` 给出的 `newIndex` 已经是移除被拖项之后的最终下标，仓库用
  /// 同一口径，直接把参数传下去即可。
  Future<void> _reorderChapters(int oldIndex, int newIndex) async {
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null) {
      return;
    }
    if (oldIndex < 0 || oldIndex >= _chapters.length) {
      return;
    }
    int target = newIndex;
    if (target < 0) {
      target = 0;
    } else if (target > _chapters.length - 1) {
      target = _chapters.length - 1;
    }
    if (target == oldIndex) {
      return;
    }

    final List<Chapter> previous = _chapters;
    final List<int> previousWords = _chapterWords;
    final List<Chapter> reordered = List<Chapter>.of(_chapters);
    final Chapter moved = reordered.removeAt(oldIndex);
    reordered.insert(target, moved);
    final List<int> reorderedWords = List<int>.of(_chapterWords);
    if (target < reorderedWords.length && oldIndex < reorderedWords.length) {
      final int movedWords = reorderedWords.removeAt(oldIndex);
      reorderedWords.insert(target, movedWords);
    }
    setState(() {
      _chapters = reordered;
      _chapterWords = reorderedWords;
    });

    try {
      await repository.reorderChapters(book.id, oldIndex, newIndex);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _chapters = previous;
        _chapterWords = previousWords;
      });
      showMessage(context, AppLocalizations.of(context).chapterEditFailed);
      return;
    }
    if (!mounted) {
      return;
    }
    await _load(syncFields: false);
  }

  Future<void> _openReader() async {
    final Book? book = _book;
    if (book == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => ReaderPage(bookId: book.id)),
    );
    if (mounted) {
      await _load(syncFields: false);
    }
  }

  Future<void> _deleteChapter(Chapter chapter) async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.chapterDeleteTitle),
        content: Text(l10n.chapterDeleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 删章会连带删正文与标注：填充按钮 + danger 底。
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await repository.deleteChapter(chapter);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.chapterEditFailed);
      }
      return;
    }
    if (!mounted) {
      return;
    }
    await _load(syncFields: false);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: tokens.colors.bg,
      appBar: AppBar(
        backgroundColor: tokens.colors.bg,
        title: Text(l10n.bookEditTitle, style: tokens.typography.subtitle),
        actions: <Widget>[
          TextButton(
            key: const Key('bookEditorRead'),
            onPressed: _book == null ? null : _openReader,
            child: Text(l10n.readerTitle),
          ),
          IconButton(
            key: const Key('bookEditorAddChapter'),
            tooltip: l10n.chapterAdd,
            visualDensity: VisualDensity.compact,
            iconSize: AppSizes.iconVisual,
            onPressed: _book == null || _addingChapter ? null : _addChapter,
            icon: Icon(LucideIcons.plus, color: tokens.colors.textSecondary),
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
                        key: const Key('bookEditorRetry'),
                        onPressed: () => _load(),
                        child: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              )
            : _loading || _book == null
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
            : _buildBody(tokens, l10n),
      ),
    );
  }

  Widget _buildBody(AppTokens tokens, AppLocalizations l10n) {
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );
    // 章节列表用 ReorderableListView 承载：书名 / 作者 / 保存按钮放 header，
    // 行尾的握把立刻拖动；上移 / 下移仍留在「⋯」菜单里，键盘与读屏用户可用。
    return ReorderableListView.builder(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        AppSpacing.x4,
        horizontal,
        AppSpacing.sectionLarge,
      ),
      header: _buildHeader(tokens, l10n),
      buildDefaultDragHandles: false,
      itemCount: _chapters.length,
      onReorderItem: _reorderChapters,
      itemBuilder: (BuildContext context, int position) =>
          _buildChapterRow(tokens, l10n, position),
    );
  }

  /// 目录之上固定不动的一块：书名、作者、保存与「章节」组头。
  Widget _buildHeader(AppTokens tokens, AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const Key('bookEditorTitleField'),
          controller: _titleController,
          style: tokens.typography.body,
          decoration: InputDecoration(
            labelText: l10n.bookEditName,
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        TextField(
          key: const Key('bookEditorAuthorField'),
          controller: _authorController,
          style: tokens.typography.body,
          decoration: InputDecoration(
            labelText: l10n.bookEditAuthor,
            isDense: true,
          ),
        ),
        const SizedBox(height: AppSpacing.x4),
        SizedBox(
          height: AppSizes.buttonLarge,
          width: double.infinity,
          child: FilledButton(
            key: const Key('bookEditorSave'),
            onPressed: _savingMeta || !_metaDirty ? null : _saveMeta,
            child: Text(l10n.readerSaveNote),
          ),
        ),
        // 组头统一用 caption + tertiary；这里不再放 20 号标题与分隔线。
        SectionHeader(l10n.readerChapters),
        if (_chapters.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x4),
            child: Text(
              l10n.chapterListEmpty,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
                height: 1.5,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChapterRow(
    AppTokens tokens,
    AppLocalizations l10n,
    int position,
  ) {
    final Chapter chapter = _chapters[position];
    final int words = position < _chapterWords.length
        ? _chapterWords[position]
        : 0;
    final bool isFirst = position == 0;
    final bool isLast = position == _chapters.length - 1;
    // 96 高两行：标题 + 「字数 · 最后编辑」。第二行不再用 FittedBox 缩字，
    // 1.3× 字号或英文界面下时间戳被截断时改用省略号。
    return SizedBox(
      key: Key('chapterRow-${chapter.id}'),
      height: AppSizes.listItemCover,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSpacing.x6,
            child: Text(
              '${position + 1}',
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _editChapter(chapter),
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
          ),
          PopupMenuButton<String>(
            key: Key('chapterMenu-${chapter.id}'),
            tooltip: l10n.notebookActions,
            iconSize: AppSizes.iconVisual,
            onSelected: (String value) => _handleChapterAction(chapter, value),
            itemBuilder: (BuildContext menuContext) => <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                key: Key('chapterEdit-${chapter.id}'),
                value: 'edit',
                child: Text(l10n.notebookEditEntry),
              ),
              PopupMenuItem<String>(
                key: Key('chapterMoveUp-${chapter.id}'),
                value: 'up',
                enabled: !isFirst,
                child: Text(l10n.chapterMoveUp),
              ),
              PopupMenuItem<String>(
                key: Key('chapterMoveDown-${chapter.id}'),
                value: 'down',
                enabled: !isLast,
                child: Text(l10n.chapterMoveDown),
              ),
              PopupMenuItem<String>(
                key: Key('chapterDelete-${chapter.id}'),
                value: 'delete',
                child: Text(
                  l10n.commonDelete,
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ),
            ],
          ),
          Semantics(
            button: true,
            label: '${l10n.chapterMoveUp} / ${l10n.chapterMoveDown}',
            child: ReorderableDragStartListener(
              index: position,
              child: SizedBox(
                width: 44,
                height: AppSizes.listItemCover,
                child: Icon(
                  LucideIcons.gripVertical,
                  size: AppSizes.iconVisual,
                  color: tokens.colors.textTertiary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleChapterAction(Chapter chapter, String action) {
    if (action == 'edit') {
      _editChapter(chapter);
      return;
    }
    if (action == 'delete') {
      _deleteChapter(chapter);
      return;
    }
    _moveChapter(chapter, action == 'up' ? -1 : 1);
  }
}
