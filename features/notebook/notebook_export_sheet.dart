import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/notebook_meta_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 导出时要带走的字段。默认全选，勾掉的字段不会写进 Markdown。
enum NotebookExportField {
  /// 原文摘录（列表里的那句正文）。
  text,
  translation,
  note,

  /// 落在划线范围内的独立注释。
  annotations,
  tags,
  links,
}

/// 导出面板的勾选结果：选中的条目 + 字段开关。
///
/// 面板负责把勾选结果「组装」出来：译文 / 备注可以直接从条目上摘掉；
/// 标签、关联、注释与正文不是条目字段，调用方用 [filterTags]、[filterLinks]、
/// [filterAnnotations] 与 [applyToMarkdown] 拼装 Markdown 时落地，导出内容才与
/// 勾选一致。
class NotebookExportSelection {
  const NotebookExportSelection({required this.entries, required this.fields});

  final List<NotebookEntry> entries;

  /// 勾选的字段集合。
  final Set<NotebookExportField> fields;

  bool includes(NotebookExportField field) => fields.contains(field);

  /// 勾掉「标签」时不再把标签映射交给导出器。
  Map<String, List<String>> filterTags(Map<String, List<String>> tags) =>
      includes(NotebookExportField.tags)
      ? tags
      : const <String, List<String>>{};

  /// 勾掉「关联」时不再把关联映射交给导出器。
  Map<String, List<NotebookLink>> filterLinks(
    Map<String, List<NotebookLink>> links,
  ) => includes(NotebookExportField.links)
      ? links
      : const <String, List<NotebookLink>>{};

  /// 勾掉「注释」时不再把范围内注释交给导出器。
  Map<String, List<Annotation>> filterAnnotations(
    Map<String, List<Annotation>> annotations,
  ) => includes(NotebookExportField.annotations)
      ? annotations
      : const <String, List<Annotation>>{};

  /// 勾掉「正文」时把「1. 原文」压成「1.」，只留编号与备注/标签等字段行。
  String applyToMarkdown(String markdown) {
    if (includes(NotebookExportField.text)) {
      return markdown;
    }
    return markdown
        .split('\n')
        .map(
          (String line) => line.replaceFirstMapped(
            _numberedEntry,
            (Match match) => '${match[1]}.',
          ),
        )
        .join('\n');
  }

  /// 导出器里的条目行：「1. 正文」。整行吃掉，只留编号。
  static final RegExp _numberedEntry = RegExp(r'^(\d+)\.\s.*$');
}

/// 「注释」字段的文案。
///
/// l10n 还没有独立的「注释」键，本版边界又不允许改 ARB，这里按界面语言给一份
/// 最小映射（与阅读器角标弹窗的 `_fieldCopy` 保持一致），避免它又退回「备注」。
String notebookAnnotationLabel(BuildContext context) {
  final bool zh = Localizations.localeOf(context).languageCode == 'zh';
  return zh ? '注释' : 'Annotation';
}

/// 导出前先勾选要带走的条目与字段。
///
/// [entries] 是本次可导出的条目（调用方传当前筛选结果），[total] 是整本总数，
/// 两者不一致时面板上会显示「当前筛选 N 条 / 共 M 条」，避免用户以为导出的是整本。
///
/// 返回选中的条目与字段勾选；用户取消返回 null。默认全选（用户点导出通常就是
/// 想全带走），但可以按章节挑几条、按字段挑几项。
Future<NotebookExportSelection?> showNotebookExportSheet(
  BuildContext context, {
  required List<NotebookEntry> entries,
  int? total,
}) {
  return showModalBottomSheet<NotebookExportSelection>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.tokens.colors.bgElev,
    builder: (BuildContext sheetContext) =>
        _NotebookExportSheet(entries: entries, total: total ?? entries.length),
  );
}

class _NotebookExportSheet extends StatefulWidget {
  const _NotebookExportSheet({required this.entries, required this.total});

  final List<NotebookEntry> entries;

  /// 整本条目数，用来显示「筛选 N 条 / 共 M 条」。
  final int total;

  @override
  State<_NotebookExportSheet> createState() => _NotebookExportSheetState();
}

class _NotebookExportSheetState extends State<_NotebookExportSheet> {
  late final Set<String> _selected = <String>{
    for (final NotebookEntry entry in widget.entries) entry.id,
  };

  /// 导出字段：默认全选，勾掉谁就少写一行。
  final Set<NotebookExportField> _fields = <NotebookExportField>{
    ...NotebookExportField.values,
  };

  bool get _allSelected => _selected.length == widget.entries.length;

