import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 一条查词/翻译缓存。
class CachedBody {
  const CachedBody({
    required this.scope,
    required this.key,
    required this.source,
    required this.body,
  });

  /// `word` 或 `sentence`。
  final String scope;

  /// 归一化后的词或句。
  final String key;

  /// `dict` / `offline` / `ai`。
  final String source;

  /// 已是排版好的纯文本。
  final String body;
}

/// 正文里一处"翻过"的标记。
class TranslationMark {
  const TranslationMark({
    required this.id,
    required this.bookId,
    required this.chapterId,
    required this.scope,
    required this.startOffset,
    required this.endOffset,
  });

  final String id;
  final String bookId;
  final String chapterId;
  final String scope;
  final int startOffset;
  final int endOffset;

  factory TranslationMark.fromRow(Map<String, Object?> row) {
    return TranslationMark(
      id: row['id'] as String? ?? '',
      bookId: row['book_id'] as String? ?? '',
      chapterId: row['chapter_id'] as String? ?? '',
      scope: row['scope'] as String? ?? 'word',
      startOffset: (row['start_offset'] as num?)?.toInt() ?? 0,
      endOffset: (row['end_offset'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 查词缓存与正文标记的落库部分。
class LookupRepository {
  LookupRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  /// 取缓存。命中返回正文，未命中返回 null。
  Future<CachedBody?> cached(String scope, String key) async {
    final List<Map<String, Object?>> rows = await database.query(
      'translation_cache',
      where: 'scope = ? AND cache_key = ?',
      whereArgs: <Object?>[scope, key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final Map<String, Object?> row = rows.first;
    return CachedBody(
      scope: row['scope'] as String? ?? scope,
      key: row['cache_key'] as String? ?? key,
      source: row['source'] as String? ?? 'dict',
      body: row['body'] as String? ?? '',
    );
  }

  /// 写缓存（覆盖旧版本；旧版本最多留 3 份由 `revisions` 决定，这里只留最新）。
  Future<void> putCache({
    required String scope,
    required String key,
    required String source,
    required String body,
  }) async {
    final String now = _iso(clock.now());
    await database.insert('translation_cache', <String, Object?>{
      'id': Id.next('tc'),
      'scope': scope,
      'cache_key': key,
      'source': source,
      'body': body,
      'created_at': now,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// 同一章里已翻过的区间，正文据此画标记。
  Future<List<TranslationMark>> marksOfChapter(String chapterId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'translation_marks',
      where: 'chapter_id = ?',
      whereArgs: <Object?>[chapterId],
      orderBy: 'start_offset ASC',
    );
    return rows
        .map(TranslationMark.fromRow)
        .toList(growable: false);
  }

  /// 记一处标记。同一区间重复命中时只留一条。
  Future<void> addMark({
    required String bookId,
    required String chapterId,
    required String scope,
    required int startOffset,
    required int endOffset,
  }) async {
    if (endOffset <= startOffset) {
      return;
    }
    final List<Map<String, Object?>> existing = await database.query(
      'translation_marks',
      columns: <String>['id'],
      where: 'chapter_id = ? AND start_offset = ? AND end_offset = ?',
      whereArgs: <Object?>[chapterId, startOffset, endOffset],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return;
    }
    await database.insert('translation_marks', <String, Object?>{
      'id': Id.next('tm'),
      'book_id': bookId,
      'chapter_id': chapterId,
      'scope': scope,
      'start_offset': startOffset,
      'end_offset': endOffset,
      'created_at': _iso(clock.now()),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  String _iso(DateTime time) => time.toUtc().toIso8601String();
}
