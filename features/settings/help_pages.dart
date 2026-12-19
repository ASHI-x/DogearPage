import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/library/builtin_manual.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/features/settings/license_detail_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 使用说明入口：把内置说明导入成一本书，再用阅读页打开。
///
/// 说明本身是一本书，用户可以在「编辑书籍」里改正文、加章节；重复点击只会
/// 回到同一本书。旧的静态使用说明页已删除，避免误接回旧样式。
class UsageManualPage extends StatefulWidget {
  const UsageManualPage({super.key});

  @override
  State<UsageManualPage> createState() => _UsageManualPageState();
}

class _UsageManualPageState extends State<UsageManualPage> {
  Future<Book>? _future;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _future = _openManual();
  }

  Future<Book> _openManual() async {
    final BookRepository? repository = AppScope.of(context).books;
    if (repository == null) {
      throw StateError('书库不可用');
    }
    final services = AppScope.of(context);
    final Book book = await ensureManualBook(
      repository,
      services.clock,
      annotations: services.annotations,
      bookmarks: services.bookmarks,
    );
    if (mounted) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => ReaderPage(bookId: book.id)),
      );
    }
    return book;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.usageTitle)),
      body: SafeArea(
        top: false,
        child: FutureBuilder<Book>(
          future: _future,
          builder: (BuildContext context, AsyncSnapshot<Book> snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.x6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.readerLoadFailed,
                        textAlign: TextAlign.center,
                        style: tokens.typography.body,
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      TextButton(
                        onPressed: () => setState(() {
                          _future = _openManual();
                        }),
                        child: Text(l10n.commonRetry),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Center(
              child: SizedBox(
                width: 160,
                child: LinearProgressIndicator(
                  minHeight: AppStroke.progressBar,
                  backgroundColor: tokens.colors.line,
                  color: tokens.colors.accent,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 开源许可：按「本应用 → 内置词典 → 模型 → OCR → 字体 → 在线服务」排序。
class LicensesPage extends StatelessWidget {
  const LicensesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    final List<_LicenseEntry> entries = <_LicenseEntry>[
      _LicenseEntry(
        title: l10n.licenseApp,
        body: l10n.licenseAppBody,
        assetPath: 'assets/licenses/AGPL-3.0.txt',
        externalLink: 'https://www.gnu.org/licenses/agpl-3.0.txt',
      ),
      _LicenseEntry(
        title: l10n.licenseDict,
        body: l10n.licenseDictBody,
        assetPath: 'assets/licenses/CC-BY-SA-4.0.txt',
        externalLink: 'https://creativecommons.org/licenses/by-sa/4.0/',
      ),
      _LicenseEntry(title: l10n.licenseModels, body: l10n.licenseModelsBody),
      _LicenseEntry(
        title: l10n.licenseOcr,
        body: l10n.licenseOcrBody,
        externalLink: 'https://developers.google.com/ml-kit/terms',
      ),
      _LicenseEntry(
        title: l10n.licenseFonts,
        body: l10n.licenseFontsBody,
        assetPath: 'assets/licenses/OFL-1.1.txt',
        externalLink: 'https://openfontlicense.org',
      ),
      _LicenseEntry(
        title: l10n.licenseOnline,
        body: l10n.licenseOnlineBody,
        externalLink: 'https://mymemory.translated.net/doc/spec.php',
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutThirdParty)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            AppSpacing.section,
            horizontal,
            AppSpacing.sectionLarge,
          ),
          children: <Widget>[
            ListGroup(
              children: <Widget>[
                for (final _LicenseEntry entry in entries)
                  AppListTile(
                    title: entry.title,
                    trailing: Icon(
                      LucideIcons.chevronRight,
                      size: AppSizes.iconVisual,
                      color: tokens.colors.textTertiary,
                    ),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => LicenseDetailPage(
                          title: entry.title,
                          description: entry.body,
                          assetPath: entry.assetPath,
                          externalLink: entry.externalLink,
                        ),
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
}

/// 许可列表的一行：说明文案、随包原文资产与官方链接均可选。
class _LicenseEntry {
  const _LicenseEntry({
    required this.title,
    required this.body,
    this.assetPath,
    this.externalLink,
  });

  final String title;
  final String body;
  final String? assetPath;
  final String? externalLink;
}
