/// html / epub / docx 的结构化正文解析。
///
/// 职责边界：只把文件字节还原成章节列表与能取到的元信息，不做入库、不碰界面、
/// 不联网。epub / docx 内部的 XML 按 BOM 与 XML 声明解码，其余编码交给
/// `TextEncoding` 探测。解析失败统一抛 [BookParseException]，由导入层转成
/// 中文短句，调用方不需要自行兜底未捕获异常。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/text/chapter_splitter.dart';
import 'package:dogearpage/core/text/text_encoding.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

/// 结构化格式的解析结果：章节与文件内声明的元信息。
///
/// 元信息可能缺失（字段为 `null`），导入层可用文件名兜底书名。
class ParsedBook {
  const ParsedBook({
    required this.chapters,
    this.title,
    this.author,
    this.language,
    this.encoding = TextEncodingKind.utf8,
    this.lossy = false,
    this.skipped = 0,
  });

  /// 按阅读顺序排好的章节，至少一章。
  final List<DraftChapter> chapters;

  /// 文件内声明的书名（epub 的 `dc:title`、docx 的核心属性、html 的 `<title>`）。
  final String? title;

  /// 文件内声明的作者，取不到时为 `null`。
  final String? author;

  /// 文件内声明的语言标签（如 `zh-CN`），取不到时为 `null`。
  final String? language;

  /// 正文实际使用的编码；epub / docx 的 XML 按 BOM 或 XML 声明解码。
  final TextEncodingKind encoding;

  /// 正文解码是否出现过无法还原的字节（替换字符 / 兜底 Latin-1）。
  /// 为 true 时导入确认页要提示「编码识别可能有误」。
  final bool lossy;

  /// 解析时跳过、没有入章的 spine 项数量（空章节、媒体类型不符、重复文件）。
  /// 大于 0 时导入确认页要提示「已跳过 N 章」。
  final int skipped;
}

/// 结构化格式解析失败。
///
/// [message] 是可直接展示的中文短句，界面层直接使用，不再套 ARB。
class BookParseException implements Exception {
  const BookParseException(this.message);

  /// 面向用户的中文短句。
  final String message;

  @override
  String toString() => message;
}

/// html / epub / docx 的正文解析入口。
///
/// 已知限制：只支持基于 xhtml 的 epub 2 / 3 与 docx；mobi、azw3 等私有容器
/// 不在支持范围。epub 的封面、脚注与内嵌样式会被忽略，只保留可读正文。
class BookFormatParser {
  const BookFormatParser({this.splitter = const ChapterSplitter()});

  /// 切章器。docx / html 没有标题结构时回落到它的既有规则。
  final ChapterSplitter splitter;

  /// 压缩包损坏、缺少必需部件时的统一提示。
  static const String corruptMessage = '文件损坏，无法解析。';

  /// ePub 的 spine 为空或没有任何可读正文时的提示。
  static const String epubNoTextMessage = 'ePub 里没有可读的章节。';

  /// ePub 带 DRM / 加密时的提示。界面按 ARB 文案再本地化。
  static const String epubEncryptedMessage = '这个 ePub 受 DRM 保护，无法导入。';

  /// 解析结果没有任何正文时的提示。
  static const String emptyTextMessage = '没有解析到可读文本。';

  /// 解析 html / xhtml 字节。
  ///
  /// `<h1>` ~ `<h3>` 作为章节标题，`<title>` 作为书名并在一章都没有时兼作
  /// 章节名；`<p>`、`<br>` 与块级标签转换行，实体统一解码。标签不闭合等
  /// 非规范写法会自动回落到正则去标签。
  ParsedBook parseHtml(Uint8List bytes) {
    final DecodedText decoded = TextEncoding.decode(bytes);
    final String source = _stripBom(decoded.text);
    if (source.trim().isEmpty) {
      throw const BookParseException(emptyTextMessage);
    }
    final _HtmlExtract extract = _extractHtml(source, markHeadings: true);
    final String body = extract.body;
    if (body.trim().isEmpty) {
      throw const BookParseException(emptyTextMessage);
    }
    final List<DraftChapter> chapters = splitter.split(
      body,
      format: extract.hasHeadings ? 'md' : 'txt',
    );
    if (chapters.isEmpty) {
      throw const BookParseException(emptyTextMessage);
    }
    // 没有分节标题的单页网页，用 <title> 给唯一的章节命名。
    final List<DraftChapter> named =
        (!extract.hasHeadings && chapters.length == 1 && extract.title != null)
        ? <DraftChapter>[
            DraftChapter(
              title: extract.title,
              content: chapters.single.content,
            ),
          ]
        : chapters;
    return ParsedBook(
      chapters: named,
      title: extract.title,
      encoding: decoded.encoding,
      lossy: decoded.lossy,
    );
  }

