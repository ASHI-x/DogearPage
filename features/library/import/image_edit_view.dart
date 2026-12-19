import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dogearpage/core/ocr/image_preprocess.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:image/image.dart' as img;
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 识别前的图片编辑页：旋转、四边裁剪、中心缩放，确认后生成临时文件返回。
///
/// 返回 `File` 是应用了编辑的新图片；直接返回（取消）时为 null，调用方不识别。
class ImageEditPage extends StatefulWidget {
  const ImageEditPage({super.key, required this.source, this.outputDirectory});

  final File source;

  /// 输出临时文件目录；测试可注入，正常走系统临时目录。
  final Directory? outputDirectory;

  @override
  State<ImageEditPage> createState() => _ImageEditPageState();
}

class _ImageEditPageState extends State<ImageEditPage> {
  OcrImageEdit _edit = OcrImageEdit.identity;
  int? _sourceWidth;
  int? _sourceHeight;
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  String? _notice;

  bool get _ready =>
      !_loading &&
      !_loadFailed &&
      _sourceWidth != null &&
      _sourceHeight != null;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  /// 预览只需要原图摆正后的宽高；实际编辑在确认时由 [ImagePreprocessor] 落盘。
  Future<void> _loadSize() async {
    try {
      final Uint8List bytes = await widget.source.readAsBytes();
      final img.Image? decoded = img.decodeImage(bytes);
      if (decoded == null) {
        if (mounted) {
          setState(() {
            _loading = false;
            _loadFailed = true;
          });
        }
        return;
      }
      final img.Image oriented = img.bakeOrientation(decoded);
      if (!mounted) {
        return;
      }
      setState(() {
        _sourceWidth = oriented.width;
        _sourceHeight = oriented.height;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  void _update(OcrImageEdit edit) {
    if (_busy) {
      return;
    }
    setState(() {
      _edit = edit;
      _notice = null;
    });
  }

  void _rotate(int delta) {
    _update(
      _edit.copyWith(quarterTurns: (_edit.normalizedTurns + delta + 4) % 4),
    );
  }

  void _reset() {
    _update(OcrImageEdit.identity);
  }

  Future<void> _apply() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (_edit.isIdentity) {
      Navigator.of(context).pop(widget.source);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final File? output = await const ImagePreprocessor().renderEdit(
        widget.source,
        _edit,
        directory: widget.outputDirectory,
      );
      if (!mounted) {
        return;
      }
      if (output == null) {
        setState(() {
          _busy = false;
          _notice = l10n.ocrEditSaveFailed;
        });
        return;
      }
      Navigator.of(context).pop(output);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _notice = l10n.ocrEditSaveFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );
    final bool enabled = _ready && !_busy;
    final double leftInset = _edit.cropLeft.clamp(0.0, 0.45).toDouble();
    final double topInset = _edit.cropTop.clamp(0.0, 0.45).toDouble();
    final double rightInset = (1 - _edit.cropRight).clamp(0.0, 0.45).toDouble();
    final double bottomInset = (1 - _edit.cropBottom)
        .clamp(0.0, 0.45)
        .toDouble();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.ocrEditTitle)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            AppSpacing.x4,
            horizontal,
            AppSpacing.x12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.ocrEditHint,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textTertiary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              _buildPreview(tokens, l10n),
              if (_loadFailed) ...<Widget>[
                const SizedBox(height: AppSpacing.x3),
                Text(
                  l10n.ocrEditLoadFailed,
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.x4),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: AppSizes.buttonMedium,
                      child: OutlinedButton.icon(
                        key: const Key('imageEditRotateLeft'),
                        onPressed: enabled ? () => _rotate(-1) : null,
                        icon: const Icon(
                          LucideIcons.rotateCcw,
                          size: AppSizes.iconVisual,
                        ),
                        label: Text(l10n.ocrEditRotateLeft),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: SizedBox(
                      height: AppSizes.buttonMedium,
                      child: OutlinedButton.icon(
                        key: const Key('imageEditRotateRight'),
                        onPressed: enabled ? () => _rotate(1) : null,
                        icon: const Icon(
                          LucideIcons.rotateCw,
                          size: AppSizes.iconVisual,
                        ),
                        label: Text(l10n.ocrEditRotateRight),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x6),
              Text(
                l10n.ocrEditCropSection,
                style: tokens.typography.subtitle.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
              _CropSlider(
                sliderKey: const Key('imageEditCropTop'),
                label: l10n.ocrEditCropTop,
                value: topInset,
                onChanged: enabled
                    ? (double value) => _update(_edit.copyWith(cropTop: value))
                    : null,
              ),
              _CropSlider(
                sliderKey: const Key('imageEditCropBottom'),
                label: l10n.ocrEditCropBottom,
                value: bottomInset,
                onChanged: enabled
                    ? (double value) =>
                          _update(_edit.copyWith(cropBottom: 1 - value))
                    : null,
              ),
              _CropSlider(
                sliderKey: const Key('imageEditCropLeft'),
                label: l10n.ocrEditCropLeft,
                value: leftInset,
                onChanged: enabled
                    ? (double value) => _update(_edit.copyWith(cropLeft: value))
                    : null,
              ),
              _CropSlider(
                sliderKey: const Key('imageEditCropRight'),
                label: l10n.ocrEditCropRight,
                value: rightInset,
                onChanged: enabled
                    ? (double value) =>
                          _update(_edit.copyWith(cropRight: 1 - value))
                    : null,
              ),
              const SizedBox(height: AppSpacing.x4),
              Row(
                children: <Widget>[
                  Text(
                    l10n.ocrEditZoom,
                    style: tokens.typography.subtitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_edit.zoom.toStringAsFixed(1)}×',
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textSecondary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
              Slider(
                key: const Key('imageEditZoom'),
                value: _edit.zoom.clamp(1.0, 2.0).toDouble(),
                min: 1,
                max: 2,
                divisions: 20,
                activeColor: tokens.colors.accent,
                onChanged: enabled
                    ? (double value) => _update(_edit.copyWith(zoom: value))
                    : null,
              ),
              if (_busy) ...<Widget>[
                const SizedBox(height: AppSpacing.x2),
                LinearProgressIndicator(
                  minHeight: AppStroke.progressBar,
                  backgroundColor: tokens.colors.line,
                  color: tokens.colors.accent,
                ),
              ],
              if (_notice != null) ...<Widget>[
                const SizedBox(height: AppSpacing.x3),
                Text(
                  _notice!,
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.x4),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: AppSizes.buttonLarge,
                      child: OutlinedButton.icon(
                        key: const Key('imageEditReset'),
                        onPressed: enabled && !_edit.isIdentity ? _reset : null,
                        icon: const Icon(
                          LucideIcons.undo2,
                          size: AppSizes.iconVisual,
                        ),
                        label: Text(l10n.ocrEditReset),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: SizedBox(
                      height: AppSizes.buttonLarge,
                      child: FilledButton(
                        key: const Key('imageEditApply'),
                        onPressed: enabled ? _apply : null,
                        child: Text(l10n.ocrEditApply),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 实时预览：用与原图相同的顺序（旋转 → 裁剪 → 中心放大）做布局变换。
  Widget _buildPreview(AppTokens tokens, AppLocalizations l10n) {
    final Widget box = Container(
      key: const Key('imageEditPreview'),
      height: 240,
      padding: const EdgeInsets.all(AppSpacing.x2),
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderPanel,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      child: _loading
          ? const Center(child: AppLoading.inline())
          : _loadFailed || _sourceWidth == null || _sourceHeight == null
          ? Center(
              child: Text(
                l10n.ocrEditLoadFailed,
                textAlign: TextAlign.center,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.danger,
                ),
              ),
            )
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final int turns = _edit.normalizedTurns;
                final double rotatedW = turns.isOdd
                    ? _sourceHeight!.toDouble()
                    : _sourceWidth!.toDouble();
                final double rotatedH = turns.isOdd
                    ? _sourceWidth!.toDouble()
                    : _sourceHeight!.toDouble();
                final double left = _edit.cropLeft.clamp(0.0, 1.0).toDouble();
                final double top = _edit.cropTop.clamp(0.0, 1.0).toDouble();
                final double right = _edit.cropRight.clamp(0.0, 1.0).toDouble();
                final double bottom = _edit.cropBottom
                    .clamp(0.0, 1.0)
                    .toDouble();
                final double cropW = math.max(0.01, right - left);
                final double cropH = math.max(0.01, bottom - top);
                final double maxW = math.max(1.0, constraints.maxWidth);
                final double maxH = math.max(1.0, constraints.maxHeight);
                final double scale = math.min(
                  maxW / (cropW * rotatedW),
                  maxH / (cropH * rotatedH),
                );
                final double contentW = rotatedW * scale;
                final double contentH = rotatedH * scale;
                final double viewW = cropW * contentW;
                final double viewH = cropH * contentH;
                return Center(
                  child: ClipRRect(
                    borderRadius: AppRadius.borderSmall,
                    child: SizedBox(
                      width: viewW,
                      height: viewH,
                      child: ClipRect(
                        child: Transform.scale(
                          scale: _edit.zoom.clamp(1.0, 2.0).toDouble(),
                          alignment: Alignment.center,
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minWidth: contentW,
                            maxWidth: contentW,
                            minHeight: contentH,
                            maxHeight: contentH,
                            child: Transform.translate(
                              offset: Offset(-left * contentW, -top * contentH),
                              child: SizedBox(
                                width: contentW,
                                height: contentH,
                                child: RotatedBox(
                                  quarterTurns: turns,
                                  child: Image.file(
                                    widget.source,
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
    return box;
  }
}

class _CropSlider extends StatelessWidget {
  const _CropSlider({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key sliderKey;
  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Row(
      children: <Widget>[
        SizedBox(
          width: AppSpacing.x12,
          child: Text(
            label,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            key: sliderKey,
            value: value.clamp(0.0, 0.45).toDouble(),
            min: 0,
            max: 0.45,
            activeColor: tokens.colors.accent,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '${(value * 100).round()}%',
            textAlign: TextAlign.end,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
