import 'dart:convert';

import 'package:dogearpage/core/library/review_card.dart';
import 'package:dogearpage/core/library/vocab.dart';
import 'package:dogearpage/core/review/cloze.dart';
import 'package:dogearpage/core/review/fsrs.dart';
import 'package:dogearpage/core/review/review_policy.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 卡片与调度读写。
///
/// 复习的唯一入口：生词库只负责词条内容，什么时候出、下次什么时候再看，
/// 全部由这里和 [ReviewPolicy] 决定。
class ReviewCardRepository {
  ReviewCardRepository({
    required this.database,
    required this.clock,
    this.policy = const ReviewPolicy(),
  });

  final Database database;
  final Clock clock;
  final ReviewPolicy policy;

  /// 落库时间统一截到毫秒。
  ///
  /// `toIso8601String()` 在微秒非零时给 6 位小数，而 `clock.today()` 给 `.000Z`；
  /// SQLite 按 TEXT 字典序比较，精度不一致会让同一毫秒的边界排序错乱。
  /// 内存里的 `DateTime` 保留原精度，比较时见 [_msAt]。
  String _iso(DateTime time) {
    final DateTime utc = time.toUtc();
    return utc
        .subtract(Duration(microseconds: utc.microsecond))
        .toIso8601String();
  }

  static const String _columns = '''
    c.id, c.kind, c.lang, c.ref_type, c.ref_id, c.exercise, c.front, c.back,
    c.answer, c.payload, c.created_at,
    s.card_id, s.phase, s.step, s.stability, s.difficulty, s.reps, s.lapses,
    s.leech, s.due_at, s.last_review_at
  ''';

  /// 到期卡（含新卡）的共用过滤条件，不含 `due_at` 判断。
  ///
  /// 句子卡挂在笔记条目上：条目删掉后卡面虽然还在，但出处已经没了，继续出题
  /// 只会让用户对着一张无主卡片评分。这里要求句子卡的条目**存在且未删**：
  /// 以前写的是「条目存在且已删才过滤」（`NOT EXISTS … deleted_at IS NOT NULL`），
  /// v13 硬删条目留下的孤儿卡（条目行都没了）照旧出题。改成 `EXISTS … deleted_at
  /// IS NULL` 后孤儿卡不再出现。历史孤儿行本身由迁移侧清理，查询不改数据。
  ///
  /// 生词卡没有条目行，靠 `ref_type <> 'notebook_entry'` 短路，不去查条目表。
  /// `due_at` 由各查询自己拼：[dueItems] 要拆新旧两条，计数只看并集。
  static const String _dueFilter = '''
    c.deleted_at IS NULL
    AND s.phase NOT IN ('suspended', 'buried')
    AND (
      c.ref_type <> 'notebook_entry'
      OR EXISTS (
        SELECT 1 FROM notebook_entries e
        WHERE e.id = c.ref_id
          AND e.deleted_at IS NULL
      )
    )''';

  /// 所有到期（含新卡）的卡，按到期时间排，新卡在前。
  ///
  /// 新卡（`due_at IS NULL`）与到期旧卡分两条查询再拼接：合在一条里的
  /// `ORDER BY (due_at IS NOT NULL)` 首列是表达式，`idx_review_sched_due(phase, due_at)`
  /// 供不了排序，每次都要建临时表排一遍。拆开后新卡按 `created_at, id` 排、
  /// 旧卡按 `due_at, created_at, id` 排，拼出来的顺序与原表达式排序完全一致。
  Future<List<ReviewItem>> dueItems({String? kind}) async {
    final String nowIso = _iso(clock.now());
    final String kindClause = kind == null ? '' : ' AND c.kind = ?';
    final List<Object?> kindArg = kind == null
        ? const <Object?>[]
        : <Object?>[kind];
    final List<Map<String, Object?>> fresh = await database.rawQuery('''
      SELECT $_columns
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE $_dueFilter
        AND s.due_at IS NULL$kindClause
      ORDER BY c.created_at ASC, c.id ASC
      ''', kindArg);
    final List<Map<String, Object?>> old = await database.rawQuery(
      '''
      SELECT $_columns
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE $_dueFilter
        AND s.due_at <= ?$kindClause
      ORDER BY s.due_at ASC, c.created_at ASC, c.id ASC
      ''',
      <Object?>[nowIso, ...kindArg],
    );
    return <ReviewItem>[...fresh.map(_itemFromRow), ...old.map(_itemFromRow)];
  }

  /// 今日队列：先新卡、再学习中的卡、最后到期的旧卡。
  ///
  /// 只有新卡与复习卡受每日上限约束；学习 / 重学中的卡是「今天已经开了头、
  /// 到点该接着走一步」的卡，一旦被 `dailyReview` 截掉，一次中断的学习就再也
  /// 接不上（首页到期数与实际出卡数也会对不上）。0 表示不限。
  Future<List<ReviewItem>> todayQueue({
    int dailyNew = 0,
    int dailyReview = 0,
    String? kind,
  }) async {
    final List<ReviewItem> items = await dueItems(kind: kind);
    final List<ReviewItem> fresh = items
        .where((ReviewItem item) => item.sched.phase == CardPhase.newCard)
        .toList(growable: false);
    final List<ReviewItem> studying = items
        .where(
          (ReviewItem item) =>
              item.sched.phase == CardPhase.learning ||
              item.sched.phase == CardPhase.relearning,
        )
        .toList(growable: false);
    final List<ReviewItem> reviewing = items
        .where((ReviewItem item) => item.sched.phase == CardPhase.review)
        .toList(growable: false);
    // 两个配额用一次聚合取回：以前这里再分别扫两遍 review_log。
    final ({int learned, int reviewedOld, int reviewedAll}) log =
        await _todayLogCounts();
    final int newQuota = _remaining(dailyNew, log.learned);
    final int reviewQuota = _remaining(dailyReview, log.reviewedOld);
    return <ReviewItem>[
      ...fresh.take(newQuota),
      ...studying,
      ...reviewing.take(reviewQuota),
    ];
  }

