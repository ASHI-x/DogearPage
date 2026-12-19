import 'package:flutter/foundation.dart';

/// 一本书。字段与 `books` 表一一对应。
@immutable
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.format,
    required this.chapterCount,
    required this.wordCount,
    required this.progressPercent,
    required this.createdAt,
    required this.updatedAt,
    required this.draft,
    this.author,
    this.language,
    this.coverPath,
    this.sourcePath,
    this.lastReadAt,
    this.categoryId,
  });

  final String id;
  final String title;
  final String? author;
  final String? language;
  final String? coverPath;

  /// 导入来源：原始文件路径或 `paste` / `ocr`。
  final String? sourcePath;

  /// `txt` / `md` / `epub` / `pdf` 等。
  final String format;

  final int chapterCount;
  final int wordCount;

  /// 0–1。
  final double progressPercent;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastReadAt;

  /// 草稿态：解析结果未确认，不参与阅读统计。
  final bool draft;

  /// 书架分类 ID；`null` 表示未分类（v9 新增）。
  final String? categoryId;

  bool get hasAuthor => author != null && author!.trim().isNotEmpty;

  /// 进度百分比文本，保留一位小数会显得虚假精确，这里取整。
  String get progressLabel => '${(progressPercent * 100).round()}%';

  factory Book.fromRow(Map<String, Object?> row) {
    return Book(
      id: row['id']! as String,
      title: row['title']! as String,
      author: row['author'] as String?,
      language: row['lang'] as String?,
      coverPath: row['cover_path'] as String?,
      sourcePath: row['source'] as String?,
      format: (row['format'] as String?) ?? 'txt',
      chapterCount: (row['chapter_count'] as int?) ?? 0,
      wordCount: (row['word_count'] as int?) ?? 0,
      progressPercent: ((row['progress_percent'] as num?) ?? 0).toDouble(),
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
      lastReadAt: row['last_read_at'] == null
          ? null
          : DateTime.parse(row['last_read_at']! as String),
      draft: ((row['draft'] as int?) ?? 0) == 1,
      categoryId: row['category_id'] as String?,
    );
  }
}

/// 一章。正文不进数据库，`contentRef` 指向数据目录里的文件。
@immutable
class Chapter {
  const Chapter({
    required this.id,
    required this.bookId,
    required this.index,
    required this.contentRef,
    this.title,
    this.charOffset = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : // 命名参数无法用私有字段做初始化形参（`this._createdAt` 不是合法命名
       // 参数），这里保留可读的参数名，空值交给 getter 回落到 [epoch]。
       // ignore: prefer_initializing_formals
       _createdAt = createdAt,
       // ignore: prefer_initializing_formals
       _updatedAt = updatedAt;

  final String id;
  final String bookId;

  /// 从 0 开始的章序。
  final int index;

  /// 相对数据根目录的正文文件路径，例如 `books/<bookId>/0.txt`。
  final String contentRef;

  final String? title;

  /// 本章在全书里的起始字符偏移（导入时累加写入）。
  /// 旧库没有这个值，全是 0，进度会回落到按章序估算。
  final int charOffset;

  final DateTime? _createdAt;
  final DateTime? _updatedAt;

  /// 本章创建时间。
  ///
  /// `chapters` 表第一版就有 `created_at`；解析不出来或手工构造的实例没给
  /// 时间时回落到 [epoch]，而不是用「现在」把旧章节伪造成刚创建。
  DateTime get createdAt => _createdAt ?? epoch;

  /// 本章最后编辑时间。标题或正文改动时由仓库刷新。
  DateTime get updatedAt => _updatedAt ?? epoch;

  /// 缺时间时的兜底：1970-01-01 00:00 UTC。
  static final DateTime epoch = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  );

  String get displayTitle =>
      (title ?? '').trim().isEmpty ? '第 ${index + 1} 章' : title!;

  factory Chapter.fromRow(Map<String, Object?> row) {
    return Chapter(
      id: row['id']! as String,
      bookId: row['book_id']! as String,
      index: (row['idx'] as int?) ?? 0,
      contentRef: row['content_ref']! as String,
      title: row['title'] as String?,
      charOffset: (row['char_offset'] as num?)?.toInt() ?? 0,
      createdAt: _parseTime(row['created_at']),
      updatedAt: _parseTime(row['updated_at']),
    );
  }

  /// 解析 ISO 时间字符串；空值或坏数据返回 null，由 getter 回落到 [epoch]。
  static DateTime? _parseTime(Object? value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }
}

/// 硬替换章节时提交的一章：标题 + 正文。
///
/// 与 [DraftChapter]（导入草稿）职责不同：这里不携带编码、跳过等导入信息，
/// 只描述最终要落库的内容，供 `BookRepository.replaceChapters` 使用。
@immutable
class ChapterDraft {
  const ChapterDraft({required this.title, required this.content});

  final String? title;
  final String content;
}

/// 阅读位置。锚点 = 章节 ID + 字符偏移 + 文本哈希。
@immutable
class ReadingPosition {
  const ReadingPosition({
    required this.bookId,
    required this.chapterId,
    required this.charOffset,
    required this.textHash,
    required this.percent,
    required this.updatedAt,
  });

  final String bookId;
  final String chapterId;
  final int charOffset;
  final String textHash;
  final double percent;
  final DateTime updatedAt;

  factory ReadingPosition.fromRow(Map<String, Object?> row) {
    return ReadingPosition(
      bookId: row['book_id']! as String,
      chapterId: row['chapter_id']! as String,
      charOffset: (row['char_offset'] as int?) ?? 0,
      textHash: (row['text_hash'] as String?) ?? '',
      percent: ((row['percent'] as num?) ?? 0).toDouble(),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}
