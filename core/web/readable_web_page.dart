import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';

/// 从网页抓取并提取出的可读正文。
///
/// [paragraphs] 已去掉标签、解码实体、压平空白，每个元素是一段可直接显示的
/// 纯文本；[truncated] 表示响应体超过 [maxResponseBytes] 被截断，尾部可能不完整。
class ReadableWebPage {
  const ReadableWebPage({
    required this.title,
    required this.url,
    required this.paragraphs,
    this.truncated = false,
  });

  /// 页面 `<title>` 的纯文本；没有时为空串。
  final String title;

  /// 规范化后的请求地址（已补协议、去片段）。
  final String url;

  /// 正文段落，按文档顺序排列。
  final List<String> paragraphs;

  /// 响应体是否超过 2 MB 上限而被截断。
  final bool truncated;

  /// 响应体上限：2 MB。
  static const int maxResponseBytes = 2 * 1024 * 1024;

  /// 单次请求总超时（连接、响应头与响应体合计）。
  static const Duration requestTimeout = Duration(seconds: 15);
}

/// 规范化用户输入的网址：只允许 http/https，缺协议时补 `https://`。
///
/// 空串、非法地址与其它协议（file、javascript、data 等）抛 [FormatException]。
Uri normalizeReadableUrl(String input) {
  final String trimmed = input.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('URL is empty');
  }
  // `host:port` 里的冒号不是协议；其余带冒号前缀的输入按显式协议处理，
  // 这样 mailto:/javascript:/data: 不会因为补 https:// 而被误当成域名。
  final bool looksLikeHostPort = RegExp(r'^[a-zA-Z0-9.\-]+:\d+(?:[/?#]|$)')
      .hasMatch(trimmed);
  final bool hasScheme =
      !looksLikeHostPort &&
      RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:').hasMatch(trimmed);
  final String withScheme = hasScheme ? trimmed : 'https://$trimmed';
  final Uri? uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) {
    throw FormatException('Invalid URL: $input');
  }
  final String scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') {
    throw FormatException('Unsupported URL scheme: ${uri.scheme}');
  }
  return uri.removeFragment();
}

/// 抓取 [url] 并提取可读正文；不执行 JavaScript，只解析返回的 HTML。
///
/// - 只允许 http/https，缺协议时自动补 `https://`；
/// - 15 秒超时（连接、响应头与响应体合计）；
/// - 只接受 2xx 响应，响应体最多读取 [ReadableWebPage.maxResponseBytes]；
/// - 字符集优先取 `Content-Type` 的 charset，认不出或缺失时按 UTF-8 宽松解码；
/// - [client] 由调用方复用时不会被关闭，内部自建的客户端会在结束时关闭。
/// - [timeout] 仅供测试缩短等待，默认 15 秒。
Future<ReadableWebPage> loadReadablePage(
  String url, {
  HttpClient? client,
  Duration timeout = ReadableWebPage.requestTimeout,
}) async {
  final Uri uri = normalizeReadableUrl(url);
  final bool ownsClient = client == null;
  final HttpClient http = client ?? HttpClient();
  if (ownsClient) {
    http.connectionTimeout = timeout;
  }
  try {
    return await _fetchReadablePage(http, uri).timeout(timeout);
  } finally {
    if (ownsClient) {
      http.close(force: true);
    }
  }
}

/// 纯函数正文提取：不联网，便于单测与复用。
///
/// [url] 与 [truncated] 原样带入结果；[html] 可以是完整文档，也可以是片段。
ReadableWebPage extractReadable(
  String html, {
  String url = '',
  bool truncated = false,
}) {
  final String title = _extractTitle(html);
  final List<String> paragraphs = _extractParagraphs(html);
  return ReadableWebPage(
    title: title,
    url: url,
    paragraphs: paragraphs,
    truncated: truncated,
  );
}

