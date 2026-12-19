import 'package:dogearpage/core/result.dart';

/// 朗读请求。
class TtsRequest {
  const TtsRequest({
    required this.text,
    required this.language,
    this.rate,
    this.pitch,
  });

  final String text;
  final String language;

  /// 语速倍数，null 表示使用系统默认。
  final double? rate;
  final double? pitch;
}

/// 朗读接口。首版实现为系统 TTS，不内置音频包（见《策划书》12.4）。
abstract interface class TtsProvider {
  /// 系统当前是否有该语言的语音；缺失时提示用户去安装。
  Future<bool> hasVoiceFor(String language);

  Future<Result<void>> speak(TtsRequest request);

  Future<void> stop();
}
