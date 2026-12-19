import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/settings_listener.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 翻译设置：来源、Key、目标语言、总开关。
///
/// 默认关着；翻译会把选中的句子发给第三方，必须由用户自己打开。
class TranslatePage extends StatefulWidget {
  const TranslatePage({super.key});

  @override
  State<TranslatePage> createState() => _TranslatePageState();
}

class _TranslatePageState extends State<TranslatePage> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _regionController = TextEditingController();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    final settings = AppScope.of(context).settings;
    _keyController.text = settings.get(SettingsKeys.translateApiKey);
    _regionController.text = settings.get(SettingsKeys.translateRegion);
  }

  @override
  void dispose() {
    _keyController.dispose();
    _regionController.dispose();
    super.dispose();
  }

  Future<void> _saveKeys() async {
    final settings = AppScope.of(context).settings;
    await settings.set(
      SettingsKeys.translateApiKey,
      _keyController.text.trim(),
    );
    await settings.set(
      SettingsKeys.translateRegion,
      _regionController.text.trim(),
    );
    if (!mounted) {
      return;
    }
    showMessage(context, AppLocalizations.of(context).translateSaved);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final settings = AppScope.of(context).settings;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    // 设置写入只通知监听者，这里必须跟着重建：来源切换要立刻收起或展开 Key 区。
    return SettingsListener(
      builder: (BuildContext context) {
        final TranslateProviderSetting provider = settings.get(
          SettingsKeys.translateProvider,
        );
        final TranslateTargetSetting target = settings.get(
          SettingsKeys.translateTarget,
        );
        final bool needsKey = provider != TranslateProviderSetting.mymemory;

        return Scaffold(
          appBar: AppBar(title: Text(l10n.translateTitle)),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
              children: <Widget>[
                const SizedBox(height: AppSpacing.x6),
                ListGroup(
                  children: <Widget>[
                    SettingSwitchRow(
                      title: l10n.settingsOnlineTranslate,
                      // 隐私相关：打开后句子会发给所选来源，说明必须一直可见。
                      subtitle: l10n.settingsOnlineTranslateSubtitle,
                      value: settings.get(SettingsKeys.translateOnline),
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.translateOnline, value),
                    ),
                  ],
                ),
                SectionHeader(l10n.translateSource),
                ListGroup(
                  children: <Widget>[
                    ChoiceRow(
                      label: l10n.translateProviderMyMemory,
                      selected: provider == TranslateProviderSetting.mymemory,
                      onTap: () => settings.set(
                        SettingsKeys.translateProvider,
                        TranslateProviderSetting.mymemory,
                      ),
                    ),
                    ChoiceRow(
                      label: l10n.translateProviderDeepL,
                      selected: provider == TranslateProviderSetting.deepl,
                      onTap: () => settings.set(
                        SettingsKeys.translateProvider,
                        TranslateProviderSetting.deepl,
                      ),
                    ),
                    ChoiceRow(
                      label: l10n.translateProviderAzure,
                      selected: provider == TranslateProviderSetting.azure,
                      onTap: () => settings.set(
                        SettingsKeys.translateProvider,
                        TranslateProviderSetting.azure,
                      ),
                    ),
                  ],
                ),
                if (needsKey) ...<Widget>[
                  SectionHeader(l10n.translateApiKeySection),
                  ListGroup(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            TextField(
                              controller: _keyController,
                              obscureText: true,
                              autocorrect: false,
                              enableSuggestions: false,
                              style: tokens.typography.body,
                              decoration: InputDecoration(
                                labelText: l10n.translateApiKey,
                                hintText: l10n.translateApiKeyHint,
                                isDense: true,
                              ),
                            ),
                            if (provider == TranslateProviderSetting.azure)
                              ...[
                                const SizedBox(height: AppSpacing.x3),
                                TextField(
                                  controller: _regionController,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  style: tokens.typography.body,
                                  decoration: InputDecoration(
                                    labelText: l10n.translateRegion,
                                    hintText: l10n.translateRegionHint,
                                    isDense: true,
                                  ),
                                ),
                              ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  SizedBox(
                    height: AppSizes.buttonLarge,
                    child: FilledButton(
                      onPressed: _saveKeys,
                      child: Text(l10n.translateSave),
                    ),
                  ),
                ],
                SectionHeader(l10n.translateTarget),
                ListGroup(
                  children: <Widget>[
                    for (final TranslateTargetSetting option
                        in TranslateTargetSetting.values)
                      ChoiceRow(
                        label: _targetLabel(l10n, option),
                        selected: target == option,
                        onTap: () =>
                            settings.set(SettingsKeys.translateTarget, option),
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

  /// 目标语言的显示名。语言名用各自写法，不翻译。
  String _targetLabel(AppLocalizations l10n, TranslateTargetSetting value) {
    return switch (value) {
      TranslateTargetSetting.zh => l10n.translateTargetZh,
      TranslateTargetSetting.en => l10n.translateTargetEn,
      TranslateTargetSetting.ja => '日本語',
      TranslateTargetSetting.ko => '한국어',
      TranslateTargetSetting.fr => 'Français',
      TranslateTargetSetting.de => 'Deutsch',
      TranslateTargetSetting.es => 'Español',
      TranslateTargetSetting.ru => 'Русский',
    };
  }
}
