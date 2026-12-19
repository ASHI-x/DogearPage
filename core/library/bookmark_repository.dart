import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 一条书签：锚定在「章节 + 字符偏移 + 文本哈希」上，和标注同一套规则。
class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.chapterId,
    required this.charOffset,
    this.firstSentence,
    this.note,
    required this.createdAt,
  });

  final String id;
  final String bookId;
  final String chapterId;
  final int charOffset;

  /// 书签所在句子的开头，列表里用来认位置。
  final String? firstSentence;

  final String? note;
  final DateTime createdAt;

  String get preview {
    final String text = (firstSentence ?? '').trim();
    if (text.isEmpty) {
      return '第 ${charOffset + 1} 字';
    }
    return text.length > 60 ? '${text.substring(0, 60)}…' : text;
  }

  factory Bookmark.fromRow(Map<String, Object?> row) {
    return Bookmark(
      id: row['id']! as String,
      bookId: row['book_id']! as String,
      chapterId: row['chapter_id']! as String,
      charOffset: (row['char_offset'] as num?)?.toInt() ?? 0,
      firstSentence: row['first_sentence'] as String?,
      note: row['note'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }
}

/// 书签仓库。表在 v1 就建好了，这一版才接上界面。
class BookmarkRepository {
  BookmarkRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  /// 一本书的书签，按位置排序，便于在详情页里对照章节。
  Future<List<Bookmark>> listOf(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'bookmarks',
      where: 'book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[bookId],
      orderBy: 'chapter_id ASC, char_offset ASC',
    );
    return rows.map(Bookmark.fromRow).toList(growable: false);
  }

  /// 当前位置是否已经有书签（避免同一处反复加）。
  Future<Bookmark?> findAt({
    required String chapterId,
    required int charOffset,
    int tolerance = 40,
  }) async {
    final List<Map<String, Object?>> rows = await database.query(
      'bookmarks',
      where: 'chapter_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[chapterId],
    );
    for (final Map<String, Object?> row in rows) {
      final int offset = (row['char_offset'] as num?)?.toInt() ?? 0;
      if ((offset - charOffset).abs() <= tolerance) {
        return Bookmark.fromRow(row);
      }
    }
    return null;
  }

  Future<Bookmark> add({
    required String bookId,
    required String chapterId,
    required int charOffset,
    required String textHash,
    String? firstSentence,
    String? note,
  }) async {
    final DateTime now = clock.now();
    final Bookmark bookmark = Bookmark(
      id: Id.next('bm'),
      bookId: bookId,
      chapterId: chapterId,
      charOffset: charOffset,
      firstSentence: firstSentence,
      note: note,
      createdAt: now,
    );
    await database.insert('bookmarks', <String, Object?>{
      'id': bookmark.id,
      'book_id': bookId,
      'chapter_id': chapterId,
      'char_offset': charOffset,
      'text_hash': textHash,
      'first_sentence': firstSentence,
      'note': note,
      'created_at': now.toUtc().toIso8601String(),
      'updated_at': now.toUtc().toIso8601String(),
    });
    return bookmark;
  }

  /// 改书签备注（详情页长按书签）。
  Future<void> updateNote(String bookmarkId, String? note) async {
    final String now = clock.now().toUtc().toIso8601String();
    final String? text = (note ?? '').trim().isEmpty ? null : note!.trim();
    await database.update(
      'bookmarks',
      <String, Object?>{'note': text, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[bookmarkId],
    );
  }

  /// 软删除，和其它数据一样留 30 天可恢复。
  Future<void> remove(String bookmarkId) async {
    final String now = clock.now().toUtc().toIso8601String();
    await database.update(
      'bookmarks',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[bookmarkId],
    );
  }
}
