import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 编辑一章正文。
///
/// 保存后本章的字符偏移会变，已有标注与书签仍按旧偏移锚定，
/// 因此保存前给出明确提示。
class ChapterEditPage extends StatefulWidget {
  const ChapterEditPage({
    super.key,
    required this.repository,
    required this.chapter,
  });

  final BookRepository repository;
  final Chapter chapter;

  @override
  State<ChapterEditPage> createState() => _ChapterEditPageState();
}

class _ChapterEditPageState extends State<ChapterEditPage> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final String text = await widget.repository.readChapterText(widget.chapter);
    if (!mounted) {
      return;
    }
    _controller.text = text;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      await widget.repository.updateChapterText(
        widget.chapter,
        _controller.text,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.chapterEditFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.chapter.displayTitle),
        actions: <Widget>[
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: Text(l10n.chapterEditSave),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const SizedBox.shrink()
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.x3,
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.sectionLarge,
                ),
                children: <Widget>[
                  Text(
                    l10n.chapterEditHint,
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textTertiary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  TextField(
                    controller: _controller,
                    minLines: 20,
                    maxLines: 200,
                    style: tokens.typography.body,
                    decoration: const InputDecoration(isDense: true),
                  ),
                ],
              ),
      ),
    );
  }
}
