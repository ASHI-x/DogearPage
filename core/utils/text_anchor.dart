import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 位置锚点：章节 ID + 字符偏移 + 文本哈希。
///
/// 三种记录（书签、笔记本条目、生词出处句）统一使用这一套锚点，
/// 章节重新解析后仍能按文本哈希重新匹配，见《策划书》6.9.1 与 7.5。
class TextAnchor {
  const TextAnchor({
    required this.chapterId,
    required this.startOffset,
    required this.endOffset,
    required this.textHash,
  });

  /// 章节主键。
  final String chapterId;

  /// 选区起始字符偏移（含）。
  final int startOffset;

  /// 选区结束字符偏移（不含）。
  final int endOffset;

  /// 选区文本的归一化哈希。
  final String textHash;

  /// 由原文与偏移生成锚点。
  factory TextAnchor.fromText({
    required String chapterId,
    required int startOffset,
    required int endOffset,
    required String sourceText,
  }) {
    final int start = startOffset.clamp(0, sourceText.length);
    final int end = endOffset.clamp(start, sourceText.length);
    return TextAnchor(
      chapterId: chapterId,
      startOffset: start,
      endOffset: end,
      textHash: hashText(sourceText.substring(start, end)),
    );
  }

  /// 锚点覆盖的字符数。
  int get length => endOffset - startOffset;

  /// 文本归一化：统一换行、去掉零宽字符与首尾空白。
  ///
  /// 归一化只影响哈希，不改变原文与偏移。
  static String normalize(String text) {
    return text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u200b', '')
        .replaceAll('\ufeff', '')
        .trim();
  }

  /// 文本哈希。取 SHA-256 前 16 个十六进制字符，足够做定位校验，也不占空间。
  static String hashText(String text) {
    final String normalized = normalize(text);
    final Digest digest = sha256.convert(utf8.encode(normalized));
    return digest.toString().substring(0, 16);
  }

  /// 章节文本变化后，用哈希在候选位置附近重新定位。
  ///
  /// 返回新的起始偏移；匹配不到时返回 null，由调用方标记为"孤儿"而不是静默丢弃。
  int? relocate(String chapterText, {int searchRadius = 400}) {
    final int from = (startOffset - searchRadius).clamp(0, chapterText.length);
    final int to = (startOffset + length + searchRadius).clamp(
      0,
      chapterText.length,
    );
    if (from >= to) {
      return null;
    }
    final String window = chapterText.substring(from, to);
    final String needle = chapterText.length >= endOffset
        ? chapterText.substring(
            startOffset.clamp(0, chapterText.length),
            endOffset.clamp(0, chapterText.length),
          )
        : '';
    if (needle.isEmpty || hashText(needle) != textHash) {
      // 偏移附近文本已变，退化为按长度滑动匹配。
      final int span = length;
      if (span <= 0) {
        return null;
      }
      for (int start = 0; start + span <= window.length; start++) {
        if (hashText(window.substring(start, start + span)) == textHash) {
          return from + start;
        }
      }
      return null;
    }
    return startOffset;
  }
}
