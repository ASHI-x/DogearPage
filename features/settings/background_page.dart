import 'dart:io';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/reader/reader_look.dart';
import 'package:dogearpage/features/settings/reader_preview.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// 色块热区尺寸：视觉 24×24，热区放大到 32×32。
const double _swatchTapTarget = 32;

/// 已选背景图片文件名的最大显示宽度。
const double _fileNameMaxWidth = 160;

/// 自定义背景色的固定饱和度：背景色过艳会压住正文，只开放色相与明度。
const double _customSaturation = 0.3;

/// 正文可读的最低对比度（WCAG AA 正文 4.5:1）。
const double _minContrast = 4.5;

/// 自定义背景色明度范围。
const double _customValueMin = 0.2;
const double _customValueMax = 0.95;

/// 阅读背景：颜色预设、自定义色、材质与背景图片。
///
/// 从阅读设置页独立成页；预览固定在页面顶部，色块、材质与图片在下方滚动。
class BackgroundPage extends StatefulWidget {
  const BackgroundPage({super.key});

  @override
  State<BackgroundPage> createState() => _BackgroundPageState();
}

class _BackgroundPageState extends State<BackgroundPage> {
  /// 自定义色拖动中的临时值：只喂预览，不写库。
  ///
  /// 每帧写库会带来拖动掉帧与 WAL 膨胀；这里滑杆只改本地态，抬手与确认时
  /// 才各落库一次。预览靠这个 draft 保持实时。
  final ValueNotifier<Color?> _customDraft = ValueNotifier<Color?>(null);

