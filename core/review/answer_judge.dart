/// 输入判定的三档结果。
enum AnswerGrade {
  right('right'),
  near('near'),
  wrong('wrong');

  const AnswerGrade(this.id);

  final String id;
}

/// 轻量判定：归一 + 多答案 + 编辑距离，不引入模型。
///
/// 对应《复习板块设计方案》W2/W3 的「对 / 接近 / 不对」三档：
/// - 归一：大小写、首尾标点、全半角空格、撇号统一；
/// - 多答案：释义按 `;` `,` `、` `/` 切分，命中任一条即算对；
/// - 笔误容错：只有纯拉丁字母、长度 ≥ 4 的答案才容许 1 次笔误算对；
///   中文答案逐字精确（去空白/全角空格后），差一个字只能算「接近」。
class AnswerJudge {
  const AnswerJudge._();

  static final RegExp _split = RegExp(r'[;；,，、/|]');
  static final RegExp _spaces = RegExp(r'[\s\u3000]+');

  /// 纯拉丁字母答案：小写字母开头，其余字母、撇号、空格、连字符。
  /// 这类答案的 1 次笔误（拼错一个字母）才是「手滑」，中文不适用。
  static final RegExp _latinAnswer = RegExp(r"^[a-z][a-z' -]*$");
  static final RegExp _edgePunctuation = RegExp(
    r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
    unicode: true,
  );

  /// 归一：小写、压空白、撇号统一、去掉首尾标点。
  static String normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll(_spaces, ' ')
        .trim()
        .replaceAll(_edgePunctuation, '');
  }

  /// 去掉全部空白（含全角空格），中文答案比较时用。
  static String _compact(String text) => text.replaceAll(_spaces, '');

  /// 把一个字段拆成多个可接受答案（已归一，去重保序）。
  static List<String> acceptedAnswers(String raw) {
    final List<String> out = <String>[];
    for (final String part in raw.split(_split)) {
      final String normalized = normalize(part);
      if (normalized.isNotEmpty && !out.contains(normalized)) {
        out.add(normalized);
      }
    }
    return out;
  }

  /// 判定一次作答。`answerField` 可含多个答案。
  static AnswerGrade judge(String input, String answerField) {
    final String typed = normalize(input);
    if (typed.isEmpty) {
      return AnswerGrade.wrong;
    }
    final List<String> accepted = acceptedAnswers(answerField);
    if (accepted.isEmpty) {
      return AnswerGrade.wrong;
    }
    if (accepted.contains(typed)) {
      return AnswerGrade.right;
    }
    int best = 1 << 20;
    for (final String answer in accepted) {
      final int d = distance(typed, answer);
      if (d < best) {
        best = d;
      }
      // 中文（含中日韩文字）按整串精确比较，只忽略空白；
      // 4 字成语差一个字往往是另一个词，不能算对。
      if (!_latinAnswer.hasMatch(answer) &&
          _compact(typed) == _compact(answer)) {
        return AnswerGrade.right;
      }
      // 只差一个字母的常见笔误直接算对；且只对足够长的拉丁答案生效。
      if (d <= 1 && _latinAnswer.hasMatch(answer) && answer.length >= 4) {
        return AnswerGrade.right;
      }
    }
    if (best <= 2) {
      return AnswerGrade.near;
    }
    return AnswerGrade.wrong;
  }

  /// Levenshtein 距离（滚动数组）。
  static int distance(String a, String b) {
    if (a == b) {
      return 0;
    }
    if (a.isEmpty) {
      return b.length;
    }
    if (b.isEmpty) {
      return a.length;
    }
    final List<int> prev = List<int>.generate(b.length + 1, (int i) => i);
    final List<int> current = List<int>.filled(b.length + 1, 0);
    for (int i = 0; i < a.length; i++) {
      current[0] = i + 1;
      for (int j = 0; j < b.length; j++) {
        final int cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        current[j + 1] = _min3(current[j] + 1, prev[j + 1] + 1, prev[j] + cost);
      }
      prev.setAll(0, current);
    }
    return prev[b.length];
  }

  static int _min3(int a, int b, int c) {
    final int m = a < b ? a : b;
    return m < c ? m : c;
  }
}
