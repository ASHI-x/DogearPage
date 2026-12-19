import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:image/image.dart' as img;

/// OCR 前的手动图片编辑参数：旋转、四边裁剪与中心缩放。
///
/// 只描述“怎么改”，不持有图片；真正处理由 [applyImageEdit] /
/// [ImagePreprocessor.renderEdit] 完成，方便单测与复用。
@immutable
class OcrImageEdit {
  const OcrImageEdit({
    this.quarterTurns = 0,
    this.cropLeft = 0,
    this.cropTop = 0,
    this.cropRight = 1,
    this.cropBottom = 1,
    this.zoom = 1,
  });

  /// 顺时针旋转的 90° 次数（可为负，应用时归一化到 0..3）。
  final int quarterTurns;

  /// 旋转后图片上的裁剪矩形，归一化到 0..1。
  final double cropLeft;
  final double cropTop;
  final double cropRight;
  final double cropBottom;

  /// 中心缩放倍数（1.0–2.0）。大于 1 时只取中心 `1 / zoom` 的区域参与 OCR。
  final double zoom;

  static const OcrImageEdit identity = OcrImageEdit();

  int get normalizedTurns => ((quarterTurns % 4) + 4) % 4;

  bool get isIdentity =>
      normalizedTurns == 0 &&
      cropLeft <= 0 &&
      cropTop <= 0 &&
      cropRight >= 1 &&
      cropBottom >= 1 &&
      zoom <= 1;

  OcrImageEdit copyWith({
    int? quarterTurns,
    double? cropLeft,
    double? cropTop,
    double? cropRight,
    double? cropBottom,
    double? zoom,
  }) {
    return OcrImageEdit(
      quarterTurns: quarterTurns ?? this.quarterTurns,
      cropLeft: cropLeft ?? this.cropLeft,
      cropTop: cropTop ?? this.cropTop,
      cropRight: cropRight ?? this.cropRight,
      cropBottom: cropBottom ?? this.cropBottom,
      zoom: zoom ?? this.zoom,
    );
  }

  /// 按「旋转 → 裁剪 → 中心缩放」的顺序应用本组参数，不修改 [source]。
  img.Image applyTo(img.Image source) => applyImageEdit(source, this);
}

/// 顺时针旋转 [quarterTurns] 个 90°；90°/270° 后宽高交换。
///
/// 不改动 [source]；无旋转时直接返回原图（后续处理也不会改它）。
img.Image rotateQuarterTurns(img.Image source, int quarterTurns) {
  final int turns = ((quarterTurns % 4) + 4) % 4;
  if (turns == 0) {
    return source;
  }
  return img.copyRotate(source, angle: turns * 90);
}

/// 按归一化矩形（0..1）裁剪 [source]；比例越界自动夹回图内，至少保留 1 像素。
img.Image cropNormalized(
  img.Image source, {
  double left = 0,
  double top = 0,
  double right = 1,
  double bottom = 1,
}) {
  final double l = left.clamp(0.0, 1.0).toDouble();
  final double t = top.clamp(0.0, 1.0).toDouble();
  final double r = right.clamp(0.0, 1.0).toDouble();
  final double b = bottom.clamp(0.0, 1.0).toDouble();
  if (l <= 0 && t <= 0 && r >= 1 && b >= 1) {
    return source;
  }
  final int width = source.width;
  final int height = source.height;
  final int x = (l * width).round().clamp(0, width - 1).toInt();
  final int y = (t * height).round().clamp(0, height - 1).toInt();
  final int rightPixel = (r * width).round().clamp(x + 1, width).toInt();
  final int bottomPixel = (b * height).round().clamp(y + 1, height).toInt();
  return img.copyCrop(
    source,
    x: x,
    y: y,
    width: rightPixel - x,
    height: bottomPixel - y,
  );
}

