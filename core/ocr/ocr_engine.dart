// 引擎字段是私有的，但构造参数对外友好命名，故关闭这条 lint。
// ignore_for_file: prefer_initializing_formals

import 'dart:io';
import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// 一段识别结果。
class OcrBlock {
  const OcrBlock({required this.text, required this.boundingBox});

  final String text;

  /// 归一化到 0..1 的矩形（左上右下），方便在预览图上画框。
  final ({double left, double top, double right, double bottom}) boundingBox;
}

/// 一次识别结果。
class OcrResult {
  const OcrResult({required this.text, required this.blocks});

  /// 按行拼好的整段文字，直接可以喂给切章逻辑。
  final String text;

  final List<OcrBlock> blocks;

  bool get isEmpty => text.trim().isEmpty;
}

/// OCR 不可用时的错误。
class OcrUnavailable implements Exception {
  const OcrUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'OcrUnavailable($reason)';
}

/// 文本识别引擎。桌面端暂无实现，安卓用 ML Kit 的离线识别器。
abstract interface class OcrEngine {
  /// 这个平台能不能用。
  bool get isSupported;

  /// 识别一张图片。
  Future<OcrResult> recognize(File image);
}

/// 安卓：ML Kit 文本识别（拉丁字母 + 中日韩模型，随应用离线运行）。
class MlKitOcrEngine implements OcrEngine {
  MlKitOcrEngine({
    TextRecognizer? recognizer,
    this.script = TextRecognitionScript.latin,
  }) : _recognizer = recognizer;


  /// 识别语种模型：拉丁字母或中文（中文模型也能读英文，但拉丁模型读不了中文）。
  final TextRecognitionScript script;

  /// 识别器懒创建：桌面端不该在构造时就去碰原生通道。
  TextRecognizer? _recognizer;

  TextRecognizer get _ensureRecognizer =>
      _recognizer ??= TextRecognizer(script: script);

  @override
  bool get isSupported => Platform.isAndroid;

  @override
  Future<OcrResult> recognize(File image) async {
    if (!isSupported) {
      throw const OcrUnavailable('platform');
    }
    if (!await image.exists()) {
      throw const OcrUnavailable('missing-file');
    }
    final InputImage input = InputImage.fromFilePath(image.path);
    final RecognizedText recognized = await _ensureRecognizer.processImage(
      input,
    );
    final double width = input.metadata?.size.width ?? 0;
    final double height = input.metadata?.size.height ?? 0;
    final List<OcrBlock> blocks = <OcrBlock>[];
    for (final TextBlock block in recognized.blocks) {
      final Rect rect = block.boundingBox;
      blocks.add(
        OcrBlock(
          text: block.text,
          boundingBox: (
            left: width > 0 ? rect.left / width : 0,
            top: height > 0 ? rect.top / height : 0,
            right: width > 0 ? rect.right / width : 1,
            bottom: height > 0 ? rect.bottom / height : 1,
          ),
        ),
      );
    }
    return OcrResult(text: recognized.text, blocks: blocks);
  }

  /// 释放识别器占用的原生资源。
  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}

/// 平台相关的 OCR 入口。
///
/// 桌面端没有可用的离线引擎，直接返回"不支持"，界面上如实说明，
/// 而不是让用户点了没反应。
class OcrService {
  OcrService({OcrEngine? engine, bool chinese = false})
    : _injected = engine,
      _chineseOnly = chinese;

  final OcrEngine? _injected;
  final bool _chineseOnly;
  OcrEngine? _latin;
  OcrEngine? _chinese;

  bool get isSupported => _injected?.isSupported ?? Platform.isAndroid;

  OcrEngine _engine({required bool chinese}) {
    if (_injected != null) {
      return _injected;
    }
    if (chinese) {
      return _chinese ??= MlKitOcrEngine(
        script: TextRecognitionScript.chinese,
      );
    }
    return _latin ??= MlKitOcrEngine(script: TextRecognitionScript.latin);
  }

  /// 自动选语言：中文模型先跑，命中汉字就直接用；
  /// 否则再跑拉丁模型，取"有效字符更多"的那份结果。
  Future<OcrResult> recognizeAuto(File image) async {
    final OcrResult chinese = await _engine(chinese: true).recognize(image);
    if (_chineseOnly || _hasCjk(chinese.text)) {
      return chinese;
    }
    final OcrResult latin = await _engine(chinese: false).recognize(image);
    return _score(latin.text) >= _score(chinese.text) ? latin : chinese;
  }

  Future<OcrResult> recognize(File image) => recognizeAuto(image);

  static bool _hasCjk(String text) =>
      RegExp(r'[\u4e00-\u9fff\u3400-\u4dbf]').hasMatch(text);

  static int _score(String text) =>
      RegExp(r'[A-Za-z0-9\u4e00-\u9fff]').allMatches(text).length;
}
