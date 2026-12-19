import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/library/vocab.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:dogearpage/core/utils/text_anchor.dart';
import 'package:sqflite/sqflite.dart';

/// 生词内容读写。
///
/// 只负责「词条是什么」：去重、出处、释义、删除。什么时候复习、下次什么时候
/// 再看由 [ReviewCardRepository] 决定；这里只顺手维护卡的内容与生命周期。
class VocabRepository {
  VocabRepository({required this.database, required this.clock, this.cards});

  final Database database;
  final Clock clock;

  /// 卡片仓储。为 null 时（部分单测）只写生词表。
  final ReviewCardRepository? cards;

  /// 加入生词库；已存在时只补出处与查词时间，不新建词条。
  Future<Vocab> addVocab({
    required String term,
    String? meaning,
    String pos = '',
    String lang = 'en',
    String? bookId,
    String? chapterId,
    String? sentence,
    int? startOffset,
    int? endOffset,
  }) async {
    final String normalized = term.trim();
    final String now = _iso(clock.now());

    final Vocab vocab = await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'vocab',
        where: 'term = ? AND pos = ? AND lang = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[normalized, pos, lang],
        limit: 1,
      );

      String vocabId;
      if (existing.isEmpty) {
        vocabId = Id.next('vocab');
        await txn.insert('vocab', <String, Object?>{
          'id': vocabId,
          'term': normalized,
          'lemma': normalized,
          'lang': lang,
          'pos': pos,
          'meanings': meaning,
          'source_book_id': bookId,
          'state': VocabState.newWord.id,
          'lookup_count': 1,
          'first_lookup_at': now,
          'last_lookup_at': now,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        vocabId = existing.first['id']! as String;
        await txn.update(
          'vocab',
          <String, Object?>{
            'lookup_count': ((existing.first['lookup_count'] as int?) ?? 0) + 1,
            'last_lookup_at': now,
            'updated_at': now,
            if (meaning != null && meaning.isNotEmpty) 'meanings': meaning,
          },
          where: 'id = ?',
          whereArgs: <Object?>[vocabId],
        );
      }

      if (sentence != null &&
          sentence.isNotEmpty &&
          chapterId != null &&
          bookId != null) {
        final List<Map<String, Object?>> sameSource = await txn.query(
          'vocab_sources',
          where: 'vocab_id = ? AND chapter_id = ? AND start_offset = ?',
          whereArgs: <Object?>[vocabId, chapterId, startOffset ?? 0],
          limit: 1,
        );
        if (sameSource.isEmpty) {
          await txn.insert('vocab_sources', <String, Object?>{
            'id': Id.next('vsrc'),
            'vocab_id': vocabId,
            'sentence_text': sentence,
            'book_id': bookId,
            'chapter_id': chapterId,
            'start_offset': startOffset ?? 0,
            'end_offset': endOffset ?? 0,
            'text_hash': TextAnchor.hashText(sentence),
            'created_at': now,
          });
        }
      }

      return _findById(txn, vocabId);
    });

