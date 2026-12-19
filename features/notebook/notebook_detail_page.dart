import 'dart:async';
import 'dart:io';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/app_services.dart';
import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/notebook_export.dart';
import 'package:dogearpage/core/library/notebook_meta_repository.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/review/cloze.dart';
import 'package:dogearpage/core/utils/file_saver.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/notebook/notebook_entry_sheet.dart';
import 'package:dogearpage/features/notebook/notebook_export_sheet.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// 条目类型筛选。
enum _EntryFilter { all, highlight, note, entryNote }

/// 笔记本条目：按书中位置排序，点击回到原文；右上角进入编辑面板。
class NotebookDetailPage extends StatefulWidget {
  const NotebookDetailPage({
    super.key,
    required this.notebookId,
    required this.title,
    this.embedded = false,
    this.onChanged,
  });

  final String notebookId;
  final String title;

  /// 嵌进桌面端分栏时为 true：不套自己的 Scaffold/AppBar。
  final bool embedded;

  /// 条目增删后通知外层（桌面分栏用它在左侧刷新计数）。
  final VoidCallback? onChanged;

  @override
  State<NotebookDetailPage> createState() => _NotebookDetailPageState();
}

class _NotebookDetailPageState extends State<NotebookDetailPage> {
  AnnotationRepository? _repository;
  NotebookMetaRepository? _meta;
  final TextEditingController _searchController = TextEditingController();
  List<NotebookEntry> _entries = const <NotebookEntry>[];
  Map<String, List<String>> _tags = const <String, List<String>>{};
  List<String> _allTags = const <String>[];

  /// 每条划线范围内命中的独立注释：条目 id → 注释列表。
  ///
  /// 注释属于原文，不随条目删除；这里只负责在条目下方展示并允许编辑。
  Map<String, List<Annotation>> _notes = const <String, List<Annotation>>{};

  /// 过滤结果缓存：只在数据、关键词或筛选变化时算一次，build 只读。
  List<NotebookEntry> _visibleEntries = const <NotebookEntry>[];
  String _query = '';
  String? _tagFilter;
  _EntryFilter _filter = _EntryFilter.all;
  bool _started = false;

  /// 多选删除：进入选择态后点击条目是选中，不是跳原文。
  bool _selecting = false;
  final Set<String> _selected = <String>{};

  /// 首帧数据还没回来时显示居中转圈，不能先用「还没有笔记」骗一帧。
  bool _loading = true;
  bool _failed = false;

