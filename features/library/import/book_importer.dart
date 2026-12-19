import 'dart:io';
import 'dart:typed_data';

import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/text/book_format_parser.dart';
import 'package:dogearpage/core/text/chapter_splitter.dart';
import 'package:dogearpage/core/text/text_encoding.dart';
import 'package:path/path.dart' as p;

/// 解析失败时携带的、面向用户的短句（界面按需再套三段式提示）。
class ImportParseError {
  const ImportParseError(this.message);

  final String message;
}

/// 导入结果。
class ImportParseResult {
  const ImportParseResult.success(this.draft) : error = null;

  const ImportParseResult.failure(this.error) : draft = null;

  final BookDraft? draft;
  final ImportParseError? error;

  bool get isOk => draft != null;

  String? get errorMessage => error?.message;
}

/// 导入解析：按扩展名分派到纯文本或结构化解析，再生成草稿。
///
/// 纯文本（txt / md）先探测编码再切章；html / docx 交给 [BookFormatParser]
/// 抽正文与标题；epub 按 spine 一项一章。只做解析，不碰数据库；确认入库由
/// `BookRepository.createBook` 负责。
class BookImporter {
  const BookImporter({
    this.splitter = const ChapterSplitter(),
    this.formatParser = const BookFormatParser(),
  });

  final ChapterSplitter splitter;
  final BookFormatParser formatParser;

  /// 允许导入的扩展名（小写、不带点），供文件选择器与界面过滤。
  static const List<String> supportedExtensions = <String>[
    'txt',
    'md',
    'markdown',
    'html',
    'htm',
    'xhtml',
    'epub',
    'docx',
  ];

  /// 格式不认识时的提示。宁可拒绝，也不要把二进制当正文存成一本书。
  static const String unsupportedMessage = '不支持的格式，请选 txt、md、html、epub 或 docx。';

  /// 三种通用失败原因；界面按语言环境换成 ARB 文案后再展示。
  static const String emptyMessage = '文件是空的。';
  static const String noTextMessage = '没有解析到可读文本。';
  static const String tooLargeMessage = '文件过大，暂不支持导入。';

  /// 导入文件大小上限。界面在 `readAsBytes` 之前按这个值拦截，
  /// 避免 50 MB+ 的文件把主 isolate 撑爆。
  static const int maxImportBytes = 40 * 1024 * 1024;

  /// 解析本地文件。
  Future<ImportParseResult> parseFile(
    String path, {
    String? displayName,
  }) async {
    final File file = File(path);
    if (!await file.exists()) {
      return const ImportParseResult.failure(ImportParseError('文件不存在或无法读取。'));
    }
    // 先按文件长度拦截，再 readAsBytes：否则 100 MB 的误选文件会直接进内存。
    try {
      if (await file.length() > maxImportBytes) {
        return const ImportParseResult.failure(
          ImportParseError(tooLargeMessage),
        );
      }
    } catch (_) {
      // 取不到长度时交给下面的字节数再判一次。
    }
    final Uint8List bytes = await file.readAsBytes();
    return parseBytes(
      bytes,
      displayName: displayName ?? path,
      sourcePath: path,
    );
  }

  /// 解析内存中的字节。文件名只用于推断格式与默认书名。
  ///
  /// 任何解析异常都在这里折成失败结果：界面只处理返回值，不再需要 try。
  ImportParseResult parseBytes(
    Uint8List bytes, {
    required String displayName,
    String? sourcePath,
  }) {
    if (bytes.isEmpty) {
      return const ImportParseResult.failure(ImportParseError(emptyMessage));
    }
    // 界面正常路径已按文件大小拦过一次；直接调 parseBytes 的入口
    // （测试、粘贴导入、未来新增的批量导入）也必须守住同一条上限，
    // 不能把 40 MB 以上的字节交给编码探测与切章。
    if (bytes.length > maxImportBytes) {
      return const ImportParseResult.failure(ImportParseError(tooLargeMessage));
    }
    try {
      return _parse(bytes, displayName: displayName, sourcePath: sourcePath);
    } catch (_) {
      return const ImportParseResult.failure(
        ImportParseError(BookFormatParser.corruptMessage),
      );
    }
  }

