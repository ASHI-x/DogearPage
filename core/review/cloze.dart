/// 句子挖空的挑词规则。
///
/// 没有分词器时用最朴素的办法：
/// - 西文：取最长的「字母词」（≥3 个字母），同一句里只挖第一处，
///   词边界用 `(?<![A-Za-z])…(?![A-Za-z])` 判定，避免把 `art` 挖进 `start`；
/// - 中日文（没有空格）：挖最后 4 个字符，至少留 2 个字符做语境。
class Cloze {
  const Cloze._();

  /// 一个西文词：两侧不能紧挨别的拉丁字母，否则就挖到词内部去了。
  static final RegExp _word = RegExp(
    r"(?<![A-Za-z])[A-Za-z][A-Za-z'’-]*(?![A-Za-z])",
  );

  /// 返回挖空后的句子与目标词；句子太短时原样返回、target 为空。
  static ClozePick pick(String sentence) {
    final String text = sentence.trim();
    if (text.isEmpty) {
      return const ClozePick(blanked: '', target: '');
    }
    final ({int start, int end, String word})? longest = _longestWord(text);
    if (longest != null && longest.word.length >= 3) {
      return ClozePick(
        blanked: text.replaceRange(longest.start, longest.end, '____'),
        target: longest.word,
      );
    }
    // 中文/日文：挖掉尾部 4 个字，保留前缀当语境。
    if (text.runes.length > 8) {
      final List<int> runes = text.runes.toList(growable: false);
      final int cut = runes.length - 4;
      final String head = String.fromCharCodes(runes.take(cut));
      final String tail = String.fromCharCodes(runes.skip(cut));
      return ClozePick(blanked: '${head}____', target: tail);
    }
    return ClozePick(blanked: text, target: '');
  }

  /// 在出处句里挖掉指定词（按词边界，`art` 不会挖到 `start` 里）。
  ///
  /// 词形对不上时（`run` vs `running`）不当作「没有出处」，而是退回
  /// [pick]：挖这句里最长的词，仍然能给出一张可答的填空卡。
  /// 只有句子空到连一个可挖的词都没有时才返回 null。
  static ClozePick? blankTerm(String sentence, String term) {
    final String text = sentence.trim();
    if (text.isEmpty) {
      return null;
    }
    final String needle = term.trim();
    if (needle.isNotEmpty) {
      final RegExp pattern = RegExp(
        '(?<![A-Za-z])${RegExp.escape(needle)}(?![A-Za-z])',
        caseSensitive: false,
      );
      final Match? match = pattern.firstMatch(text);
      if (match != null) {
        return ClozePick(
          blanked: text.replaceRange(match.start, match.end, '____'),
          target: match[0]!,
        );
      }
    }
    final ClozePick fallback = pick(text);
    return fallback.isEmpty ? null : fallback;
  }

  /// 作答前的提示：首字母 + 长度，不直接把答案给出来。
  static String hintFor(String target) {
    if (target.isEmpty) {
      return '';
    }
    final String first = String.fromCharCode(target.runes.first);
    final int length = target.runes.length;
    return '$first…（$length 个字符）';
  }

  /// 句子里的最长西文词，连同它在句子里的位置一起返回。
  static ({int start, int end, String word})? _longestWord(String text) {
    ({int start, int end, String word})? best;
    for (final Match match in _word.allMatches(text)) {
      final String word = match[0]!;
      if (best == null || word.length > best.word.length) {
        best = (start: match.start, end: match.end, word: word);
      }
    }
    return best;
  }
}

/// [Cloze.pick] 的结果。
class ClozePick {
  const ClozePick({required this.blanked, required this.target});

  final String blanked;
  final String target;

  bool get isEmpty => target.isEmpty;
}