  /// 解析 ePub 字节。
  ///
  /// 读 `META-INF/container.xml` 定位 OPF，按 `<spine>` 顺序逐项拆章；章节名取
  /// `toc.ncx` 或 epub3 `nav` 的标题，取不到时用 xhtml 的 `<title>`，再取不到
  /// 用「第 N 章」。书名 / 作者 / 语言来自 OPF 的 `dc:title` / `dc:creator` /
  /// `dc:language`。
  ParsedBook parseEpub(Uint8List bytes) {
    final Archive archive = _openArchive(bytes, epub: true);
    final Map<String, ArchiveFile> entries = _indexEntries(archive);

    // 加密 / DRM 的 epub 仍能解出目录结构，但正文解不开；提前给出明确提示，
    // 不要让它变成「文件损坏」。字体混淆很常见，不能一刀切当 DRM。
    final List<_EncryptedResource> encrypted = _readEncryption(entries);

    final String? containerText = _readEntryText(
      entries,
      'META-INF/container.xml',
    );
    String? opfPath = containerText == null
        ? null
        : _containerOpfPath(containerText);
    opfPath ??= _firstEntryPath(entries, '.opf');
    if (opfPath == null) {
      throw const BookParseException(corruptMessage);
    }
    final String? opfText = _readEntryText(entries, opfPath);
    if (opfText == null) {
      throw const BookParseException(corruptMessage);
    }
    final XmlDocument opf = _parseXml(opfText);
    final String baseDir = p.posix.dirname(opfPath);
    final Map<String, _ManifestItem> manifest = _readManifest(opf, baseDir);
    final List<String> spine = _elementsByLocal(opf, 'itemref')
        .map((XmlElement element) => _attr(element, 'idref'))
        .whereType<String>()
        .toList(growable: false);
    if (spine.isEmpty || manifest.isEmpty) {
      throw const BookParseException(epubNoTextMessage);
    }

    final Map<String, String> tocTitles = _readTocTitles(entries, manifest);
    // 只有加密资源指向 spine 正文时才是 DRM；字体混淆（IDPF / Adobe）继续解正文。
    final Set<String> spinePaths = <String>{
      for (final String idref in spine)
        if (manifest[idref] != null) manifest[idref]!.path.toLowerCase(),
    };
    if (_hasDrm(encrypted, spinePaths, opfBaseDir: baseDir)) {
      throw const BookParseException(epubEncryptedMessage);
    }

    final List<DraftChapter> chapters = <DraftChapter>[];
    // spine 允许同一个 xhtml 被多个 itemref 引用（常见于分卷 / 锚点目录）。
    // 去掉 fragment 后路径相同的只取第一次，避免整章重复。
    final Set<String> seenPaths = <String>{};
    int skipped = 0;
    TextEncodingKind encoding = TextEncodingKind.utf8;
    bool lossy = false;
    bool sawBody = false;
    for (final String idref in spine) {
      final _ManifestItem? item = manifest[idref];
      if (item == null || item.path.isEmpty) {
        skipped++;
        continue;
      }
      if (item.mediaType.isNotEmpty && !item.mediaType.contains('html')) {
        skipped++;
        continue;
      }
      if (!seenPaths.add(item.path.toLowerCase())) {
        skipped++;
        continue;
      }
      final DecodedText? decoded = _decodeEntry(entries, item.path);
      if (decoded == null) {
        skipped++;
        continue;
      }
      final String raw = _stripBom(decoded.text);
      final _HtmlExtract extract = _extractHtml(raw, markHeadings: false);
      final String content = extract.body.trim();
      if (content.isEmpty) {
        skipped++;
        continue;
      }
      if (!sawBody) {
        encoding = decoded.encoding;
        sawBody = true;
      }
      lossy = lossy || decoded.lossy;
      chapters.add(
        DraftChapter(
          title:
              tocTitles[item.path] ??
              _nonEmpty(extract.title) ??
              '第 ${chapters.length + 1} 章',
          content: content,
        ),
      );
    }
    if (chapters.isEmpty) {
      throw const BookParseException(epubNoTextMessage);
    }

    return ParsedBook(
      chapters: chapters,
      title: _firstTextByLocal(opf, 'title'),
      author: _firstTextByLocal(opf, 'creator'),
      language: _firstTextByLocal(opf, 'language'),
      encoding: encoding,
      lossy: lossy,
      skipped: skipped,
    );
  }