  @override
  void dispose() {
    _customDraft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final SettingsRepository settings = AppScope.of(context).settings;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    // 色块选中态、材质单选圈与图片文件名都要跟着设置写入刷新。
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) {
        final ReaderTextureSetting texture = settings.get(
          SettingsKeys.readerTexture,
        );
        return Scaffold(
          appBar: AppBar(title: Text(l10n.readerBackground)),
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
                  // ReaderPreview 自己监听设置，色块/纸纹/图片改动会立即反映；
                  // 自定义色拖动中的临时色通过 draft 喂进去，不等落库。
                  child: ReaderPreview(
                    settings: settings,
                    customColorDraft: _customDraft,
                  ),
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
                      SectionHeader(l10n.settingsSectionReaderBackground),
                      _BackgroundSwatches(
                        settings: settings,
                        customColorDraft: _customDraft,
                      ),
                      SectionHeader(l10n.readerTexture),
                      ListGroup(
                        children: <Widget>[
                          ChoiceRow(
                            label: l10n.readerTextureNone,
                            selected: texture == ReaderTextureSetting.none,
                            onTap: () => settings.set(
                              SettingsKeys.readerTexture,
                              ReaderTextureSetting.none,
                            ),
                          ),
                          ChoiceRow(
                            label: l10n.readerTexturePaper,
                            selected: texture == ReaderTextureSetting.paper,
                            onTap: () => settings.set(
                              SettingsKeys.readerTexture,
                              ReaderTextureSetting.paper,
                            ),
                          ),
                        ],
                      ),
                      _BackgroundImageGroup(settings: settings),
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

/// 背景色块行 + 当前选择说明。
class _BackgroundSwatches extends StatelessWidget {
  const _BackgroundSwatches({
    required this.settings,
    required this.customColorDraft,
  });

  final SettingsRepository settings;
  final ValueNotifier<Color?> customColorDraft;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final ReaderBackgroundSetting current = settings.get(
      SettingsKeys.readerBackground,
    );
    final Color custom = Color(
      customColorDraft.value?.toARGB32() ??
          settings.get(SettingsKeys.readerBackgroundColor),
    );

    Widget swatch(ReaderBackgroundSetting setting, Color color, String label) {
      return _BackgroundSwatch(
        color: color,
        label: label,
        selected: current == setting,
        onTap: () => settings.set(SettingsKeys.readerBackground, setting),
      );
    }

    return ListGroup(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: AppSpacing.x2,
                runSpacing: AppSpacing.x2,
                children: <Widget>[
                  swatch(
                    ReaderBackgroundSetting.theme,
                    tokens.colors.bg,
                    l10n.readerBackgroundTheme,
                  ),
                  swatch(
                    ReaderBackgroundSetting.paper,
                    ReaderLook.paper,
                    l10n.readerBackgroundPaper,
                  ),
                  swatch(
                    ReaderBackgroundSetting.sepia,
                    ReaderLook.sepia,
                    l10n.readerBackgroundSepia,
                  ),
                  swatch(
                    ReaderBackgroundSetting.gray,
                    ReaderLook.gray,
                    l10n.readerBackgroundGray,
                  ),
                  swatch(
                    ReaderBackgroundSetting.dark,
                    ReaderLook.dark,
                    l10n.readerBackgroundDark,
                  ),
                  swatch(
                    ReaderBackgroundSetting.black,
                    ReaderLook.black,
                    l10n.readerBackgroundBlack,
                  ),
                  _BackgroundSwatch(
                    color: custom,
                    label: l10n.readerBackgroundCustom,
                    selected: current == ReaderBackgroundSetting.custom,
                    onTap: () =>
                        _selectCustomColor(context, settings, customColorDraft),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                readerBackgroundLabel(current, l10n),
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 单个色块：24×24、圆角 6；选中时 2px 描边，其余 1px。
class _BackgroundSwatch extends StatelessWidget {
  const _BackgroundSwatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderLarge,
        child: SizedBox(
          width: _swatchTapTarget,
          height: _swatchTapTarget,
          child: Center(
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: color,
                borderRadius: AppRadius.borderLarge,
                border: Border.all(
                  color: selected ? tokens.colors.accent : tokens.colors.line,
                  width: selected ? 2 : AppStroke.regular,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 背景图片：选图、显示文件名、清除。
class _BackgroundImageGroup extends StatelessWidget {
  const _BackgroundImageGroup({required this.settings});

  final SettingsRepository settings;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final String path = settings.get(SettingsKeys.readerBackgroundImage);
    final bool hasImage = path.isNotEmpty;

    return ListGroup(
      children: <Widget>[
        AppListTile(
          title: l10n.readerBackgroundImage,
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _fileNameMaxWidth),
            child: Text(
              hasImage ? p.basename(path) : l10n.readerBackgroundPick,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption.copyWith(
                color: hasImage
                    ? tokens.colors.textSecondary
                    : tokens.colors.textTertiary,
              ),
            ),
          ),
          onTap: () => _pickBackgroundImage(context, settings),
        ),
        if (hasImage)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
              child: TextButton(
                onPressed: () => _clearBackgroundImage(context, settings),
                child: Text(l10n.readerBackgroundClear),
              ),
            ),
          ),
      ],
    );
  }
}

/// 选图后复制到数据目录 `backgrounds/`，文件名 = `Id.next('bg')` + 原扩展名。
Future<void> _pickBackgroundImage(
  BuildContext context,
  SettingsRepository settings,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final Directory backgrounds = Directory(
    p.join(AppScope.of(context).paths.dataDirectory.path, 'backgrounds'),
  );

  final PlatformFile? picked;
  try {
    picked = await FilePicker.pickFile(
      dialogTitle: l10n.readerBackgroundImage,
      type: FileType.image,
    );
  } catch (_) {
    if (context.mounted) {
      showMessage(context, l10n.readerBackgroundFailed);
    }
    return;
  }
  final String? sourcePath = picked?.path;
  if (sourcePath == null) {
    return;
  }

  final bool copied = await _copyBackgroundImage(
    sourcePath: sourcePath,
    fileName: picked?.name ?? sourcePath,
    backgrounds: backgrounds,
    settings: settings,
  );
  if (!context.mounted) {
    return;
  }
  showMessage(
    context,
    copied ? l10n.readerBackgroundSet : l10n.readerBackgroundFailed,
  );
}

/// 复制背景图片并落库。
///
/// 成功时删掉旧背景文件（换 10 次不该留 9 张孤儿照片）；写库没生效时删掉
/// 刚复制的新文件，界面不能停在「设置里没这张图、磁盘上却有一张」。
Future<bool> _copyBackgroundImage({
  required String sourcePath,
  required String fileName,
  required Directory backgrounds,
  required SettingsRepository settings,
}) async {
  final String extension = p.extension(fileName);
  final File target = File(
    p.join(backgrounds.path, '${Id.next('bg')}$extension'),
  );
  final String previous = settings.get(SettingsKeys.readerBackgroundImage);
  try {
    await backgrounds.create(recursive: true);
    await File(sourcePath).copy(target.path);
    await settings.set(SettingsKeys.readerBackgroundImage, target.path);
    // set 现在乐观更新、失败会回滚，不再抛异常；以实际生效值为准。
    if (settings.get(SettingsKeys.readerBackgroundImage) != target.path) {
      await _deleteFile(target);
      return false;
    }
    await _deleteBackgroundFile(
      backgrounds,
      previous,
      keep: target.path,
    );
    return true;
  } catch (_) {
    // 半成品清不掉也不影响给用户报错。
    await _deleteFile(target);
    return false;
  }
}

/// 清除背景图片：只删除 `backgrounds/` 内的文件，再置空设置。
Future<void> _clearBackgroundImage(
  BuildContext context,
  SettingsRepository settings,
) async {
  final Directory backgrounds = Directory(
    p.join(AppScope.of(context).paths.dataDirectory.path, 'backgrounds'),
  );
  await _deleteBackgroundFile(
    backgrounds,
    settings.get(SettingsKeys.readerBackgroundImage),
  );
  await settings.set(SettingsKeys.readerBackgroundImage, '');
}

/// 删除 `backgrounds/` 内的背景文件。
///
/// 设置里存的是任意路径（可能被手改过），只有落在 backgrounds/ 内、且不是
/// 当前使用的那一张时才删。
Future<void> _deleteBackgroundFile(
  Directory backgrounds,
  String path, {
  String? keep,
}) async {
  if (path.isEmpty || path == keep) {
    return;
  }
  if (!p.isWithin(backgrounds.path, path)) {
    return;
  }
  await _deleteFile(File(path));
}

/// 删文件：失败不影响后续流程。
Future<void> _deleteFile(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // 删不掉就留着，不能因此打断界面流程。
  }
}

/// 打开自定义色对话框；确认后才切到「自定义」，取消回到打开前的预设。
Future<void> _selectCustomColor(
  BuildContext context,
  SettingsRepository settings,
  ValueNotifier<Color?> customColorDraft,
) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final AppTokens tokens = context.tokens;
  final int initialColor = settings.get(SettingsKeys.readerBackgroundColor);
  final HSVColor initial = HSVColor.fromColor(Color(initialColor));
  double hue = initial.hue;
  double value = initial.value.clamp(_customValueMin, _customValueMax);

  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocalState) {
          // 拖动只改本地态与预览用的临时色，不写库。
          void update({double? nextHue, double? nextValue}) {
            final double updatedHue = nextHue ?? hue;
            final double updatedValue = nextValue ?? value;
            setLocalState(() {
              hue = updatedHue;
              value = updatedValue;
            });
            customColorDraft.value = _customColorOf(updatedHue, updatedValue);
          }

          // 抬手落库一次；拖动过程中的每帧只在本地。
          void commit() {
            settings.set(
              SettingsKeys.readerBackgroundColor,
              _customColorOf(hue, value).toARGB32(),
            );
          }

          final Color preview = _customColorOf(hue, value);
          // 与阅读器同一套墨色换算：底色变了，墨色跟着翻深 / 翻浅。
          final double contrast = ReaderLook.contrastRatio(
            ReaderLook.inkFor(preview),
            preview,
          );
          return AlertDialog(
            title: Text(l10n.readerBackgroundCustom),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: preview,
                      borderRadius: AppRadius.borderLarge,
                      border: Border.all(
                        color: tokens.colors.line,
                        width: AppStroke.regular,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x1),
                  // 对比度实时跟着滑杆走：低于 4.5:1 只提示，不拦保存。
                  Text(
                    '${contrast.toStringAsFixed(1)}:1',
                    style: tokens.typography.caption2.copyWith(
                      color: tokens.colors.textTertiary,
                    ),
                  ),
                  if (contrast < _minContrast) ...<Widget>[
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      l10n.readerContrastLow,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.x3),
                  Row(
                    children: <Widget>[
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${hue.round()}°',
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: hue.clamp(0, 360),
                          max: 360,
                          onChanged: (double next) => update(nextHue: next),
                          onChangeEnd: (double _) => commit(),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${(value * 100).round()}%',
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          value: value,
                          min: _customValueMin,
                          max: _customValueMax,
                          onChanged: (double next) => update(nextValue: next),
                          onChangeEnd: (double _) => commit(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.commonCancel),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.commonConfirm),
              ),
            ],
          );
        },
      );
    },
  );

  // 预览回到设置里的真实值（确认时下面会写进去）。
  customColorDraft.value = null;
  if (confirmed != true) {
    // 取消：把拖动期间落库的颜色改回打开前的值，预设完全不动。
    if (settings.get(SettingsKeys.readerBackgroundColor) != initialColor) {
      await settings.set(SettingsKeys.readerBackgroundColor, initialColor);
    }
    return;
  }
  await settings.set(
    SettingsKeys.readerBackgroundColor,
    _customColorOf(hue, value).toARGB32(),
  );
  // 确认之后才切到「自定义」：点空白或取消都必须回到打开前的预设。
  await settings.set(
    SettingsKeys.readerBackground,
    ReaderBackgroundSetting.custom,
  );
}

/// 自定义色：固定饱和度的 HSV 转 RGB。
Color _customColorOf(double hue, double value) {
  return HSVColor.fromAHSV(
    1,
    hue.clamp(0, 360),
    _customSaturation,
    value.clamp(_customValueMin, _customValueMax),
  ).toColor();
}

/// 背景选择的文字说明；阅读设置页的入口副标题也用它。
String readerBackgroundLabel(
  ReaderBackgroundSetting setting,
  AppLocalizations l10n,
) {
  return switch (setting) {
    ReaderBackgroundSetting.theme => l10n.readerBackgroundTheme,
    ReaderBackgroundSetting.paper => l10n.readerBackgroundPaper,
    ReaderBackgroundSetting.sepia => l10n.readerBackgroundSepia,
    ReaderBackgroundSetting.gray => l10n.readerBackgroundGray,
    ReaderBackgroundSetting.dark => l10n.readerBackgroundDark,
    ReaderBackgroundSetting.black => l10n.readerBackgroundBlack,
    ReaderBackgroundSetting.custom => l10n.readerBackgroundCustom,
  };
}