/// 中心缩放 [zoom] 倍（1.0–2.0）：只保留中心 `1 / zoom` 的区域。
///
/// 例如 100×80 放大 2 倍后得到 50×40 的中心区域，正好是屏幕上放大后看到的范围。
img.Image zoomCenter(img.Image source, double zoom) {
  final double z = zoom.clamp(1.0, 2.0).toDouble();
  if (z <= 1.0) {
    return source;
  }
  final int width = (source.width / z).round().clamp(1, source.width).toInt();
  final int height = (source.height / z)
      .round()
      .clamp(1, source.height)
      .toInt();
  final int x = ((source.width - width) / 2).round();
  final int y = ((source.height - height) / 2).round();
  return img.copyCrop(source, x: x, y: y, width: width, height: height);
}

/// 依次应用旋转、裁剪、中心缩放，返回处理后的新图。
img.Image applyImageEdit(img.Image source, OcrImageEdit edit) {
  img.Image image = rotateQuarterTurns(source, edit.quarterTurns);
  image = cropNormalized(
    image,
    left: edit.cropLeft,
    top: edit.cropTop,
    right: edit.cropRight,
    bottom: edit.cropBottom,
  );
  return zoomCenter(image, edit.zoom);
}

/// 识别前的图片预处理。
///
/// 截图里上下两端往往是状态栏、标题栏、工具栏与进度条，识别进去只会变成垃圾文本。
/// 这里按比例把上下边缘裁掉再送识别；不做二值化、去噪这些重活——
/// ML Kit 对原始截图已经够准，裁边收益最大、风险最小。
class ImagePreprocessor {
  const ImagePreprocessor();

  /// 应用手动编辑并把结果写成临时 JPG，返回新文件路径。
  ///
  /// 解码后先按 EXIF 方向摆正，再按 [OcrImageEdit] 的顺序处理；
  /// 源文件不存在或不是可解码图片时返回 null。
  Future<File?> renderEdit(
    File source,
    OcrImageEdit edit, {
    Directory? directory,
  }) async {
    if (!await source.exists()) {
      return null;
    }
    final Uint8List bytes = await source.readAsBytes();
    final img.Image? decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return null;
    }
    final img.Image edited = applyImageEdit(img.bakeOrientation(decoded), edit);
    final Uint8List encoded = img.encodeJpg(edited, quality: 95);
    final Directory targetDir = directory ?? Directory.systemTemp;
    await targetDir.create(recursive: true);
    final File target = File(
      '${targetDir.path}${Platform.pathSeparator}'
      'dogear-ocr-edit-${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await target.writeAsBytes(encoded, flush: true);
    return target;
  }

  /// 裁掉上下边缘，返回新图片文件；[topRatio]/[bottomRatio] 是比例（0..0.4）。
  Future<File?> cropEdges(
    File source, {
    double topRatio = 0.08,
    double bottomRatio = 0.08,
  }) async {
    if (!await source.exists()) {
      return null;
    }
    final Uint8List bytes = await source.readAsBytes();
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final ui.Image image = frame.image;

    final int width = image.width;
    final int height = image.height;
    final int top = (height * topRatio.clamp(0.0, 0.4)).round();
    final int bottom = (height * bottomRatio.clamp(0.0, 0.4)).round();
    final int cropHeight = height - top - bottom;
    if (cropHeight <= 16) {
      image.dispose();
      return null;
    }

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    final ui.Paint paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(
        0,
        top.toDouble(),
        width.toDouble(),
        cropHeight.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, width.toDouble(), cropHeight.toDouble()),
      paint,
    );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image cropped = await picture.toImage(width, cropHeight);
    final ByteData? data = await cropped.toByteData(
      format: ui.ImageByteFormat.png,
    );
    picture.dispose();
    image.dispose();
    cropped.dispose();
    if (data == null) {
      return null;
    }
    final File target = File(
      '${Directory.systemTemp.path}/dogear-ocr-${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await target.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return target;
  }
}
