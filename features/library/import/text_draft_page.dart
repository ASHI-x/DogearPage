import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/text/chapter_splitter.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 新建文本：自己写一段（或粘贴一段）文字，直接存成一本书，随时还能回来改。
class TextDraftPage extends StatefulWidget {
  const TextDraftPage({super.key});

  @override
  State<TextDraftPage> createState() => _TextDraftPageState();
}

class _TextDraftPageState extends State<TextDraftPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _authorController = TextEditingController();
  final TextEditingController _textController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final BookRepository? repository = AppScope.of(context).books;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String text = _textController.text.trim();
    if (repository == null) {
      showMessage(context, l10n.libraryImportUnavailable);
      return;
    }
    if (text.isEmpty) {
      showMessage(context, l10n.textDraftEmpty);
      return;
    }
    final String title = _titleController.text.trim().isEmpty
        ? l10n.textDraftDefaultTitle
        : _titleController.text.trim();
    final String author = _authorController.text.trim();
    setState(() => _busy = true);
    try {
      final List<DraftChapter> chapters = const ChapterSplitter().split(text);
      final Book book = await repository.createBook(
        BookDraft(
          title: title,
          author: author.isEmpty ? null : author,
          format: 'txt',
          chapters: chapters.isEmpty
              ? <DraftChapter>[DraftChapter(title: title, content: text)]
              : chapters,
        ),
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(book);
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.textDraftFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.textDraftTitle),
        actions: <Widget>[
          TextButton(
            key: const Key('textDraftSave'),
            onPressed: _busy ? null : _save,
            child: Text(l10n.textDraftSave),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
          children: <Widget>[
            const SizedBox(height: AppSpacing.x4),
            Text(
              l10n.textDraftHint,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            Text(
              l10n.ocrBookTitle,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            TextField(
              key: const Key('textDraftTitleField'),
              controller: _titleController,
              style: tokens.typography.body,
              decoration: InputDecoration(
                hintText: l10n.textDraftTitleHint,
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            Text(
              l10n.importAuthor,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            TextField(
              key: const Key('textDraftAuthorField'),
              controller: _authorController,
              style: tokens.typography.body,
              decoration: const InputDecoration(isDense: true),
            ),
            const SizedBox(height: AppSpacing.x4),
            Text(
              l10n.textDraftContent,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            TextField(
              key: const Key('textDraftContentField'),
              controller: _textController,
              minLines: 12,
              maxLines: 40,
              style: tokens.typography.body,
              decoration: InputDecoration(
                hintText: l10n.textDraftContentHint,
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
