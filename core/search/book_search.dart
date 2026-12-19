import 'package:dogearpage/core/library/book.dart';

/// 一条书内搜索结果。
class SearchHit {
  const SearchHit({
    required this.chapterId,
    required this.chapterTitle,
    required this.chapterIndex,
    required this.startOffset,
    required this.snippet,
    required this.matchLength,
  });

  final String chapterId;
  final String chapterTitle;

  /// 章序，用于显示"第 N 章"。
  final int chapterIndex;

  /// 命中处在整章正文里的字符偏移，阅读页直接用它定位。
  final int startOffset;

  /// 命中处前后各留一段，界面上高亮命中词。
  final String snippet;

  final int matchLength;
}

/// 书内搜索：按章扫正文，返回命中位置与片段。
///
/// 只做纯文本包含匹配（大小写不敏感），不引入倒排索引：
/// 一本书几千章也能在几十毫秒内扫完，不值得为此加一层索引维护。
Future<List<SearchHit>> searchBook({
  required List<Chapter> chapters,
  required Future<String> Function(Chapter chapter) readChapterText,
  required String query,
  int maxPerChapter = 3,
  int maxTotal = 100,
  int snippetRadius = 24,
}) async {
  final String needle = query.trim();
  if (needle.isEmpty) {
    return const <SearchHit>[];
  }
  final String lowerNeedle = needle.toLowerCase();
  final List<SearchHit> hits = <SearchHit>[];

  for (int index = 0; index < chapters.length; index++) {
    final Chapter chapter = chapters[index];
    final String text = await readChapterText(chapter);
    if (text.isEmpty) {
      continue;
    }
    final String lower = text.toLowerCase();
    int from = 0;
    int found = 0;
    while (found < maxPerChapter) {
      final int at = lower.indexOf(lowerNeedle, from);
      if (at < 0) {
        break;
      }
      final int left = (at - snippetRadius).clamp(0, text.length);
      final int right = (at + needle.length + snippetRadius).clamp(
        0,
        text.length,
      );
      hits.add(
        SearchHit(
          chapterId: chapter.id,
          chapterTitle: chapter.displayTitle,
          chapterIndex: index,
          startOffset: at,
          snippet: text.substring(left, right).replaceAll('\n', ' '),
          matchLength: needle.length,
        ),
      );
      found++;
      from = at + needle.length;
      if (hits.length >= maxTotal) {
        return hits;
      }
    }
  }
  return hits;
}