    // 内容进库之后补卡：卡面存前/背面快照，句式题以后直接在这上面长。
    await cards?.ensureCardForVocab(
      vocabId: vocab.id,
      term: vocab.term,
      meaning: vocab.meaning,
      lang: vocab.lang,
    );
    return vocab;
  }

  /// 全部生词，按加入时间倒序；`dueOnly` 时只返回到期或新词。
  ///
  /// 默认不含暂停词；生词库的「已暂停」筛选需要显式传
  /// `includeSuspended: true`（或直接按 `state` 过滤），否则永远查不到。
  Future<List<Vocab>> listVocab({
    bool dueOnly = false,
    bool includeSuspended = false,
    VocabState? state,
  }) async {
    final String nowIso = _iso(clock.now());
    final List<String> conditions = <String>['v.deleted_at IS NULL'];
    final List<Object?> args = <Object?>[];
    if (state != null) {
      conditions.add('v.state = ?');
      args.add(state.id);
    } else if (!includeSuspended) {
      conditions.add("v.state != 'suspended'");
    }
    if (dueOnly) {
      conditions.add("(s.phase = 'new' OR s.due_at IS NULL OR s.due_at <= ?)");
      args.add(nowIso);
    }
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT v.*, s.stability, s.difficulty, s.reps, s.lapses, s.last_review_at, s.due_at,
             (SELECT COUNT(*) FROM vocab_sources vs WHERE vs.vocab_id = v.id) AS source_count
      FROM vocab v
      LEFT JOIN review_sched s ON s.card_id = 'card_' || v.id
      WHERE ${conditions.join(' AND ')}
      ORDER BY v.created_at DESC
      ''', args);
    return rows.map(Vocab.fromRow).toList(growable: false);
  }

  Future<List<VocabSource>> sourcesOf(String vocabId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT s.*, b.title AS book_title, c.title AS chapter_title
      FROM vocab_sources s
      LEFT JOIN books b ON b.id = s.book_id
      LEFT JOIN chapters c ON c.id = s.chapter_id
      WHERE s.vocab_id = ?
      ORDER BY s.created_at ASC
    ''',
      <Object?>[vocabId],
    );
    return rows.map(VocabSource.fromRow).toList(growable: false);
  }

  /// 一次查出多个词的出处，按词 id 分组（导出的 N+1 修复）。
  ///
  /// 导出 500 条生词时逐条 `sourcesOf` 是 500 次查询；这里用一条
  /// `IN (…)` 拿回全部，再按 `vocab_id` 归组。没有出处的词给空列表。
  Future<Map<String, List<VocabSource>>> sourcesOfMany(
    Iterable<String> vocabIds,
  ) async {
    final List<String> ids = vocabIds.toSet().toList(growable: false);
    if (ids.isEmpty) {
      return <String, List<VocabSource>>{};
    }
    final String placeholders = List<String>.filled(ids.length, '?').join(', ');
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT s.*, b.title AS book_title, c.title AS chapter_title
      FROM vocab_sources s
      LEFT JOIN books b ON b.id = s.book_id
      LEFT JOIN chapters c ON c.id = s.chapter_id
      WHERE s.vocab_id IN ($placeholders)
      ORDER BY s.created_at ASC
    ''', ids);
    final Map<String, List<VocabSource>> grouped = <String, List<VocabSource>>{
      for (final String id in ids) id: <VocabSource>[],
    };
    for (final Map<String, Object?> row in rows) {
      final VocabSource source = VocabSource.fromRow(row);
      grouped[source.vocabId]?.add(source);
    }
    return grouped;
  }

  /// 改释义（生词库里点词条编辑）。卡面同步更新。
  Future<void> updateMeaning(String vocabId, String? meaning) async {
    final String now = _iso(clock.now());
    final String? text = (meaning ?? '').trim().isEmpty
        ? null
        : meaning!.trim();
    await database.update(
      'vocab',
      // 表里的列叫 meanings（复数），模型对外暴露为 meaning。
      <String, Object?>{'meanings': text, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[vocabId],
    );
    await cards?.syncContent(
      refType: 'vocab',
      refId: vocabId,
      back: text ?? '',
    );
  }

  /// 软删除生词；卡一起软删除，队列里不再出现。
  Future<void> deleteVocab(String vocabId) async {
    final String now = _iso(clock.now());
    await database.update(
      'vocab',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[vocabId],
    );
    await cards?.deleteForVocab(vocabId);
  }

  Future<Vocab> _findById(DatabaseExecutor txn, String id) async {
    final List<Map<String, Object?>> rows = await txn.rawQuery(
      '''
      SELECT v.*, s.stability, s.difficulty, s.reps, s.lapses, s.last_review_at, s.due_at,
             (SELECT COUNT(*) FROM vocab_sources vs WHERE vs.vocab_id = v.id) AS source_count
      FROM vocab v
      LEFT JOIN review_sched s ON s.card_id = 'card_' || v.id
      WHERE v.id = ?
    ''',
      <Object?>[id],
    );
    return Vocab.fromRow(rows.first);
  }

  String _iso(DateTime time) => time.toUtc().toIso8601String();
}
