import 'package:dogearpage/core/utils/clock.dart';
import 'package:sqflite/sqflite.dart';

/// 阅读统计：按天累计读过的字符数。
///
/// 只记"进度前进了多少字"，不做时长统计——阅读器没有可靠的"正在读"信号，
/// 把停留时间当阅读时长容易失真。
class ReadingStatsRepository {
  ReadingStatsRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  String get _today {
    final DateTime now = clock.today();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  /// 记一笔阅读；[chars] 为本次进度增量（非正数忽略）。
  Future<void> addRead(int chars) async {
    if (chars <= 0) {
      return;
    }
    final String now = clock.now().toUtc().toIso8601String();
    await database.rawInsert(
      '''
      INSERT INTO reading_stats (day, chars, updated_at)
      VALUES (?, ?, ?)
      ON CONFLICT(day) DO UPDATE SET
        chars = chars + excluded.chars,
        updated_at = excluded.updated_at
      ''',
      <Object?>[_today, chars, now],
    );
  }

  /// 今日已读字符数。
  Future<int> todayChars() async {
    final List<Map<String, Object?>> rows = await database.query(
      'reading_stats',
      where: 'day = ?',
      whereArgs: <Object?>[_today],
    );
    return (rows.isEmpty ? 0 : (rows.first['chars'] as num?)?.toInt()) ?? 0;
  }

  /// 最近 [days] 天的每日字数（含 0，按时间正序）。
  Future<List<DailyChars>> recentDays({int days = 7}) async {
    final DateTime today = clock.today();
    final DateTime start = today.subtract(Duration(days: days - 1));
    final List<Map<String, Object?>> rows = await database.query(
      'reading_stats',
      where: 'day >= ?',
      whereArgs: <Object?>[_dayOf(start)],
    );
    final Map<String, int> byDay = <String, int>{
      for (final Map<String, Object?> row in rows)
        row['day'] as String: (row['chars'] as num?)?.toInt() ?? 0,
    };
    return <DailyChars>[
      for (int i = 0; i < days; i++)
        () {
          final String day = _dayOf(today.subtract(Duration(days: days - 1 - i)));
          return DailyChars(day: day, chars: byDay[day] ?? 0);
        }(),
    ];
  }

  String _dayOf(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  /// 累计已读字符数。
  Future<int> totalChars() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COALESCE(SUM(chars), 0) AS c FROM reading_stats',
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }
}

/// 一天的阅读量。
class DailyChars {
  const DailyChars({required this.day, required this.chars});

  /// `yyyy-MM-dd`。
  final String day;
  final int chars;

  /// 图表里显示的日号，例如 `01`。
  String get dayLabel => day.substring(day.length - 2);
}