  /// 解析 docx 字节。
  ///
  /// 只读 `word/document.xml` 的正文，并从 `docProps/core.xml` 取书名 / 作者 /
  /// 语言（取不到不影响正文）。`w:pStyle` 含 `Heading` 或「标题」的段落作为
  /// 章节标题，否则按 [ChapterSplitter] 的规则切分。
  ParsedBook parseDocx(Uint8List bytes) {
    final Archive archive = _openArchive(bytes);
    final Map<String, ArchiveFile> entries = _indexEntries(archive);

    final DecodedText? documentDecoded = _decodeEntry(
      entries,
      'word/document.xml',
    );
    if (documentDecoded == null) {
      throw const BookParseException(corruptMessage);
    }
    final String documentXml = _stripBom(documentDecoded.text);
    final XmlDocument document = _parseXml(documentXml);

    final List<_DocxParagraph> paragraphs = <_DocxParagraph>[];
    for (final XmlElement paragraph in _elementsByLocal(document, 'p')) {
      if (_hasAncestor(paragraph, 'p')) {
        continue;
      }
      final String text = _docxParagraphText(paragraph).trim();
      if (text.isEmpty) {
        continue;
      }
      paragraphs.add(
        _DocxParagraph(text: text, headingLevel: _docxHeadingLevel(paragraph)),
      );
    }
    if (paragraphs.isEmpty) {
      throw const BookParseException(emptyTextMessage);
    }

    final bool hasHeadings = paragraphs.any(
      (_DocxParagraph paragraph) => paragraph.headingLevel > 0,
    );
    final StringBuffer body = StringBuffer();
    for (final _DocxParagraph paragraph in paragraphs) {
      if (hasHeadings && paragraph.headingLevel > 0) {
        body.write('#' * paragraph.headingLevel);
        body.write(' ');
      }
      body.writeln(paragraph.text);
      body.writeln();
    }
    final List<DraftChapter> chapters = splitter.split(
      body.toString(),
      format: hasHeadings ? 'md' : 'txt',
    );
    if (chapters.isEmpty) {
      throw const BookParseException(emptyTextMessage);
    }

    String? title;
    String? author;
    String? language;
    final String? coreXml = _readEntryText(entries, 'docProps/core.xml');
    if (coreXml != null) {
      try {
        final XmlDocument core = XmlDocument.parse(coreXml);
        title = _firstTextByLocal(core, 'title');
        author = _firstTextByLocal(core, 'creator');
        language = _firstTextByLocal(core, 'language');
      } on XmlException {
        // 元信息损坏只是少几个字段，不影响正文阅读。
      }
    }

    return ParsedBook(
      chapters: chapters,
      title: title,
      author: author,
      language: language,
      encoding: documentDecoded.encoding,
      lossy: documentDecoded.lossy,
    );
  }
}

/// 清单项：正文路径与媒体类型。
class _ManifestItem {
  const _ManifestItem({
    required this.path,
    required this.mediaType,
    required this.properties,
  });

  final String path;
  final String mediaType;
  final String properties;
}

/// docx 段落：文本与识别出的标题层级（0 表示正文）。
class _DocxParagraph {
  const _DocxParagraph({required this.text, required this.headingLevel});

  final String text;
  final int headingLevel;
}

/// html 抽取结果。
class _HtmlExtract {
  const _HtmlExtract({
    required this.body,
    required this.hasHeadings,
    this.title,
  });

  final String body;
  final bool hasHeadings;
  final String? title;
}

/// 把 html 字节解码成带标题标记的纯文本。
///
/// 优先走 xml 解析器以保留结构；html 常有不闭合标签，失败时回落到正则。
_HtmlExtract _extractHtml(String html, {required bool markHeadings}) {
  try {
    final XmlDocument document = XmlDocument.parse(
      html,
      entityMapping: const XmlDefaultEntityMapping.html5(),
    );
    return _extractFromTree(document, markHeadings: markHeadings);
  } catch (_) {
    return _extractByRegex(html, markHeadings: markHeadings);
  }
}

_HtmlExtract _extractFromTree(
  XmlDocument document, {
  required bool markHeadings,
}) {
  String? title;
  for (final XmlElement element in _elementsByLocal(document, 'title')) {
    final String text = _collapse(element.innerText);
    if (text.isNotEmpty) {
      title = text;
      break;
    }
  }
  final _HtmlWalker walker = _HtmlWalker(markHeadings: markHeadings);
  walker.walk(document.rootElement);
  return _HtmlExtract(
    body: _tidy(walker.toString()),
    hasHeadings: walker.headingCount > 0,
    title: title,
  );
}

