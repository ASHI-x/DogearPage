import 'dart:async';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/background_page.dart';
import 'package:dogearpage/features/settings/reader_preview.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 行内备注字号：11–18，步进 1。与正文字号分开，默认在设置键里。
const double _noteInlineSizeMin = 11;
const double _noteInlineSizeMax = 18;
const double _noteInlineSizeStep = 1;

/// 阅读默认值：字号、行距、页边距、字体、阅读方式与背景入口。
///
/// 数值范围只从 [ReaderDefaults] 取；拖动时只改本地状态，
/// 抬手（`onChangeEnd`）才落库，避免一次拖动写几十行设置。
/// 预览固定在页面顶部，其余控件按分组折叠并可滚动。
class ReaderSettingsPage extends StatelessWidget {
  const ReaderSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final SettingsRepository settings = AppScope.of(context).settings;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    // 设置写入后要重建页面，否则单选圈、数值、背景名与预览都停在旧值上。
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) {
        final ReadingFlow flow = settings.get(SettingsKeys.readerFlow);
        final ReaderFontSetting font = settings.get(SettingsKeys.readerFont);
        final ReaderBackgroundSetting background = settings.get(
          SettingsKeys.readerBackground,
        );
        final String browserHomePage = settings
            .get(SettingsKeys.browserHomePage)
            .trim();
        return Scaffold(
          appBar: AppBar(title: Text(l10n.settingsReaderDefaults)),
          body: SafeArea(
            top: false,
            child: Column(
              children: <Widget>[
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
                    padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
                    children: <Widget>[
                      CollapsibleSection(
                        title: l10n.settingsSectionReading,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _SettingSlider(
                              settings: settings,
                              settingKey: SettingsKeys.readerFontSize,
                              title: l10n.readerSettingsFontSize,
                              min: ReaderDefaults.fontSizeMin,
                              max: ReaderDefaults.fontSizeMax,
                              step: ReaderDefaults.fontSizeStep,
                              label: (double value) => value.toStringAsFixed(0),
                            ),
                            _SettingSlider(
                              settings: settings,
                              settingKey: SettingsKeys.readerLineHeight,
                              title: l10n.readerSettingsLineHeight,
                              min: ReaderDefaults.lineHeightMin,
                              max: ReaderDefaults.lineHeightMax,
                              step: ReaderDefaults.lineHeightStep,
                              label: (double value) => value.toStringAsFixed(2),
                            ),
                            _SettingSlider(
                              settings: settings,
                              settingKey: SettingsKeys.readerMargin,
                              title: l10n.readerSettingsMargin,
                              min: ReaderDefaults.marginMin,
                              max: ReaderDefaults.marginMax,
                              step: 2,
                              label: (double value) => value.toStringAsFixed(0),
                            ),
                          ],
                        ),
                      ),
                      CollapsibleSection(
                        title: l10n.readerSettingsFont,
                        initiallyExpanded: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            ListGroup(
                              children: <Widget>[
                                ChoiceRow(
                                  label: l10n.readerFontInter,
                                  selected: font == ReaderFontSetting.inter,
                                  onTap: () => settings.set(
                                    SettingsKeys.readerFont,
                                    ReaderFontSetting.inter,
                                  ),
                                ),
                                ChoiceRow(
                                  label: l10n.readerFontSerif,
                                  selected: font == ReaderFontSetting.serif,
                                  onTap: () => settings.set(
                                    SettingsKeys.readerFont,
                                    ReaderFontSetting.serif,
                                  ),
                                ),
                              ],
                            ),
                            // 行内备注跟正文分开调：正文放大时旁注仍保持克制。
                            _SettingSlider(
                              key: const ValueKey<String>(
                                'reader-note-inline-size-slider',
                              ),
                              settings: settings,
                              settingKey: SettingsKeys.readerNoteInlineSize,
                              title: l10n.readerNoteInlineSize,
                              min: _noteInlineSizeMin,
                              max: _noteInlineSizeMax,
                              step: _noteInlineSizeStep,
                              label: (double value) => value.toStringAsFixed(0),
                            ),
                          ],
                        ),
                      ),
                      CollapsibleSection(
                        title: l10n.readerSettingsFlow,
                        initiallyExpanded: false,
                        child: ListGroup(
                          children: <Widget>[
                            ChoiceRow(
                              label: l10n.readerSettingsFlowScroll,
                              selected: flow == ReadingFlow.scroll,
                              onTap: () => settings.set(
                                SettingsKeys.readerFlow,
                                ReadingFlow.scroll,
                              ),
                            ),
                            ChoiceRow(
                              label: l10n.readerSettingsFlowPage,
                              selected: flow == ReadingFlow.page,
                              onTap: () => settings.set(
                                SettingsKeys.readerFlow,
                                ReadingFlow.page,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CollapsibleSection(
                        title: l10n.browserOpenMode,
                        initiallyExpanded: false,
                        child: ListGroup(
                          children: <Widget>[
                            ChoiceRow(
                              label: l10n.browserOpenEmbedded,
                              selected:
                                  settings.get(SettingsKeys.browserOpenMode) ==
                                  BrowserOpenMode.embedded,
                              onTap: () => settings.set(
                                SettingsKeys.browserOpenMode,
                                BrowserOpenMode.embedded,
                              ),
                            ),
                            ChoiceRow(
                              label: l10n.browserOpenExternal,
                              selected:
                                  settings.get(SettingsKeys.browserOpenMode) ==
                                  BrowserOpenMode.external,
                              onTap: () => settings.set(
                                SettingsKeys.browserOpenMode,
                                BrowserOpenMode.external,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // 浏览器主页：点开弹框改网址，弹框里可一键恢复默认。
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x2),
                        child: ListGroup(
                          children: <Widget>[
                            AppListTile(
                              key: const ValueKey<String>(
                                'browser-home-page-tile',
                              ),
                              title: l10n.browserHomePage,
                              subtitle: browserHomePage.isEmpty
                                  ? l10n.browserHomePageUnset
                                  : browserHomePage,
                              trailing: const Icon(
                                LucideIcons.chevronRight,
                                size: AppSizes.iconVisual,
                              ),
                              onTap: () {
                                unawaited(
                                  _editBrowserHomePage(context, settings, l10n),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      // 背景已独立成页，这里只留一行入口；副标题是当前背景名。
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.section),
                        child: ListGroup(
                          children: <Widget>[
                            AppListTile(
                              title: l10n.readerBackground,
                              subtitle: readerBackgroundLabel(background, l10n),
                              trailing: const Icon(
                                LucideIcons.chevronRight,
                                size: AppSizes.iconVisual,
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const BackgroundPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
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

/// 浏览器主页编辑框：保存输入内容（允许清空）、一键恢复默认，取消不改设置。
Future<void> _editBrowserHomePage(
  BuildContext context,
  SettingsRepository settings,
  AppLocalizations l10n,
) async {
  final AppTokens tokens = context.tokens;
  String draft = settings.get(SettingsKeys.browserHomePage);
  final String? result = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(l10n.browserHomePage),
      content: SizedBox(
        width: AppSizes.bubbleMaxWidth,
        child: TextFormField(
          key: const ValueKey<String>('browser-home-page-field'),
          initialValue: draft,
          autofocus: true,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          style: tokens.typography.body,
          decoration: InputDecoration(
            hintText: l10n.browserUrlHint,
            border: const OutlineInputBorder(
              borderRadius: AppRadius.borderLarge,
            ),
          ),
          onChanged: (String value) => draft = value,
          onFieldSubmitted: (String value) {
            Navigator.of(dialogContext).pop(value);
          },
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('browser-home-page-reset'),
          onPressed: () {
            Navigator.of(dialogContext)
                .pop(SettingsKeys.browserHomePageDefault);
          },
          child: Text(l10n.browserHomePageReset),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('browser-home-page-save'),
          onPressed: () => Navigator.of(dialogContext).pop(draft),
          child: Text(l10n.browserSave),
        ),
      ],
    ),
  );
  if (result != null) {
    await settings.set(SettingsKeys.browserHomePage, result.trim());
  }
}

/// 数值设置：标题 + 当前值 + 滑杆。
class _SettingSlider extends StatefulWidget {
  const _SettingSlider({
    super.key,
    required this.settings,
    required this.settingKey,
    required this.title,
    required this.min,
    required this.max,
    required this.step,
    required this.label,
  });

  final SettingsRepository settings;
  final SettingKey<double> settingKey;
  final String title;
  final double min;
  final double max;
  final double step;
  final String Function(double value) label;

  @override
  State<_SettingSlider> createState() => _SettingSliderState();
}

class _SettingSliderState extends State<_SettingSlider> {
  /// 拖动中的临时值；为空时显示设置里的值。
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final double stored = widget.settings.get(widget.settingKey);
    final double value = (_dragging ?? stored).clamp(widget.min, widget.max);
    final int divisions = ((widget.max - widget.min) / widget.step)
        .round()
        .clamp(1, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x2,
            AppSpacing.x4,
            AppSpacing.x2,
            AppSpacing.x1,
          ),
          child: Row(
            children: <Widget>[
              Text(
                widget.title,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                widget.label(value),
                style: tokens.typography.body.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
        ListGroup(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
              child: Semantics(
                label: widget.title,
                value: widget.label(value),
                child: Slider(
                  value: value,
                  min: widget.min,
                  max: widget.max,
                  divisions: divisions,
                  label: widget.label(value),
                  onChanged: (double next) => setState(() => _dragging = next),
                  onChangeEnd: (double next) {
                    setState(() => _dragging = null);
                    widget.settings.set(widget.settingKey, next);
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
