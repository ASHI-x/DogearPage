import 'package:dogearpage/core/library/book_draft.dart';

/// 章节切分。
///
/// 规则优先级：Markdown 标题 → 中文章节名 → 英文章节名 → 数字小标题；
/// 一条都没命中时按段落长度切块，保证"总能读"，切得不理想可后续手动调（0.1.x 再做）。
class ChapterSplitter {
  const ChapterSplitter({this.maxFallbackChars = 4000});

  /// 无标题文本按多少字符切一块。
  final int maxFallbackChars;

  static final RegExp _mdHeading = RegExp(
    r'^#{1,3}\s+(.+?)\s*$',
    multiLine: true,
  );
  static final RegExp _cjkHeading = RegExp(
    r'^\s*(第[〇零一二三四五六七八九十百千两0-9]{1,10}[章卷回节篇]|序章|楔子|尾声|终章|后记|補遺|补遗)[\s：:、.·]*(.*)$',
  );

  /// 英文数字章节号：one ~ ninety-nine，支持 `Twenty-One` 这类连字符写法。
  static const String _numberWord =
      r'(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|'
      r'thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|'
      r'twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred)';

  static final RegExp _latinHeading = RegExp(
    r'^\s*((?:chapter|part|book)\s+'
    r'(?:[0-9]+|[ivxlc]+|'
    '$_numberWord'
    r'(?:[- ]'
    '$_numberWord'
    r')?))\b[.:：\s]*(.*)$',
    caseSensitive: false,
  );
  static final RegExp _numericHeading = RegExp(
    r'^(\d{1,3})[、.．]\s*(\S.{0,28})$',
  );

  /// 空行（只含空格 / 全角空格的行）。
  static final RegExp _blankLine = RegExp(r'\n[ \t\u3000]*\n');

  /// 句末标点：按长度切长段时在这些位置断句。
  static const String _sentenceEndChars = '。！？；.!?;…';

  /// 行末句末标点：命中就不与下一行合并。中英文按导入约定各取一套。
  ///
  /// 全角收尾符必须成对收全：中文段落常以「他说：“走吧。”」「《山海小记》」结尾，
  /// 只认「。」会把下一段吞进这一行，段落边界整体错位。
  static final RegExp _terminalPunctuation = RegExp(
    r'[。！？；：…」』”’》〉】〕）］｝〞〟.!?;:'
    '"'
    "'"
    r')\]]$',
  );

  /// 切分。
  List<DraftChapter> split(String rawText, {String format = 'txt'}) {
    final String text = mergeHardWraps(rawText, format: format);
    if (text.trim().isEmpty) {
      return const <DraftChapter>[];
    }

    final List<String> lines = text.split('\n');
    final List<_Heading> headings = <_Heading>[];
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      if (line.trim().isEmpty || line.length > 60) {
        continue;
      }
      final _Heading? heading = _matchHeading(line, format);
      if (heading != null) {
        headings.add(
          _Heading(index: i, title: heading.title, level: heading.level),
        );
      }
    }

    if (headings.isEmpty) {
      return _splitByLength(text);
    }

    final List<DraftChapter> chapters = <DraftChapter>[];
    final String preface = lines.sublist(0, headings.first.index).join('\n');
    if (preface.trim().isNotEmpty) {
      chapters.add(DraftChapter(title: '前言', content: preface.trim()));
    }