/// 正则兜底：不依赖标签闭合，先摘标题，再去标签、解码实体。
_HtmlExtract _extractByRegex(String html, {required bool markHeadings}) {
  final bool hasHeadings = RegExp(
    r'<h[1-3]\b',
    caseSensitive: false,
  ).hasMatch(html);

  String source = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), ' ');
  final RegExpMatch? titleMatch = RegExp(
    r'<title\b[^>]*>([\s\S]*?)</title\s*>',
    caseSensitive: false,
  ).firstMatch(source);
  final String? title = titleMatch == null
      ? null
      : _nonEmpty(
          _decodeEntities(_stripTags(titleMatch.group(1) ?? '')).trim(),
        );

  source = source.replaceAll(
    RegExp(
      r'<(script|style|noscript|head|template|svg)\b[^>]*>[\s\S]*?</\1\s*>',
      caseSensitive: false,
    ),
    ' ',
  );
  if (markHeadings) {
    source = source.replaceAllMapped(
      RegExp(r'<h([1-3])\b[^>]*>', caseSensitive: false),
      (Match match) => '\n${'#' * int.parse(match.group(1)!)} ',
    );
  } else {
    source = source.replaceAll(
      RegExp(r'<h[1-3]\b[^>]*>', caseSensitive: false),
      '\n',
    );
  }
  source = source.replaceAll(
    RegExp(r'</h[1-6]\s*>', caseSensitive: false),
    '\n',
  );
  source = source.replaceAll(
    RegExp(r'<br\b[^>]*>', caseSensitive: false),
    '\n',
  );
  source = source.replaceAll(_blockTagPattern, '\n');
  // 实体在去标签之后解码，避免 &lt;b&gt; 被当成标签吃掉。
  source = _decodeEntities(_stripTags(source));
  return _HtmlExtract(
    body: _tidy(source),
    hasHeadings: markHeadings && hasHeadings,
    title: title,
  );
}

/// 遍历 DOM 拼纯文本的小工具。
class _HtmlWalker {
  _HtmlWalker({required this.markHeadings});

  /// 是否把 `<h1>` ~ `<h3>` 写成 Markdown 标题行，交给切章器识别。
  final bool markHeadings;

  final StringBuffer _buffer = StringBuffer();
  int _headingCount = 0;

  int get headingCount => _headingCount;

  /// 这些标签只有噪声，整棵子树都不进正文。
  static const Set<String> _skipTags = <String>{
    'script',
    'style',
    'noscript',
    'head',
    'title',
    'template',
    'svg',
    'iframe',
  };

  void walk(XmlNode node) {
    for (final XmlNode child in node.children) {
      if (child is XmlText || child is XmlCDATA) {
        _buffer.write(_collapse(child.value ?? ''));
      } else if (child is XmlElement) {
        _walkElement(child);
      }
    }
  }

  void _walkElement(XmlElement element) {
    final String name = element.name.local.toLowerCase();
    if (_skipTags.contains(name)) {
      return;
    }
    if (name == 'br') {
      _buffer.write('\n');
      return;
    }
    final int heading = _headingLevel(name);
    if (heading > 0) {
      _headingCount++;
      _buffer.write('\n');
      if (markHeadings) {
        _buffer.write('#' * heading);
        _buffer.write(' ');
      }
      walk(element);
      _buffer.write('\n');
      return;
    }
    if (_blockTags.contains(name)) {
      _buffer.write('\n');
      walk(element);
      _buffer.write('\n');
      return;
    }
    walk(element);
  }

  @override
  String toString() => _buffer.toString();
}

/// 标题标签对应的层级；0 表示不是 1~3 级标题。
int _headingLevel(String name) {
  switch (name) {
    case 'h1':
      return 1;
    case 'h2':
      return 2;
    case 'h3':
      return 3;
    default:
      return 0;
  }
}

/// 需要断行的块级标签。
const Set<String> _blockTags = <String>{
  'p',
  'div',
  'li',
  'ul',
  'ol',
  'tr',
  'td',
  'th',
  'table',
  'thead',
  'tbody',
  'section',
  'article',
  'blockquote',
  'pre',
  'figure',
  'figcaption',
  'hr',
  'dd',
  'dt',
  'dl',
  'main',
  'header',
  'footer',
  'aside',
  'nav',
  'h4',
  'h5',
  'h6',
};

