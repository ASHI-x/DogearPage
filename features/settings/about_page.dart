import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/build_info.dart';
import 'package:dogearpage/app/router.dart';
import 'package:dogearpage/core/utils/external_link.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 关于：版本、项目地址、作者、数据目录与开源许可。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final String dataPath = AppScope.of(context).paths.displayPath;

    Future<void> copy(String value, String hint) async {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(hint), duration: const Duration(seconds: 2)),
      );
    }

    Future<void> open(String url) async {
      final bool opened = await openExternalLink(url);
      if (!opened && context.mounted) {
        showMessage(context, l10n.linkOpenFailed);
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
            0,
            AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
            AppSpacing.sectionLarge,
          ),
          children: <Widget>[
            SectionHeader(l10n.aboutSectionInfo),
            ListGroup(
              children: <Widget>[
                AppListTile(
                  title: l10n.aboutVersion,
                  trailing: const _Value(BuildInfo.version),
                ),
                AppListTile(
                  title: l10n.aboutProjectHome,
                  trailing: const _Value('github.com/ASHI-x/DogearPage'),
                  onTap: () => open('https://github.com/ASHI-x/DogearPage'),
                ),
                AppListTile(
                  title: l10n.aboutAuthor,
                  trailing: const _Value('github.com/ASHI-x'),
                  onTap: () => open('https://github.com/ASHI-x'),
                ),
                AppListTile(
                  title: l10n.aboutDataPath,
                  trailing: _Value(dataPath, maxWidth: 220),
                  onTap: () => copy(dataPath, l10n.aboutCopied),
                ),
              ],
            ),
            SectionHeader(l10n.aboutSectionResources),
            ListGroup(
              children: <Widget>[
                AppListTile(
                  title: l10n.aboutThirdParty,
                  trailing: const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconVisual,
                  ),
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.licenses),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 行尾取值：右对齐，超长省略。
class _Value extends StatelessWidget {
  const _Value(this.text, {this.maxWidth});

  final String text;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth ?? 200),
      child: Text(
        text,
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.typography.body.copyWith(
          color: tokens.colors.textSecondary,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
