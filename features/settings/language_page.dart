import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/settings_listener.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 界面语言：跟随系统 / 简体中文 / English。
class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final settings = AppScope.of(context).settings;

    // 设置写入只通知监听者，这里必须跟着重建，否则单选圈停在旧值上。
    return SettingsListener(
      builder: (BuildContext context) {
        final InterfaceLanguage current = settings.get(
          SettingsKeys.interfaceLanguage,
        );

        return Scaffold(
          appBar: AppBar(title: Text(l10n.languageTitle)),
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
                const SizedBox(height: AppSpacing.x6),
                ListGroup(
                  children: <Widget>[
                    ChoiceRow(
                      label: l10n.settingsLanguageSystem,
                      selected: current == InterfaceLanguage.system,
                      onTap: () => settings.set(
                        SettingsKeys.interfaceLanguage,
                        InterfaceLanguage.system,
                      ),
                    ),
                    ChoiceRow(
                      label: l10n.settingsLanguageZh,
                      selected: current == InterfaceLanguage.zh,
                      onTap: () => settings.set(
                        SettingsKeys.interfaceLanguage,
                        InterfaceLanguage.zh,
                      ),
                    ),
                    ChoiceRow(
                      label: l10n.settingsLanguageEn,
                      selected: current == InterfaceLanguage.en,
                      onTap: () => settings.set(
                        SettingsKeys.interfaceLanguage,
                        InterfaceLanguage.en,
                      ),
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