  /// 到期（含新卡）张数。
  ///
  /// 只数行；以前是 `(await dueItems()).length`，为了一个数字把整队连卡面
  /// 一起 join 出来再排序。
  Future<int> dueCount() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT COUNT(*) AS c
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE $_dueFilter
        AND (s.due_at IS NULL OR s.due_at <= ?)
      ''',
      <Object?>[_iso(clock.now())],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 今天真正会出的张数（已扣配额）。
  ///
  /// 直接按阶段聚合，不再跑 [todayQueue]：那条路会把整队 join 出来物化，
  /// 首页只是要一个数字。配额口径与 [todayQueue] 完全一致。
  Future<int> plannedCount({int dailyNew = 0, int dailyReview = 0}) async {
    final ({int due, int newCards, int studyingCards, int reviewCards}) due =
        await _dueCounts();
    final ({int learned, int reviewedOld, int reviewedAll}) log =
        await _todayLogCounts();
    return _plannedCountOf(
      newCards: due.newCards,
      studyingCards: due.studyingCards,
      reviewCards: due.reviewCards,
      learned: log.learned,
      reviewedOld: log.reviewedOld,
      dailyNew: dailyNew,
      dailyReview: dailyReview,
    );
  }

  /// 今日第一次复习（新卡出池）的条数。
  Future<int> learnedToday() async => (await _todayLogCounts()).learned;

  /// 今日已复习条数（含新卡）。
  Future<int> reviewedToday() async => (await _todayLogCounts()).reviewedAll;

  /// 今日复习的「旧卡」条数，用于复习额度。
  ///
  /// 只算「卡已经进入 review 阶段之后的评分」（`prev_phase = 'review'`）：
  /// 新卡的首评（`new`）、学习步的第二步（`learning`，也就是毕业那次）与重学步
  /// （`relearning`）都是同一张卡当天的重复评分，不能吃掉旧卡的复习额度。
  Future<int> reviewedOldToday() async => (await _todayLogCounts()).reviewedOld;

  /// 到期卡的计数聚合：一次扫描同时给出总数与各阶段的张数。
  ///
  /// [dueCount] 只要总数，走单条 `COUNT(*)`；[plannedCount] 要按阶段裁剪，
  /// 走这条，不再为了计数把整队 `ReviewItem` 物化一遍。
  Future<({int due, int newCards, int studyingCards, int reviewCards})>
  _dueCounts() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT
        COUNT(*) AS due,
        SUM(CASE WHEN s.phase = ? THEN 1 ELSE 0 END) AS new_cards,
        SUM(CASE WHEN s.phase IN (?, ?) THEN 1 ELSE 0 END) AS studying_cards,
        SUM(CASE WHEN s.phase = ? THEN 1 ELSE 0 END) AS review_cards
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE $_dueFilter
        AND (s.due_at IS NULL OR s.due_at <= ?)
      ''',
      <Object?>[
        CardPhase.newCard.id,
        CardPhase.learning.id,
        CardPhase.relearning.id,
        CardPhase.review.id,
        _iso(clock.now()),
      ],
    );
    final Map<String, Object?> row = rows.first;
    int count(String key) => (row[key] as int?) ?? 0;
    return (
      due: count('due'),
      newCards: count('new_cards'),
      studyingCards: count('studying_cards'),
      reviewCards: count('review_cards'),
    );
  }

  /// 今日日志计数：新卡首评 / 旧卡复习 / 全部评分共用一次扫描。
  ///
  /// 以前首页刷新会为这三个数字把 `review_log` 扫三遍。
  Future<({int learned, int reviewedOld, int reviewedAll})>
  _todayLogCounts() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT
        SUM(CASE WHEN prev_phase = ? THEN 1 ELSE 0 END) AS learned,
        SUM(CASE WHEN prev_phase = ? THEN 1 ELSE 0 END) AS reviewed_old,
        COUNT(*) AS reviewed_all
      FROM review_log
      WHERE reviewed_at >= ?
      ''',
      <Object?>[CardPhase.newCard.id, CardPhase.review.id, _iso(clock.today())],
    );
    final Map<String, Object?> row = rows.first;
    int count(String key) => (row[key] as int?) ?? 0;
    return (
      learned: count('learned'),
      reviewedOld: count('reviewed_old'),
      reviewedAll: count('reviewed_all'),
    );
  }

  /// 剩余额度；0 表示不限。
  static int _remaining(int limit, int done) =>
      limit <= 0 ? 1 << 20 : (limit - done).clamp(0, 1 << 20);

  /// 计划张数：新卡与复习卡各按剩余额度截断，学习 / 重学中的卡不受限。
  static int _plannedCountOf({
    required int newCards,
    required int studyingCards,
    required int reviewCards,
    required int learned,
    required int reviewedOld,
    required int dailyNew,
    required int dailyReview,
  }) {
    final int newQuota = _remaining(dailyNew, learned);
    final int reviewQuota = _remaining(dailyReview, reviewedOld);
    final int fresh = newCards <= newQuota ? newCards : newQuota;
    final int reviewing = reviewCards <= reviewQuota
        ? reviewCards
        : reviewQuota;
    return fresh + studyingCards + reviewing;
  }

  /// 今日新增词条数（按 created_at）。
  Future<int> addedToday() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) AS c FROM vocab '
      'WHERE deleted_at IS NULL AND created_at >= ?',
      <Object?>[_iso(clock.today())],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 一个生词对应的卡（当前只有「认词」一种问法）。
  Future<ReviewItem?> cardForVocab(String vocabId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT $_columns
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE c.deleted_at IS NULL AND c.ref_type = 'vocab' AND c.ref_id = ?
      ORDER BY c.created_at ASC
      LIMIT 1
      ''',
      <Object?>[vocabId],
    );
    return rows.isEmpty ? null : _itemFromRow(rows.first);
  }

  /// 按卡 id 取「现在真该出」的那一张：未删除、未暂停/埋藏、已到期，
  /// 句子卡还要求条目存在且未删。
  ///
  /// 会话页撞到乐观锁后用它重取「当前这张卡」：只换成库里的最新排期还不够，
  /// 卡可能已被别处暂停、删掉，或推到未来（另一会话刚评过）。这些情况都不该
  /// 留在会话里再评一次，返回 null 让页面跳过。
  Future<ReviewItem?> dueItemOf(String cardId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT $_columns
      FROM review_card c
      JOIN review_sched s ON s.card_id = c.id
      WHERE $_dueFilter
        AND (s.due_at IS NULL OR s.due_at <= ?)
        AND c.id = ?
      LIMIT 1
      ''',
      <Object?>[_iso(clock.now()), cardId],
    );
    return rows.isEmpty ? null : _itemFromRow(rows.first);
  }

  /// 一个生词现有的全部卡片（认词、回忆、填空…）。
  Future<List<ReviewCard>> cardsOfVocab(String vocabId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'review_card',
      where: "ref_type = 'vocab' AND ref_id = ? AND deleted_at IS NULL",
      whereArgs: <Object?>[vocabId],
      orderBy: 'created_at ASC',
    );
    return rows.map(ReviewCard.fromRow).toList(growable: false);
  }

  /// 给一个生词再加一种问法；同一问法只保留一张。
  ///
  /// 词条处于「已暂停」时，新卡直接建成暂停卡：生词库显示「已暂停」、
  /// 复习队列里也不出这张，否则同一个词在两个界面上状态相反。
  ///
  /// 返回 true 表示新建了卡片。
  Future<bool> addExercise({
    required String vocabId,
    required String exercise,
    required String front,
    required String back,
    required String answer,
    String? payload,
  }) async {
    final String now = _iso(clock.now());
    return database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'review_card',
        columns: <String>['id'],
        where:
            "ref_type = 'vocab' AND ref_id = ? AND exercise = ? "
            'AND deleted_at IS NULL',
        whereArgs: <Object?>[vocabId, exercise],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return false;
      }
      final List<Map<String, Object?>> vocabRows = await txn.query(
        'vocab',
        columns: <String>['lang', 'state'],
        where: 'id = ?',
        whereArgs: <Object?>[vocabId],
        limit: 1,
      );
      final String lang = vocabRows.isEmpty
          ? 'en'
          : (vocabRows.first['lang'] as String?) ?? 'en';
      final bool suspended =
          vocabRows.isNotEmpty &&
          vocabRows.first['state'] == VocabState.suspended.id;
      final String cardId = Id.next('card');
      await txn.insert('review_card', <String, Object?>{
        'id': cardId,
        'kind': 'word',
        'lang': lang,
        'ref_type': 'vocab',
        'ref_id': vocabId,
        'exercise': exercise,
        'front': front,
        'back': back,
        'answer': answer,
        'payload': payload,
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert('review_sched', <String, Object?>{
        'card_id': cardId,
        'phase': suspended ? CardPhase.suspended.id : CardPhase.newCard.id,
        'step': 0,
        'stability': 0,
        'difficulty': 0,
        'reps': 0,
        'lapses': 0,
        'leech': 0,
        'due_at': null,
        'last_review_at': null,
        'updated_at': now,
      });
      return true;
    });
  }

  /// 停用一张卡（比如不想要「填空」这种问法）。
  Future<void> deleteCard(String cardId) async {
    final String now = _iso(clock.now());
    await database.update(
      'review_card',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[cardId],
    );
  }

  /// 从一条笔记建一张句子挖空卡；同一条笔记只留一张。
  ///
  /// 条目必须存在且未删除：v13 硬删条目那种情况不能再长出新卡，否则又是一张
  /// 没人认领的孤儿卡。`lang` 不传时按条目所属书取（`books.lang`），中文句子卡
  /// 不会再被默认标成 `en`。
  ///
  /// 返回 true 表示新建了卡片；条目不存在/已删会抛 [StateError]（调用方按错误处理）。
  Future<bool> addSentenceCard({
    required String entryId,
    required String sentence,
    required String blanked,
    required String target,
    String? hint,
    String? lang,
  }) async {
    final String now = _iso(clock.now());
    return database.transaction((Transaction txn) async {
      final Map<String, Object?>? entry = await _entrySnapshot(txn, entryId);
      if (entry == null) {
        throw StateError('notebook entry $entryId is missing or deleted');
      }
      final List<Map<String, Object?>> existing = await txn.query(
        'review_card',
        columns: <String>['id'],
        where:
            "ref_type = 'notebook_entry' AND ref_id = ? AND exercise = ? "
            'AND deleted_at IS NULL',
        whereArgs: <Object?>[entryId, 'cloze'],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return false;
      }
      final ({String front, String back, String answer, String payload})
      snapshot = _sentenceSnapshot(
        sentence: sentence,
        blanked: blanked,
        target: target,
        autoHint: hint,
        note: entry['note'] as String?,
      );
      final String cardId = Id.next('card');
      await txn.insert('review_card', <String, Object?>{
        'id': cardId,
        'kind': 'sentence',
        'lang': lang ?? (entry['book_lang'] as String?) ?? 'en',
        'ref_type': 'notebook_entry',
        'ref_id': entryId,
        'exercise': 'cloze',
        'front': snapshot.front,
        'back': snapshot.back,
        'answer': snapshot.answer,
        'payload': snapshot.payload,
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert('review_sched', <String, Object?>{
        'card_id': cardId,
        'phase': 'new',
        'step': 0,
        'stability': 0,
        'difficulty': 0,
        'reps': 0,
        'lapses': 0,
        'leech': 0,
        'due_at': null,
        'last_review_at': null,
        'updated_at': now,
      });
      return true;
    });
  }

  /// 条目内容变了之后，把它的句子卡快照同步过来。
  ///
  /// 句子卡建卡时把「整句 / 挖空 / 目标词 / 提示」快照在卡上；只靠建卡那一份
  /// 快照，条目正文或备注改过之后卡面就永远是旧的（答案页与笔记对不上）。
  /// 这里按条目当前内容重算：条目已删或正文被改到挖不出空时把卡软删，
  /// 不再出无主题的卡。
  ///
  /// 返回 true 表示确实改动了卡片；没有句子卡或条目没变化时为 false。
  Future<bool> syncSentenceCardFor(String entryId) async {
    final String now = _iso(clock.now());
    return database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> cardRows = await txn.query(
        'review_card',
        columns: <String>['id', 'lang'],
        where:
            "ref_type = 'notebook_entry' AND ref_id = ? AND exercise = 'cloze' "
            'AND deleted_at IS NULL',
        whereArgs: <Object?>[entryId],
        limit: 1,
      );
      if (cardRows.isEmpty) {
        return false;
      }
      final String cardId = cardRows.first['id']! as String;
      final Map<String, Object?>? entry = await _entrySnapshot(txn, entryId);
      final String text = (entry?['text'] as String?) ?? '';
      if (entry == null || text.trim().isEmpty) {
        await txn.update(
          'review_card',
          <String, Object?>{'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: <Object?>[cardId],
        );
        return true;
      }
      final ClozePick pick = Cloze.pick(text);
      if (pick.isEmpty) {
        // 句子被改短到挖不出空了：这张卡不再成立，软删掉。
        await txn.update(
          'review_card',
          <String, Object?>{'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: <Object?>[cardId],
        );
        return true;
      }
      final ({String front, String back, String answer, String payload})
      snapshot = _sentenceSnapshot(
        sentence: text,
        blanked: pick.blanked,
        target: pick.target,
        note: entry['note'] as String?,
      );
      await txn.update(
        'review_card',
        <String, Object?>{
          'lang':
              (entry['book_lang'] as String?) ??
              (cardRows.first['lang'] as String?) ??
              'en',
          'front': snapshot.front,
          'back': snapshot.back,
          'answer': snapshot.answer,
          'payload': snapshot.payload,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[cardId],
      );
      return true;
    });
  }

  /// 条目快照：正文、备注与所属书的语言；条目不存在或已删返回 null。
  ///
  /// 备注取「条目整理备注优先，退到划线的笔记」：两者都是用户自己写的，
  /// 复习时当成提示比「p…（4 个字符）」更有用。
  Future<Map<String, Object?>?> _entrySnapshot(
    DatabaseExecutor txn,
    String entryId,
  ) async {
    final List<Map<String, Object?>> rows = await txn.rawQuery(
      '''
      SELECT e.text, e.note, e.entry_note, b.lang AS book_lang
      FROM notebook_entries e
      LEFT JOIN notebooks n ON n.id = e.notebook_id
      LEFT JOIN books b ON b.id = n.book_id
      WHERE e.id = ? AND e.deleted_at IS NULL
      LIMIT 1
      ''',
      <Object?>[entryId],
    );
    if (rows.isEmpty) {
      return null;
    }
    final Map<String, Object?> row = rows.first;
    String? note(String? value) =>
        value == null || value.trim().isEmpty ? null : value.trim();
    return <String, Object?>{
      'text': row['text'] as String?,
      'note':
          note(row['entry_note'] as String?) ?? note(row['note'] as String?),
      'book_lang': row['book_lang'] as String?,
    };
  }

  /// 句子卡的内容快照：整句、挖空、目标词与提示。
  ///
  /// 建卡与同步共用这一处计算：提示沿用 [Cloze.hintFor]，条目里写了备注就
  /// 把备注放在前面，这样「编辑笔记」之后卡面确实会跟着变。
  ({String front, String back, String answer, String payload})
  _sentenceSnapshot({
    required String sentence,
    required String blanked,
    required String target,
    required String? note,
    String? autoHint,
  }) {
    final String base = (autoHint ?? Cloze.hintFor(target)).trim();
    final String hint = note == null || note.isEmpty
        ? base
        : (base.isEmpty ? note : '$note · $base');
    return (
      front: blanked,
      back: sentence,
      answer: target,
      payload: jsonEncode(<String, String>{
        'sentence': sentence,
        if (hint.isNotEmpty) 'hint': hint,
      }),
    );
  }

  /// 某条笔记是否已经有句子卡。
  Future<ReviewCard?> sentenceCardOf(String entryId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'review_card',
      where:
          "ref_type = 'notebook_entry' AND ref_id = ? AND exercise = ? "
          'AND deleted_at IS NULL',
      whereArgs: <Object?>[entryId, 'cloze'],
      limit: 1,
    );
    return rows.isEmpty ? null : ReviewCard.fromRow(rows.first);
  }

  /// 卡片出处句（可能多条）。
  Future<List<VocabSource>> sourcesOf(ReviewCard card) async {
    final String? vocabId = card.refId;
    if (card.refType != 'vocab' || vocabId == null) {
      return const <VocabSource>[];
    }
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

  /// 评分：写调度、写日志、同步生词状态缓存（展示用）。
  ///
  /// 带乐观锁：写入前校验库里的排期仍是 [item] 携带的快照，不一致就抛
  /// [ReviewSchedConflictException]，让会话重载后再评，避免第二个会话/重复进入
  /// 拿旧快照覆盖更晚的排期。`ReviewSched` 不带 `updated_at`，这里用整份排期元组
  /// 比对代替（本仓库里唯一会写 `review_sched` 的 rate/suspend/resume/undo 都会改
  /// phase 或 reps，两者等价）。
  ///
  /// 暂停 / 埋藏的卡直接拒评：策略对这两种阶段是「原样返回」，真写进去会留下
  /// `prev_phase='suspended'` 的日志，撤销时又按阶段机还原，成熟卡会被显示成
  /// 新卡。页面拿到异常后按冲突重载，卡本来就不在队列里。
  Future<ReviewDecision> rate({
    required ReviewItem item,
    required ReviewRating rating,
    required String sessionId,
  }) async {
    final DateTime now = clock.now();
    final ReviewSched sched = item.sched;
    if (sched.phase == CardPhase.suspended || sched.phase == CardPhase.buried) {
      throw const ReviewSchedConflictException();
    }
    final ReviewDecision decision = policy.decide(
      sched: sched,
      rating: rating,
      now: now,
    );
    final String nowIso = _iso(now);
    await database.transaction((Transaction txn) async {
      await _assertSchedUnchanged(txn, cardId: item.card.id, expected: sched);
      await txn.insert('review_sched', <String, Object?>{
        'card_id': item.card.id,
        'phase': decision.phase.id,
        'step': decision.step,
        'stability': decision.stability,
        'difficulty': decision.difficulty,
        'reps': decision.reps,
        'lapses': decision.lapses,
        'leech': decision.leech,
        'due_at': _iso(decision.dueAt),
        'last_review_at': nowIso,
        'updated_at': nowIso,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert('review_log', <String, Object?>{
        'id': Id.next('rlog'),
        // 只有词卡写 vocab_id；句子卡没有 vocab 行，写了会违反外键。
        'vocab_id': item.card.refType == 'vocab' ? item.card.refId : null,
        'card_id': item.card.id,
        'session_id': sessionId,
        'rating': rating.value,
        'reviewed_at': nowIso,
        'interval_days': decision.intervalDays,
        // 前态快照：撤销时原样还原，不重算。
        'prev_state': sched.phase.id,
        'prev_phase': sched.phase.id,
        'prev_step': sched.step,
        'prev_stability': sched.stability,
        'prev_difficulty': sched.difficulty,
        'prev_reps': sched.reps,
        'prev_lapses': sched.lapses,
        'prev_leech': sched.leech,
        'prev_last_review_at': sched.lastReviewAt == null
            ? null
            : _iso(sched.lastReviewAt!),
        'prev_due_at': sched.dueAt == null ? null : _iso(sched.dueAt!),
      });
      await _syncVocabState(txn, item.card, decision);
    });
    return decision;
  }

  /// 撤销：只撤这张卡最近一条日志（可再限定本次会话）。
  ///
  /// 写回前同样要过乐观锁：库里的排期必须仍是「要撤销的那次评分之后」的状态。
  /// 会话 A 评分、会话 B 又评分后 A 再撤销，会把排期倒回 A 之前，而 B 的日志
  /// 还在，谁再撤销都会还原出从未存在过的中间态。对不上就返回 false，
  /// 让页面重载最新排期。
  ///
  /// 返回 false 表示没有可撤销的记录，或排期已被别处更新。
  Future<bool> undo({required String cardId, String? sessionId}) async {
    final List<Map<String, Object?>> rows = await database.query(
      'review_log',
      where: sessionId == null
          ? 'card_id = ?'
          : 'card_id = ? AND session_id = ?',
      whereArgs: <Object?>[cardId, ?sessionId],
      // 同一毫秒可能有多条（连点评分）：rowid 只作同时刻的次序兜底，
      // 不能单靠它——v12 重建表时 `INSERT…SELECT` 不保证 rowid 顺序。
      orderBy: 'reviewed_at DESC, rowid DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return false;
    }
    final Map<String, Object?> last = rows.first;
    final CardPhase phase = CardPhase.fromId(
      (last['prev_phase'] as String?) ?? (last['prev_state'] as String?),
    );
    final DateTime? reviewedAt = _parseTime(last['reviewed_at']);
    final String nowIso = _iso(clock.now());
    try {
      await database.transaction((Transaction txn) async {
        if (reviewedAt != null) {
          // 「那次评分之后的排期」= 用日志里的评分前快照重放一次阶段机。
          final ReviewDecision after = policy.decide(
            sched: _schedFromLog(cardId, last),
            rating: ReviewRating.fromValue(
              (last['rating'] as int?) ?? ReviewRating.good.value,
            ),
            now: reviewedAt,
          );
          await _assertSchedUnchanged(
            txn,
            cardId: cardId,
            expected: ReviewSched(
              cardId: cardId,
              phase: after.phase,
              step: after.step,
              stability: after.stability,
              difficulty: after.difficulty,
              reps: after.reps,
              lapses: after.lapses,
              leech: after.leech,
              dueAt: after.dueAt,
              lastReviewAt: reviewedAt,
            ),
          );
        }
        await txn.insert('review_sched', <String, Object?>{
          'card_id': cardId,
          'phase': phase.id,
          'step': (last['prev_step'] as int?) ?? 0,
          'stability': ((last['prev_stability'] as num?) ?? 0).toDouble(),
          'difficulty': ((last['prev_difficulty'] as num?) ?? 0).toDouble(),
          'reps': (last['prev_reps'] as int?) ?? 0,
          'lapses': (last['prev_lapses'] as int?) ?? 0,
          'leech': (last['prev_leech'] as int?) ?? 0,
          'due_at': last['prev_due_at'],
          'last_review_at': last['prev_last_review_at'],
          'updated_at': nowIso,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        final String? vocabId = last['vocab_id'] as String?;
        if (vocabId != null) {
          final List<Map<String, Object?>> cardRows = await txn.query(
            'review_card',
            columns: <String>['exercise'],
            where: 'id = ?',
            whereArgs: <Object?>[cardId],
            limit: 1,
          );
          final String exercise = cardRows.isEmpty
              ? 'recognize'
              : (cardRows.first['exercise'] as String? ?? 'recognize');
          if (await _ownsVocabState(txn, vocabId, exercise)) {
            await txn.update(
              'vocab',
              <String, Object?>{
                'state': _vocabStateFor(
                  phase,
                  ((last['prev_stability'] as num?) ?? 0).toDouble(),
                ),
                'updated_at': nowIso,
              },
              where: 'id = ?',
              whereArgs: <Object?>[vocabId],
            );
          }
        }
        await txn.delete(
          'review_log',
          where: 'id = ?',
          whereArgs: <Object?>[last['id']],
        );
      });
    } on ReviewSchedConflictException {
      return false;
    }
    return true;
  }

  /// 不再复习：进暂停阶段，评分与队列都不再取它。
  ///
  /// 与 [rate] 同一把乐观锁：调用方传手里的排期快照，库里的排期已经被别处
  /// 改过就返回 false（不写任何东西），让页面重载最新排期再决定要不要暂停。
  /// 否则「会话 A 暂停、会话 B 刚评完分一刷新」会把 B 的进度直接盖成暂停。
  Future<bool> suspend({
    required String cardId,
    required ReviewSched expected,
  }) async {
    final String nowIso = _iso(clock.now());
    try {
      await database.transaction((Transaction txn) async {
        await _assertSchedUnchanged(txn, cardId: cardId, expected: expected);
        await txn.update(
          'review_sched',
          <String, Object?>{
            'phase': CardPhase.suspended.id,
            'updated_at': nowIso,
          },
          where: 'card_id = ?',
          whereArgs: <Object?>[cardId],
        );
        await _syncVocabStateFor(
          txn,
          cardId,
          VocabState.suspended.id,
          nowIso: nowIso,
        );
      });
    } on ReviewSchedConflictException {
      return false;
    }
    return true;
  }

  /// 暂停一个生词的全部卡片（生词库的「不再复习」）。
  ///
  /// 单事务一条 UPDATE：逐张 `suspend` 中途失败会留下「一半暂停」的词，
  /// 生词库状态与复习队列就对不上。
  Future<void> suspendAllForVocab(String vocabId) async {
    final String nowIso = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      await txn.rawUpdate(
        '''
        UPDATE review_sched
        SET phase = ?, updated_at = ?
        WHERE card_id IN (
          SELECT id FROM review_card
          WHERE ref_type = 'vocab' AND ref_id = ? AND deleted_at IS NULL
        )
        ''',
        <Object?>[CardPhase.suspended.id, nowIso, vocabId],
      );
      await txn.update(
        'vocab',
        <String, Object?>{
          'state': VocabState.suspended.id,
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: <Object?>[vocabId],
      );
    });
  }

  /// 恢复复习：还原成暂停前的阶段（新卡 / 学习 / 重学 / 复习）。
  ///
  /// 暂停会把 `review_sched.phase` 覆写成 `suspended`，所以原阶段只能从
  /// `review_log` 里最近一条「评分前快照 + 评分档位」重放出来（见
  /// [_phaseBeforeSuspend]）。以前按 `stability > 0` 猜：重学卡（S 是遗忘公式
  /// 算出的正数）会被猜成 `review`，会话队列里那张仍是 `relearning`，
  /// 下一次评分必然撞乐观锁 ——「忘记 → 暂停 → 撤销 → 评分」100% 卡死。
  ///
  /// 到期时间只在「没有」或「已过期」时才落到现在：暂停一张 20 天后到期的卡再
  /// 恢复，不能把原排期提前到今天（提前复习还会按「提前」算 retrievability）。
  /// `vocab.state` 按还原后的阶段推导，已 mastered 的词恢复后不会被降级。
  ///
  /// 与 [suspend] 对称的乐观锁：`expected` 是暂停后的快照（phase=suspended），
  /// 库里排期已被别处改过就返回 false，不拿旧数据覆盖。
  Future<bool> resume({
    required String cardId,
    required ReviewSched expected,
  }) async {
    final DateTime now = clock.now();
    final String nowIso = _iso(now);
    try {
      await database.transaction((Transaction txn) async {
        await _assertSchedUnchanged(txn, cardId: cardId, expected: expected);
        final ({CardPhase phase, double stability})? restored =
            await _restoreSched(txn, cardId, now);
        if (restored == null) {
          return;
        }
        await _syncVocabStateFor(
          txn,
          cardId,
          _vocabStateFor(restored.phase, restored.stability),
          nowIso: nowIso,
        );
      });
    } on ReviewSchedConflictException {
      return false;
    }
    return true;
  }

  /// 恢复一个生词的全部卡片；`vocab.state` 以认词主卡为准。
  Future<void> resumeAllForVocab(String vocabId) async {
    final DateTime now = clock.now();
    final String nowIso = _iso(now);
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.rawQuery(
        '''
        SELECT c.id, c.exercise
        FROM review_card c
        WHERE c.deleted_at IS NULL AND c.ref_type = 'vocab' AND c.ref_id = ?
        ORDER BY c.created_at ASC
        ''',
        <Object?>[vocabId],
      );
      CardPhase? ownerPhase;
      double ownerStability = 0;
      for (final Map<String, Object?> row in rows) {
        final ({CardPhase phase, double stability})? restored =
            await _restoreSched(txn, row['id']! as String, now);
        if (restored == null) {
          continue;
        }
        // 认词主卡后出现时覆盖前面问法卡推出来的状态。
        if (row['exercise'] == 'recognize' || ownerPhase == null) {
          ownerPhase = restored.phase;
          ownerStability = restored.stability;
        }
      }
      if (ownerPhase == null) {
        return;
      }
      await txn.update(
        'vocab',
        <String, Object?>{
          'state': _vocabStateFor(ownerPhase, ownerStability),
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: <Object?>[vocabId],
      );
    });
  }

  /// 词条含义或原形改了之后，把「认词」卡的背面同步过去。
  ///
  /// 只同步 `exercise = 'recognize'` 的卡：回忆卡的 `back` 是原词、填空卡的是
  /// 挖空目标词，一起写会变成「正确答案：harbour / 港口」这种自相矛盾的答案页。
  Future<void> syncContent({
    required String refType,
    required String refId,
    String? front,
    String? back,
  }) async {
    if (front == null && back == null) {
      return;
    }
    final Map<String, Object?> values = <String, Object?>{
      'updated_at': _iso(clock.now()),
    };
    if (front != null) {
      values['front'] = front;
    }
    if (back != null) {
      values['back'] = back;
    }
    await database.update(
      'review_card',
      values,
      where:
          "ref_type = ? AND ref_id = ? AND exercise = 'recognize' "
          'AND deleted_at IS NULL',
      whereArgs: <Object?>[refType, refId],
    );
  }

  /// 新建生词时补一张「认词」卡与它的调度行；已存在则什么都不做。
  Future<void> ensureCardForVocab({
    required String vocabId,
    required String term,
    required String? meaning,
    required String lang,
  }) async {
    final String now = _iso(clock.now());
    final String cardId = 'card_$vocabId';
    await database.transaction((Transaction txn) async {
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO review_card
          (id, kind, lang, ref_type, ref_id, exercise, front, back, created_at, updated_at)
        VALUES (?, 'word', ?, 'vocab', ?, 'recognize', ?, ?, ?, ?)
        ''',
        <Object?>[cardId, lang, vocabId, term, meaning ?? '', now, now],
      );
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO review_sched
          (card_id, phase, step, stability, difficulty, reps, lapses, leech, due_at, last_review_at, updated_at)
        VALUES (?, 'new', 0, 0, 0, 0, 0, 0, NULL, NULL, ?)
        ''',
        <Object?>[cardId, now],
      );
    });
  }

  /// 生词软删除时把卡一起软删除，队列里不再出现。
  Future<void> deleteForVocab(String vocabId) async {
    final String now = _iso(clock.now());
    await database.update(
      'review_card',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: "ref_type = 'vocab' AND ref_id = ?",
      whereArgs: <Object?>[vocabId],
    );
  }

  ReviewItem _itemFromRow(Map<String, Object?> row) {
    return ReviewItem(
      card: ReviewCard.fromRow(row),
      sched: ReviewSched.fromRow(row),
    );
  }

  Future<void> _syncVocabState(
    Transaction txn,
    ReviewCard card,
    ReviewDecision decision,
  ) async {
    if (card.refType != 'vocab' || card.refId == null) {
      return;
    }
    await _syncVocabStateFor(
      txn,
      card.id,
      _vocabStateFor(decision.phase, decision.stability),
      nowIso: _iso(clock.now()),
    );
  }

  /// `vocab.state` 只由「认词主卡」维护。
  ///
  /// 一个词可能有多张问法卡（认词/回忆/填空），各卡独立排期；如果谁最后评分谁
  /// 写 `vocab.state`，筛选与统计会随评分顺序来回跳。认词卡不存在时（用户删过）
  /// 退化成「谁写谁算」，避免状态彻底不更新。
  Future<bool> _ownsVocabState(
    DatabaseExecutor? txn,
    String vocabId,
    String exercise,
  ) async {
    if (exercise == 'recognize') {
      return true;
    }
    final DatabaseExecutor executor = txn ?? database;
    final List<Map<String, Object?>> rows = await executor.rawQuery(
      "SELECT COUNT(*) AS c FROM review_card "
      "WHERE ref_type = 'vocab' AND ref_id = ? AND exercise = 'recognize' "
      'AND deleted_at IS NULL',
      <Object?>[vocabId],
    );
    return (((rows.first['c'] as int?) ?? 0)) == 0;
  }

  /// `vocab.state` 写回展示缓存：只认「认词主卡」维护它。
  ///
  /// 一个词可能有多张问法卡，各卡独立排期；谁最后评分谁写会让筛选与统计
  /// 随评分顺序来回跳。认词卡不存在时（用户删过）退化成「谁写谁算」。
  Future<void> _syncVocabStateFor(
    Transaction txn,
    String cardId,
    String state, {
    required String nowIso,
  }) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'review_card',
      columns: <String>['ref_id', 'ref_type', 'exercise'],
      where: 'id = ?',
      whereArgs: <Object?>[cardId],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['ref_type'] != 'vocab') {
      return;
    }
    final Map<String, Object?> card = rows.first;
    final String vocabId = card['ref_id']! as String;
    if (!await _ownsVocabState(
      txn,
      vocabId,
      (card['exercise'] as String?) ?? 'recognize',
    )) {
      return;
    }
    await txn.update(
      'vocab',
      <String, Object?>{'state': state, 'updated_at': nowIso},
      where: 'id = ?',
      whereArgs: <Object?>[vocabId],
    );
  }

  /// 把一张暂停的卡还原成暂停前的阶段，返回还原后的阶段与稳定度。
  ///
  /// 返回 null 表示这张卡没有排期行（老数据），调用方什么都不做。
  Future<({CardPhase phase, double stability})?> _restoreSched(
    Transaction txn,
    String cardId,
    DateTime now,
  ) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'review_sched',
      where: 'card_id = ?',
      whereArgs: <Object?>[cardId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final ReviewSched sched = ReviewSched.fromRow(rows.first);
    final CardPhase phase = await _phaseBeforeSuspend(txn, cardId, sched);
    final int step = phase == CardPhase.newCard ? 0 : sched.step;
    final DateTime? dueAt = phase == CardPhase.newCard
        ? null
        : (sched.dueAt != null && sched.dueAt!.isAfter(now)
              ? sched.dueAt
              : now);
    await txn.update(
      'review_sched',
      <String, Object?>{
        'phase': phase.id,
        'step': step,
        'due_at': dueAt == null ? null : _iso(dueAt),
        'updated_at': _iso(now),
      },
      where: 'card_id = ?',
      whereArgs: <Object?>[cardId],
    );
    return (phase: phase, stability: sched.stability);
  }

  /// 暂停前的阶段。
  ///
  /// 暂停把 `phase` 覆写成 `suspended` 而 `step`/`stability` 原样保留，
  /// 原阶段只剩 `review_log` 里最近一条「评分前快照 + 评分档位」能还原：
  /// 用这份快照重放一次阶段机，就是那次评分之后的阶段（重学的卡仍是重学）。
  Future<CardPhase> _phaseBeforeSuspend(
    Transaction txn,
    String cardId,
    ReviewSched sched,
  ) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'review_log',
      columns: <String>['rating', 'prev_phase', 'prev_state', 'prev_step'],
      where: 'card_id = ?',
      whereArgs: <Object?>[cardId],
      orderBy: 'reviewed_at DESC, rowid DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      // 从没评过分的卡（或日志被清掉的老数据）：按有没有推进过学习步兜底。
      if (sched.reps == 0) {
        return CardPhase.newCard;
      }
      return sched.stability > 0 ? CardPhase.review : CardPhase.learning;
    }
    final Map<String, Object?> last = rows.first;
    final CardPhase prev = CardPhase.fromId(
      (last['prev_phase'] as String?) ?? (last['prev_state'] as String?),
    );
    return _phaseAfter(
      prev,
      (last['prev_step'] as int?) ?? 0,
      ReviewRating.fromValue(
        (last['rating'] as int?) ?? ReviewRating.good.value,
      ),
    );
  }

  /// 一次评分之后的阶段：只走阶段机，不重算时间。
  CardPhase _phaseAfter(CardPhase prev, int step, ReviewRating rating) {
    switch (prev) {
      case CardPhase.newCard:
      case CardPhase.learning:
        switch (rating) {
          case ReviewRating.again:
          case ReviewRating.hard:
            return CardPhase.learning;
          case ReviewRating.good:
            final int current = prev == CardPhase.newCard
                ? 0
                : step.clamp(0, policy.newSteps.length);
            return current + 1 >= policy.newSteps.length
                ? CardPhase.review
                : CardPhase.learning;
          case ReviewRating.easy:
            return CardPhase.review;
        }
      case CardPhase.review:
        return rating == ReviewRating.again
            ? CardPhase.relearning
            : CardPhase.review;
      case CardPhase.relearning:
        return rating == ReviewRating.hard || rating == ReviewRating.again
            ? CardPhase.relearning
            : CardPhase.review;
      case CardPhase.suspended:
      case CardPhase.buried:
        // 暂停/埋藏的卡不会被评分；真碰上就回新卡重来，不猜阶段。
        return CardPhase.newCard;
    }
  }

  /// 从日志的 `prev_*` 快照重建「那次评分之前」的排期。
  ReviewSched _schedFromLog(String cardId, Map<String, Object?> log) {
    return ReviewSched(
      cardId: cardId,
      phase: CardPhase.fromId(
        (log['prev_phase'] as String?) ?? (log['prev_state'] as String?),
      ),
      step: (log['prev_step'] as int?) ?? 0,
      stability: ((log['prev_stability'] as num?) ?? 0).toDouble(),
      difficulty: ((log['prev_difficulty'] as num?) ?? 0).toDouble(),
      reps: (log['prev_reps'] as int?) ?? 0,
      lapses: (log['prev_lapses'] as int?) ?? 0,
      leech: (log['prev_leech'] as int?) ?? 0,
      dueAt: _parseTime(log['prev_due_at']),
      lastReviewAt: _parseTime(log['prev_last_review_at']),
    );
  }

  DateTime? _parseTime(Object? value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  /// 乐观锁：库里的排期必须仍是调用方给出的快照。
  Future<void> _assertSchedUnchanged(
    Transaction txn, {
    required String cardId,
    required ReviewSched expected,
  }) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'review_sched',
      where: 'card_id = ?',
      whereArgs: <Object?>[cardId],
      limit: 1,
    );
    if (rows.isEmpty ||
        !_sameSched(ReviewSched.fromRow(rows.first), expected)) {
      throw const ReviewSchedConflictException();
    }
  }

  /// 排期快照全等比较。
  ///
  /// 不比 `due_at` / `last_review_at`：这两个值是派生时间。会话页把学习步的卡
  /// 追加回队尾时用的是内存里的 `DateTime`（带微秒），库里存的是 [_iso] 截断到
  /// 毫秒的值；任一真实写入都会改 phase 或 reps，上面几个字段已经足够判定冲突。
  bool _sameSched(ReviewSched a, ReviewSched b) {
    return a.phase == b.phase &&
        a.step == b.step &&
        a.stability == b.stability &&
        a.difficulty == b.difficulty &&
        a.reps == b.reps &&
        a.lapses == b.lapses &&
        a.leech == b.leech;
  }

  /// `vocab.state` 只是展示缓存，真源是 `review_sched.phase`。
  String _vocabStateFor(CardPhase phase, double stability) {
    return switch (phase) {
      CardPhase.newCard => 'new',
      CardPhase.learning || CardPhase.relearning => 'learning',
      CardPhase.review => stability >= 21 ? 'mastered' : 'learning',
      CardPhase.suspended || CardPhase.buried => 'suspended',
    };
  }
}

/// 评分/撤销写入前发现排期已被别处改过（旧快照 / 双会话 / 重复进入）。
///
/// 用异常而不是 `null`：`rate()` 的调用方按非空决策使用。会话页捕获后
/// 重取当前卡并按最新排期提示重评，不再停在原地报「未预期错误」。
class ReviewSchedConflictException implements Exception {
  const ReviewSchedConflictException();

  @override
  String toString() => 'ReviewSchedConflictException: 排期已变化';
}