/// 正则兜底里需要换成换行的块级标签（含首尾斜杠）。
final RegExp _blockTagPattern = RegExp(
  r'</?(?:p|div|section|article|blockquote|pre|li|ul|ol|tr|td|th|table|'
  r'thead|tbody|figure|figcaption|hr|dl|dt|dd|main|header|footer|aside|nav|'
  r'h[4-6])\b[^>]*>',
  caseSensitive: false,
);

/// 把字节里的 zip 打开；任何损坏都折算成统一的失败提示。
///
/// [epub] 为 true 时，zip 级别的加密会报「受 DRM 保护」而不是「文件损坏」。
Archive _openArchive(Uint8List bytes, {bool epub = false}) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } on ArchivePasswordException {
    throw BookParseException(
      epub
          ? BookFormatParser.epubEncryptedMessage
          : BookFormatParser.corruptMessage,
    );
  } catch (_) {
    throw const BookParseException(BookFormatParser.corruptMessage);
  }
}

/// zip 条目索引。键统一小写并去掉 `./`、`/` 前缀，容忍大小写差异。
Map<String, ArchiveFile> _indexEntries(Archive archive) {
  final Map<String, ArchiveFile> entries = <String, ArchiveFile>{};
  for (final ArchiveFile file in archive.files) {
    if (file.isDirectory) {
      continue;
    }
    entries[_entryKey(file.name).toLowerCase()] = file;
  }
  return entries;
}

/// 读 zip 条目并解成字符串；条目不存在或解压失败时返回 `null`。
String? _readEntryText(Map<String, ArchiveFile> entries, String path) {
  final DecodedText? decoded = _decodeEntry(entries, path);
  return decoded == null ? null : _stripBom(decoded.text);
}

/// 读 zip 条目并保留解码结果（实际编码 + 是否有损），供 encoding/lossy 上报。
DecodedText? _decodeEntry(Map<String, ArchiveFile> entries, String path) {
  final ArchiveFile? file = entries[_entryKey(path).toLowerCase()];
  if (file == null) {
    return null;
  }
  try {
    final Uint8List content = file.content;
    if (content.isEmpty) {
      return const DecodedText(
        text: '',
        encoding: TextEncodingKind.utf8,
        lossy: false,
      );
    }
    return TextEncoding.decode(
      content,
      declaredEncoding: _declaredEncoding(content),
    );
  } catch (_) {
    return null;
  }
}

/// 加密清单里的一条：算法与它指向的资源。
class _EncryptedResource {
  const _EncryptedResource({required this.algorithm, required this.uri});

  final String algorithm;
  final String uri;
}

/// 解析 `META-INF/encryption.xml`。没有该文件、或清单损坏时返回空列表。
///
/// 该文件在未加密的 EPUB 里也很常见：Adobe / Apple / Kobo 只用它标记字体混淆，
/// 正文 xhtml 仍然是明文，不能见到就报 DRM。
List<_EncryptedResource> _readEncryption(Map<String, ArchiveFile> entries) {
  final String? xml = _readEntryText(entries, 'META-INF/encryption.xml');
  if (xml == null) {
    return const <_EncryptedResource>[];
  }
  try {
    final XmlDocument document = XmlDocument.parse(xml);
    final List<_EncryptedResource> resources = <_EncryptedResource>[];
    for (final XmlElement data in _elementsByLocal(document, 'EncryptedData')) {
      String algorithm = '';
      for (final XmlElement method in _elementsByLocal(
        data,
        'EncryptionMethod',
      )) {
        algorithm = _attr(method, 'Algorithm') ?? '';
        if (algorithm.isNotEmpty) {
          break;
        }
      }
      String uri = '';
      for (final XmlElement reference in _elementsByLocal(
        data,
        'CipherReference',
      )) {
        uri = _attr(reference, 'URI') ?? '';
        if (uri.isNotEmpty) {
          break;
        }
      }
      resources.add(_EncryptedResource(algorithm: algorithm, uri: uri));
    }
    return resources;
  } catch (_) {
    // 清单坏了就没有可确认的加密正文证据；让后续正文解析给出结论。
    return const <_EncryptedResource>[];
  }
}

/// 是否是字体混淆算法（不是 DRM）。IDPF 与 Adobe 两套最常见。
bool _isFontObfuscation(String algorithm) {
  final String value = algorithm.toLowerCase();
  return value.contains('idpf.org/2008/embedding') ||
      value.contains('ns.adobe.com/pdf/enc') ||
      value.contains('adobe:ns:meta') ||
      value.contains('obfuscation');
}

