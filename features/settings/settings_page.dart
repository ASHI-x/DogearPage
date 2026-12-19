import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/router.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_section_header.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/library/recently_deleted_page.dart';
import 'package:dogearpage/features/settings/background_page.dart';
import 'package:dogearpage/features/settings/clear_cache_action.dart';
import 'package:dogearpage/features/settings/settings_listener.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 设置：外观与语言、阅读、翻译与资源、数据、关于。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final settings = AppScope.of(context).settings;

    // 设置写入只通知监听者，这里必须跟着重建，否则副标题停在旧值上。
    return SettingsListener(
      builder: (BuildContext context) {
        final ThemeModeSetting themeMode = settings.get(SettingsKeys.themeMode);
        final bool highContrast = settings.get(SettingsKeys.highContrast);
        final InterfaceLanguage language = settings.get(
          SettingsKeys.interfaceLanguage,
        );

        final String themeLabel = switch (themeMode) {
          ThemeModeSetting.system => l10n.settingsThemeModeSystem,
          ThemeModeSetting.light => l10n.settingsThemeModeLight,
          ThemeModeSetting.dark => l10n.settingsThemeModeDark,
        };
        final String languageLabel = switch (language) {
          InterfaceLanguage.system => l10n.settingsLanguageSystem,
          InterfaceLanguage.zh => l10n.settingsLanguageZh,
          InterfaceLanguage.en => l10n.settingsLanguageEn,
        };

        return Scaffold(
          appBar: AppBar(title: Text(l10n.settingsTitle)),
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
                const SizedBox(height: AppSpacing.section),
                AppSectionHeader(l10n.settingsSectionAppearance),
                ListGroup(
                  children: <Widget>[
                    AppListTile(
                      title: l10n.settingsThemeMode,
                      subtitle: themeLabel,
                      leading: const Icon(
                        LucideIcons.palette,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.appearance),
                    ),
                    SettingSwitchRow(
                      title: l10n.settingsHighContrast,
                      // 高对比会改掉阴影与半透明，副标题说明它到底做什么。
                      subtitle: l10n.settingsHighContrastSubtitle,
                      value: highContrast,
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.highContrast, value),
                    ),
                    AppListTile(
                      title: l10n.settingsUiLanguage,
                      subtitle: languageLabel,
                      leading: const Icon(
                        LucideIcons.languages,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.language),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                AppSectionHeader(l10n.settingsSectionReading),
                ListGroup(
                  children: <Widget>[
                    AppListTile(
                      title: l10n.settingsReaderDefaults,
                      leading: const Icon(
                        LucideIcons.type,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.reader),
                    ),
                    AppListTile(
                      title: l10n.readerBackground,
                      leading: const Icon(
                        LucideIcons.image,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const BackgroundPage(),
                        ),
                      ),
                    ),
                    AppListTile(
                      title: l10n.reviewSettingsTitle,
                      leading: const Icon(
                        LucideIcons.gauge,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.review),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                AppSectionHeader(l10n.settingsSectionTranslatePacks),
                ListGroup(
                  children: <Widget>[
                    SettingSwitchRow(
                      title: l10n.settingsOnlineTranslate,
                      // 打开后会把正文句子发给第三方：隐私说明必须显示。
                      subtitle: l10n.settingsOnlineTranslateSubtitle,
                      value: settings.get(SettingsKeys.translateOnline),
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.translateOnline, value),
                    ),
                    AppListTile(
                      title: l10n.translateTitle,
                      leading: const Icon(
                        LucideIcons.settings2,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.translate),
                    ),
                    AppListTile(
                      title: l10n.packsTitle,
                      leading: const Icon(
                        LucideIcons.package,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.packs),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                AppSectionHeader(l10n.settingsSectionData),
                ListGroup(
                  children: <Widget>[
                    SettingSwitchRow(
                      title: l10n.statsTitle,
                      value: settings.get(SettingsKeys.statisticsEnabled),
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.statisticsEnabled, value),
                    ),
                    AppListTile(
                      title: l10n.settingsImportExport,
                      leading: const Icon(
                        LucideIcons.database,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.backup),
                    ),
                    AppListTile(
                      title: l10n.statsTitle,
                      leading: const Icon(
                        LucideIcons.barChart3,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.stats),
                    ),
                    AppListTile(
                      title: l10n.libraryRecentlyDeleted,
                      leading: const Icon(
                        LucideIcons.history,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      // 恢复页是本页的子页面，直接用 MaterialPageRoute 压栈，
                      // 不进命名路由表（路由表不在本次改动范围内）。
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const RecentlyDeletedPage(),
                        ),
                      ),
                    ),
                    AppListTile(
                      title: l10n.settingsClearCache,
                      leading: const Icon(
                        LucideIcons.trash2,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () => confirmClearCache(context),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.section),
                AppSectionHeader(l10n.settingsSectionAbout),
                ListGroup(
                  children: <Widget>[
                    AppListTile(
                      title: l10n.settingsAbout,
                      leading: const Icon(
                        LucideIcons.info,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.about),
                    ),
                    AppListTile(
                      title: l10n.settingsUsage,
                      leading: const Icon(
                        LucideIcons.fileText,
                        size: AppSizes.iconVisual,
                      ),
                      trailing: const Icon(
                        LucideIcons.chevronRight,
                        size: AppSizes.iconVisual,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed(AppRoutes.usage),
                    ),
                    AppListTile(
                      title: l10n.aboutThirdParty,
                      leading: const Icon(
                        LucideIcons.shield,
                        size: AppSizes.iconVisual,
                      ),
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
      },
    );
  }
}