  ImportParseResult _parse(
    Uint8List bytes, {
    required String displayName,
    String? sourcePath,
  }) {
    final String format = _resolveFormat(bytes, displayName);
    if (format.isEmpty) {
      return const ImportParseResult.failure(
        ImportParseError(unsupportedMessage),
      );
    }
    final String fallbackTitle = _cleanTitle(
      p.basenameWithoutExtension(displayName),
    );

    if (format == 'txt' || format == 'md') {
      final DecodedText decoded = TextEncoding.decode(bytes);
      final List<DraftChapter> chapters = splitter.split(
        decoded.text,
        format: format,
      );
      if (chapters.isEmpty) {
        return const ImportParseResult.failure(ImportParseError(noTextMessage));
      }
      return ImportParseResult.success(
        BookDraft(
          title: fallbackTitle,
          format: format,
          sourcePath: sourcePath,
          encoding: decoded.encoding.label,
          lossy: decoded.lossy,
          chapters: chapters,
        ),
      );
    }

    try {
      final ParsedBook parsed = switch (format) {
        'epub' => formatParser.parseEpub(bytes),
        'docx' => formatParser.parseDocx(bytes),
        _ => formatParser.parseHtml(bytes),
      };
      return _fromParsed(
        parsed,
        format: format,
        sourcePath: sourcePath,
        fallbackTitle: fallbackTitle,
      );
    } on BookParseException catch (error) {
      return ImportParseResult.failure(ImportParseError(error.message));
    }
  }

  /// 直接解析文本（粘贴导入、测试用）。
  ImportParseResult parseText(
    String text, {
    String title = '未命名',
    String format = 'txt',
  }) {
    final List<DraftChapter> chapters = splitter.split(text, format: format);
    if (chapters.isEmpty) {
      return const ImportParseResult.failure(ImportParseError(noTextMessage));
    }
    return ImportParseResult.success(
      BookDraft(title: title, format: format, chapters: chapters),
    );
  }

  /// 结构化解析结果转草稿：文件内元信息优先，文件名兜底。
  ImportParseResult _fromParsed(
    ParsedBook parsed, {
    required String format,
    required String fallbackTitle,
    String? sourcePath,
  }) {
    if (parsed.chapters.isEmpty) {
      return const ImportParseResult.failure(ImportParseError(noTextMessage));
    }
    return ImportParseResult.success(
      BookDraft(
        title: _cleanTitle(_cleanOptional(parsed.title) ?? fallbackTitle),
        author: _cleanOptional(parsed.author),
        language: _cleanOptional(parsed.language),
        format: format,
        sourcePath: sourcePath,
        encoding: parsed.encoding.label,
        skipped: parsed.skipped,
        lossy: parsed.lossy,
        chapters: parsed.chapters,
      ),
    );
  }

  /// 先看扩展名；扩展名不认识时看内容，纯文本才按 txt 收。
  ///
  /// 返回空串表示拒绝：二进制（含 NUL）、PDF、zip 但扩展名不对，
  /// 都不再「静默当 txt」存成垃圾书。
  static String _resolveFormat(Uint8List bytes, String pathOrName) {
    final String byExtension = _formatOf(pathOrName);
    if (byExtension.isNotEmpty) {
      // 扩展名与内容都对不上时宁可拒绝：.pdf 改名 .txt 是常见误操作。
      if ((byExtension == 'txt' || byExtension == 'md') &&
          !_looksLikeText(bytes)) {
        return '';
      }
      return byExtension;
    }
    return _looksLikeText(bytes) ? 'txt' : '';
  }

  static bool _looksLikeText(Uint8List bytes) {
    final int headLength = bytes.length < 4096 ? bytes.length : 4096;
    // BOM 是明确证据：UTF-16 的 ASCII 字符天然带 NUL，不能按二进制拒收。
    if (headLength >= 2 &&
        ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
            (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
      return true;
    }
    // PDF 与 zip（epub/docx）有固定魔数，识别成文本一定是错的。
    if (headLength >= 4) {
      if (bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46) {
        return false;
      }
      if (bytes[0] == 0x50 && bytes[1] == 0x4B) {
        return false;
      }
    }
    int nulCount = 0;
    for (int i = 0; i < headLength; i++) {
      if (bytes[i] == 0) {
        nulCount++;
      }
    }
    if (nulCount == 0) {
      return true;
    }
    // 无 BOM 的 UTF-16：ASCII 字符天然带 NUL。交给编码层按「NUL 同侧 +
    // 16 位码位可读率」判断；不规则夹杂 NUL 的二进制仍然拒收。
    return TextEncoding.looksLikeUtf16(bytes);
  }

  static String _formatOf(String pathOrName) {
    final String ext = p.extension(pathOrName).toLowerCase();
    return switch (ext) {
      '.txt' => 'txt',
      '.md' || '.markdown' => 'md',
      '.html' || '.htm' || '.xhtml' => 'html',
      '.epub' => 'epub',
      '.docx' => 'docx',
      _ => '',
    };
  }

  static String? _cleanOptional(String? value) {
    final String text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  /// 文件名常带括号、版本号等噪声，去掉尾部的下载后缀。
  static String _cleanTitle(String raw) {
    String title = raw
        .replaceAll(RegExp(r'\s*[\(\（\[].{0,20}[\)\）\]]\s*$'), '')
        .trim();
    if (title.isEmpty) {
      title = raw.trim();
    }
    return title.isEmpty ? '未命名' : title;
  }
}
