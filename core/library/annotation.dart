import 'package:flutter/foundation.dart';

/// 标注类型。划线只加下划线，备注额外带一个角标。
///
/// 模型：`highlight` 对应的是一条笔记本条目，它的 [Annotation.noteText] 是
/// 这条划线的「笔记」；`note` 是独立的正文注释，带 [Annotation.markerIndex]
/// 角标，一般不进笔记本，只有落在某条划线范围内时才在笔记本里随条展示。
enum AnnotationType { highlight, note }

/// 预置四种划线颜色，与标签一一对应（见策划书 6.3）。
enum HighlightColor {
  defaultColor('default'),
  emphasis('emphasis'),
  good('good'),
  vocab('vocab');

  const HighlightColor(this.id);

  /// 落库值，与 token 名对应。
  final String id;

  static HighlightColor fromId(String? id) {
    return HighlightColor.values.firstWhere(
      (HighlightColor c) => c.id == id,
      orElse: () => HighlightColor.defaultColor,
    );
  }
}

/// 一条标注：一个字符区间上的划线或备注。
@immutable
class Annotation {
  const Annotation({
    required this.id,
    required this.bookId,
    required this.chapterId,
    required this.startOffset,
    required this.endOffset,
    required this.text,
    required this.type,
    required this.color,
    required this.createdAt,
    this.label,
    this.noteText,
    this.markerIndex,
  });

  final String id;
  final String bookId;
  final String chapterId;
  final int startOffset;
  final int endOffset;
  final String text;
  final AnnotationType type;
  final HighlightColor color;

  /// 标签名，空表示未命名，界面按颜色给默认标签。
  final String? label;

  /// 正文内容：划线的「笔记」，或独立注释（角标）的正文。
  final String? noteText;

  /// 角标序号；只有独立注释（[AnnotationType.note]）有，划线为空。
  final int? markerIndex;

  final DateTime createdAt;

  bool get isNote => type == AnnotationType.note;

  factory Annotation.fromRow(Map<String, Object?> row) {
    return Annotation(
      id: row['id']! as String,
      bookId: row['book_id']! as String,
      chapterId: row['chapter_id']! as String,
      startOffset: (row['start_offset'] as int?) ?? 0,
      endOffset: (row['end_offset'] as int?) ?? 0,
      text: (row['selected_text'] as String?) ?? '',
      type: (row['type'] as String?) == 'note'
          ? AnnotationType.note
          : AnnotationType.highlight,
      color: HighlightColor.fromId(row['color'] as String?),
      label: row['label'] as String?,
      noteText: row['note_text'] as String?,
      markerIndex: row['marker_index'] as int?,
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }
}

/// 笔记本。
///
/// 书对应的同名本自动创建（[autoNamed] 为 true）；用户也可以手动新建
/// （[autoNamed] 为 false，[bookId] 可空，不跟随书名改名）。
@immutable
class Notebook {
  const Notebook({
    required this.id,
    required this.name,
    required this.autoNamed,
    this.bookId,
    this.entryCount = 0,
    this.updatedAt,
  });

  final String id;
  final String name;
  final bool autoNamed;
  final String? bookId;
  final int entryCount;
  final DateTime? updatedAt;

  factory Notebook.fromRow(Map<String, Object?> row, {int entryCount = 0}) {
    return Notebook(
      id: row['id']! as String,
      name: row['name']! as String,
      autoNamed: ((row['auto_named'] as int?) ?? 1) == 1,
      bookId: row['book_id'] as String?,
      entryCount: entryCount,
      updatedAt: row['updated_at'] == null
          ? null
          : DateTime.parse(row['updated_at']! as String),
    );
  }
}

/// 笔记本条目：原文句 + 可选译文 + 条目备注 + 位置锚点。
@immutable
class NotebookEntry {
  const NotebookEntry({
    required this.id,
    required this.notebookId,
    required this.text,
    required this.chapterId,
    required this.startOffset,
    required this.endOffset,
    required this.createdAt,
    this.annotationId,
    this.note,
    this.entryNote,
    this.translation,
    this.annotationType,
    this.highlightColor,
    this.chapterTitle,
    this.bookTitle,
    this.bookId,
    this.notebookName,
  });

  final String id;
  final String notebookId;
  final String? annotationId;
  final String text;
  final String? translation;
  final String? note;

  /// 条目备注：用户整理用，不显示在正文角标上。
  ///
  /// 与 [note] 分开存：`note` 是正文角标内容的镜像，`entry_note` 是这条
  /// 笔记自己的整理意见，两者互不覆盖。
  final String? entryNote;

  /// 来源标注的类型；手工条目为 null。
  final AnnotationType? annotationType;

  /// 来源划线的颜色；手工条目为 null。
  final HighlightColor? highlightColor;

  bool get isNoteEntry => annotationType == AnnotationType.note;

  bool get isHighlightEntry => annotationType == AnnotationType.highlight;
  final String chapterId;
  final int startOffset;
  final int endOffset;
  final DateTime createdAt;

  /// 关联章节标题，列表展示用，来自 JOIN。
  final String? chapterTitle;
  final String? bookTitle;

  /// 所属书籍 ID，跳回原文用。
  final String? bookId;

  /// 所属笔记本名，只有 [AnnotationRepository.entryById] 会带出。
  final String? notebookName;

  /// 列表预览用的备注：优先条目备注；旧数据只有正文备注镜像。
  String? get previewNote {
    final String? organize = entryNote;
    if (organize != null && organize.isNotEmpty) {
      return organize;
    }
    return note;
  }

  factory NotebookEntry.fromRow(Map<String, Object?> row) {
    return NotebookEntry(
      id: row['id']! as String,
      notebookId: row['notebook_id']! as String,
      annotationId: row['annotation_id'] as String?,
      text: (row['text'] as String?) ?? '',
      translation: row['translation'] as String?,
      note: row['note'] as String?,
      entryNote: row['entry_note'] as String?,
      annotationType: switch (row['annotation_type']) {
        'note' => AnnotationType.note,
        'highlight' => AnnotationType.highlight,
        _ => null,
      },
      highlightColor: row['annotation_color'] == null
          ? null
          : HighlightColor.fromId(row['annotation_color'] as String?),
      chapterId: row['chapter_id']! as String,
      startOffset: (row['start_offset'] as int?) ?? 0,
      endOffset: (row['end_offset'] as int?) ?? 0,
      createdAt: DateTime.parse(row['created_at']! as String),
      chapterTitle: row['chapter_title'] as String?,
      bookTitle: row['book_title'] as String?,
      bookId: row['notebook_book_id'] as String?,
      notebookName: row['notebook_name'] as String?,
    );
  }
}
