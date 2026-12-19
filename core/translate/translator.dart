import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dogearpage/core/dict/lookup_repository.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';

/// 一次翻译的结果。
class TranslationResult {
  const TranslationResult({
    required this.text,
    required this.source,
    this.cached = false,
  });

  /// 译文。
  final String text;

  /// 来源标识：`mymemory` / `offline` / `ai`。界面上要如实写出来。
  final String source;

  /// 是否命中本地缓存（没有联网）。
  final bool cached;
}

/// 翻译失败。分得比错误码细一点，界面才能说人话。
class TranslationException implements Exception {
  const TranslationException(this.kind, this.detail);

  final TranslationErrorKind kind;
  final String detail;

  @override
  String toString() => 'TranslationException(${kind.name}): $detail';
}

enum TranslationErrorKind {
  /// 网络不通。
  network,

  /// 免费额度用完或参数被拒。
  quota,

  /// 返回体看不懂。
  badResponse,

  /// 选了需要 Key 的来源，但还没填 Key。
  notConfigured,
}

/// 翻译来源。
///
/// 首版只接免费公共接口（MyMemory），离线模型作为可选补充包排在后面：
/// 模型几十 MB，不能强制随包，接进来只要实现这个接口即可。
abstract interface class Translator {
  /// 稳定标识，写进缓存表。
  String get id;

  /// 界面上显示的名字。
  String get label;

  Future<TranslationResult> translate(
    String text, {
    required String targetLang,
  });
}

/// 一次 HTTP 取回的原始结果，便于测试替换。
typedef HttpPost = Future<HttpResponseBody> Function(
  Uri uri,
  Map<String, String> headers,
  String body,
);

typedef HttpGet = Future<HttpResponseBody> Function(Uri uri);

class HttpResponseBody {
  const HttpResponseBody(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

/// MyMemory：免费公共翻译接口，不需要 API Key。
///
/// 匿名额度大约每天 1000 词（同一个 IP），超了会返回 403 或带警告的译文。
/// 用完不静默：抛 [TranslationErrorKind.quota]，界面直接告诉用户明天再来。
class MyMemoryTranslator implements Translator {
  MyMemoryTranslator({HttpGet? get, this.sourceLang = 'en'})
    : _get = get ?? _httpGet;

  static const String endpoint = 'https://api.mymemory.translated.net/get';

  final HttpGet _get;
  final String sourceLang;

  @override
  String get id => 'mymemory';

  @override
  String get label => 'MyMemory';

  @override
  Future<TranslationResult> translate(
    String text, {
    required String targetLang,
  }) async {
    final Uri uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': '$sourceLang|$targetLang',
    });
    final HttpResponseBody response;
    try {
      response = await _get(uri);
    } catch (error) {
      throw TranslationException(TranslationErrorKind.network, '$error');
    }
    if (response.statusCode != 200) {
      throw TranslationException(
        TranslationErrorKind.network,
        'http ${response.statusCode}',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (error) {
      throw TranslationException(TranslationErrorKind.badResponse, '$error');
    }
    if (decoded is! Map<String, Object?>) {
      throw const TranslationException(
        TranslationErrorKind.badResponse,
        'unexpected body',
      );
    }

    final Object? status = decoded['responseStatus'];
    final Object? data = decoded['responseData'];
    final String? translated = data is Map<String, Object?>
        ? data['translatedText'] as String?
        : null;

    // 额度用完时接口仍返回 200，但 responseStatus 是 403 或译文里带警告。
    final bool quotaHit =
        (status is num && status >= 400) ||
        (translated != null &&
            translated.toUpperCase().contains('MYMEMORY WARNING'));
    if (quotaHit) {
      throw TranslationException(
        TranslationErrorKind.quota,
        translated ?? 'status $status',
      );
    }
    if (translated == null || translated.trim().isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.badResponse,
        'empty',
      );
    }
    return TranslationResult(text: translated.trim(), source: label);
  }

  static Future<HttpResponseBody> _httpGet(Uri uri) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      return HttpResponseBody(response.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }
}

/// 翻译入口：先查缓存，再决定要不要联网。
class TranslateService {
  TranslateService({
    required this.translator,
    required this.targetLang,
    this.cache,
    this.translatorProvider,
    this.targetLangProvider,
  });

