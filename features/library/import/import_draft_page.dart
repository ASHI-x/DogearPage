import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 导入确认页：核对书名 / 作者 / 章节数与编码，再入库。
///
/// 解析结果先落"草稿"再确认，不直接写库（见策划书 5.4 通用流程）。
class ImportDraftPage extends StatefulWidget {
  const ImportDraftPage({
    super.key,
    required this.draft,
    required this.repository,
  });

  final BookDraft draft;
  final BookRepository repository;

  @override
  State<ImportDraftPage> createState() => _ImportDraftPageState();
}

class _ImportDraftPageState extends State<ImportDraftPage> {
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.draft.title);
    _authorController = TextEditingController(text: widget.draft.author ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = l10n.importBookTitle);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final BookDraft draft = widget.draft.copyWith(
        title: title,
        author: _authorController.text.trim(),
      );
      final Book book = await widget.repository.createBook(draft);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(book);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = l10n.libraryImportEmpty;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BookDraft draft = widget.draft;
    final DraftChapter? first = draft.chapters.isEmpty
        ? null
        : draft.chapters.first;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.importDraftTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
            AppSpacing.x4,
            AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
            AppSpacing.sectionLarge,
          ),
          children: <Widget>[
            TextField(
              controller: _titleController,
              decoration: InputDecoration(labelText: l10n.importBookTitle),
              style: tokens.typography.body,
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _authorController,
              decoration: InputDecoration(labelText: l10n.importAuthor),
              style: tokens.typography.body,
            ),
            const SizedBox(height: AppSpacing.x4),
            _InfoRow(
              label: l10n.importChapterCount,
              value: '${draft.chapterCount}',
            ),
            _InfoRow(label: l10n.importWordCount, value: '${draft.wordCount}'),
            if (draft.encoding != null)
              _InfoRow(label: l10n.importEncoding, value: draft.encoding!),
            if (draft.skipped > 0) ...<Widget>[
              const SizedBox(height: AppSpacing.x2),
              Text(
                l10n.importSkippedChapters(draft.skipped),
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
            if (draft.lossy) ...<Widget>[
              const SizedBox(height: AppSpacing.x2),
              Text(
                l10n.importLossyHint,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.danger,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.section),
            Text(l10n.importChapterPreview, style: tokens.typography.title),
            const SizedBox(height: AppSpacing.x2),
            if (first != null)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.colors.bgElev,
                  borderRadius: AppRadius.borderLarge,
                  border: Border.all(
                    color: tokens.colors.line,
                    width: AppStroke.regular,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        first.title ?? '',
                        style: tokens.typography.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        _excerpt(first.content),
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.x4),
              Text(
                _error!,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.danger,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.section),
            SizedBox(
              height: AppSizes.buttonLarge,
              child: FilledButton(
                onPressed: _saving ? null : _confirm,
                child: Text(
                  _saving ? l10n.libraryImportParsing : l10n.importConfirm,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _excerpt(String content) {
    final String flat = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    return flat.length <= 220 ? flat : '${flat.substring(0, 220)}…';
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.x1),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.x3),
          Text(value, style: tokens.typography.caption),
        ],
      ),
    );
  }
}
