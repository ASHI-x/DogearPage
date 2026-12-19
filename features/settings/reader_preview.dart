import 'dart:io';
import 'dart:math' as math;

import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:dogearpage/features/reader/reader_look.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 预览卡片宽度。固定宽度让「预览宽度 ÷ 屏幕宽度」的等比缩放有确定参照。
const double _previewWidth = 360;

/// 预览卡片最小高度，保证一行文案时仍保有「一页」的比例。
const double _previewMinHeight = 96;

/// 屏幕宽度下限：窄屏也按 320 算，避免缩放比失真。
const double _minScreenWidth = 320;

/// 中文首行缩进：两个字。
const String _indentZh = '\u3000\u3000';

/// 纸纹横线间距。
const double _textureLineGap = 4;

/// 纸纹线条颜色 = 墨色 × 6% 透明度。
const double _textureLineOpacity = 0.06;

/// 预览图解码宽度上限：按预览宽度 × 像素比裁剪，避免大图占满内存。
const double _imageCacheMin = 320;
const double _imageCacheMax = 2048;

/// 阅读排版与背景的实时预览。
///
/// 与阅读器共用 [ReaderLook] 取背景色与墨色；字号、页边距与段距按
/// 「预览宽度 ÷ 屏幕宽度」等比缩放，换行与分页仍由阅读器负责。
class ReaderPreview extends StatelessWidget {
  const ReaderPreview({
    required this.settings,
    this.overrides,
    this.customColorDraft,
    super.key,
  });

  /// 设置来源。全局设置与将来的单书覆盖都从这里读。
  final SettingsRepository settings;

  /// 单书覆盖项，为「本书设置」预留。
  ///
  /// 目前不参与渲染：为 null 时读全局值；非 null 的合并逻辑待本书设置接入。
  final Map<String, String>? overrides;

  /// 自定义背景色拖动中的临时色。
  ///
  /// 滑杆拖动只改本地态、不写库，预览靠这个 draft 保持实时；为空时读设置。
  final ValueNotifier<Color?>? customColorDraft;

  @override
  Widget build(BuildContext context) {
    final ValueNotifier<Color?>? draft = customColorDraft;
    return ListenableBuilder(
      listenable: draft == null
          ? settings
          : Listenable.merge(<Listenable>[settings, draft]),
      builder: (BuildContext context, Widget? _) => _buildPreview(context),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final MediaQueryData media = MediaQuery.of(context);
    // 预览与真实阅读区同比例：字号、页边距、段距都乘这个缩放比。
    final double scale =
        _previewWidth / math.max(media.size.width, _minScreenWidth);
    // 系统字号缩放与阅读器一致：最多放到 1.3，避免预览被撑变形。
    final TextScaler textScaler = media.textScaler.clamp(maxScaleFactor: 1.3);

    // 单书覆盖优先，其次全局；与阅读器取值顺序一致。
    T value<T>(SettingKey<T> key) {
      final String? raw = overrides?[key.id];
      if (raw == null) {
        return settings.get(key);
      }
      return key.codec.tryDecode(raw) ?? key.defaultValue;
    }

    // 拖动自定义色时，预览直接切到临时色，不等落库。
    final Color? draftColor = customColorDraft?.value;
    final ReaderBackgroundSetting background = draftColor == null
        ? settings.get(SettingsKeys.readerBackground)
        : ReaderBackgroundSetting.custom;
    final Color baseColor = ReaderLook.backgroundFor(
      tokens.colors,
      background,
      draftColor?.toARGB32() ??
          settings.get(SettingsKeys.readerBackgroundColor),
    );
    final Color ink = ReaderLook.inkFor(baseColor);
    final Color secondaryInk = ReaderLook.secondaryInkFor(baseColor);

    final bool serif = value(SettingsKeys.readerFont) == ReaderFontSetting.serif;
    final double realFontSize = value(
      SettingsKeys.readerFontSize,
    ).clamp(ReaderDefaults.fontSizeMin, ReaderDefaults.fontSizeMax);
    final double fontSize = realFontSize * scale;
    final double lineHeight = value(
      SettingsKeys.readerLineHeight,
    ).clamp(ReaderDefaults.lineHeightMin, ReaderDefaults.lineHeightMax);
    final double margin =
        value(SettingsKeys.readerMargin).clamp(
          ReaderDefaults.marginMin,
          ReaderDefaults.marginMax,
        ) *
        scale;
    final double paragraphSpacing =
        realFontSize *
        value(SettingsKeys.readerParagraphSpacing).clamp(
          ReaderDefaults.paragraphSpacingEmMin,
          ReaderDefaults.paragraphSpacingEmMax,
        ) *
        scale;
    // 首行缩进与正文同一规则：中文段两字，可关；英文段不缩进。
    final bool indentZh = value(SettingsKeys.readerFirstLineIndent);

    final File? image = _existingImage(
      settings.get(SettingsKeys.readerBackgroundImage),
    );
    final int imageCacheWidth = (_previewWidth * media.devicePixelRatio)
        .clamp(_imageCacheMin, _imageCacheMax)
        .round();
    final bool textured =
        settings.get(SettingsKeys.readerTexture) == ReaderTextureSetting.paper;

    final TextStyle style = TextStyle(
      fontFamily: serif ? 'DogearSerif' : AppFonts.ui,
      fontFamilyFallback: serif
          ? const <String>['Inter']
          : AppFonts.serifFallback,
      fontSize: fontSize,
      height: lineHeight,
      color: ink,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _previewWidth),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: _previewMinHeight),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: baseColor,
            borderRadius: AppRadius.borderPanel,
            border: Border.all(
              color: tokens.colors.line,
              width: AppStroke.regular,
            ),
          ),
          child: Stack(
            children: <Widget>[
              if (image != null)
                Positioned.fill(
                  child: Image.file(
                    image,
                    fit: BoxFit.cover,
                    cacheWidth: imageCacheWidth,
                    errorBuilder: (
                      BuildContext context,
                      Object error,
                      StackTrace? stackTrace,
                    ) => const SizedBox.shrink(),
                  ),
                ),
              if (image != null)
                Positioned.fill(
                  child: ColoredBox(
                    color: baseColor.withValues(
                      alpha: ReaderLook.imageScrimFor(baseColor),
                    ),
                  ),
                ),
              if (textured)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PaperTexturePainter(
                      color: ink.withValues(alpha: _textureLineOpacity),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: margin,
                  vertical: ReaderDefaults.marginVertical * scale,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      indentZh
                          ? '$_indentZh${l10n.readerPreviewSample}'
                          : l10n.readerPreviewSample,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: textScaler,
                      style: style,
                    ),
                    SizedBox(height: paragraphSpacing),
                    Text(
                      l10n.readerPreviewSampleEn,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textScaler: textScaler,
                      style: style.copyWith(
                        fontSize: fontSize * 0.86,
                        color: secondaryInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 背景图存在才用；路径为空或文件缺失都按「没有图片」处理。
File? _existingImage(String path) {
  if (path.isEmpty) {
    return null;
  }
  try {
    final File file = File(path);
    return file.existsSync() ? file : null;
  } catch (_) {
    // 路径异常时不能让设置页崩掉，预览退回纯色背景。
    return null;
  }
}

/// 程序绘制的纸纹：每 4px 一条细横线。
class _PaperTexturePainter extends CustomPainter {
  const _PaperTexturePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = AppStroke.regular
      ..style = PaintingStyle.stroke;
    for (double y = _textureLineGap; y < size.height; y += _textureLineGap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_PaperTexturePainter oldDelegate) =>
      oldDelegate.color != color;
}
