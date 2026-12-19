/// 一条词典释义。
class DictEntry {
  const DictEntry({
    required this.word,
    required this.spelling,
    required this.phonetic,
    required this.translation,
    required this.pos,
    required this.tags,
    required this.freq,
  });

  /// 查词键（小写）。
  final String word;

  /// 原始拼写，保留大小写。
  final String spelling;

  /// 音标，可能为空串。
  final String phonetic;

  /// 中文释义，一条一行。
  final String translation;

  /// 词性串，如 `n:92/v:8`，可能为空串。
  final String pos;

  /// 考试标签，如 `cet4 cet6`，可能为空串。
  final String tags;

  /// BNC/COCA 词频排名，0 表示未知。
  final int freq;

  /// 分行后的释义。
  List<String> get senses => translation
      .split('\n')
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList(growable: false);

  /// 折叠态只显示的一行释义。
  String get brief => senses.isEmpty ? '' : senses.first;

  /// 是否还有没展示的释义（决定气泡要不要给"展开"）。
  bool get hasMore => senses.length > 1;

  factory DictEntry.fromRow(Map<String, Object?> row) {
    return DictEntry(
      word: row['word'] as String? ?? '',
      spelling: row['spelling'] as String? ?? '',
      phonetic: row['phonetic'] as String? ?? '',
      translation: row['trans'] as String? ?? '',
      pos: row['pos'] as String? ?? '',
      tags: row['tags'] as String? ?? '',
      freq: (row['freq'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一次查词的结果。
///
/// 查不到也算一次结果——气泡要能把"词典没有这个词"讲清楚，
/// 而不是静默什么都不发生。
class DictLookup {
  const DictLookup({
    required this.query,
    required this.entry,
    this.formOf,
    this.cached = false,
  });

  /// 用户实际点到的词（原文大小写）。
  final String query;

  /// 命中的词条，未收录时为 null。
  final DictEntry? entry;

  /// 命中屈折形时，指向的原形（如 `went` → `go`）。
  final String? formOf;

  /// 是否来自本地缓存。
  final bool cached;

  bool get found => entry != null;

  factory DictLookup.miss(String query) =>
      DictLookup(query: query, entry: null);
}
