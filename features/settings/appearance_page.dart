import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/reader_preview.dart';
import 'package:dogearpage/features/settings/settings_listener.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 主题：三选一单选 + 高对比度。
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final settings = AppScope.of(context).settings;

    // 设置写入只通知监听者，这里必须跟着重建，否则单选圈与开关停在旧值上。
    return SettingsListener(
      builder: (BuildContext context) {
        final ThemeModeSetting current = settings.get(SettingsKeys.themeMode);
        final bool highContrast = settings.get(SettingsKeys.highContrast);

        final double horizontal = AppSpacing.pageHorizontal(
          isDesktop: tokens.isDesktop,
        );
        return Scaffold(
          appBar: AppBar(title: Text(l10n.appearanceTitle)),
          body: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
                // 外观页也给一张正文预览：换主题或背景后立刻能看到排版效果。
                // 预览固定，主题与高对比选项在下方滚动。
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    AppSpacing.x4,
                    horizontal,
                    0,
                  ),
                  child: ReaderPreview(settings: settings),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      0,
                      horizontal,
                      AppSpacing.sectionLarge,
                    ),
                    children: <Widget>[
                      SectionHeader(l10n.appearanceModeSection),
                      ListGroup(
                        children: <Widget>[
                          for (final ThemeModeSetting mode
                              in ThemeModeSetting.values)
                            ChoiceRow(
                              label: switch (mode) {
                                ThemeModeSetting.system =>
                                  l10n.settingsThemeModeSystem,
                                ThemeModeSetting.light =>
                                  l10n.settingsThemeModeLight,
                                ThemeModeSetting.dark =>
                                  l10n.settingsThemeModeDark,
                              },
                              selected: mode == current,
                              onTap: () =>
                                  settings.set(SettingsKeys.themeMode, mode),
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.x1,
                          AppSpacing.x2,
                          AppSpacing.x1,
                          0,
                        ),
                        child: Text(
                          l10n.appearanceModeSubtitle,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                      SectionHeader(l10n.appearanceHighContrastSection),
                      ListGroup(
                        children: <Widget>[
                          SettingSwitchRow(
                            title: l10n.settingsHighContrast,
                            value: highContrast,
                            onChanged: (bool value) =>
                                settings.set(SettingsKeys.highContrast, value),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
