import 'package:dogearpage/core/result.dart';

/// 一次大模型调用。
class AiRequest {
  const AiRequest({
    required this.messages,
    this.model,
    this.temperature,
    this.maxTokens,
  });

  final List<AiMessage> messages;
  final String? model;
  final double? temperature;
  final int? maxTokens;
}

/// 对话消息。
class AiMessage {
  const AiMessage({required this.role, required this.content});

  const AiMessage.system(this.content) : role = 'system';

  const AiMessage.user(this.content) : role = 'user';

  final String role;
  final String content;
}

/// 调用结果。
class AiResponse {
  const AiResponse({required this.content, this.model, this.usage});

  final String content;
  final String? model;
  final Map<String, int>? usage;
}

/// AI 接口。唯一实现为 OpenAI 兼容协议；厂商只是填表预设，不做私有协议适配。
///
/// 约束：密钥本地加密存储，导出备份默认不含 Key；发往 AI 的内容必须先显式提示。
abstract interface class AiProvider {
  bool get isConfigured;

  Future<Result<AiResponse>> complete(AiRequest request);

  /// 流式输出；不支持流式时返回单次结果。
  Stream<String> completeStreaming(AiRequest request);
}
