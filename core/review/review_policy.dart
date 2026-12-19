import 'dart:math' as math;

import 'package:dogearpage/core/library/review_card.dart';
import 'package:dogearpage/core/review/fsrs.dart';

/// 一次评分后排出来的下一步。
class ReviewDecision {
  const ReviewDecision({
    required this.phase,
    required this.step,
    required this.dueAt,
    required this.stability,
    required this.difficulty,
    required this.reps,
    required this.lapses,
    required this.leech,
    required this.intervalDays,
    required this.lapsed,
  });

  final CardPhase phase;
  final int step;
  final DateTime dueAt;
  final double stability;
  final double difficulty;
  final int reps;
  final int lapses;
  final int leech;

  /// 天数间隔；学习步里是 0。
  final int intervalDays;

  /// 这次评分是否算「忘记」。
  final bool lapsed;
}

/// 阶段机：学习步 + 分区配额 + leech，外面包住 [FsrsScheduler]。
///
/// 规则见《复习板块设计方案》4.6：
/// - 新卡先过学习步（默认 1 分钟、10 分钟），到末步才交给 FSRS；
/// - 复习中「忘记」进重学，10 分钟后再出；
/// - 学习/重学里的评分只推进步骤，不写长期间隔。
class ReviewPolicy {
  const ReviewPolicy({
    this.newSteps = const <Duration>[
      Duration(minutes: 1),
      Duration(minutes: 10),
    ],
    this.relearnSteps = const <Duration>[Duration(minutes: 10)],
    this.leechThreshold = 8,
    this.maxIntervalDays = 365,
    this.easyBonus = 1.3,
    this.scheduler = const FsrsScheduler(),
  });

  /// 新卡的学习步。
  final List<Duration> newSteps;

  /// 忘记后的重学步。
  final List<Duration> relearnSteps;

  /// 遗忘次数达到它就在卡片上标 leech（不自动暂停）。
  final int leechThreshold;

  final int maxIntervalDays;

  /// 「简单」直接毕业时的间隔加成。
  final double easyBonus;

  final FsrsScheduler scheduler;

  ReviewDecision decide({
    required ReviewSched sched,
    required ReviewRating rating,
    required DateTime now,
  }) {
    switch (sched.phase) {
      case CardPhase.newCard:
      case CardPhase.learning:
        return _studyStep(sched, rating, now);
      case CardPhase.review:
        if (rating == ReviewRating.again) {
          return _lapse(sched, now);
        }
        return _graduate(sched, rating, now);
      case CardPhase.relearning:
        if (rating == ReviewRating.again) {
          return _lapse(sched, now);
        }
        if (rating == ReviewRating.hard) {
          // 重学里点「模糊」：再走一遍重学步，不直接回长期记忆。
          return _relearnStep(sched, now);
        }
        return _graduate(sched, rating, now);
      case CardPhase.suspended:
      case CardPhase.buried:
        // 暂停/埋藏的卡不该出现在队列里；万一评到分，原样不动。
        return ReviewDecision(
          phase: sched.phase,
          step: sched.step,
          dueAt: sched.dueAt ?? now,
          stability: sched.stability,
          difficulty: sched.difficulty,
          reps: sched.reps,
          lapses: sched.lapses,
          leech: sched.leech,
          intervalDays: 0,
          lapsed: false,
        );
    }
  }

  ReviewDecision _studyStep(
    ReviewSched sched,
    ReviewRating rating,
    DateTime now,
  ) {
    // 新卡第一次出现时 step 记为 0，表示「还没完成任何一步」。
    final int current = sched.phase == CardPhase.newCard
        ? 0
        : sched.step.clamp(0, newSteps.length);
    switch (rating) {
      case ReviewRating.again:
        return _atStep(sched, 0, now, lapsed: true);
      case ReviewRating.hard:
        return _atStep(sched, current, now);
      case ReviewRating.good:
        final int next = current + 1;
        if (next >= newSteps.length) {
          return _graduate(sched, rating, now);
        }
        return _atStep(sched, next, now);
      case ReviewRating.easy:
        return _graduate(sched, rating, now, easy: true);
    }
  }

