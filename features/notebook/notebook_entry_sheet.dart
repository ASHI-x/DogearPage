import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/notebook_meta_repository.dart';
import 'package:dogearpage/core/utils/external_link.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/notebook/notebook_detail_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 单条笔记的详情面板：备注、标签、关联、角标备注。
class NotebookEntrySheet extends StatefulWidget {
  const NotebookEntrySheet({
    super.key,
    required this.entry,
    required this.repository,
    required this.meta,
    required this.onChanged,
  });

  final NotebookEntry entry;
  final AnnotationRepository repository;
  final NotebookMetaRepository meta;

  /// 面板内改动后通知外层刷新列表。
  final VoidCallback onChanged;

  @override
  State<NotebookEntrySheet> createState() => _NotebookEntrySheetState();
}

class _NotebookEntrySheetState extends State<NotebookEntrySheet> {
  // 面板里的「备注」是条目备注（entry_note），不是正文角标内容。
  late final TextEditingController _noteController = TextEditingController(
    text: widget.entry.entryNote ?? '',
  );
  List<String> _tags = const <String>[];
  List<String> _allTags = const <String>[];
  List<NotebookLink> _links = const <NotebookLink>[];
  List<Annotation> _markers = const <Annotation>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final List<String> tags = await widget.meta.tagsOf(widget.entry.id);
    final List<String> allTags = await widget.meta.allTags();
    final List<NotebookLink> links = await widget.meta.linksOf(widget.entry.id);
    // 条目范围内命中的独立注释；用「交集」语义，和列表页保持一致。
    final String? bookId = widget.entry.bookId;
    final List<Annotation> markers = bookId == null
        ? const <Annotation>[]
        : (await widget.repository.notesInRange(
                bookId: bookId,
                chapterId: widget.entry.chapterId,
                startOffset: widget.entry.startOffset,
                endOffset: widget.entry.endOffset,
              ))
              .where(
                (Annotation a) =>
                    a.id != widget.entry.annotationId &&
                    (a.noteText ?? '').isNotEmpty,
              )
              .toList(growable: false);
    if (!mounted) {
      return;
    }
    setState(() {
      _tags = tags;
      _allTags = allTags;
      _links = links;
      _markers = markers;
    });
  }

  /// 只重查标签：加 / 删标签不会改动关联与正文角标，逐次全量重查会明显拖慢面板。
  Future<void> _loadTags() async {
    final List<String> tags = await widget.meta.tagsOf(widget.entry.id);
    final List<String> allTags = await widget.meta.allTags();
    if (!mounted) {
      return;
    }
    setState(() {
      _tags = tags;
      _allTags = allTags;
    });
  }

  /// 只重查关联：加 / 删关联不影响标签与正文角标。
  Future<void> _loadLinks() async {
    final List<NotebookLink> links = await widget.meta.linksOf(widget.entry.id);
    if (!mounted) {
      return;
    }
    setState(() => _links = links);
  }

  Future<void> _saveNote() async {
    setState(() => _busy = true);
    // 只写条目备注；正文角标内容在阅读器里改，两者互不覆盖。
    await widget.repository.updateEntryNote(
      widget.entry.id,
      _noteController.text,
    );
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    showMessage(context, AppLocalizations.of(context).bookmarkNoteSaved);
    widget.onChanged();
  }

  Future<void> _addTag([String? preset]) async {
    final String tag = (preset ?? '').trim();
    if (tag.isEmpty) {
      return;
    }
    await widget.meta.addTag(widget.entry.id, tag);
    await _loadTags();
    widget.onChanged();
  }

  Future<void> _removeTag(String tag) async {
    await widget.meta.removeTag(widget.entry.id, tag);
    await _loadTags();
    widget.onChanged();
  }

  Future<void> _linkToEntry() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<NotebookEntry> all = await widget.repository.listAllEntries();
    final List<NotebookEntry> candidates = all
        .where((NotebookEntry e) => e.id != widget.entry.id)
        .toList(growable: false);
    if (!mounted) {
      return;
    }
    final NotebookEntry? target = await showDialog<NotebookEntry>(
      context: context,
      builder: (BuildContext dialogContext) => SimpleDialog(
        title: Text(l10n.linkPickEntry),
        children: <Widget>[
          for (final NotebookEntry e in candidates.take(50))
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(e),
              child: Text(
                '${e.text}${e.bookTitle == null ? '' : ' · ${e.bookTitle}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
    if (target == null || !mounted) {
      return;
    }
    final bool? both = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.linkKindTitle),
        content: Text(l10n.linkBidirectionalHint),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.linkOneWay),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.linkTwoWay),
          ),
        ],
      ),
    );
    if (both == null || !mounted) {
      return;
    }
    await widget.meta.addEntryLink(
      fromEntryId: widget.entry.id,
      toEntryId: target.id,
      bidirectional: both,
    );
    await _loadLinks();
    widget.onChanged();
  }

  Future<void> _linkToUrl() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController url = TextEditingController();
    final TextEditingController label = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.linkAddUrl),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: url,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'https://',
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.x2),
            TextField(
              controller: label,
              decoration: InputDecoration(
                hintText: l10n.linkLabelHint,
                isDense: true,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    await widget.meta.addUrlLink(
      fromEntryId: widget.entry.id,
      url: url.text,
      label: label.text.trim().isEmpty ? null : label.text.trim(),
    );
    await _loadLinks();
    widget.onChanged();
  }

  Future<void> _openLink(NotebookLink link) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (link.isUrl) {
      final String? url = link.url;
      final bool opened = url != null && await openExternalLink(url);
      if (!opened && mounted) {
        showMessage(context, l10n.linkOpenFailed);
      }
      return;
    }
    final String? targetId = link.toEntryId;
    final NotebookEntry? linked = targetId == null
        ? null
        : await widget.repository.entryById(targetId);
    if (!mounted) {
      return;
    }
    if (linked == null) {
      showMessage(context, l10n.linkOpenFailed);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotebookDetailPage(
          notebookId: linked.notebookId,
          title: linked.notebookName ?? linked.bookTitle ?? linked.text,
        ),
      ),
    );
  }

  Future<void> _editMarkerNote(Annotation annotation) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: annotation.noteText ?? '',
    );
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookEditNote),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.readerSaveNote),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    await widget.repository.updateNote(annotation.id, controller.text);
    await _load();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    Widget sectionTitle(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x4, bottom: AppSpacing.x2),
      child: Text(
        text,
        style: tokens.typography.caption.copyWith(
          color: tokens.colors.textSecondary,
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.x4,
        right: AppSpacing.x4,
        top: AppSpacing.x4,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.entry.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.body,
            ),
            sectionTitle(l10n.entryNoteSection),
            TextField(
              controller: _noteController,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: l10n.bookmarkNoteHint,
                isDense: true,
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _saveNote,
                child: Text(l10n.readerSaveNote),
              ),
            ),
            sectionTitle(l10n.entryTagsSection),
            Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x1,
              children: <Widget>[
                for (final String tag in _tags)
                  InputChip(label: Text(tag), onDeleted: () => _removeTag(tag)),
                ActionChip(
                  avatar: const Icon(LucideIcons.plus, size: 16),
                  label: Text(l10n.tagAdd),
                  onPressed: () async {
                    final String? preset = await showDialog<String>(
                      context: context,
                      builder: (BuildContext dialogContext) {
                        final TextEditingController c = TextEditingController();
                        return AlertDialog(
                          title: Text(l10n.tagAdd),
                          content: TextField(
                            controller: c,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: l10n.tagHint,
                              isDense: true,
                            ),
                          ),
                          actions: <Widget>[
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: Text(l10n.commonCancel),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(c.text),
                              child: Text(l10n.commonConfirm),
                            ),
                          ],
                        );
                      },
                    );
                    if (preset != null) {
                      await _addTag(preset);
                    }
                  },
                ),
              ],
            ),
            if (_allTags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.x1),
                child: Wrap(
                  spacing: AppSpacing.x1,
                  children: <Widget>[
                    for (final String tag in _allTags.take(12))
                      if (!_tags.contains(tag))
                        TextButton(
                          onPressed: () => _addTag(tag),
                          child: Text(tag, style: tokens.typography.caption2),
                        ),
                  ],
                ),
              ),
            sectionTitle(l10n.entryLinksSection),
            for (final NotebookLink link in _links)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  link.isUrl ? LucideIcons.link : LucideIcons.gitBranch,
                  size: AppSizes.iconVisual,
                ),
                onTap: () => _openLink(link),
                title: Text(
                  link.label ??
                      (link.isUrl ? (link.url ?? '') : (link.targetText ?? '')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.caption,
                ),
                subtitle: link.isUrl
                    ? null
                    : Text(
                        <String>[
                          if (link.targetBookTitle != null)
                            link.targetBookTitle!,
                          if (link.targetChapterTitle != null)
                            link.targetChapterTitle!,
                        ].join(' · '),
                        style: tokens.typography.caption2,
                      ),
                trailing: IconButton(
                  // 移除关联是破坏性动作：补语义标签并统一 danger 色。
                  tooltip: l10n.commonDelete,
                  icon: Icon(
                    LucideIcons.x,
                    size: 16,
                    color: tokens.colors.danger,
                  ),
                  onPressed: () async {
                    await widget.meta.removeLink(link.id);
                    await _loadLinks();
                    widget.onChanged();
                  },
                ),
              ),
            Row(
              children: <Widget>[
                TextButton.icon(
                  onPressed: _linkToEntry,
                  icon: const Icon(LucideIcons.gitBranch, size: 16),
                  label: Text(l10n.linkAddEntry),
                ),
                TextButton.icon(
                  onPressed: _linkToUrl,
                  icon: const Icon(LucideIcons.link, size: 16),
                  label: Text(l10n.linkAddUrl),
                ),
              ],
            ),
            if (_markers.isNotEmpty) ...<Widget>[
              sectionTitle(l10n.entryMarkersSection),
              for (final Annotation marker in _markers)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 10,
                    backgroundColor: tokens.colors.bgSunken,
                    child: Text(
                      '${marker.markerIndex ?? ''}',
                      style: tokens.typography.caption2,
                    ),
                  ),
                  title: Text(
                    marker.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.caption,
                  ),
                  subtitle: Text(
                    marker.noteText ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.caption2,
                  ),
                  trailing: IconButton(
                    tooltip: l10n.notebookEditNote,
                    icon: const Icon(LucideIcons.pencil, size: 16),
                    onPressed: () => _editMarkerNote(marker),
                  ),
                ),
            ],
            const SizedBox(height: AppSpacing.x4),
          ],
        ),
      ),
    );
  }
}
