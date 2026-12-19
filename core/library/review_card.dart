import 'dart:convert';

import 'package:flutter/foundation.dart';

/// 卡片类型。当前只建「词卡」，句子卡与语法卡共用同一张表。
enum CardKind {
  word('word'),
  sentence('sentence'),
  grammar('grammar');

  const CardKind(this.id);

  final String id;

  static CardKind fromId(String? id) {
    return CardKind.values.firstWhere(
      (CardKind kind) => kind.id == id,
      orElse: () => CardKind.word,
    );
  }
}

/// 卡片的学习阶段。
///
/// 与《复习板块设计方案》4.6 的阶段机一一对应；`phase` 是进度的唯一真源，
/// `vocab.state` 降级成展示缓存。
enum CardPhase {
  newCard('new'),
  learning('learning'),
  review('review'),
  relearning('relearning'),
  suspended('suspended'),
  buried('buried');

  const CardPhase(this.id);

  final String id;

  bool get isStudying =>
      this == CardPhase.newCard ||
      this == CardPhase.learning ||
      this == CardPhase.relearning;

  static CardPhase fromId(String? id) {
    return CardPhase.values.firstWhere(
      (CardPhase phase) => phase.id == id,
      orElse: () => CardPhase.newCard,
    );
  }
}

/// 卡片 payload 解析：挖空题的完整句、提示与译文。
///
/// 早期卡片的 payload 直接存整句字符串，这里兼容两种形态。
@immutable
class CardHints {
  const CardHints({this.sentence, this.hint, this.translation});

  final String? sentence;

  /// 作答前的提示：中文释义、首字母或词原型。
  final String? hint;
  final String? translation;

  bool get isEmpty =>
      (sentence ?? '').isEmpty &&
      (hint ?? '').isEmpty &&
      (translation ?? '').isEmpty;

  static CardHints parse(String? payload) {
    final String? raw = payload?.trim();
    if (raw == null || raw.isEmpty) {
      return const CardHints();
    }
    if (!raw.startsWith('{')) {
      // 老格式：整句。
      return CardHints(sentence: raw);
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) {
        return CardHints(sentence: raw);
      }
      String? text(String key) {
        final Object? value = decoded[key];
        return value is String && value.trim().isNotEmpty ? value.trim() : null;
      }

      return CardHints(
        sentence: text('sentence'),
        hint: text('hint'),
        translation: text('translation'),
      );
    } catch (_) {
      return CardHints(sentence: raw);
    }
  }
}

/// 一张卡：正面、背面、判定答案与出处锚点。
@immutable
class ReviewCard {
  const ReviewCard({
    required this.id,
    required this.kind,
    required this.lang,
    required this.refType,
    required this.exercise,
    required this.front,
    required this.back,
    required this.createdAt,
    this.refId,
    this.answer,
    this.payload,
  });

  final String id;
  final CardKind kind;
  final String lang;

  /// `vocab` / `notebook_entry` / `grammar_example` / `manual`。
  final String refType;
  final String? refId;

  /// 问法：`recognize` / `produce` / `cloze` / `listen` / ...
  final String exercise;
  final String front;
  final String back;

  /// 判定标准答案；null 表示纯自评。
  final String? answer;

  /// JSON：读音、词性、挖空区间等。
  final String? payload;
  final DateTime createdAt;

  bool get isWord => kind == CardKind.word;

  factory ReviewCard.fromRow(Map<String, Object?> row) {
    return ReviewCard(
      id: row['id']! as String,
      kind: CardKind.fromId(row['kind'] as String?),
      lang: (row['lang'] as String?) ?? 'en',
      refType: (row['ref_type'] as String?) ?? 'manual',
      refId: row['ref_id'] as String?,
      exercise: (row['exercise'] as String?) ?? 'recognize',
      front: (row['front'] as String?) ?? '',
      back: (row['back'] as String?) ?? '',
      answer: row['answer'] as String?,
      payload: row['payload'] as String?,
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }
}

/// 一张卡的调度状态。
@immutable
class ReviewSched {
  const ReviewSched({
    required this.cardId,
    required this.phase,
    required this.step,
    required this.stability,
    required this.difficulty,
    required this.reps,
    required this.lapses,
    required this.leech,
    this.dueAt,
    this.lastReviewAt,
  });

  const ReviewSched.fresh(this.cardId)
    : phase = CardPhase.newCard,
      step = 0,
      stability = 0,
      difficulty = 0,
      reps = 0,
      lapses = 0,
      leech = 0,
      dueAt = null,
      lastReviewAt = null;

  final String cardId;
  final CardPhase phase;

  /// 学习步骤下标；进入复习阶段后归零。
  final int step;

  final double stability;
  final double difficulty;
  final int reps;
  final int lapses;

  /// 遗忘次数超过阈值后置位的提醒计数（不自动暂停）。
  final int leech;

  final DateTime? dueAt;
  final DateTime? lastReviewAt;

  factory ReviewSched.fromRow(Map<String, Object?> row) {
    return ReviewSched(
      cardId: row['card_id']! as String,
      phase: CardPhase.fromId(row['phase'] as String?),
      step: (row['step'] as int?) ?? 0,
      stability: ((row['stability'] as num?) ?? 0).toDouble(),
      difficulty: ((row['difficulty'] as num?) ?? 0).toDouble(),
      reps: (row['reps'] as int?) ?? 0,
      lapses: (row['lapses'] as int?) ?? 0,
      leech: (row['leech'] as int?) ?? 0,
      dueAt: _parse(row['due_at']),
      lastReviewAt: _parse(row['last_review_at']),
    );
  }

  static DateTime? _parse(Object? value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }
}

/// 队列里的一项：卡面 + 进度。
@immutable
class ReviewItem {
  const ReviewItem({required this.card, required this.sched});

  final ReviewCard card;
  final ReviewSched sched;
}