Future<ReadableWebPage> _fetchReadablePage(HttpClient http, Uri uri) async {
  final HttpClientRequest request = await http.getUrl(uri);
  request.followRedirects = true;
  request.maxRedirects = 5;
  request.headers.set(
    HttpHeaders.acceptHeader,
    'text/html,application/xhtml+xml;q=0.9,text/plain;q=0.8,*/*;q=0.5',
  );
  request.headers.set(
    HttpHeaders.acceptLanguageHeader,
    'zh-CN,zh;q=0.9,en;q=0.8',
  );
  request.headers.set(
    HttpHeaders.userAgentHeader,
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36 DogearPage/0.41',
  );
  final HttpClientResponse response = await request.close();
  if (response.statusCode < 200 || response.statusCode >= 300) {
    // 把错误页排空，连接回到池里；随后抛错由界面统一显示失败态。
    try {
      await response.drain<void>();
    } on Object {
      // 排空失败不影响状态码错误本身。
    }
    throw HttpException('HTTP ${response.statusCode}', uri: uri);
  }
  final String? charset = _charsetFromHeaders(response.headers);
  final (Uint8List bytes, bool truncated) = await _readCappedBody(
    response,
    ReadableWebPage.maxResponseBytes,
  );
  final String html = _decodeBytes(bytes, charset);
  final ReadableWebPage extracted = extractReadable(
    html,
    url: uri.toString(),
    truncated: truncated,
  );
  return extracted;
}

/// 读取响应体，最多保留 [maxBytes] 字节；超出时停止并标记截断。
Future<(Uint8List, bool)> _readCappedBody(
  Stream<List<int>> stream,
  int maxBytes,
) async {
  final BytesBuilder builder = BytesBuilder(copy: false);
  int received = 0;
  bool truncated = false;
  await for (final List<int> chunk in stream) {
    if (chunk.isEmpty) {
      continue;
    }
    final int remaining = maxBytes - received;
    if (remaining <= 0) {
      truncated = true;
      break;
    }
    if (chunk.length > remaining) {
      builder.add(chunk.sublist(0, remaining));
      received += remaining;
      truncated = true;
      break;
    }
    builder.add(chunk);
    received += chunk.length;
  }
  return (builder.takeBytes(), truncated);
}

String? _charsetFromHeaders(HttpHeaders headers) {
  final String? contentType = headers.value(HttpHeaders.contentTypeHeader);
  if (contentType == null) {
    return null;
  }
  final RegExpMatch? match = RegExp(
    r'''charset\s*=\s*["']?([^;"'\s]+)''',
    caseSensitive: false,
  ).firstMatch(contentType);
  return match?.group(1);
}

String _decodeBytes(Uint8List bytes, String? charset) {
  final String name = (charset ?? '').trim().toLowerCase();
  String text;
  if (name == 'gbk' ||
      name == 'gb2312' ||
      name == 'gb18030' ||
      name == 'cp936' ||
      name == 'windows-936' ||
      name == 'x-gbk') {
    text = const GbkCodec(allowInvalid: true).decode(bytes);
  } else if (name == 'big5' || name == 'big-5' || name == 'cp950') {
    text = const Big5Codec(allowInvalid: true).decode(bytes);
  } else if (name == 'iso-8859-1' ||
      name == 'iso8859-1' ||
      name == 'latin1' ||
      name == 'latin-1' ||
      name == 'windows-1252' ||
      name == 'cp1252') {
    text = latin1.decode(bytes);
  } else {
    // UTF-8（含显式声明与未知/缺失 charset）宽松解码，坏字节换成替换字符。
    text = utf8.decode(bytes, allowMalformed: true);
  }
  if (text.startsWith('\uFEFF')) {
    text = text.substring(1);
  }
  return text;
}

/// 块级边界用私有占位符标记，源文档里的换行与空白一律压成单个空格。
const String _blockBreak = '\u0000';

final RegExp _commentPattern = RegExp(r'<!--[\s\S]*?-->');

final RegExp _titlePattern = RegExp(
  r'<title\b[^>]*>([\s\S]*?)</title\s*>',
  caseSensitive: false,
);

final RegExp _headPattern = RegExp(
  r'<head\b[^>]*>[\s\S]*?</head\s*>',
  caseSensitive: false,
);

final RegExp _removedElementPattern = RegExp(
  r'<(script|style|nav|footer|header)\b[^>]*>[\s\S]*?</\1\s*>',
  caseSensitive: false,
);

final RegExp _unclosedRemovedElementPattern = RegExp(
  r'<(script|style|nav|footer|header)\b[^>]*>[\s\S]*$',
  caseSensitive: false,
);