    for (int h = 0; h < headings.length; h++) {
      final int startLine = headings[h].index;
      final int endLine = h + 1 < headings.length
          ? headings[h + 1].index
          : lines.length;
      final String body = lines.sublist(startLine, endLine).join('\n');
      if (format == 'md') {
        chapters.add(
          DraftChapter(title: headings[h].title, content: _stripMarkdown(body)),
        );
      } else {
        chapters.add(
          DraftChapter(title: headings[h].title, content: body.trim()),
        );
      }
    }
    return chapters
        .where((DraftChapter c) => c.content.trim().isNotEmpty)
        .toList();
  }

  /// 软换行合并：把 80 列硬折行的 txt / md 还原成自然段。
  ///
  /// 只合并同一段内的连续行：空行是真正的分段边界；上一行以句末标点结尾、
  /// 或下一行是标题 / 列表项 / 引用 / 缩进代码时都不合并。西文用单个空格拼接，
  /// 行末连字符表示断词，去掉连字符直接相连；任一侧是中日韩字符时也不插空格。
  /// Markdown 的围栏代码块原样保留，标题识别因此不受影响。
  String mergeHardWraps(String rawText, {String format = 'txt'}) {
    final String text = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (!text.contains('\n')) {
      return text;
    }
    final List<String> out = <String>[];
    _HardWrapParagraph pending = _HardWrapParagraph();
    bool inFence = false;

    for (final String line in text.split('\n')) {
      final String trimmed = line.trim();
      final bool fenceLine =
          format == 'md' &&
          (trimmed.startsWith('```') || trimmed.startsWith('~~~'));
      if (inFence) {
        pending.flushTo(out);
        out.add(line);
        if (fenceLine) {
          inFence = false;
        }
        continue;
      }
      if (fenceLine) {
        pending.flushTo(out);
        out.add(line);
        inFence = true;
        continue;
      }
      if (trimmed.isEmpty) {
        pending.flushTo(out);
        out.add(line);
        continue;
      }
      if (pending.isEmpty) {
        pending.add(line);
        continue;
      }
      if (_canMergeHardWrap(pending, line, format)) {
        pending.mergeWith(line);
      } else {
        pending.flushTo(out);
        pending = _HardWrapParagraph()..add(line);
      }
    }
    pending.flushTo(out);
    return out.join('\n');
  }

  /// 是否可以把 [next] 并入 [pending] 这一段的最后一行。
  ///
  /// 只读段落的「首行（结构行判断）、末尾（句末标点判断）、限长全文（标题
  /// 判断）」，因此不必把整段拼成字符串；百万字的硬折行长文也不会退化成
  /// 二次复杂度。
  bool _canMergeHardWrap(
    _HardWrapParagraph pending,
    String next,
    String format,
  ) {
    final String prev = pending.lastTrimmed;
    final String nextTrimmed = next.trim();
    if (prev.isEmpty || nextTrimmed.isEmpty) {
      return false;
    }
    // 上一行本身是列表 / 引用 / 代码 / 标题，保持独立。
    if (_startsStructuralLine(pending.first, format)) {
      return false;
    }
    // 段落超过 [_HardWrapParagraph.smallTextLimit] 字符后，标题规则一定不命中：
    // 章节名后面的正文最多 30 字，命中意味着整段几乎都是标题号。
    final String? whole = pending.smallText;
    if (whole != null && _isHeadingLine(whole.trimRight(), format)) {
      return false;
    }
    // 句末标点结尾视为真正的段落结尾。
    if (_endsSentence(prev)) {
      return false;
    }
    // 下一行是空行（调用方已排除）/ 标题 / 列表 / 代码时不并入上一行。
    if (_startsStructuralLine(next, format)) {
      return false;
    }
    return !_isHeadingLine(nextTrimmed, format);
  }

  /// 行首是列表项、引用、Markdown 标题或缩进代码。
  bool _startsStructuralLine(String line, String format) {
    final String trimmed = line.trimLeft();
    if (trimmed.isEmpty) {
      return true;
    }
    if (trimmed.startsWith('#') ||
        trimmed.startsWith('>') ||
        trimmed.startsWith('-') ||
        trimmed.startsWith('*') ||
        trimmed.startsWith('+')) {
      return true;
    }
    // 有序列表项，同时保护「1. 小标题」这种数字标题。
    if (RegExp(r'^\d{1,3}[.)]\s').hasMatch(trimmed)) {
      return true;
    }
    // Markdown 缩进代码块：Tab 或四个以上半角空格。
    if (line.startsWith('\t') || line.startsWith('    ')) {
      return true;
    }
    return format == 'md' &&
        (trimmed.startsWith('```') || trimmed.startsWith('~~~'));
  }

  bool _isHeadingLine(String line, String format) =>
      _matchHeading(line, format) != null;

  bool _endsSentence(String line) {
    if (line.isEmpty) {
      return false;
    }
    // 行末连字符是西文断词，必须合并（拼接时去掉连字符）。
    if (line.endsWith('-')) {
      return false;
    }
    return _terminalPunctuation.hasMatch(line);
  }

  static bool _isWideRune(int rune) {
    return (rune >= 0x3000 && rune <= 0x303F) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0xAC00 && rune <= 0xD7AF) ||
        (rune >= 0xF900 && rune <= 0xFAFF) ||
        (rune >= 0xFF00 && rune <= 0xFFEF);
  }

  _Heading? _matchHeading(String line, String format) {
    if (format == 'md') {
      final RegExpMatch? md = _mdHeading.firstMatch(line);
      if (md != null) {
        return _Heading(index: 0, title: md.group(1)!.trim(), level: 1);
      }
    }
    final RegExpMatch? cjk = _cjkHeading.firstMatch(line);
    if (cjk != null) {
      final String rest = (cjk.group(2) ?? '').trim();
      // 正文里的"第一章的正文，比较长。"也会命中前缀，用长度与句末标点排除。
      if (!_looksLikeHeading(rest)) {
        return null;
      }
      return _Heading(
        index: 0,
        title: rest.isEmpty ? cjk.group(1)! : '${cjk.group(1)} $rest',
        level: 1,
      );
    }
    final RegExpMatch? latin = _latinHeading.firstMatch(line);
    if (latin != null) {
      final String rest = (latin.group(2) ?? '').trim();
      if (!_looksLikeHeading(rest)) {
        return null;
      }
      return _Heading(
        index: 0,
        title: rest.isEmpty ? latin.group(1)! : '${latin.group(1)} $rest',
        level: 1,
      );
    }
    final RegExpMatch? numeric = _numericHeading.firstMatch(line);
    if (numeric != null) {
      return _Heading(index: 0, title: line.trim(), level: 2);
    }
    return null;
  }

  /// 章节名后面不允许是长句或带句末标点的正文。
  bool _looksLikeHeading(String rest) {
    if (rest.length > 30) {
      return false;
    }
    return !RegExp(r'[。！？；，]').hasMatch(rest);
  }

  /// 无标题：先按空行分段；整篇没有空行时按单换行分段，再按句末标点累积。
  /// 最终每块仍受 [maxFallbackChars] 限制。
  List<DraftChapter> _splitByLength(String text) {
    final List<String> paragraphs = _fallbackParagraphs(text);
    final List<DraftChapter> chapters = <DraftChapter>[];
    final StringBuffer buffer = StringBuffer();
    int index = 1;

    void flush() {
      final String content = buffer.toString().trim();
      if (content.isEmpty) {
        return;
      }
      chapters.add(DraftChapter(title: '第 $index 部分', content: content));
      index++;
      buffer.clear();
    }

    for (final String paragraph in paragraphs) {
      if (buffer.isNotEmpty &&
          buffer.length + 1 + paragraph.length > maxFallbackChars) {
        flush();
      }
      if (buffer.isNotEmpty) {
        buffer.write('\n');
      }
      buffer.write(paragraph);
    }
    flush();
    return chapters;
  }

  /// 把无标题正文拆成不超过 [maxFallbackChars] 的段落单元。
  ///
  /// 有空白行时按空行分段；完全没有空行时（长文只用单换行）按单换行分段，
  /// 这样 2 万字的 txt 也不会整本变成一章。单段超长时再按句末标点拆句，
  /// 连句末标点都没有就按上限硬切。
  List<String> _fallbackParagraphs(String text) {
    final bool hasBlankLine = _blankLine.hasMatch(text);
    final List<String> raw = hasBlankLine
        ? text.split(_blankLine)
        : text.split('\n');
    final List<String> units = <String>[];
    for (final String chunk in raw) {
      final String paragraph = chunk.trim();
      if (paragraph.isEmpty) {
        continue;
      }
      if (paragraph.length <= maxFallbackChars) {
        units.add(paragraph);
      } else {
        units.addAll(_splitLongParagraph(paragraph));
      }
    }
    return units;
  }

  /// 超长段落按句末标点累积；单句仍超限时按 [maxFallbackChars] 硬切。
  List<String> _splitLongParagraph(String paragraph) {
    final List<String> sentences = <String>[];
    final StringBuffer sentence = StringBuffer();
    for (final int rune in paragraph.runes) {
      final String char = String.fromCharCode(rune);
      sentence.write(char);
      if (_sentenceEndChars.contains(char)) {
        sentences.add(sentence.toString());
        sentence.clear();
      }
    }
    if (sentence.isNotEmpty) {
      sentences.add(sentence.toString());
    }

    final List<String> chunks = <String>[];
    final StringBuffer chunk = StringBuffer();

    void flushChunk() {
      final String content = chunk.toString().trim();
      if (content.isNotEmpty) {
        chunks.add(content);
      }
      chunk.clear();
    }

    for (final String current in sentences) {
      if (current.length > maxFallbackChars) {
        flushChunk();
        for (int start = 0; start < current.length; start += maxFallbackChars) {
          final int end = start + maxFallbackChars < current.length
              ? start + maxFallbackChars
              : current.length;
          final String part = current.substring(start, end).trim();
          if (part.isNotEmpty) {
            chunks.add(part);
          }
        }
        continue;
      }
      if (chunk.isNotEmpty &&
          chunk.length + current.length > maxFallbackChars) {
        flushChunk();
      }
      chunk.write(current);
    }
    flushChunk();
    return chunks;
  }

  /// Markdown 轻量清理：保留文字与段落，去掉标题井号、强调标记、行内代码围栏与链接外壳。
  String _stripMarkdown(String text) {
    String out = text;
    out = out.replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');
    out = out.replaceAll(RegExp(r'^>\s?', multiLine: true), '');
    out = out.replaceAll(RegExp(r'```[\s\S]*?```'), '');
    out = out.replaceAll('**', '');
    out = out.replaceAll('__', '');
    out = out.replaceAll(RegExp(r'(?<!\*)\*(?!\*)'), '');
    out = out.replaceAll('`', '');
    out = out.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]*\)'),
      (Match m) => m.group(1)!,
    );
    return out.trim();
  }
}