  /// 停在学习步 [step]：到点后再出这张卡。
  ReviewDecision _atStep(
    ReviewSched sched,
    int step,
    DateTime now, {
    bool lapsed = false,
  }) {
    // 空学习步是合法配置（新卡直接交给 FSRS）；此时不能再对 `-1` 做 clamp，
    // 否则 `int.clamp(0, -1)` 会抛 ArgumentError，评分直接崩。
    final int index = newSteps.isEmpty ? 0 : step.clamp(0, newSteps.length - 1);
    final Duration wait = newSteps.isEmpty
        ? const Duration(minutes: 10)
        : newSteps[index];
    final int lapses = sched.lapses + (lapsed ? 1 : 0);
    return ReviewDecision(
      phase: CardPhase.learning,
      step: step,
      dueAt: now.add(wait),
      stability: sched.stability,
      difficulty: sched.difficulty,
      reps: sched.reps + 1,
      lapses: lapses,
      leech: lapses >= leechThreshold ? sched.leech + 1 : sched.leech,
      intervalDays: 0,
      lapsed: lapsed,
    );
  }

  /// 「忘记」：先让 FSRS 的遗忘公式算出新的稳定度/难度，再进重学步。
  ///
  /// 这是长期间隔唯一会变短的地方。以前这里把 [ReviewSched.stability] 原样透传，
  /// 结果 S≈30 的卡忘记一次后仍按 30 天排期：遗忘公式 [FsrsScheduler.schedule]
  /// 的 `again` 分支成了业务路径永远走不到的死代码，越容易忘的词回来得越晚。
  ReviewDecision _lapse(ReviewSched sched, DateTime now) {
    final FsrsResult result = scheduler.schedule(
      _fsrsCard(sched),
      ReviewRating.again,
      now,
    );
    final int lapses = result.card.lapses;
    return ReviewDecision(
      phase: CardPhase.relearning,
      step: 0,
      dueAt: now.add(_relearnWait()),
      stability: result.card.stability,
      difficulty: result.card.difficulty,
      reps: result.card.reps,
      lapses: lapses,
      leech: lapses >= leechThreshold ? sched.leech + 1 : sched.leech,
      intervalDays: 0,
      lapsed: true,
    );
  }

  /// 重学里点「模糊」：仍停在同一重学步。
  ///
  /// 「模糊」不算忘记，不套遗忘公式，稳定度保持上次 lapse 后的值；
  /// 只有 `again` 才会由 [_lapse] 重新计算。
  ReviewDecision _relearnStep(ReviewSched sched, DateTime now) {
    return ReviewDecision(
      phase: CardPhase.relearning,
      step: 0,
      dueAt: now.add(_relearnWait()),
      stability: sched.stability,
      difficulty: sched.difficulty,
      reps: sched.reps + 1,
      lapses: sched.lapses,
      leech: sched.leech,
      intervalDays: 0,
      lapsed: false,
    );
  }

  Duration _relearnWait() =>
      relearnSteps.isEmpty ? const Duration(minutes: 10) : relearnSteps.first;

  FsrsCard _fsrsCard(ReviewSched sched) {
    return FsrsCard(
      stability: sched.stability,
      difficulty: sched.difficulty,
      reps: sched.reps,
      lapses: sched.lapses,
      lastReviewAt: sched.lastReviewAt,
      dueAt: sched.dueAt,
    );
  }

  /// 交给 FSRS，进入（或回到）长期复习阶段。
  ReviewDecision _graduate(
    ReviewSched sched,
    ReviewRating rating,
    DateTime now, {
    bool easy = false,
  }) {
    final FsrsResult result = scheduler.schedule(
      _fsrsCard(sched),
      rating,
      now,
    );
    int days = result.intervalDays;
    if (easy) {
      days = math.max(1, (days * easyBonus).round());
    }
    days = days.clamp(1, math.max(1, maxIntervalDays));
    final int lapses = result.card.lapses;
    return ReviewDecision(
      phase: CardPhase.review,
      step: 0,
      dueAt: now.add(Duration(days: days)),
      stability: result.card.stability,
      difficulty: result.card.difficulty,
      reps: result.card.reps,
      lapses: lapses,
      leech: lapses >= leechThreshold ? sched.leech + 1 : sched.leech,
      intervalDays: days,
      lapsed: rating == ReviewRating.again,
    );
  }
}
