import 'package:flutter/foundation.dart';

/// 解析完成、等待用户确认的一章。
@immutable
class DraftChapter {
  const DraftChapter({required this.title, required this.content});

  final String? title;
  final String content;

  /// 去掉换行与空白后的字符数，用于字数统计。
  int get wordCount => content.replaceAll(RegExp(r'\s'), '').length;
}

/// 一份导入草稿。用户确认书名与作者后才正式入库。
@immutable
class BookDraft {
  const BookDraft({
    required this.title,
    required this.format,
    required this.chapters,
    this.author,
    this.language,
    this.sourcePath,
    this.encoding,
    this.skipped = 0,
    this.lossy = false,
  });

  final String title;
  final String? author;
  final String? language;
  final String format;
  final String? sourcePath;

  /// 探测到的编码名，只用于提示，不落库。
  final String? encoding;

  /// 解析时跳过、没有入章的项数（目前来自 epub spine）。
  final int skipped;

  /// 编码识别不可信（回落 Latin-1 或含替换字符），确认页需要提示。
  final bool lossy;

  final List<DraftChapter> chapters;

  int get chapterCount => chapters.length;

  int get wordCount =>
      chapters.fold(0, (int sum, DraftChapter c) => sum + c.wordCount);

  BookDraft copyWith({String? title, String? author}) {
    return BookDraft(
      title: title ?? this.title,
      author: author ?? this.author,
      language: language,
      format: format,
      sourcePath: sourcePath,
      encoding: encoding,
      skipped: skipped,
      lossy: lossy,
      chapters: chapters,
    );
  }
}
