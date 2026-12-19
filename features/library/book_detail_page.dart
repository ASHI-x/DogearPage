import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/library/bookmark_repository.dart';
import 'package:dogearpage/core/library/shelf_category_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/library/book_editor_page.dart';
import 'package:dogearpage/features/library/book_settings_page.dart';
import 'package:dogearpage/features/library/import/chapter_edit_page.dart';
import 'package:dogearpage/features/library/import/ocr_import_page.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/features/search/book_search_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 目录弹层里的一次操作。
enum _ChapterAction { read, edit, add }

/// 目录弹层的结果：点中的章节（新增时为 null）与这次点击的意图。
///
/// 用一个返回值承载多种意图会让「点了编辑」被当成「选了这章」，
/// 所以把意图拆成独立字段，由调用方分派。
typedef _ChapterSheetResult = ({Chapter? chapter, _ChapterAction action});

/// 分类选择器里「未分类」的占位值：区分"选中了未分类"与"直接关掉弹层"。
const String _uncategorizedCategoryValue = '__book_detail_uncategorized__';

/// 书籍详情：进来先看清"这是什么书、读到哪了"，再决定继续读还是从头读。
///
/// 书架上点一本书进这里，不直接跳正文——目录、书籍信息、删除都要有个落点。
class BookDetailPage extends StatefulWidget {
  const BookDetailPage({super.key, required this.bookId, this.repository});

  final String bookId;