  /// 搜索输入去抖，避免每敲一个字就全量过滤。
  Timer? _searchDebounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _meta = AppScope.of(context).notebookMeta;
    final AnnotationRepository? repository = AppScope.of(context).annotations;
    if (repository == null) {
      _loading = false;
      return;
    }
    _repository = repository;
    _reload();
  }

  @override
  void didUpdateWidget(NotebookDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notebookId != widget.notebookId) {
      // 关键词与标签属于上一本，留着会让新本一开始就是「无匹配」。
      _searchDebounce?.cancel();
      _query = '';
      _tagFilter = null;
      _filter = _EntryFilter.all;
      _selecting = false;
      _selected.clear();
      _searchController.clear();
      // 换本后先回到加载态，避免新本头一帧显示上一本的空态文案。
      _loading = true;
      _failed = false;
      _reload();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      if (!mounted) {
        return;
      }
      setState(() => _loading = false);
      return;
    }
    try {
      final List<NotebookEntry> entries = await repository.entriesOf(
        widget.notebookId,
      );
      final Map<String, List<Annotation>> notes = await _loadEntryNotes(
        repository,
        entries,
      );
      final NotebookMetaRepository? meta = _meta;
      final Map<String, List<String>> tags = meta == null
          ? const <String, List<String>>{}
          : await meta.tagsOfNotebook(widget.notebookId);
      final List<String> allTags = meta == null
          ? const <String>[]
          : await meta.allTags();
      if (!mounted) {
        return;
      }
      setState(() {
        _entries = entries;
        _tags = tags;
        _allTags = allTags;
        _notes = notes;
        _visibleEntries = _filtered(entries, tags);
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // 读库失败要留重试入口，不能停在空白或永久转圈上。
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// 逐条查落在划线范围内的独立注释。
  ///
  /// 只有划线条目会有注释；手工条目没有原文范围。空文本的注释不展示，
  /// 避免列表里出现点开也什么都没有的空白行。
  Future<Map<String, List<Annotation>>> _loadEntryNotes(
    AnnotationRepository repository,
    List<NotebookEntry> entries,
  ) async {
    final List<NotebookEntry> targets = entries
        .where((NotebookEntry e) => e.isHighlightEntry && e.bookId != null)
        .toList(growable: false);
    if (targets.isEmpty) {
      return const <String, List<Annotation>>{};
    }
    final List<List<Annotation>> found = await Future.wait(
      targets.map(
        (NotebookEntry e) => repository.notesInRange(
          bookId: e.bookId!,
          chapterId: e.chapterId,
          startOffset: e.startOffset,
          endOffset: e.endOffset,
        ),
      ),
    );
    final Map<String, List<Annotation>> result = <String, List<Annotation>>{};
    for (int i = 0; i < targets.length; i++) {
      final List<Annotation> notes = found[i]
          .where((Annotation a) => (a.noteText ?? '').isNotEmpty)
          .toList(growable: false);
      if (notes.isNotEmpty) {
        result[targets[i].id] = notes;
      }
    }
    return result;
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _reload();
  }

  /// 按当前关键词与标签过滤；只在数据或筛选条件变化时调用。
  List<NotebookEntry> _filtered(
    List<NotebookEntry> entries,
    Map<String, List<String>> tags,
  ) {
    final String query = _query.trim().toLowerCase();
    return entries
        .where((NotebookEntry e) {
          if (_tagFilter != null &&
              !(tags[e.id] ?? const <String>[]).contains(_tagFilter)) {
            return false;
          }
          if (_filter == _EntryFilter.highlight && !e.isHighlightEntry) {
            return false;
          }
          if (_filter == _EntryFilter.note && !e.isNoteEntry) {
            return false;
          }
          if (_filter == _EntryFilter.entryNote &&
              (e.entryNote ?? '').isEmpty) {
            return false;
          }
          if (query.isEmpty) {
            return true;
          }
          return e.text.toLowerCase().contains(query) ||
              (e.previewNote ?? '').toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  void _onQueryChanged(String value) {
    // 选择态锁定搜索：输入框已禁用，这里再兜一层，防止外部清空/程序触发时
    // 把「可见条目」改小、造成已选项与可见项不一致。
    if (_selecting) {
      return;
    }
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _query = value;
        _visibleEntries = _filtered(_entries, _tags);
      });
    });
  }

  Future<void> _openSheet(NotebookEntry entry) async {
    final NotebookMetaRepository? meta = _meta;
    final AnnotationRepository? repository = _repository;
    if (meta == null || repository == null) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => NotebookEntrySheet(
        entry: entry,
        repository: repository,
        meta: meta,
        onChanged: _reload,
      ),
    );
    await _reload();
    widget.onChanged?.call();
  }

  /// 编辑落在划线范围内的独立注释：只写 `annotations.note_text`，不动条目。
  Future<void> _editNote(Annotation annotation) async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: annotation.noteText ?? '',
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.readerNoteTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: l10n.readerNoteHint,
            isDense: true,
          ),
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
    await repository.updateNote(annotation.id, result);
    if (!mounted) {
      return;
    }
    await _reload();
    widget.onChanged?.call();
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.bookmarkNoteSaved);
  }

  Future<void> _jump(NotebookEntry entry) async {
    final String? bookId = entry.bookId;
    if (bookId == null) {
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderPage(
          bookId: bookId,
          initialChapterId: entry.chapterId,
          initialOffset: entry.startOffset,
        ),
      ),
    );
    // 阅读器里可能改了标注或备注，返回后重查，避免列表停在旧内容。
    await _reload();
  }

  /// 把一条笔记变成句子挖空卡：长词挖空，中文句挖尾四字。
  Future<void> _addToReview(NotebookEntry entry) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ReviewCardRepository? cards = AppScope.of(context).reviewCards;
    if (cards == null) {
      return;
    }
    final ClozePick pick = Cloze.pick(entry.text);
    if (pick.isEmpty) {
      showMessage(context, l10n.reviewSentenceShort);
      return;
    }
    try {
      final bool added = await cards.addSentenceCard(
        entryId: entry.id,
        sentence: entry.text,
        blanked: pick.blanked,
        target: pick.target,
        hint: Cloze.hintFor(pick.target),
      );
      if (!mounted) {
        return;
      }
      showMessage(
        context,
        added ? l10n.reviewSentenceAdded : l10n.reviewSentenceExists,
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.errorUnknownBody);
      }
    }
  }

  Future<void> _delete(NotebookEntry entry) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookDeleteEntry),
        content: Text(entry.text, maxLines: 3, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.colors.danger,
              foregroundColor: context.tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    if (entry.annotationId != null) {
      await repository.deleteAnnotation(entry.annotationId!);
    } else {
      await repository.deleteEntry(entry.id);
    }
    await _reload();
    // 桌面分栏：左侧列表的条目计数由外层重查，不跟着本页的 State 走。
    widget.onChanged?.call();
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.notebookEntryDeleted);
  }

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (_selecting) {
        // 进入选择态先清空搜索与筛选并锁住（见 build 里的 enabled/onSelected）：
        // 已选项始终等于可见项，删除不会波及被筛选隐藏的条目。
        _searchDebounce?.cancel();
        _searchController.clear();
        _query = '';
        _tagFilter = null;
        _filter = _EntryFilter.all;
        _visibleEntries = _filtered(_entries, _tags);
      }
      _selected.clear();
    });
  }

  /// 顶栏在选择态显示「已选 N / M 条」，让删除前能核对数量。
  String _selectionLabel(AppLocalizations l10n) {
    return '${l10n.notebookSelect} · '
        '${l10n.notebookEntryCount(_selected.length)}'
        ' / ${l10n.notebookEntryCount(_visibleEntries.length)}';
  }

  /// 当前可见的已选条目 id：删除只认这一批。
  List<String> get _selectedVisibleIds => <String>[
    for (final NotebookEntry entry in _visibleEntries)
      if (_selected.contains(entry.id)) entry.id,
  ];

  void _toggleSelected(NotebookEntry entry) {
    setState(() {
      if (!_selected.add(entry.id)) {
        _selected.remove(entry.id);
      }
    });
  }

  Future<void> _deleteSelected() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    // 只删当前可见的已选项；即使别处把筛选改小了，也不会删掉看不见的条目。
    final List<String> ids = _selectedVisibleIds;
    if (ids.isEmpty) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(
          '${l10n.notebookDeleteSelected} · '
          '${l10n.notebookEntryCount(ids.length)}',
        ),
        content: Text(l10n.notebookDeleteSelectedHint),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.colors.danger,
              foregroundColor: context.tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await repository.deleteEntries(ids);
    if (!mounted) {
      return;
    }
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    await _reload();
    widget.onChanged?.call();
    if (!mounted) {
      return;
    }
    showMessageAction(
      context,
      l10n.notebookDeletedSelected,
      actionLabel: l10n.notebookUndo,
      onAction: () async {
        await repository.restoreEntries(ids);
        if (!mounted) {
          return;
        }
        await _reload();
        if (!mounted) {
          return;
        }
        showMessage(context, l10n.notebookRestoredSelected);
      },
    );
  }

  /// 导出：先勾选条目、再确认，最后写文件。
  ///
  /// 只导出「当前筛选」的条目（[_visibleEntries]），不是整本；面板上会显示
  /// 「当前筛选 N 条 / 共 M 条」，默认全选也只基于这批可见条目。
  Future<void> _export() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AnnotationRepository? repository = _repository;
    if (repository == null || _entries.isEmpty || _visibleEntries.isEmpty) {
      showMessage(context, l10n.notebookExportEmpty);
      return;
    }
    final NotebookExportSelection? picked = await showNotebookExportSheet(
      context,
      entries: _visibleEntries,
      total: _entries.length,
    );
    if (picked == null || picked.entries.isEmpty || !mounted) {
      return;
    }
    final bool confirmed = await confirmNotebookExport(
      context,
      count: picked.entries.length,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final NotebookMetaRepository? meta = _meta;
    final AppServices services = AppScope.of(context);
    try {
      final Map<String, List<NotebookLink>> links =
          <String, List<NotebookLink>>{};
      // 勾掉「关联」时连查都不查：导出的内容与面板上的勾选一致。
      if (meta != null && picked.includes(NotebookExportField.links)) {
        for (final NotebookEntry entry in picked.entries) {
          links[entry.id] = await meta.linksOf(entry.id);
        }
      }
      final String? bookId = picked.entries.first.bookId;
      final Book? book = bookId == null
          ? null
          : await services.books?.findBook(bookId);
      final DateTime now = services.clock.now();
      final String markdown = picked.applyToMarkdown(
        NotebookMarkdown.build(
          bookTitle: book?.title ?? widget.title,
          author: book?.author,
          notebookName: widget.title,
          entries: picked.entries,
          tags: picked.filterTags(_tags),
          links: picked.filterLinks(links),
          // 面板勾掉「注释」时传空映射；勾上则带上每条划线范围内的注释。
          annotations: picked.filterAnnotations(_notes),
          exportedAt: now,
          labels: _markdownLabels(l10n, picked.entries.length),
        ),
      );
      final Directory temp = await getTemporaryDirectory();
      final String fileName = NotebookMarkdown.fileNameFor(
        book?.title ?? widget.title,
        now,
      );
      final File file = File('${temp.path}${Platform.pathSeparator}$fileName');
      await file.writeAsString(markdown);
      final String? saved = await FileSaver.save(
        fileName: fileName,
        bytes: await file.readAsBytes(),
        dialogTitle: l10n.notebookExport,
      );
      if (!mounted) {
        return;
      }
      // 用户取消保存时返回 null，不当作成功。
      if (saved != null) {
        showMessage(context, l10n.notebookExportDone);
      }
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.notebookExportFailed);
      }
    }
  }

  /// 导出文案全部来自 ARB；核心导出函数不写死中文（本次不新增 ARB 键，
  /// 所以「位置」用空标签，只输出章节与起止偏移；「注释」按界面语言给最小映射）。
  MarkdownLabels _markdownLabels(AppLocalizations l10n, int count) {
    return MarkdownLabels(
      notesHeading: l10n.notebookTitle,
      author: l10n.bookDetailAuthor,
      note: l10n.readerNoteTitle,
      entryNote: l10n.entryNoteSection,
      annotation: notebookAnnotationLabel(context),
      tags: l10n.entryTagsSection,
      links: l10n.entryLinksSection,
      position: '',
      unchaptered: l10n.notebookNoChapter,
      translation: l10n.readerSplitTranslated,
      exportedBy: l10n.appName,
      countText: l10n.notebookEntryCount(count),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    // 章节标题与条目混排：一章一个 ListGroup，条目是组内的行 + 1px 分隔线，
    // 不再「每条一个框」——那是全站唯一的列表语言，一屏 5-6 个框太吵。
    final List<Widget> blocks = <Widget>[];
    String? currentChapter;
    List<NotebookEntry> chapterEntries = <NotebookEntry>[];

    void flushChapter() {
      if (chapterEntries.isEmpty) {
        return;
      }
      blocks.add(
        ListGroup(
          children: <Widget>[
            for (final NotebookEntry entry in chapterEntries)
              _EntryRow(
                entry: entry,
                tags: _tags[entry.id] ?? const <String>[],
                notes: _notes[entry.id] ?? const <Annotation>[],
                selecting: _selecting,
                selected: _selected.contains(entry.id),
                onTap: () => _selecting ? _toggleSelected(entry) : _jump(entry),
                onToggle: () => _toggleSelected(entry),
                onReview: () => _addToReview(entry),
                onEdit: () => _openSheet(entry),
                onEditNote: _editNote,
                onDelete: () => _delete(entry),
              ),
          ],
        ),
      );
      chapterEntries = <NotebookEntry>[];
    }

    for (final NotebookEntry entry in _visibleEntries) {
      final String title = (entry.chapterTitle ?? '').trim().isEmpty
          ? l10n.notebookNoChapter
          : entry.chapterTitle!.trim();
      if (title != currentChapter) {
        flushChapter();
        currentChapter = title;
        blocks.add(_ChapterHeader(title: title));
      }
      chapterEntries.add(entry);
    }
    flushChapter();

    final Widget body = SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4,
              AppSpacing.x3,
              AppSpacing.x4,
              0,
            ),
            child: TextField(
              controller: _searchController,
              // 选择态锁搜索：可见项与已选项保持一致，删除不会波及隐藏条目。
              enabled: !_selecting,
              onChanged: _onQueryChanged,
              style: tokens.typography.body,
              decoration: InputDecoration(
                hintText: l10n.notebookSearchHint,
                isDense: true,
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: AppSizes.iconVisual,
                ),
              ),
            ),
          ),
          if (_allTags.isNotEmpty || _entries.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x2,
                AppSpacing.x4,
                0,
              ),
              child: Row(
                children: <Widget>[
                  for (final (String label, _EntryFilter value)
                      in <(String, _EntryFilter)>[
                        (l10n.notebookFilterAll, _EntryFilter.all),
                        (l10n.notebookFilterHighlight, _EntryFilter.highlight),
                        (l10n.notebookFilterNote, _EntryFilter.note),
                        (l10n.notebookFilterEntryNote, _EntryFilter.entryNote),
                      ])
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.x2),
                      child: AppFilterChip(
                        label: label,
                        selected: _filter == value,
                        // 选择态筛选被锁：可见项不会再变，已选项都看得见。
                        onTap: () {
                          if (_selecting) {
                            return;
                          }
                          setState(() {
                            _filter = _filter == value
                                ? _EntryFilter.all
                                : value;
                            _visibleEntries = _filtered(_entries, _tags);
                          });
                        },
                      ),
                    ),
                  // 类型（单选）与标签（另一种维度）之间用 1px 竖线分开，
                  // 否则两排 chip 连成一条，看不出是两组筛选。
                  if (_allTags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(
                        right: AppSpacing.x2,
                        left: AppSpacing.x1,
                      ),
                      child: Container(
                        width: AppStroke.regular,
                        height: AppSizes.iconVisual,
                        color: tokens.colors.line,
                      ),
                    ),
                  for (final String tag in _allTags)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.x2),
                      child: AppFilterChip(
                        label: tag,
                        selected: _tagFilter == tag,
                        onTap: () {
                          if (_selecting) {
                            return;
                          }
                          setState(() {
                            _tagFilter = _tagFilter == tag ? null : tag;
                            _visibleEntries = _filtered(_entries, _tags);
                          });
                        },
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.x4,
                      vertical: AppSpacing.x2,
                    ),
                    child: AppLoading.list(),
                  )
                : _failed
                ? AppErrorState(reason: l10n.errorUnknownBody, onRetry: _retry)
                : _visibleEntries.isEmpty
                ? EmptyState.compact(
                    icon: _entries.isEmpty
                        ? LucideIcons.highlighter
                        : LucideIcons.search,
                    title: _entries.isEmpty
                        ? l10n.notebookEmptyDescription
                        : l10n.notebookSearchEmpty,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.x4,
                      AppSpacing.x2,
                      AppSpacing.x4,
                      AppSpacing.sectionLarge,
                    ),
                    itemCount: blocks.length,
                    itemBuilder: (BuildContext context, int index) =>
                        blocks[index],
                  ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      // 内嵌在桌面分栏时没有 AppBar，标题要自己出，否则右侧面板看不出是哪一本。
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4,
              AppSpacing.x3,
              AppSpacing.x2,
              0,
            ),
            child: Container(
              padding: const EdgeInsets.only(bottom: AppSpacing.x2),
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
                  Expanded(
                    child: Text(
                      _selecting ? _selectionLabel(l10n) : widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.title,
                    ),
                  ),
                  ..._actions(l10n),
                ],
              ),
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selecting ? _selectionLabel(l10n) : widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: _actions(l10n),
      ),
      body: body,
    );
  }

  /// 顶栏动作：选择态只留「退出 / 删除」，平时是「选择 / 导出」。
  List<Widget> _actions(AppLocalizations l10n) {
    final AppTokens tokens = context.tokens;
    final bool canDelete = _selectedVisibleIds.isNotEmpty;
    if (_selecting) {
      return <Widget>[
        IconButton(
          tooltip: l10n.notebookSelectCancel,
          onPressed: _toggleSelecting,
          icon: const Icon(LucideIcons.x, size: AppSizes.iconVisual),
        ),
        IconButton(
          tooltip: l10n.notebookDeleteSelected,
          onPressed: canDelete ? _deleteSelected : null,
          // 删除是不可逆动作：可用时用 danger 色，别和普通图标混在一起。
          icon: Icon(
            LucideIcons.trash2,
            size: AppSizes.iconVisual,
            color: canDelete ? tokens.colors.danger : null,
          ),
        ),
      ];
    }
    return <Widget>[
      IconButton(
        tooltip: l10n.notebookSelect,
        onPressed: _entries.isEmpty ? null : _toggleSelecting,
        icon: const Icon(LucideIcons.listChecks, size: AppSizes.iconVisual),
      ),
      IconButton(
        tooltip: l10n.notebookExport,
        onPressed: _entries.isEmpty ? null : _export,
        icon: const Icon(LucideIcons.download, size: AppSizes.iconVisual),
      ),
    ];
  }
}

