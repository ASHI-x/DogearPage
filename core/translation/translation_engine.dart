import 'package:dogearpage/core/result.dart';

/// 翻译来源：离线模型或用户自填的 AI。
enum TranslationEngineKind { offline, ai }

/// 翻译范围。
enum TranslationScope { word, sentence, paragraph, chapter }

/// 一次翻译请求。
class TranslationRequest {
  const TranslationRequest({
    required this.text,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.scope,
    required this.engine,
    this.bookId,
    this.chapterId,
    this.startOffset,
  });

  final String text;
  final String sourceLanguage;
  final String targetLanguage;
  final TranslationScope scope;
  final TranslationEngineKind engine;
  final String? bookId;
  final String? chapterId;
  final int? startOffset;
}

/// 一次翻译结果。
class TranslationResult {
  const TranslationResult({
    required this.text,
    required this.engine,
    required this.kind,
    this.engineVersion,
  });

  final String text;
  final String engine;
  final TranslationEngineKind kind;
  final String? engineVersion;
}

/// 翻译引擎接口。离线 NMT 与 AI 都实现它，气泡只认这个接口。
abstract interface class TranslationEngine {
  TranslationEngineKind get kind;

  /// 当前语言对是否可用；不可用时界面置灰并给出安装入口，不静默失败。
  Future<bool> isAvailable({
    required String sourceLanguage,
    required String targetLanguage,
  });

  Future<Result<TranslationResult>> translate(TranslationRequest request);
}
