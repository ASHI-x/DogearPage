import 'dart:math' as math;

/// 复习评分四档（见策划书 9.1）。
enum ReviewRating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const ReviewRating(this.value);

  /// FSRS 的 1–4 分。
  final int value;

  static ReviewRating fromValue(int value) {
    return ReviewRating.values.firstWhere(
      (ReviewRating r) => r.value == value,
      orElse: () => ReviewRating.good,
    );
  }
}

/// 一张卡片的调度状态，对应 `review_state` 表。
class FsrsCard {
  const FsrsCard({
    required this.stability,
    required this.difficulty,
    required this.reps,
    required this.lapses,
    required this.lastReviewAt,
    required this.dueAt,
  });

  /// 新卡：没有历史，稳定度与难度都是 0。
  const FsrsCard.newCard()
    : stability = 0,
      difficulty = 0,
      reps = 0,
      lapses = 0,
      lastReviewAt = null,
      dueAt = null;

  /// 记忆稳定度（天）。
  final double stability;

  /// 难度 1–10。
  final double difficulty;

  final int reps;
  final int lapses;
  final DateTime? lastReviewAt;
  final DateTime? dueAt;

  bool get isNew => reps == 0;

  FsrsCard copyWith({
    double? stability,
    double? difficulty,
    int? reps,
    int? lapses,
    DateTime? lastReviewAt,
    DateTime? dueAt,
  }) {
    return FsrsCard(
      stability: stability ?? this.stability,
      difficulty: difficulty ?? this.difficulty,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      lastReviewAt: lastReviewAt ?? this.lastReviewAt,
      dueAt: dueAt ?? this.dueAt,
    );
  }
}

/// 一次调度结果。
class FsrsResult {
  const FsrsResult({
    required this.card,
    required this.intervalDays,
    required this.retrievability,
  });

  final FsrsCard card;

  /// 下次间隔（天，向上取整，最小 1）。
  final int intervalDays;

  /// 复习前的可提取概率，仅用于展示。
  final double retrievability;
}

/// FSRS-5 调度器（默认参数，见 9.1：默认 FSRS，可换简易模式）。
///
/// 只实现排期所需的核心公式，不依赖网络、不引入第三方包；
/// 参数集中在这里，后续要做"参数可调"时从这里暴露。
class FsrsScheduler {
  const FsrsScheduler({this.desiredRetention = 0.9});

  /// 目标保持率，0.9 时与 Anki 默认口径接近。
  final double desiredRetention;

  /// FSRS-5 默认权重。
  static const List<double> weights = <double>[
    0.40255,
    1.18385,
    3.173,
    15.69105,
    7.1949,
    0.5345,
    1.4604,
    0.0046,
    1.54575,
    0.1192,
    1.01925,
    1.9395,
    0.11,
    0.29605,
    2.2698,
    0.2315,
    2.9898,
    0.51655,
    0.6621,
  ];

  /// 按评分排下一次复习。
  FsrsResult schedule(FsrsCard card, ReviewRating rating, DateTime now) {
    final double w4 = weights[4];
    final double w5 = weights[5];
    final double w6 = weights[6];
    final double w7 = weights[7];
    final double w8 = weights[8];
    final double w9 = weights[9];
    final double w10 = weights[10];
    final double w11 = weights[11];
    final double w12 = weights[12];
    final double w13 = weights[13];
    final double w14 = weights[14];

    final int grade = rating.value;
    double stability;
    double difficulty;
    double retrievability = 0;

    if (card.isNew || card.stability <= 0) {
      stability = math.max(0.1, weights[grade - 1]);
      difficulty = _clampDifficulty(w4 - math.exp(w5 * (grade - 1)) + 1);
    } else {
      final double elapsedDays = card.lastReviewAt == null
          ? 0
          : math.max(0, now.difference(card.lastReviewAt!).inHours / 24);
      retrievability = pow(
        1 + elapsedDays / (9 * card.stability),
        -1,
      ).toDouble();

      // 难度：先按本次评分调整，再向初始值回归。
      final double deltaD = -w6 * (grade - 3);
      final double d0 = _initialDifficulty(grade);
      difficulty = _clampDifficulty(
        w7 * d0 + (1 - w7) * (card.difficulty + deltaD),
      );

      if (grade == ReviewRating.again.value) {
        stability = math.max(
          0.1,
          w11 *
              math.pow(difficulty, -w12) *
              (math.pow(card.stability + 1, w13) - 1) *
              math.exp((1 - retrievability) * w14),
        );
      } else {
        stability =
            card.stability *
            (1 +
                math.exp(w8) *
                    (11 - difficulty) *
                    math.pow(card.stability, -w9) *
                    (math.exp((1 - retrievability) * w10) - 1));
      }
      stability = math.max(0.1, stability);
    }

    final int intervalDays = _intervalFor(stability);
    final DateTime due = now.add(Duration(days: intervalDays));

    return FsrsResult(
      card: FsrsCard(
        stability: stability,
        difficulty: difficulty,
        reps: card.reps + 1,
        lapses: grade == ReviewRating.again.value
            ? card.lapses + 1
            : card.lapses,
        lastReviewAt: now,
        dueAt: due,
      ),
      intervalDays: intervalDays,
      retrievability: retrievability,
    );
  }

  /// 当前可提取概率（界面可显示"记忆强度"）。
  double retrievability(FsrsCard card, DateTime now) {
    if (card.isNew || card.lastReviewAt == null || card.stability <= 0) {
      return 0;
    }
    final double elapsedDays = now.difference(card.lastReviewAt!).inHours / 24;
    return pow(
      1 + math.max(0, elapsedDays) / (9 * card.stability),
      -1,
    ).toDouble();
  }

  /// 由稳定度反推间隔：R(target) = 0.9。
  int _intervalFor(double stability) {
    final double days = 9 * stability * (1 / desiredRetention - 1);
    return math.max(1, days.round());
  }

  double _initialDifficulty(int grade) {
    return _clampDifficulty(
      weights[4] - math.exp(weights[5] * (grade - 1)) + 1,
    );
  }

  double _clampDifficulty(double value) => value.clamp(1.0, 10.0);

  double pow(num x, num exponent) => math.pow(x, exponent).toDouble();
}
