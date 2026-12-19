/// 时间来源。
///
/// 便于测试与统计口径固定：所有"现在"都从这里取，不直接调用 DateTime.now()。
abstract interface class Clock {
  DateTime now();

  /// 当日日期（本地时区，零点）。
  DateTime today();
}

/// 系统时钟。
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();

  @override
  DateTime today() {
    final DateTime n = now();
    return DateTime(n.year, n.month, n.day);
  }
}

/// 固定时钟，用于测试。
class FixedClock implements Clock {
  FixedClock(this._now);

  DateTime _now;

  /// 推进时间。
  void advance(Duration duration) => _now = _now.add(duration);

  @override
  DateTime now() => _now;

  @override
  DateTime today() => DateTime(_now.year, _now.month, _now.day);
}