  /// 兜底来源；给了 [translatorProvider] 时以它为准。
  final Translator translator;

  /// 兜底目标语言，例如 `zh`。
  final String targetLang;

  /// 现取来源：用户改完设置立刻生效，不用重启。
  final Translator Function()? translatorProvider;

  /// 现取目标语言。
  final String Function()? targetLangProvider;

  /// 本次实际使用的来源。
  Translator get activeTranslator => translatorProvider?.call() ?? translator;

  /// 本次实际使用的目标语言。
  String get activeTargetLang => targetLangProvider?.call() ?? targetLang;

  /// 缓存与正文标记都走这里；为空时只翻译不留痕（测试用）。
  final LookupRepository? cache;

  /// 缓存键：目标语言 + 去掉首尾空白、内部连续空白压成一个的正文。
  ///
  /// 目标语言必须进键：同一句翻成中文和英文是两份结果，混在一起会拿错译文。
  String cacheKeyOf(String text, {String? targetLang}) {
    final String normalized = text
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
    final String lang = (targetLang ?? activeTargetLang).toLowerCase();
    return '$lang:$normalized';
  }

  Future<TranslationResult> sentence(String text, {String? targetLang}) async {
    final String query = text.trim();
    if (query.isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.badResponse,
        'empty',
      );
    }
    final String target = targetLang ?? activeTargetLang;
    final String key = cacheKeyOf(query, targetLang: target);
    final CachedBody? hit = await cache?.cached('sentence', key);
    if (hit != null && hit.body.isNotEmpty) {
      return TranslationResult(
        text: hit.body,
        source: hit.source,
        cached: true,
      );
    }
    final Translator active = activeTranslator;
    final TranslationResult result = await active.translate(
      query,
      targetLang: target,
    );
    await cache?.putCache(
      scope: 'sentence',
      key: key,
      source: active.id,
      body: result.text,
    );
    return result;
  }
}

/// DeepL（免费版）：需要用户自填 Key，质量最好的一档。
///
/// 免费版端点与付费版不同（`api-free.deepl.com`），Key 以 `:fx` 结尾时用免费端点。
class DeepLTranslator implements Translator {
  DeepLTranslator({required this.apiKey, HttpPost? post})
    : _post = post ?? _httpPost;

  final String apiKey;
  final HttpPost _post;

  @override
  String get id => 'deepl';

  @override
  String get label => 'DeepL';

  @override
  Future<TranslationResult> translate(
    String text, {
    required String targetLang,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.notConfigured,
        'missing key',
      );
    }
    final bool free = apiKey.trim().endsWith(':fx');
    final Uri uri = Uri.https(
      free ? 'api-free.deepl.com' : 'api.deepl.com',
      '/v2/translate',
    );
    final HttpResponseBody response;
    try {
      response = await _post(
        uri,
        <String, String>{
          'Authorization': 'DeepL-Auth-Key ${apiKey.trim()}',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        'text=${Uri.encodeQueryComponent(text)}'
        '&target_lang=${targetLang.toUpperCase()}',
      );
    } catch (error) {
      throw TranslationException(TranslationErrorKind.network, '$error');
    }
    if (response.statusCode == 403) {
      throw TranslationException(
        TranslationErrorKind.quota,
        'auth ${response.statusCode}',
      );
    }
    if (response.statusCode == 456) {
      throw const TranslationException(
        TranslationErrorKind.quota,
        'quota exceeded',
      );
    }
    if (response.statusCode != 200) {
      throw TranslationException(
        TranslationErrorKind.network,
        'http ${response.statusCode}',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (error) {
      throw TranslationException(TranslationErrorKind.badResponse, '$error');
    }
    final Object? list = decoded is Map<String, Object?>
        ? decoded['translations']
        : null;
    final String? translated = list is List && list.isNotEmpty
        ? (list.first as Map<String, Object?>)['text'] as String?
        : null;
    if (translated == null || translated.trim().isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.badResponse,
        'empty',
      );
    }
    return TranslationResult(text: translated.trim(), source: label);
  }

  static Future<HttpResponseBody> _httpPost(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) => postForm(uri, headers, body);
}

/// Azure Translator（F0 免费档：200 万字符/月）：需要 Key，区域可选。
class AzureTranslator implements Translator {
  AzureTranslator({
    required this.apiKey,
    this.region = '',
    required this.sourceLang,
    HttpPost? post,
  }) : _post = post ?? _httpPost;

