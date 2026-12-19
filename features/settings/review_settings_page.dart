import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/settings_listener.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 复习设置：每日新词上限、每日复习上限、简单模式。
class ReviewSettingsPage extends StatelessWidget {
  const ReviewSettingsPage({super.key});

  static const List<int> newOptions = <int>[10, 20, 50, 0];
  static const List<int> reviewOptions = <int>[50, 100, 200, 0];

  /// 档位 + 库里的当前值。
  ///
  /// 旧版本或手工写进来的 30 不在固定档位里，直接按档位渲染会「全不选中」，
  /// 用户既看不出当前上限、也没法再选回它；这里把当前值补成一个档位。
  /// 0 表示「不限」，固定排最后。
  static List<int> optionsFor(List<int> options, int current) {
    if (options.contains(current)) {
      return options;
    }
    final List<int> merged = <int>[
      for (final int option in options)
        if (option != 0) option,
      current,
    ]..sort();
    return <int>[...merged, 0];
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final settings = AppScope.of(context).settings;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    String label(int value) => value == 0 ? l10n.reviewUnlimited : '$value';

    // 设置写入只通知监听者，这里必须跟着重建，否则单选圈与开关停在旧值上。
    return SettingsListener(
      builder: (BuildContext context) {
        final int dailyNew = settings.get(SettingsKeys.reviewDailyNew);
        final int dailyReview = settings.get(SettingsKeys.reviewDailyReview);

        return Scaffold(
          appBar: AppBar(title: Text(l10n.reviewSettingsTitle)),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
              children: <Widget>[
                SectionHeader(l10n.reviewDailyNew),
                ListGroup(
                  children: <Widget>[
                    for (final int option in optionsFor(newOptions, dailyNew))
                      ChoiceRow(
                        label: label(option),
                        selected: dailyNew == option,
                        onTap: () =>
                            settings.set(SettingsKeys.reviewDailyNew, option),
                      ),
                  ],
                ),
                SectionHeader(l10n.reviewDailyReview),
                ListGroup(
                  children: <Widget>[
                    for (final int option in optionsFor(
                      reviewOptions,
                      dailyReview,
                    ))
                      ChoiceRow(
                        label: label(option),
                        selected: dailyReview == option,
                        onTap: () => settings.set(
                          SettingsKeys.reviewDailyReview,
                          option,
                        ),
                      ),
                  ],
                ),
                SectionHeader(l10n.settingsSectionReview),
                ListGroup(
                  children: <Widget>[
                    SettingSwitchRow(
                      title: l10n.reviewSimpleMode,
                      // 简单模式只改评分档位；是否显示出处句是另一个开关。
                      subtitle: l10n.reviewSimpleModeSubtitle,
                      value: settings.get(SettingsKeys.reviewSimpleMode),
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.reviewSimpleMode, value),
                    ),
                    SettingSwitchRow(
                      title: l10n.reviewShowSource,
                      subtitle: l10n.reviewShowSourceSubtitle,
                      value: settings.get(SettingsKeys.reviewShowSource),
                      onChanged: (bool value) =>
                          settings.set(SettingsKeys.reviewShowSource, value),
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