/// 内部结构：标题所在行与标题文本。
class _Heading {
  const _Heading({
    required this.index,
    required this.title,
    required this.level,
  });

  final int index;
  final String title;
  final int level;
}

/// 正在合并的一段硬折行文本。
///
/// 按「片段」保存，而不是每合并一行就把整段拼成新字符串——后者在几十万字的
/// 硬折行长文上会退化成 O(n²)（每行都要复制一遍已积累的整段）。片段本身是
/// `text.split('\n')` 产生的子串，除断词连字符需要去掉末尾字符外都不再复制。
class _HardWrapParagraph {
  /// 超过这个字符数后，章节标题规则不可能命中（见 `_looksLikeHeading`：
  /// 标题号之后最多允许 30 字正文，1 KiB 已是极宽松的上界）。
  static const int smallTextLimit = 1024;

  final List<String> _parts = <String>[];

  /// 全部片段拼接后的总长度。
  int _length = 0;

  bool get isEmpty => _parts.isEmpty;

  String get first => _parts.first;

  /// 段落最后一段去掉行尾空白；分段判断与补空格只看它。
  String get lastTrimmed => _parts.last.trimRight();

  /// 段落全文；超过 [smallTextLimit] 时返回 `null`，调用方据此跳过标题判断。
  String? get smallText => _length <= smallTextLimit ? _parts.join() : null;