/// 是否有加密资源指向 spine 正文。
///
/// 只有「非字体混淆算法 + CipherReference 命中 spine 文档」才判 DRM；
/// 指向字体、样式或其它附属资源的加密条款一律不影响正文导入。
///
/// CipherReference 按 OCF 规范是相对容器根目录的，但部分工具写成相对 OPF
/// 目录或 META-INF，三种解析结果都要比对：只认一种会把加密正文当成明文导入，
/// 读者最终拿到的是一整本乱码。
bool _hasDrm(
  List<_EncryptedResource> resources,
  Set<String> spinePaths, {
  String opfBaseDir = '',
}) {
  for (final _EncryptedResource resource in resources) {
    if (resource.uri.isEmpty || _isFontObfuscation(resource.algorithm)) {
      continue;
    }
    final List<String> candidates = <String>[
      _entryKey(_resolvePath('', resource.uri)).toLowerCase(),
      _entryKey(_resolvePath('META-INF', resource.uri)).toLowerCase(),
      _entryKey(_resolvePath(opfBaseDir, resource.uri)).toLowerCase(),
    ];
    for (final String candidate in candidates) {
      if (candidate.isNotEmpty && spinePaths.contains(candidate)) {
        return true;
      }
    }
  }
  return false;
}

/// 从 XML 声明里取编码名。只扫开头 1 KiB，声明必须出现在最前面。
String? _declaredEncoding(Uint8List bytes) {
  final int limit = bytes.length < 1024 ? bytes.length : 1024;
  final String head = latin1.decode(bytes.sublist(0, limit));
  final RegExpMatch? match = RegExp(
    r'''<\?xml[^>]*?\bencoding\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(head);
  return match?.group(1)?.trim();
}

/// 按后缀找第一个条目，用于 container.xml 缺失时兜底定位 OPF。
String? _firstEntryPath(Map<String, ArchiveFile> entries, String suffix) {
  String? best;
  for (final String key in entries.keys) {
    if (!key.endsWith(suffix)) {
      continue;
    }
    if (best == null || key.length < best.length) {
      best = key;
    }
  }
  return best;
}

/// 从 container.xml 里取第一个 rootfile 的完整路径。
String? _containerOpfPath(String xml) {
  try {
    final XmlDocument document = XmlDocument.parse(xml);
    for (final XmlElement rootfile in _elementsByLocal(document, 'rootfile')) {
      final String? path = _attr(rootfile, 'full-path');
      if (path != null) {
        return _entryKey(path);
      }
    }
  } catch (_) {
    // 容器描述损坏时，调用方会退回扫描 .opf。
  }
  return null;
}

/// 解析 OPF 的 manifest，键为 item id。
Map<String, _ManifestItem> _readManifest(XmlDocument opf, String baseDir) {
  final Map<String, _ManifestItem> items = <String, _ManifestItem>{};
  for (final XmlElement item in _elementsByLocal(opf, 'item')) {
    final String? id = _attr(item, 'id');
    final String? href = _attr(item, 'href');
    if (id == null || href == null) {
      continue;
    }
    items[id] = _ManifestItem(
      path: _resolvePath(baseDir, href),
      mediaType: _attr(item, 'media-type') ?? '',
      properties: _attr(item, 'properties') ?? '',
    );
  }
  return items;
}

/// 收集目录标题：优先 toc.ncx，其次带 `nav` 属性的 xhtml。
Map<String, String> _readTocTitles(
  Map<String, ArchiveFile> entries,
  Map<String, _ManifestItem> manifest,
) {
  final Map<String, String> titles = <String, String>{};
  for (final _ManifestItem item in manifest.values) {
    final String lowerPath = item.path.toLowerCase();
    final bool isNcx =
        lowerPath.endsWith('.ncx') || item.mediaType.contains('dtbncx');
    if (isNcx) {
      _collectNcxTitles(entries, item.path, titles);
    } else if (item.properties.split(RegExp(r'\s+')).contains('nav')) {
      _collectNavTitles(entries, item.path, titles);
    }
  }
  return titles;
}

void _collectNcxTitles(
  Map<String, ArchiveFile> entries,
  String ncxPath,
  Map<String, String> out,
) {
  final String? xml = _readEntryText(entries, ncxPath);
  if (xml == null) {
    return;
  }
  try {
    final XmlDocument document = XmlDocument.parse(xml);
    final String baseDir = p.posix.dirname(ncxPath);
    for (final XmlElement navPoint in _elementsByLocal(document, 'navPoint')) {
      final XmlElement? content = _firstElement(navPoint, 'content');
      final String? label = _firstTextByLocal(navPoint, 'navLabel');
      final String? src = content == null ? null : _attr(content, 'src');
      if (src == null || label == null) {
        continue;
      }
      final String path = _resolvePath(baseDir, src);
      if (path.isNotEmpty) {
        out.putIfAbsent(path, () => label);
      }
    }
  } catch (_) {
    // 目录坏了不影响正文，只是章节名退化为 <title>。
  }
}

void _collectNavTitles(
  Map<String, ArchiveFile> entries,
  String navPath,
  Map<String, String> out,
) {
  final String? xml = _readEntryText(entries, navPath);
  if (xml == null) {
    return;
  }
  try {
    final XmlDocument document = XmlDocument.parse(xml);
    final String baseDir = p.posix.dirname(navPath);
    for (final XmlElement anchor in _elementsByLocal(document, 'a')) {
      if (!_insideNav(anchor)) {
        continue;
      }
      final String? href = _attr(anchor, 'href');
      final String label = _collapse(anchor.innerText);
      if (href == null || label.isEmpty) {
        continue;
      }
      final String path = _resolvePath(baseDir, href);
      if (path.isNotEmpty) {
        out.putIfAbsent(path, () => label);
      }
    }
  } catch (_) {
    // 同 toc.ncx：失败只是少一层章节名来源。
  }
}

/// 是否位于 `<nav>` 内，用来跳过页眉页脚里的链接。
bool _insideNav(XmlElement element) {
  XmlNode? parent = element.parent;
  while (parent != null) {
    if (parent is XmlElement && parent.name.local == 'nav') {
      return true;
    }
    parent = parent.parent;
  }
  return false;
}

/// 递归取 docx 段落的可见文字：`w:t` 取文本，`w:br` 换行，跳过域代码与删除文本。
String _docxParagraphText(XmlElement paragraph) {
  final StringBuffer buffer = StringBuffer();

  void walk(XmlNode node) {
    for (final XmlNode child in node.children) {
      if (child is! XmlElement) {
        continue;
      }
      final String local = child.name.local;
      if (local == 't') {
        buffer.write(child.innerText);
      } else if (local == 'br' || local == 'cr') {
        buffer.write('\n');
      } else if (local == 'tab') {
        buffer.write('\t');
      } else if (local != 'delText' && local != 'instrText') {
        walk(child);
      }
    }
  }

  walk(paragraph);
  return buffer.toString();
}

/// 识别 docx 段落标题层级；样式名含 `Heading` 或「标题」才算，0 表示正文。
int _docxHeadingLevel(XmlElement paragraph) {
  for (final XmlElement style in _elementsByLocal(paragraph, 'pStyle')) {
    final String? value = _attr(style, 'val');
    if (value == null) {
      continue;
    }
    final String lower = value.toLowerCase();
    if (!lower.contains('heading') && !value.contains('标题')) {
      continue;
    }
    final RegExpMatch? match = RegExp(r'[1-6]').firstMatch(value);
    final int level = match == null ? 1 : int.parse(match.group(0)!);
    // 只有 1~3 级算章节，4 级以下当普通段落。
    return level <= 3 ? level : 0;
  }
  return 0;
}

/// 判断元素是否有指定本地名的祖先，避免文本框里的段落被重复处理。
bool _hasAncestor(XmlElement element, String local) {
  XmlNode? parent = element.parent;
  while (parent != null) {
    if (parent is XmlElement && parent.name.local == local) {
      return true;
    }
    parent = parent.parent;
  }
  return false;
}

/// 按本地名遍历后代元素，兼容不同的命名空间前缀。
Iterable<XmlElement> _elementsByLocal(XmlNode node, String local) sync* {
  for (final XmlNode child in node.descendants) {
    if (child is XmlElement && child.name.local == local) {
      yield child;
    }
  }
}

/// 第一个指定本地名的后代元素。
XmlElement? _firstElement(XmlNode node, String local) {
  for (final XmlElement element in _elementsByLocal(node, local)) {
    return element;
  }
  return null;
}

/// 按本地名取属性，忽略 `dc:`、`w:` 之类的前缀。
String? _attr(XmlElement element, String local) {
  for (final XmlAttribute attribute in element.attributes) {
    if (attribute.name.local == local) {
      final String value = attribute.value.trim();
      if (value.isNotEmpty) {
        return value;
      }
    }
  }
  return null;
}

/// 第一个非空的后代文本，用于元信息字段。
String? _firstTextByLocal(XmlNode node, String local) {
  for (final XmlElement element in _elementsByLocal(node, local)) {
    final String text = _collapse(element.innerText);
    if (text.isNotEmpty) {
      return text;
    }
  }
  return null;
}

/// 把相对 href 解析成 zip 内的绝对路径，去掉锚点与查询串。
String _resolvePath(String baseDir, String href) {
  // 少数 epub 生成器把 href 写成反斜杠，先统一成 zip 里的正向斜杠。
  String path = href.trim().replaceAll('\\', '/');
  final int hash = path.indexOf('#');
  if (hash >= 0) {
    path = path.substring(0, hash);
  }
  final int query = path.indexOf('?');
  if (query >= 0) {
    path = path.substring(0, query);
  }
  if (path.isEmpty) {
    return '';
  }
  try {
    path = Uri.decodeComponent(path);
  } on ArgumentError {
    // 百分号转义不合法时按原文处理。
  }
  final String joined = baseDir.isEmpty || baseDir == '.'
      ? path
      : p.posix.join(baseDir, path);
  return p.posix.normalize(joined);
}

/// zip 条目名归一化：统一斜杠，去掉 `./` 与开头的 `/`。
String _entryKey(String name) {
  String key = name.replaceAll('\\', '/').trim();
  while (key.startsWith('./')) {
    key = key.substring(2);
  }
  if (key.startsWith('/')) {
    key = key.substring(1);
  }
  return key;
}

/// 解析内部 XML；不合法时折算成统一的损坏提示。
XmlDocument _parseXml(String xml) {
  try {
    return XmlDocument.parse(xml);
  } on XmlException {
    throw const BookParseException(BookFormatParser.corruptMessage);
  }
}

/// 空白折叠，避免缩进产生大量空行。
String _collapse(String text) =>
    text.replaceAll(RegExp(r'[ \t\r\n\u000C\u00A0]+'), ' ');

/// 逐行规整：行首尾空白去掉，空行折叠成一个段落间隔。
String _tidy(String raw) {
  final StringBuffer out = StringBuffer();
  bool pendingBreak = false;
  bool previousBlank = true;
  for (final String line in raw.split('\n')) {
    final String text = line.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim();
    if (text.isEmpty) {
      if (!previousBlank && out.isNotEmpty) {
        out.write('\n\n');
        previousBlank = true;
        pendingBreak = false;
      }
      continue;
    }
    if (pendingBreak) {
      out.write('\n');
    }
    out.write(text);
    pendingBreak = true;
    previousBlank = false;
  }
  return out.toString();
}

/// 正则兜底里的去标签。实体解码必须放在它之后。
String _stripTags(String text) => text.replaceAll(RegExp(r'<[^>]*>'), ' ');

/// 命名实体表。只覆盖常见排版实体，未列出的原样保留。
const Map<String, String> _namedEntities = <String, String>{
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': '\u00A0',
  'ensp': '\u2002',
  'emsp': '\u2003',
  'hellip': '\u2026',
  'mdash': '\u2014',
  'ndash': '\u2013',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
  'middot': '\u00B7',
  'bull': '\u2022',
  'copy': '\u00A9',
  'reg': '\u00AE',
  'trade': '\u2122',
  'laquo': '\u00AB',
  'raquo': '\u00BB',
  'times': '\u00D7',
  'divide': '\u00F7',
};

/// 实体匹配：命名实体与十进制 / 十六进制字符引用，分号可省略。
final RegExp _entityPattern = RegExp(
  r'&(#[xX][0-9a-fA-F]+|#\d+|[a-zA-Z][a-zA-Z0-9]{1,31});?',
);

/// 解码 html 实体，语法不合法的原样保留。
String _decodeEntities(String text) {
  if (!text.contains('&')) {
    return text;
  }
  return text.replaceAllMapped(_entityPattern, (Match match) {
    final String body = match.group(1)!;
    if (body.startsWith('#')) {
      final bool hex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
      final int? code = int.tryParse(
        body.substring(hex ? 2 : 1),
        radix: hex ? 16 : 10,
      );
      if (code == null || code <= 0 || code > 0x10FFFF) {
        return match.group(0)!;
      }
      if (code >= 0xD800 && code <= 0xDFFF) {
        return match.group(0)!;
      }
      return String.fromCharCode(code);
    }
    return _namedEntities[body.toLowerCase()] ?? match.group(0)!;
  });
}

/// 去掉 UTF-8 BOM，避免它挡住 XML 解析。
String _stripBom(String text) =>
    text.startsWith('\uFEFF') ? text.substring(1) : text;

/// 空字符串折算成 `null`，便于区分「没取到」与「取到空值」。
String? _nonEmpty(String? value) {
  final String text = value?.trim() ?? '';
  return text.isEmpty ? null : text;
}