  bool get _filtered => widget.entries.length != widget.total;

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(widget.entries.map((NotebookEntry e) => e.id));
      }
    });
  }

  void _toggleField(NotebookExportField field) {
    setState(() {
      if (!_fields.add(field)) {
        _fields.remove(field);
      }
    });
  }

  /// 勾掉译文 / 备注时直接从条目上摘掉，导出的 Markdown 里就不会再有这一行。
  NotebookEntry _applyFields(NotebookEntry entry) {
    final bool note = _fields.contains(NotebookExportField.note);
    return NotebookEntry(
      id: entry.id,
      notebookId: entry.notebookId,
      annotationId: entry.annotationId,
      text: entry.text,
      translation: _fields.contains(NotebookExportField.translation)
          ? entry.translation
          : null,
      note: note ? entry.note : null,
      entryNote: note ? entry.entryNote : null,
      annotationType: entry.annotationType,
      highlightColor: entry.highlightColor,
      chapterId: entry.chapterId,
      startOffset: entry.startOffset,
      endOffset: entry.endOffset,
      createdAt: entry.createdAt,
      chapterTitle: entry.chapterTitle,
      bookTitle: entry.bookTitle,
      bookId: entry.bookId,
      notebookName: entry.notebookName,
    );
  }

  /// 字段勾选的本地化短标签；本页不新增 ARB 键，全部复用已有条目字段文案，
  /// 「注释」按界面语言给一份最小映射（见 [notebookAnnotationLabel]）。
  static String _fieldLabel(
    BuildContext context,
    AppLocalizations l10n,
    NotebookExportField field,
  ) => switch (field) {
    NotebookExportField.text => l10n.textDraftContent,
    NotebookExportField.translation => l10n.readerSplitTranslated,
    NotebookExportField.note => l10n.readerNoteTitle,
    NotebookExportField.annotations => notebookAnnotationLabel(context),
    NotebookExportField.tags => l10n.entryTagsSection,
    NotebookExportField.links => l10n.entryLinksSection,
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final List<NotebookEntry> selectedEntries = widget.entries
        .where((NotebookEntry e) => _selected.contains(e.id))
        .map(_applyFields)
        .toList(growable: false);

    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x1,
                AppSpacing.x2,
                0,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          l10n.notebookExportTitle,
                          style: tokens.typography.title,
                        ),
                        Text(
                          l10n.notebookExportPickHint,
                          style: tokens.typography.caption2.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        Text(
                          _filtered
                              ? '${l10n.notebookEntryCount(widget.entries.length)}'
                                    ' / ${l10n.notebookEntryCount(widget.total)}'
                              : l10n.notebookEntryCount(widget.total),
                          style: tokens.typography.caption2.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleAll,
                    child: Text(
                      _allSelected
                          ? l10n.notebookExportNone
                          : l10n.notebookExportAll,
                    ),
                  ),
                ],
              ),
            ),
            // 字段勾选：和全站的筛选胶囊同一套视觉，勾上才算导出。
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                0,
                AppSpacing.x4,
                0,
              ),
              child: Wrap(
                spacing: AppSpacing.x2,
                runSpacing: AppSpacing.x1,
                children: <Widget>[
                  for (final NotebookExportField field
                      in NotebookExportField.values)
                    AppFilterChip(
                      label: _fieldLabel(context, l10n, field),
                      selected: _fields.contains(field),
                      onTap: () => _toggleField(field),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
                itemCount: widget.entries.length,
                itemBuilder: (BuildContext context, int index) {
                  final NotebookEntry entry = widget.entries[index];
                  final bool checked = _selected.contains(entry.id);
                  return CheckboxListTile(
                    value: checked,
                    onChanged: (bool? value) {
                      setState(() {
                        if (value ?? false) {
                          _selected.add(entry.id);
                        } else {
                          _selected.remove(entry.id);
                        }
                      });
                    },
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      entry.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.body,
                    ),
                    subtitle: Text(
                      <String>[
                        if (entry.chapterTitle != null) entry.chapterTitle!,
                        '${entry.startOffset}–${entry.endOffset}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.caption2.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x2,
                AppSpacing.x4,
                AppSpacing.x3,
              ),
              child: SizedBox(
                height: AppSizes.buttonLarge,
                child: FilledButton(
                  onPressed: selectedEntries.isEmpty
                      ? null
                      : () => Navigator.of(context).pop(
                          NotebookExportSelection(
                            entries: selectedEntries,
                            fields: Set<NotebookExportField>.unmodifiable(
                              _fields,
                            ),
                          ),
                        ),
                  child: Text(l10n.notebookExportCount(selectedEntries.length)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 导出前的二次确认：写文件是不可见的动作，先说清楚要去哪、多少条。
Future<bool> confirmNotebookExport(
  BuildContext context, {
  required int count,
}) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(l10n.notebookExportConfirmTitle),
      content: Text(l10n.notebookExportConfirmBody(count)),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.notebookExport),
        ),
      ],
    ),
  );
  return confirmed == true;
}