  final String apiKey;
  final String region;
  final String sourceLang;
  final HttpPost _post;

  @override
  String get id => 'azure';

  @override
  String get label => 'Azure';

  @override
  Future<TranslationResult> translate(
    String text, {
    required String targetLang,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.notConfigured,
        'missing key',
      );
    }
    final String to = switch (targetLang) {
      'zh' => 'zh-Hans',
      'en' => 'en',
      _ => targetLang,
    };
    final Uri uri = Uri.https(
      'api.cognitive.microsofttranslator.com',
      '/translate',
      <String, String>{'api-version': '3.0', 'from': sourceLang, 'to': to},
    );
    final HttpResponseBody response;
    try {
      response = await _post(
        uri,
        <String, String>{
          'Ocp-Apim-Subscription-Key': apiKey.trim(),
          if (region.trim().isNotEmpty)
            'Ocp-Apim-Subscription-Region': region.trim(),
          'Content-Type': 'application/json',
        },
        jsonEncode(<Map<String, String>>[
          <String, String>{'Text': text},
        ]),
      );
    } catch (error) {
      throw TranslationException(TranslationErrorKind.network, '$error');
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw TranslationException(
        TranslationErrorKind.quota,
        'auth ${response.statusCode}',
      );
    }
    if (response.statusCode == 429) {
      throw const TranslationException(
        TranslationErrorKind.quota,
        'rate limited',
      );
    }
    if (response.statusCode != 200) {
      throw TranslationException(
        TranslationErrorKind.network,
        'http ${response.statusCode}',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (error) {
      throw TranslationException(TranslationErrorKind.badResponse, '$error');
    }
    final String? translated = _firstTranslation(decoded);
    if (translated == null || translated.trim().isEmpty) {
      throw const TranslationException(
        TranslationErrorKind.badResponse,
        'empty',
      );
    }
    return TranslationResult(text: translated.trim(), source: label);
  }

  static String? _firstTranslation(Object? decoded) {
    if (decoded is! List || decoded.isEmpty) {
      return null;
    }
    final Object? first = decoded.first;
    if (first is! Map<String, Object?>) {
      return null;
    }
    final Object? list = first['translations'];
    if (list is! List || list.isEmpty) {
      return null;
    }
    final Object? item = list.first;
    return item is Map<String, Object?> ? item['text'] as String? : null;
  }

  static Future<HttpResponseBody> _httpPost(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) => postForm(uri, headers, body);
}

/// POST 表单/JSON 的共用实现（不引第三方 HTTP 包）。
Future<HttpResponseBody> postForm(
  Uri uri,
  Map<String, String> headers,
  String body,
) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  try {
    final HttpClientRequest request = await client.postUrl(uri);
    headers.forEach((String key, String value) {
      request.headers.set(key, value);
    });
    request.add(utf8.encode(body));
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    return HttpResponseBody(response.statusCode, text);
  } finally {
    client.close(force: true);
  }
}

/// 按设置挑一个来源；缺 Key 时照样返回实现，由它自己抛 `notConfigured`，
/// 这样界面能告诉用户"去填 Key"，而不是悄悄换成别的来源。
Translator translatorFor({
  required TranslateProviderSetting provider,
  required String apiKey,
  required String region,
  required String sourceLang,
}) {
  return switch (provider) {
    TranslateProviderSetting.mymemory => MyMemoryTranslator(),
    TranslateProviderSetting.deepl => DeepLTranslator(apiKey: apiKey),
    TranslateProviderSetting.azure => AzureTranslator(
      apiKey: apiKey,
      region: region,
      sourceLang: sourceLang,
    ),
  };
}