final RegExp _blockTagPattern = RegExp(
  r'</?(?:address|article|aside|blockquote|br|caption|dd|details|div|dl|dt|'
  r'fieldset|figcaption|figure|footer|form|h[1-6]|header|hgroup|hr|legend|li|'
  r'main|nav|ol|p|pre|section|summary|table|tbody|tfoot|thead|tr|ul)\b[^>]*>',
  caseSensitive: false,
);

final RegExp _cellTagPattern = RegExp(
  r'</?(?:td|th)\b[^>]*>',
  caseSensitive: false,
);

final RegExp _tagPattern = RegExp(r'</?[a-zA-Z][^>]*>|<![^>]*>|<\?[\s\S]*?\?>');

final RegExp _entityPattern = RegExp(
  r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z][a-zA-Z0-9]*);',
);

final RegExp _whitespacePattern = RegExp(
  r'[\s\u00A0\u200B\uFEFF]+',
  unicode: true,
);

const Map<String, String> _namedEntities = <String, String>{
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ensp': ' ',
  'emsp': ' ',
  'thinsp': ' ',
  'ndash': '\u2013',
  'mdash': '\u2014',
  'hellip': '\u2026',
  'middot': '\u00B7',
  'bull': '\u2022',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
  'laquo': '\u00AB',
  'raquo': '\u00BB',
  'copy': '\u00A9',
  'reg': '\u00AE',
  'trade': '\u2122',
  'deg': '\u00B0',
  'plusmn': '\u00B1',
  'times': '\u00D7',
  'divide': '\u00F7',
  'frac12': '\u00BD',
  'frac14': '\u00BC',
  'frac34': '\u00BE',
  'sect': '\u00A7',
  'para': '\u00B6',
  'euro': '\u20AC',
  'pound': '\u00A3',
  'yen': '\u00A5',
  'cent': '\u00A2',
  'larr': '\u2190',
  'rarr': '\u2192',
  'uarr': '\u2191',
  'darr': '\u2193',
  'zwnj': '\u200C',
  'zwj': '\u200D',
};

String _extractTitle(String html) {
  final RegExpMatch? match = _titlePattern.firstMatch(html);
  if (match == null) {
    return '';
  }
  final String raw = _decodeEntities(
    match.group(1)!.replaceAll(_tagPattern, ''),
  );
  return raw.replaceAll(_whitespacePattern, ' ').trim();
}

List<String> _extractParagraphs(String html) {
  String text = html;
  text = text.replaceAll(_commentPattern, ' ');
  text = text.replaceAll(_headPattern, ' ');
  text = text.replaceAll(_titlePattern, ' ');
  // 成对标签整段剔除（含内部文字）；循环两轮以处理简单的相邻/嵌套重复。
  for (int i = 0; i < 2; i++) {
    final String next = text.replaceAll(_removedElementPattern, ' ');
    if (next == text) {
      break;
    }
    text = next;
  }
  text = text.replaceAll(_unclosedRemovedElementPattern, ' ');
  text = text.replaceAll(_blockTagPattern, _blockBreak);
  text = text.replaceAll(_cellTagPattern, ' ');
  text = text.replaceAll(_tagPattern, '');
  text = _decodeEntities(text);
  text = text.replaceAll(_whitespacePattern, ' ');
  final List<String> paragraphs = <String>[];
  for (final String part in text.split(_blockBreak)) {
    final String paragraph = part.trim();
    if (paragraph.isNotEmpty) {
      paragraphs.add(paragraph);
    }
  }
  return List<String>.unmodifiable(paragraphs);
}

String _decodeEntities(String input) {
  return input.replaceAllMapped(_entityPattern, (Match match) {
    final String body = match.group(1)!;
    if (body.startsWith('#')) {
      final bool hex =
          body.length > 1 &&
          (body.codeUnitAt(1) == 0x78 || body.codeUnitAt(1) == 0x58);
      final int? codePoint = hex
          ? int.tryParse(body.substring(2), radix: 16)
          : int.tryParse(body.substring(1));
      final String? decoded = _fromCodePoint(codePoint);
      return decoded ?? match.group(0)!;
    }
    return _namedEntities[body.toLowerCase()] ?? match.group(0)!;
  });
}

String? _fromCodePoint(int? codePoint) {
  if (codePoint == null ||
      codePoint <= 0 ||
      codePoint > 0x10FFFF ||
      (codePoint >= 0xD800 && codePoint <= 0xDFFF)) {
    return null;
  }
  return String.fromCharCodes(<int>[codePoint]);
}