  void add(String line) {
    _parts.add(line);
    _length += line.length;
  }

  /// 把一段结束换行输出到 [out]（空段不输出）。
  void flushTo(List<String> out) {
    if (_parts.isEmpty) {
      return;
    }
    out.add(_parts.join());
    _parts.clear();
    _length = 0;
  }

  /// 把 [nextLine] 并入当前段：西文用空格、中文直接相连，行末连字符去掉。
  void mergeWith(String nextLine) {
    final String next = nextLine.trim();
    // 原实现每次都 trimRight 整段；这里只trim最后一段（其余段早已无尾随空白）。
    final String previous = lastTrimmed;
    _setLast(previous);
    if (previous.endsWith('-') &&
        next.isNotEmpty &&
        RegExp(r'^[A-Za-z0-9]').hasMatch(next)) {
      // 断词连字符：well-\nknown -> wellknown，不保留连字符与空格。
      final String body = previous.substring(0, previous.length - 1);
      if (body.isEmpty) {
        _dropLast();
      } else {
        _setLast(body);
      }
      _append(next);
      return;
    }
    if (_needsNoSpace(previous, next)) {
      _append(next);
    } else {
      _append(' $next');
    }
  }

  void _setLast(String value) {
    _length += value.length - _parts.last.length;
    _parts[_parts.length - 1] = value;
  }

  void _dropLast() {
    _length -= _parts.removeLast().length;
  }

  void _append(String piece) {
    _parts.add(piece);
    _length += piece.length;
  }

  /// 中日韩字符与全角标点两侧不插空格。
  bool _needsNoSpace(String previous, String next) {
    final bool prevCjk =
        previous.isNotEmpty && ChapterSplitter._isWideRune(previous.runes.last);
    final bool nextCjk =
        next.isNotEmpty && ChapterSplitter._isWideRune(next.runes.first);
    return prevCjk || nextCjk;
  }
}