  /// 测试可注入；正常走 `AppScope`。
  final BookRepository? repository;

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

class _BookDetailPageState extends State<BookDetailPage> {
  BookRepository? _repository;
  BookmarkRepository? _bookmarks;
  ShelfCategoryRepository? _shelf;
  List<ShelfCategory> _categories = const <ShelfCategory>[];
  Book? _book;
  List<Chapter> _chapters = const <Chapter>[];
  List<Bookmark> _marks = const <Bookmark>[];
  ReadingPosition? _position;
  bool _started = false;
  bool _loading = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = widget.repository ?? AppScope.of(context).books;
    _bookmarks = AppScope.of(context).bookmarks;
    _shelf = AppScope.of(context).shelf;
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final BookRepository? repository = _repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).readerLoadFailed;
      });
      return;
    }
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
      final ReadingPosition? position = await repository.lastPosition(book.id);
      final List<Bookmark> marks =
          await _bookmarks?.listOf(book.id) ?? const <Bookmark>[];
      // 分类名要从分类仓库取；没有分类仓库时按未分类处理。
      final List<ShelfCategory> categories =
          await _shelf?.listCategories() ?? const <ShelfCategory>[];
      if (!mounted) {
        return;
      }
      setState(() {
        _book = book;
        _chapters = chapters;
        _marks = marks;
        _position = position;
        _categories = categories;
        _loading = false;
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

  void _openReader({String? chapterId, int? offset}) {
    final Book? book = _book;
    if (book == null) {
      return;
    }
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ReaderPage(
              bookId: book.id,
              initialChapterId: chapterId,
              initialOffset: offset,
            ),
          ),
        )
        .then((_) => _load());
  }

  /// 继续读：有位置就跳回去，没位置从头开始。
  ///
  /// 位置指向的章节可能已被删除（旧版本删章不清位置，或另一窗口删过）；
  /// 这时提示并回落到第 1 章，不能拿着旧章节 ID 和旧偏移静默读第 1 章。
  void _continueReading() {
    final ReadingPosition? position = _position;
    if (position == null) {
      _openReader();
      return;
    }
    final Chapter? chapter = _chapterById(position.chapterId);
    if (chapter == null) {
      showMessage(context, AppLocalizations.of(context).chapterDeleteBody);
      if (_chapters.isEmpty) {
        _openReader();
      } else {
        _openReader(chapterId: _chapters.first.id, offset: 0);
      }
      return;
    }
    _openReader(chapterId: chapter.id, offset: position.charOffset);
  }

  Future<void> _showChapters() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _ChapterSheetResult? picked =
        await showModalBottomSheet<_ChapterSheetResult>(
          context: context,
          showDragHandle: true,
          backgroundColor: context.tokens.colors.bgElev,
          builder: (BuildContext sheetContext) {
            final AppTokens tokens = sheetContext.tokens;
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.x4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l10n.readerChapters,
                            style: tokens.typography.subtitle.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${_chapters.length}',
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    leading: const Icon(
                      LucideIcons.plus,
                      size: AppSizes.iconVisual,
                    ),
                    title: Text('新增章节', style: tokens.typography.body),
                    onTap: () =>
                        Navigator.of(sheetContext)
                            .pop((chapter: null, action: _ChapterAction.add)),
                  ),
                  if (_chapters.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.x4,
                        0,
                        AppSpacing.x4,
                        AppSpacing.x4,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '还没有章节。',
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textTertiary,
                          ),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _chapters.length,
                        separatorBuilder: (_, _) => Divider(
                          height: AppStroke.regular,
                          thickness: AppStroke.regular,
                          color: tokens.colors.line,
                        ),
                        itemBuilder: (BuildContext context, int index) {
                          final Chapter chapter = _chapters[index];
                          return ListTile(
                            title: Text(
                              chapter.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typography.body,
                            ),
                            trailing: IconButton(
                              tooltip: l10n.chapterEditTitle,
                              icon: const Icon(
                                LucideIcons.pencil,
                                size: AppSizes.iconVisual,
                              ),
                              onPressed: () => Navigator.of(sheetContext).pop((
                                chapter: chapter,
                                action: _ChapterAction.edit,
                              )),
                            ),
                            onTap: () => Navigator.of(sheetContext).pop((
                              chapter: chapter,
                              action: _ChapterAction.read,
                            )),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
    if (picked == null || !mounted) {
      return;
    }
    switch (picked.action) {
      case _ChapterAction.add:
        await _addChapter();
        break;
      case _ChapterAction.edit:
        final Chapter? chapter = picked.chapter;
        if (chapter != null) {
          await _editChapter(chapter);
        }
        break;
      case _ChapterAction.read:
        final Chapter? toRead = picked.chapter;
        if (toRead != null) {
          _openReader(chapterId: toRead.id, offset: 0);
        }
        break;
    }
  }

  /// 目录弹层直接新增一章：写库后重新查询，不动书名 / 作者输入。
  Future<void> _addChapter() async {
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ChapterEditResult? result = await showChapterEditDialog(
      context,
      isNew: true,
    );
    if (result == null || !mounted) {
      return;
    }
    if (result.title.isEmpty && result.content.trim().isEmpty) {
      showMessage(context, l10n.textDraftEmpty);
      return;
    }
    try {
      await repository.addChapter(
        book.id,
        title: result.title,
        content: result.content,
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.chapterEditFailed);
      }
      return;
    }
    if (!mounted) {
      return;
    }
    await _load();
  }

  /// 打开编辑页：书名 / 作者与章节 CRUD 都在那里。返回后重查详情。
  Future<void> _openEditor() async {
    final Book? book = _book;
    if (book == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            BookEditorPage(bookId: book.id, repository: _repository),
      ),
    );
    if (mounted) {
      await _load();
    }
  }

  /// 追加图片 OCR：识别、校对后按章节追加到本书，不新建书；回来刷新目录与字数。
  Future<void> _openOcrAppend() async {
    final Book? book = _book;
    if (book == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int? added = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => OcrImportPage(
          appendToBookId: book.id,
          appendToBookTitle: book.title,
        ),
      ),
    );
    if (!mounted || added == null) {
      return;
    }
    await _load();
    if (mounted) {
      showMessage(context, l10n.ocrAppendDone(added));
    }
  }

  /// 编辑章节目录信息：返回后只在真的改过时重查，避免无谓的整页刷新。
  Future<void> _editChapter(Chapter chapter) async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            ChapterEditPage(repository: repository, chapter: chapter),
      ),
    );
    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _showInfo() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Book? book = _book;
    if (book == null) {
      return;
    }
    final String imported =
        '${book.createdAt.toLocal().year}-'
        '${book.createdAt.toLocal().month.toString().padLeft(2, '0')}-'
        '${book.createdAt.toLocal().day.toString().padLeft(2, '0')}';
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final AppTokens tokens = dialogContext.tokens;
        Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.x2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 88,
                child: Text(
                  label,
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
              ),
              Expanded(child: Text(value, style: tokens.typography.body)),
            ],
          ),
        );
        return AlertDialog(
          title: Text(l10n.bookDetailInfo),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              row(l10n.bookDetailAuthor, book.author ?? '—'),
              row(l10n.bookDetailFormat, book.format.toUpperCase()),
              row(l10n.importChapterCount, '${book.chapterCount}'),
              row(l10n.importWordCount, '${book.wordCount}'),
              row(l10n.bookDetailImported, imported),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.commonConfirm),
            ),
          ],
        );
      },
    );
  }

  /// 当前分类名；分类被删除或未归类时回落到「未分类」。
  String _categoryLabel(Book book, AppLocalizations l10n) {
    final String? categoryId = book.categoryId;
    if (categoryId == null) {
      return l10n.shelfUncategorized;
    }
    for (final ShelfCategory category in _categories) {
      if (category.id == categoryId) {
        return category.name;
      }
    }
    return l10n.shelfUncategorized;
  }

  /// 给本书选分类：第一项未分类，其后是书架分类，当前项打勾。
  Future<void> _pickCategory() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Book? book = _book;
    final BookRepository? repository = _repository;
    if (book == null || repository == null) {
      return;
    }
    final String? current = book.categoryId;
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        final AppTokens tokens = sheetContext.tokens;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.bookCategory,
                    style: tokens.typography.subtitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(LucideIcons.folderOpen),
                      title: Text(
                        l10n.shelfUncategorized,
                        style: tokens.typography.body,
                      ),
                      trailing: current == null
                          ? Icon(
                              LucideIcons.check,
                              size: AppSizes.iconVisual,
                              color: tokens.colors.accent,
                            )
                          : null,
                      onTap: () =>
                          Navigator.of(sheetContext)
                              .pop(_uncategorizedCategoryValue),
                    ),
                    for (final ShelfCategory category in _categories)
                      ListTile(
                        leading: Icon(
                          LucideIcons.folder,
                          color: current == category.id
                              ? tokens.colors.accent
                              : tokens.colors.textSecondary,
                        ),
                        title: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.body,
                        ),
                        trailing: current == category.id
                            ? Icon(
                                LucideIcons.check,
                                size: AppSizes.iconVisual,
                                color: tokens.colors.accent,
                              )
                            : null,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(category.id),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
            ],
          ),
        );
      },
    );
    if (!mounted || picked == null) {
      return;
    }
    final String? target = picked == _uncategorizedCategoryValue
        ? null
        : picked;
    if (target == current) {
      return;
    }
    try {
      await repository.setCategory(book.id, target);
    } catch (_) {
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.shelfCategoryFailed);
      return;
    }
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.shelfCategorySaved);
    await _load();
  }

  Future<void> _confirmDelete() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.libraryDeleteConfirmTitle),
        content: Text(l10n.libraryDeleteConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 删除书是危险动作：填充按钮 + danger 底。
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
    final BookRepository? repository = _repository;
    final Book? book = _book;
    if (repository == null || book == null) {
      return;
    }
    await repository.softDelete(book.id);
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Book? book = _book;

    return Scaffold(
      backgroundColor: tokens.colors.bg,
      appBar: AppBar(
        backgroundColor: tokens.colors.bg,
        title: Text(
          book?.title ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('bookDetailEdit'),
            tooltip: l10n.bookEditTitle,
            iconSize: AppSizes.iconVisual,
            onPressed: book == null ? null : _openEditor,
            icon: Icon(LucideIcons.pencil, color: tokens.colors.textSecondary),
          ),
        ],
      ),
      body: _error != null
          ? AppErrorState(reason: _error!, onRetry: _load)
          : _loading || book == null
          ? const Center(child: AppLoading.inline())
          : _buildBody(tokens, l10n, book),
    );
  }

  Widget _buildBody(AppTokens tokens, AppLocalizations l10n, Book book) {
    // progressPercent 存的是 0~1 的比例，不是百分数。
    final double fraction = book.progressPercent.clamp(0.0, 1.0);
    final int readPercent = (fraction * 100).round();
    final bool hasPosition = _position != null;
    final Chapter? currentChapter = _currentChapter();

    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        vertical: AppSpacing.x6,
      ),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _Cover(book: book, tokens: tokens),
            const SizedBox(width: AppSpacing.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(book.title, style: tokens.typography.title),
                  if (book.author?.isNotEmpty == true) ...<Widget>[
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      book.author!,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.x2),
                  Text(
                    '${book.chapterCount} ${l10n.importChapterCount} · '
                    '${book.wordCount} ${l10n.importWordCount}',
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.x6),
        Container(
          padding: const EdgeInsets.all(AppSpacing.x4),
          decoration: BoxDecoration(
            color: tokens.colors.bgSunken,
            borderRadius: AppRadius.borderLarge,
            border: Border.all(
              color: tokens.colors.line,
              width: AppStroke.regular,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    l10n.libraryBookProgress,
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$readPercent%',
                    style: tokens.typography.body.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x2),
              ClipRRect(
                borderRadius: AppRadius.borderSmall,
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: AppStroke.progressBar,
                  backgroundColor: tokens.colors.line,
                  color: tokens.colors.accent,
                ),
              ),
              if (hasPosition && currentChapter != null) ...<Widget>[
                const SizedBox(height: AppSpacing.x3),
                Text(
                  '${l10n.bookDetailLastRead}：'
                  '${currentChapter.title ?? l10n.readerChapterProgress}',
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        SizedBox(
          height: AppSizes.buttonLarge,
          child: FilledButton(
            onPressed: _continueReading,
            child: Text(
              hasPosition ? l10n.bookDetailContinue : l10n.bookDetailStart,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        SizedBox(
          height: AppSizes.buttonLarge,
          child: OutlinedButton(
            onPressed: _showChapters,
            child: Text(l10n.readerChapters),
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        _buildBookmarks(tokens, l10n),
        const SizedBox(height: AppSpacing.x6),
        _ActionRow(
          icon: LucideIcons.search,
          label: l10n.searchTitle,
          onTap: () {
            final Book? target = _book;
            if (target == null) {
              return;
            }
            Navigator.of(context)
                .push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => BookSearchPage(
                      bookId: target.id,
                      recommendedTitle: target.title,
                    ),
                  ),
                )
                // 搜索页里可能跳到阅读器改了进度 / 标注，回到详情要重查。
                .then((_) => _load());
          },
        ),
        Divider(
          height: AppStroke.regular,
          thickness: AppStroke.regular,
          color: tokens.colors.line,
        ),
        _ActionRow(
          icon: LucideIcons.folder,
          label: l10n.bookCategory,
          value: _categoryLabel(book, l10n),
          onTap: _pickCategory,
        ),
        Divider(
          height: AppStroke.regular,
          thickness: AppStroke.regular,
          color: tokens.colors.line,
        ),
        _ActionRow(
          icon: LucideIcons.slidersHorizontal,
          label: l10n.bookSettingsTitle,
          onTap: () {
            final Book? target = _book;
            if (target == null) {
              return;
            }
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => BookSettingsPage(bookId: target.id),
              ),
            );
          },
        ),
        Divider(
          height: AppStroke.regular,
          thickness: AppStroke.regular,
          color: tokens.colors.line,
        ),
        _ActionRow(
          icon: LucideIcons.info,
          label: l10n.bookDetailInfo,
          onTap: _showInfo,
        ),
        Divider(
          height: AppStroke.regular,
          thickness: AppStroke.regular,
          color: tokens.colors.line,
        ),
        _ActionRow(
          icon: LucideIcons.scanLine,
          label: l10n.ocrAppend,
          onTap: _openOcrAppend,
        ),
        Divider(
          height: AppStroke.regular,
          thickness: AppStroke.regular,
          color: tokens.colors.line,
        ),
        _ActionRow(
          icon: LucideIcons.trash2,
          label: l10n.libraryDeleteConfirmTitle,
          danger: true,
          onTap: _confirmDelete,
        ),
      ],
    );
  }

  Widget _buildBookmarks(AppTokens tokens, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              l10n.bookDetailBookmarks,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const Spacer(),
            Text(
              '${_marks.length}',
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.x2),
        if (_marks.isEmpty)
          Text(
            l10n.bookDetailBookmarksEmpty,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textTertiary,
              height: 1.5,
            ),
          )
        else
          for (final Bookmark mark in _marks)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.x2),
              child: InkWell(
                onTap: () => _openReader(
                  chapterId: mark.chapterId,
                  offset: mark.charOffset,
                ),
                // 长按改备注；点击仍然是跳到原文。
                onLongPress: () => _editBookmarkNote(mark),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.x3),
                  decoration: BoxDecoration(
                    color: tokens.colors.bgSunken,
                    borderRadius: AppRadius.borderLarge,
                    border: Border.all(
                      color: tokens.colors.line,
                      width: AppStroke.regular,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              mark.preview,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typography.body,
                            ),
                            if (mark.note != null &&
                                mark.note!.isNotEmpty) ...<Widget>[
                              const SizedBox(height: AppSpacing.x1),
                              Text(
                                mark.note!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typography.caption.copyWith(
                                  color: tokens.colors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.x1),
                            Text(
                              _chapterTitleOf(mark.chapterId),
                              style: tokens.typography.caption2.copyWith(
                                color: tokens.colors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _deleteBookmark(mark),
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        tooltip: l10n.bookDetailBookmarkDelete,
                        icon: Icon(
                          LucideIcons.trash2,
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  String _chapterTitleOf(String chapterId) {
    for (final Chapter chapter in _chapters) {
      if (chapter.id == chapterId) {
        return chapter.displayTitle;
      }
    }
    return '';
  }

  Future<void> _editBookmarkNote(Bookmark mark) async {
    final BookmarkRepository? repository = _bookmarks;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: mark.note ?? '',
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.bookmarkNoteTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(hintText: l10n.bookmarkNoteHint),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(l10n.readerSaveNote),
          ),
        ],
      ),
    );
    // 退场动画期间输入框还在监听，立即 dispose 会抛 used-after-disposed。
    if (result == null || !mounted) {
      return;
    }
    await repository.updateNote(mark.id, result);
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.bookmarkNoteSaved);
    await _load();
  }

  Future<void> _deleteBookmark(Bookmark mark) async {
    final BookmarkRepository? repository = _bookmarks;
    if (repository == null) {
      return;
    }
    await repository.remove(mark.id);
    if (!mounted) {
      return;
    }
    showMessage(
      context,
      AppLocalizations.of(context).bookDetailBookmarkDeleted,
    );
    await _load();
  }

  Chapter? _chapterById(String chapterId) {
    for (final Chapter chapter in _chapters) {
      if (chapter.id == chapterId) {
        return chapter;
      }
    }
    return null;
  }

  Chapter? _currentChapter() {
    final ReadingPosition? position = _position;
    if (position == null) {
      return null;
    }
    return _chapterById(position.chapterId);
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.book, required this.tokens});

  final Book book;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 84,
      height: 112,
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderLarge,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      alignment: Alignment.center,
      child: Text(
        book.title.isEmpty ? '?' : book.title.characters.first.toUpperCase(),
        style: tokens.typography.headline.copyWith(
          color: tokens.colors.textTertiary,
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.value,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  /// 行尾的当前值（如分类名），显示在箭头左侧。
  final String? value;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color color = danger ? tokens.colors.danger : tokens.colors.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.x4),
        child: Row(
          children: <Widget>[
            Icon(icon, size: AppSizes.iconVisual, color: color),
            const SizedBox(width: AppSpacing.x3),
            Text(label, style: tokens.typography.body.copyWith(color: color)),
            const Spacer(),
            if (value != null) ...<Widget>[
              Text(
                value!,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textTertiary,
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
            ],
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: tokens.colors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
