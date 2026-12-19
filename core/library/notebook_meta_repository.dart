import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 一条笔记关联：指向另一条笔记，或一条外部链接。
class NotebookLink {
  const NotebookLink({
    required this.id,
    required this.fromEntryId,
    required this.kind,
    this.toEntryId,
    this.label,
    this.url,
    this.targetText,
    this.targetBookTitle,
    this.targetChapterTitle,
  });

  final String id;
  final String fromEntryId;

  /// `entry` 指向笔记，`url` 指向外部链接。
  final String kind;
  final String? toEntryId;
  final String? label;
  final String? url;

  /// 目标笔记的正文片段与出处，列表展示用。
  final String? targetText;
  final String? targetBookTitle;
  final String? targetChapterTitle;

  bool get isUrl => kind == 'url';

  factory NotebookLink.fromRow(Map<String, Object?> row) {
    return NotebookLink(
      id: row['id'] as String? ?? '',
      fromEntryId: row['from_entry_id'] as String? ?? '',
      kind: row['kind'] as String? ?? 'entry',
      toEntryId: row['to_entry_id'] as String?,
      label: row['label'] as String?,
      url: row['url'] as String?,
      targetText: row['target_text'] as String?,
      targetBookTitle: row['target_book_title'] as String?,
      targetChapterTitle: row['target_chapter_title'] as String?,
    );
  }
}

/// 笔记的标签与关联。
///
/// 单独的类而不是塞进 [AnnotationRepository]：两者关注点不同，
/// 迁移也各自独立（标签/关联是 v8 才有的结构）。
class NotebookMetaRepository {
  NotebookMetaRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  String _now() => clock.now().toUtc().toIso8601String();

  // ---------- 标签 ----------

  /// 一条笔记的标签。
  Future<List<String>> tagsOf(String entryId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'notebook_tags',
      columns: <String>['tag'],
      where: 'entry_id = ?',
      whereArgs: <Object?>[entryId],
      orderBy: 'created_at ASC',
    );
    return rows
        .map((Map<String, Object?> r) => r['tag'] as String)
        .toList(growable: false);
  }

  /// 整本笔记本的标签索引：笔记 id → 标签列表。
  Future<Map<String, List<String>>> tagsOfNotebook(String notebookId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT t.entry_id, t.tag
      FROM notebook_tags t
      JOIN notebook_entries e ON e.id = t.entry_id
      WHERE e.notebook_id = ? AND e.deleted_at IS NULL
      ORDER BY t.created_at ASC
      ''',
      <Object?>[notebookId],
    );
    final Map<String, List<String>> out = <String, List<String>>{};
    for (final Map<String, Object?> row in rows) {
      final String entryId = row['entry_id'] as String;
      (out[entryId] ??= <String>[]).add(row['tag'] as String);
    }
    return out;
  }

  /// 可复用标签列表：按使用次数降序、名称升序。
  Future<List<String>> allTags() async {
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT tag, COUNT(*) AS c
      FROM notebook_tags
      GROUP BY tag
      ORDER BY c DESC, tag ASC
    ''');
    return rows
        .map((Map<String, Object?> r) => r['tag'] as String)
        .toList(growable: false);
  }

  Future<void> addTag(String entryId, String tag) async {
    final String clean = tag.trim();
    if (clean.isEmpty) {
      return;
    }
    await database.insert('notebook_tags', <String, Object?>{
      'id': Id.next('tag'),
      'entry_id': entryId,
      'tag': clean,
      'created_at': _now(),
      'updated_at': _now(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeTag(String entryId, String tag) async {
    await database.delete(
      'notebook_tags',
      where: 'entry_id = ? AND tag = ?',
      whereArgs: <Object?>[entryId, tag],
    );
  }

  // ---------- 关联 ----------

  /// 一条笔记的关联（含目标笔记的正文与出处）。
  Future<List<NotebookLink>> linksOf(String entryId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT l.*,
             e.text AS target_text,
             b.title AS target_book_title,
             c.title AS target_chapter_title
      FROM notebook_links l
      LEFT JOIN notebook_entries e ON e.id = l.to_entry_id
      LEFT JOIN notebooks n ON n.id = e.notebook_id
      LEFT JOIN books b ON b.id = n.book_id
      LEFT JOIN chapters c ON c.id = e.chapter_id
      WHERE l.from_entry_id = ?
      ORDER BY l.created_at ASC
      ''',
      <Object?>[entryId],
    );
    return rows.map(NotebookLink.fromRow).toList(growable: false);
  }

  /// 新建关联。[bidirectional] 为真时同时写入反向关联。
  ///
  /// 同一对条目之间同方向的关联只保留一条；重复点击不会长出重复行
  /// （图视图会把重复边画成双线）。
  Future<void> addEntryLink({
    required String fromEntryId,
    required String toEntryId,
    String? label,
    bool bidirectional = false,
  }) async {
    if (fromEntryId == toEntryId) {
      return;
    }
    final String now = _now();
    await database.transaction((Transaction txn) async {
      await _insertEntryLink(
        txn,
        fromEntryId: fromEntryId,
        toEntryId: toEntryId,
        label: label,
        now: now,
      );
      if (bidirectional) {
        await _insertEntryLink(
          txn,
          fromEntryId: toEntryId,
          toEntryId: fromEntryId,
          label: label,
          now: now,
        );
      }
    });
  }

  Future<void> _insertEntryLink(
    Transaction txn, {
    required String fromEntryId,
    required String toEntryId,
    required String now,
    String? label,
  }) async {
    final List<Map<String, Object?>> existing = await txn.query(
      'notebook_links',
      columns: <String>['id'],
      where: 'from_entry_id = ? AND to_entry_id = ? AND kind = ?',
      whereArgs: <Object?>[fromEntryId, toEntryId, 'entry'],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return;
    }
    await txn.insert('notebook_links', <String, Object?>{
      'id': Id.next('link'),
      'from_entry_id': fromEntryId,
      'to_entry_id': toEntryId,
      'kind': 'entry',
      'label': label,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> addUrlLink({
    required String fromEntryId,
    required String url,
    String? label,
  }) async {
    final String clean = url.trim();
    if (clean.isEmpty) {
      return;
    }
    final String now = _now();
    await database.insert('notebook_links', <String, Object?>{
      'id': Id.next('link'),
      'from_entry_id': fromEntryId,
      'kind': 'url',
      'label': label,
      'url': clean,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> removeLink(String linkId) async {
    await database.delete(
      'notebook_links',
      where: 'id = ?',
      whereArgs: <Object?>[linkId],
    );
  }

  /// 备注条目里包含的角标备注：按章节与区间查找正文角标。
  ///
  /// [excludeAnnotationId] 是条目自身的标注 id：不排除的话，备注条目会把
  /// 自己当成「本条中的角标备注」列出来。
  Future<List<Annotation>> notesWithin({
    required String chapterId,
    required int startOffset,
    required int endOffset,
    String? excludeAnnotationId,
  }) async {
    final List<Map<String, Object?>> rows = await database.query(
      'annotations',
      where:
          'chapter_id = ? AND type = ? AND deleted_at IS NULL '
          'AND start_offset >= ? AND end_offset <= ? '
          '${excludeAnnotationId == null ? '' : 'AND id != ? '}',
      whereArgs: <Object?>[
        chapterId,
        'note',
        startOffset,
        endOffset,
        ?excludeAnnotationId,
      ],
      orderBy: 'start_offset ASC',
    );
    return rows.map(Annotation.fromRow).toList(growable: false);
  }
}
