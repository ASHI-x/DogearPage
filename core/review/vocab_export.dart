import 'dart:convert';
import 'dart:typed_data';

import 'package:dogearpage/core/library/vocab.dart';

/// 生词导出成 Anki 可导入的 TSV。
///
/// 一列一个字段：正面、背面、例句、出处。不含表头（Anki 会把首行当字段名）。
/// 制表符与换行会破坏列结构，统一压成空格；`<`/`&` 转义成 HTML 实体，
/// 避免 Anki 把词条当标签渲染；行首 `#` 用 `\#` 转义（Anki 文本导入会把
/// `#` 开头的行整行丢弃）。
class VocabExport {
  const VocabExport._();

  /// UTF-8 BOM：Windows 上用 Excel 打开中文 TSV 不乱码。
  static const List<int> _bom = <int>[0xEF, 0xBB, 0xBF];

  static String ankiTsv(
    List<Vocab> words,
    Map<String, List<VocabSource>> sources,
  ) {
    final List<String> rows = <String>[];
    for (final Vocab word in words) {
      final List<VocabSource> wordSources =
          sources[word.id] ?? const <VocabSource>[];
      final VocabSource? first = wordSources.isEmpty ? null : wordSources.first;
      rows.add(
        <String>[
          _clean(word.term),
          _clean(word.meaning ?? ''),
          _clean(first?.sentenceText ?? ''),
          _clean(first?.bookTitle ?? ''),
        ].join('\t'),
      );
    }
    return rows.join('\n');
  }

  /// 写盘用的字节：TSV 文本前加 UTF-8 BOM。
  static Uint8List tsvBytes(String tsv) {
    return Uint8List.fromList(<int>[..._bom, ...utf8.encode(tsv)]);
  }

  static String fileName(DateTime now) {
    final String month = now.month.toString().padLeft(2, '0');
    final String day = now.day.toString().padLeft(2, '0');
    return 'dogearpage-anki-${now.year}$month$day.txt';
  }

  static String _clean(String value) {
    String text = value.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();
    // 先转义 & 再转义尖括号，避免把已经转义出来的实体再转一次。
    text = text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    if (text.startsWith('#')) {
      text = '\\$text';
    }
    return text;
  }
}