/// 条目卡上的操作项。
enum _EntryAction { review, edit, delete }

/// 章节小标题：一条细线把同一章的笔记圈在一起。
class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x4, bottom: AppSpacing.x2),
      child: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: Divider(
              height: AppStroke.regular,
              thickness: AppStroke.regular,
              color: tokens.colors.line,
            ),
          ),
        ],
      ),
    );
  }
}

/// 折叠态条目：像备忘录的一条——左侧色条记来源，正文、备注、标签与时间依次排下。
///
/// 现在它是 [ListGroup] 里的一行（组提供底色、圆角与分隔线），不再是独立卡片。
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.tags,
    required this.notes,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onToggle,
    required this.onReview,
    required this.onEdit,
    required this.onEditNote,
    required this.onDelete,
  });

  final NotebookEntry entry;
  final List<String> tags;

  /// 落在本条划线范围内的独立注释，显示在原文下方。
  final List<Annotation> notes;

  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onReview;
  final VoidCallback onEdit;
  final ValueChanged<Annotation> onEditNote;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool hasNote = (entry.previewNote ?? '').isNotEmpty;
    final Color mark = switch (entry.highlightColor) {
      HighlightColor.emphasis => tokens.colors.markerEmphasis,
      HighlightColor.good => tokens.colors.markerGood,
      HighlightColor.vocab => tokens.colors.markerVocab,
      HighlightColor.defaultColor => tokens.colors.markerDefault,
      null => tokens.colors.lineStrong,
    };

    return InkWell(
      onTap: onTap,
      // 选择态里长按不再打开编辑面板：那时点/长按都只做选择，避免误触弹层。
      onLongPress: selecting ? null : onEdit,
      child: CustomPaint(
        foregroundPainter: _SpinePainter(mark),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4,
            AppSpacing.x3,
            AppSpacing.x1,
            AppSpacing.x2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (selecting)
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: AppSpacing.x2),
                  child: Icon(
                    selected ? LucideIcons.checkSquare : LucideIcons.square,
                    size: AppSizes.iconVisual,
                    color: selected
                        ? tokens.colors.accent
                        : tokens.colors.textSecondary,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.body,
                    ),
                    if (hasNote)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x1),
                        child: Text(
                          entry.previewNote!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                    // 落在本条划线范围内的独立注释：一行一条，点开编辑。
                    // 没有注释时这里什么都不留，不放占位。
                    for (final Annotation note in notes)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x1),
                        child: InkWell(
                          key: ValueKey<String>('entry-annotation-${note.id}'),
                          onTap: selecting ? onTap : () => onEditNote(note),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  LucideIcons.messageSquare,
                                  // 行内图标统一 16（AppSizes 暂无 iconSmall）。
                                  size: 16,
                                  color: tokens.colors.textTertiary,
                                ),
                                const SizedBox(width: AppSpacing.x1),
                                Expanded(
                                  child: Text(
                                    note.noteText ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.typography.caption.copyWith(
                                      color: tokens.colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.x2),
                    Row(
                      children: <Widget>[
                        if (tags.isNotEmpty)
                          Expanded(
                            child: Text(
                              tags
                                  .take(3)
                                  .map((String tag) => '#$tag')
                                  .join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typography.caption2.copyWith(
                                color: tokens.colors.accent,
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        if (entry.isNoteEntry)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.x1,
                            ),
                            child: Icon(
                              LucideIcons.messageSquare,
                              // 行内图标统一 16（AppSizes 暂无 iconSmall）。
                              size: 16,
                              color: tokens.colors.textTertiary,
                            ),
                          ),
                        Text(
                          _stamp(entry.createdAt),
                          style: tokens.typography.caption2.copyWith(
                            color: tokens.colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!selecting) ...<Widget>[
                // 「⋯」菜单外的可见删除键：同一个确认删除流程，选择态不重复出现。
                // 固定 44 热区（移动端标准），比图标本身大一圈，便于单指命中。
                SizedBox(
                  width: AppSizes.iconTapTarget(isDesktop: false),
                  height: AppSizes.iconTapTarget(isDesktop: false),
                  child: IconButton(
                    key: ValueKey<String>('entry-delete-${entry.id}'),
                    tooltip: l10n.notebookDeleteEntry,
                    padding: EdgeInsets.zero,
                    onPressed: onDelete,
                    icon: Icon(
                      LucideIcons.trash2,
                      size: AppSizes.iconVisual,
                      color: tokens.colors.danger,
                    ),
                  ),
                ),
                PopupMenuButton<_EntryAction>(
                  tooltip: l10n.notebookActions,
                  icon: const Icon(
                    LucideIcons.moreVertical,
                    size: AppSizes.iconVisual,
                  ),
                  onSelected: (_EntryAction action) {
                    switch (action) {
                      case _EntryAction.review:
                        onReview();
                      case _EntryAction.edit:
                        onEdit();
                      case _EntryAction.delete:
                        onDelete();
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<_EntryAction>>[
                        PopupMenuItem<_EntryAction>(
                          value: _EntryAction.review,
                          child: Text(l10n.reviewAddSentence),
                        ),
                        PopupMenuItem<_EntryAction>(
                          value: _EntryAction.edit,
                          child: Text(l10n.notebookEditEntry),
                        ),
                        PopupMenuItem<_EntryAction>(
                          value: _EntryAction.delete,
                          child: Text(
                            l10n.commonDelete,
                            style: TextStyle(color: tokens.colors.danger),
                          ),
                        ),
                      ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 「12-12 20:31」：备忘录的时间戳，比完整日期好扫。
  static String _stamp(DateTime time) {
    final DateTime local = time.toLocal();
    final String month = local.month.toString().padLeft(2, '0');
    final String day = local.day.toString().padLeft(2, '0');
    final String hour = local.hour.toString().padLeft(2, '0');
    final String minute = local.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }
}

/// 行左缘的色条：沿用划线颜色，画在内容之上才不会被组的 1px 描边盖住。
///
/// 上下各留 12 的内缩，避开 [ListGroup] 首尾行的圆角。
class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.color);

  final Color color;

  /// 竖条宽度：2px 只做来源提示，不做卡片装饰。
  static const double _width = 2;

  @override
  void paint(Canvas canvas, Size size) {
    const double inset = AppSpacing.x3;
    if (size.height <= inset * 2) {
      return;
    }
    final RRect spine = RRect.fromRectAndRadius(
      Rect.fromLTWH(AppStroke.regular, inset, _width, size.height - inset * 2),
      const Radius.circular(AppRadius.small),
    );
    canvas.drawRRect(spine, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpinePainter oldDelegate) => oldDelegate.color != color;
}
