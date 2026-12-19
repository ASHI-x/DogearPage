import 'dart:math' as math;

import 'package:dogearpage/core/reader_surface/reader_surface.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:material_ui/material_ui.dart';

/// 阅读器专用排版参数：在通用 [ReaderStyle] 上补「某段后预留行内备注高度」。
///
/// [ReaderStyle] 属于 core 的通用排版接口，本轮只允许改 reader 目录，所以用
/// 子类承载阅读器自己的输入，不改通用契约。[inlineNoteParagraph] 是按 `\n`
/// 切分的原始段落序号（空段也计数），[inlineNoteHeight] 是追加到该段之后的
/// 额外下边距（含备注文字与上下留白），下一段据此整体下移。
class ReaderNoteStyle extends ReaderStyle {
  const ReaderNoteStyle({
    required super.fontSize,
    required super.lineHeight,
    required super.paragraphSpacingEm,
    required super.horizontalMargin,
    required super.verticalMargin,
    required super.firstLineIndent,
    required super.color,
    super.fontFamily,
    super.fontFamilyFallback = const <String>[],
    super.textAlign = TextAlign.left,
    super.vertical = false,
    super.textScaler = TextScaler.noScaling,
    this.inlineNoteParagraph = -1,
    this.inlineNoteHeight = 0,
  });

  /// 从基础样式派生，只改行内备注相关字段。
  ReaderNoteStyle.from(
    ReaderStyle base, {
    this.inlineNoteParagraph = -1,
    this.inlineNoteHeight = 0,
  }) : super(
         fontSize: base.fontSize,
         lineHeight: base.lineHeight,
         paragraphSpacingEm: base.paragraphSpacingEm,
         horizontalMargin: base.horizontalMargin,
         verticalMargin: base.verticalMargin,
         firstLineIndent: base.firstLineIndent,
         color: base.color,
         fontFamily: base.fontFamily,
         fontFamilyFallback: base.fontFamilyFallback,
         textAlign: base.textAlign,
         vertical: base.vertical,
         textScaler: base.textScaler,
       );

  /// 行内备注挂在哪一段之后；-1 表示没有行内备注。
  final int inlineNoteParagraph;

  /// 该段之后额外预留的高度；0 表示不预留。
  final double inlineNoteHeight;
}

/// 一个段落在排版后的结果：TextPainter + 在章节文本里的起始偏移。
class LaidOutParagraph {
  LaidOutParagraph({
    required this.painter,
    required this.startOffset,
    required this.prefixLength,
    required this.top,
    required this.height,
    required this.text,
  });

  final TextPainter painter;

  /// 段落在章节文本中的起始偏移。
  final int startOffset;

  /// 首行缩进前缀的字符数（只在排版文本里存在，不进入正文偏移）。
  final int prefixLength;

  final double top;
  final double height;
  final String text;

  double get bottom => top + height;
}

/// `ReaderSurface` 的 Flutter 自绘实现（横排）。
///
/// 排版单位是段落：每段一个 TextPainter，行信息由 `computeLineMetrics` 与
/// `getLineBoundary` 推出；绘制与命中测试都用同一套 painter，保证坐标一致。
class FlutterTextSurface implements ReaderSurface {
  FlutterTextSurface();

  ReaderStyle? _style;

  /// 正文左侧留白：行宽有上限时取居中后的值，可以是负数外的任意值。
  double _leftMargin = 0;
  String? _lastHeading;
  bool _firstNonEmptySeen = false;
  Size? _viewport;
  String? _lastText;
  ReaderLayout? _layout;

  /// 上一次排版用的行内备注输入：样式相等（不含子类字段）时也要靠它判断
  /// 是否重排，否则打开/收起备注会复用旧布局。
  int _lastNoteParagraph = -1;
  double _lastNoteHeight = 0;

  /// 排版版本号：每次真正重排（未命中缓存）时自增。
  ///
  /// 绘制器持有的是同一个 surface 实例，原地重排后只比较引用发现不了变化，
  /// 所以要用版本号判断段落布局是否变过。
  int revision = 0;

  /// 已排版的段落，供绘制使用。
  final List<LaidOutParagraph> paragraphs = <LaidOutParagraph>[];

  /// 内容总高度（含上下页边距）。
  double get contentHeight {
    if (paragraphs.isEmpty) {
      return (_style?.verticalMargin ?? 0) * 2;
    }
    return paragraphs.last.bottom + (_style?.verticalMargin ?? 0);
  }

  /// 正文行宽：与 [layout] 内部同一套计算，供阅读器测量行内备注高度。
  ///
  /// 大窗口下不让一行铺满整屏；阅读器画备注时要用同一个宽度量文字，
  /// 否则预留高度与实际 Text 高度对不上。
  double contentWidthFor(ReaderStyle style, Size viewport) {
    final double available = (viewport.width - style.horizontalMargin * 2)
        .clamp(1.0, double.infinity);
    return available > ReaderDefaults.maxLineWidthLatin
        ? ReaderDefaults.maxLineWidthLatin
        : available;
  }

  @override
  ReaderLayout layout(
    String text,
    ReaderStyle style,
    Size viewport, {
    String? headingText,
  }) {
    final int noteParagraph = style is ReaderNoteStyle
        ? style.inlineNoteParagraph
        : -1;
    final double noteHeight = style is ReaderNoteStyle
        ? style.inlineNoteHeight
        : 0;
    if (_layout != null &&
        _lastText == text &&
        _style == style &&
        _viewport == viewport &&
        _lastHeading == headingText &&
        _lastNoteParagraph == noteParagraph &&
        _lastNoteHeight == noteHeight) {
      return _layout!;
    }
    // 只有真正重排才自增，命中缓存时保持原值。
    revision++;
    _lastHeading = headingText;
    _style = style;
    _viewport = viewport;
    _lastText = text;
    _lastNoteParagraph = noteParagraph;
    _lastNoteHeight = noteHeight;

    // 行宽上限：大窗口下不让一行铺满整屏，中文约 36 字、西文约 65 字符。
    final double contentWidth = contentWidthFor(style, viewport);
    _leftMargin = (viewport.width - contentWidth) / 2;
    final List<String> rawParagraphs = text.split('\n');
    final List<ReaderLine> lines = <ReaderLine>[];
    _firstNonEmptySeen = false;
    for (final LaidOutParagraph paragraph in paragraphs) {
      paragraph.painter.dispose();
    }
    paragraphs.clear();

    // 首行缩进：按 em 换算成全角空格数，前缀只存在于排版文本。
    final int indentChars = style.firstLineIndent > 0
        ? style.firstLineIndent.round()
        : 0;

    double top = style.verticalMargin;
    int charOffset = 0;
    for (int p = 0; p < rawParagraphs.length; p++) {
      final String paragraph = rawParagraphs[p];
      final int paragraphStart = charOffset;
      charOffset += paragraph.length + 1; // +1 为换行符

      if (paragraph.trim().isEmpty) {
        top += style.fontSize * style.paragraphSpacingEm;
        continue;
      }

      // 章节标题行：段落内容与章名一致时按标题排版（更大更粗），
      // 只改字形不改字符数，所以偏移锚点不受影响。
      final bool isHeading =
          headingText != null &&
          _firstNonEmptySeen == false &&
          paragraph.trim() == headingText.trim();
      if (paragraph.trim().isNotEmpty) {
        _firstNonEmptySeen = true;
      }
      // 首行缩进只作用于中文段落（西文首行缩进为 0，见 3.3）。
      final bool indentThis =
          !isHeading &&
          indentChars > 0 &&
          !style.vertical &&
          _startsWithCjk(paragraph);
      final String indentText = indentThis ? '\u3000' * indentChars : '';
      final String painted = '$indentText$paragraph';
      final TextPainter painter = TextPainter(
        text: TextSpan(
          text: painted,
          style: TextStyle(
            fontFamily: style.fontFamily,
            fontFamilyFallback: style.fontFamilyFallback,
            fontSize: isHeading ? style.fontSize * 1.3 : style.fontSize,
            height: isHeading ? 1.4 : style.lineHeight,
            fontWeight: isHeading ? FontWeight.w600 : FontWeight.w400,
            color: style.color,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: style.textScaler,
        textAlign: style.textAlign,
        maxLines: null,
      )..layout(maxWidth: contentWidth);

      final int prefixLength = indentText.length;
      final List<LineMetrics> metrics = painter.computeLineMetrics();
      // 行首偏移：按每行中线做一次命中测试，开销与行数成正比。
      //
      // 不能用 getLineBoundary 逐行取：它在长段落上是
      // O(行数 × 文本长度)，实测 2 万字段落（1347 行）单次排版 2.6 秒，
      // 十万字单段要一分钟以上；getPositionForOffset 同一段落只要 12ms。
      final List<int> lineStarts = <int>[];
      for (int i = 0; i < metrics.length; i++) {
        lineStarts.add(
          painter
              .getPositionForOffset(Offset(0, metrics[i].baseline))
              .offset
              .clamp(0, painted.length),
        );
      }
      if (lineStarts.isNotEmpty) {
        lineStarts[0] = 0;
        for (int i = 1; i < lineStarts.length; i++) {
          // 极窄行宽下行首偶尔会被判到上一行末尾，夹住保证单调递增。
          if (lineStarts[i] < lineStarts[i - 1]) {
            lineStarts[i] = lineStarts[i - 1];
          }
        }
      }
      for (int i = 0; i < metrics.length; i++) {
        final int lineStart = lineStarts[i];
        final int lineEnd = i + 1 < lineStarts.length
            ? lineStarts[i + 1]
            : painted.length;
        final LineMetrics m = metrics[i];
        final int mappedStart = math
            .max(0, lineStart - prefixLength)
            .clamp(0, paragraph.length);
        final int mappedEnd = math
            .max(0, lineEnd - prefixLength)
            .clamp(0, paragraph.length);
        lines.add(
          ReaderLine(
            startOffset: paragraphStart + mappedStart,
            endOffset: paragraphStart + mappedEnd,
            top: top + m.baseline - m.ascent,
            baseline: top + m.baseline,
            height: m.height,
            left: _leftMargin,
            width: contentWidth,
          ),
        );
      }

      paragraphs.add(
        LaidOutParagraph(
          painter: painter,
          startOffset: paragraphStart,
          prefixLength: prefixLength,
          top: top,
          height: painter.height,
          text: paragraph,
        ),
      );

      top += painter.height + style.fontSize * style.paragraphSpacingEm;
      // 行内备注画在这段下方，额外下边距把下一段整体推下去，备注就不压字。
      if (p == noteParagraph && noteHeight > 0) {
        top += noteHeight;
      }
    }

    final ReaderLayout layout = ReaderLayout(
      lines: lines,
      contentWidth: contentWidth,
      contentHeight: top + style.verticalMargin,
    );
    _layout = layout;
    return layout;
  }

  @override
  ReaderHit? hitTest(ReaderLayout layout, Offset position) {
    if (paragraphs.isEmpty) {
      return null;
    }
    LaidOutParagraph? target;
    for (final LaidOutParagraph paragraph in paragraphs) {
      if (position.dy >= paragraph.top && position.dy <= paragraph.bottom) {
        target = paragraph;
        break;
      }
    }
    target ??= position.dy < paragraphs.first.top
        ? paragraphs.first
        : paragraphs.last;

    final Offset local = Offset(
      position.dx - (_leftMargin),
      position.dy - target.top,
    );
    final TextPosition textPosition = target.painter.getPositionForOffset(
      local,
    );
    final int charInParagraph = (textPosition.offset - target.prefixLength)
        .clamp(0, target.text.length);
    final int offset = target.startOffset + charInParagraph;

    int lineIndex = 0;
    for (int i = 0; i < layout.lines.length; i++) {
      if (offset >= layout.lines[i].startOffset &&
          offset <= layout.lines[i].endOffset) {
        lineIndex = i;
        break;
      }
    }
    return ReaderHit(offset: offset, lineIndex: lineIndex);
  }

  /// 偏移 → 纵向位置，用于恢复阅读位置。
  double offsetToY(int offset) {
    for (final LaidOutParagraph paragraph in paragraphs) {
      if (offset <= paragraph.startOffset + paragraph.text.length) {
        final int inParagraph = (offset - paragraph.startOffset).clamp(
          0,
          paragraph.text.length,
        );
        final TextPosition position = TextPosition(
          offset: inParagraph + paragraph.prefixLength,
        );
        final Offset caret = paragraph.painter.getOffsetForCaret(
          position,
          Rect.zero,
        );
        return paragraph.top + caret.dy;
      }
    }
    return contentHeight;
  }

  /// 纵向位置 → 偏移，用于滚动时保存阅读位置。
  int yToOffset(double y) {
    for (final LaidOutParagraph paragraph in paragraphs) {
      if (y <= paragraph.bottom) {
        // 命中点正好落在行首时，引擎会把这条边界判给上一行末尾，
        // 于是「偏移 → y → 偏移 → y」会往回跳整整一行。向下探半像素，
        // 把探测点钉在 y 所在的那一行里，往返就稳定了。
        final double localY =
            ((y - paragraph.top).clamp(0.0, paragraph.height)) + 0.5;
        final TextPosition position = paragraph.painter.getPositionForOffset(
          Offset(0, localY),
        );
        final int inParagraph = (position.offset - paragraph.prefixLength)
            .clamp(0, paragraph.text.length);
        return paragraph.startOffset + inParagraph;
      }
    }
    return paragraphs.isEmpty
        ? 0
        : paragraphs.last.startOffset + paragraphs.last.text.length;
  }

  /// 绘制全部段落。
  void paint(Canvas canvas) => paintWindow(canvas, 0, double.infinity);

  /// 只画与 [top, bottom] 相交的段落。
  ///
  /// 翻页模式下每页都只有一屏高，整章全画会白白铺一遍长文本；
  /// 这里按段落纵向区间过滤，绘制量与可见内容成正比。
  void paintWindow(Canvas canvas, double top, double bottom) {
    final double left = _leftMargin;
    for (final LaidOutParagraph paragraph in paragraphs) {
      if (paragraph.bottom < top || paragraph.top > bottom) {
        continue;
      }
      paragraph.painter.paint(canvas, Offset(left, paragraph.top));
    }
  }

  /// 字符区间的矩形列表（内容坐标系），用于选区底色与划线下划线。
  ///
  /// [top] / [bottom] 是当前绘制窗口（内容坐标）。传了就只处理与窗口相交的
  /// 段落：翻页模式下不必为屏幕外的段落反复算 `getBoxesForSelection`。
  /// 不传则遍历全部段落（命中测试等需要全量数据的调用方保持原行为）。
  List<Rect> boxesForRange(int start, int end, {double? top, double? bottom}) {
    if (start >= end) {
      return const <Rect>[];
    }
    final List<Rect> rects = <Rect>[];
    for (final LaidOutParagraph paragraph in paragraphs) {
      if (top != null && paragraph.bottom < top) {
        continue;
      }
      if (bottom != null && paragraph.top > bottom) {
        continue;
      }
      final int paragraphStart = paragraph.startOffset;
      final int paragraphEnd = paragraphStart + paragraph.text.length;
      if (end <= paragraphStart || start >= paragraphEnd) {
        continue;
      }
      final int localStart =
          (start > paragraphStart ? start - paragraphStart : 0) +
          paragraph.prefixLength;
      final int localEnd =
          (end < paragraphEnd ? end - paragraphStart : paragraph.text.length) +
          paragraph.prefixLength;
      if (localEnd <= localStart) {
        continue;
      }
      final List<TextBox> boxes = paragraph.painter.getBoxesForSelection(
        TextSelection(baseOffset: localStart, extentOffset: localEnd),
      );
      // TextPainter 的坐标从 0 开始，正文整体按页边距平移过，这里要补上。
      final double leftOffset = _leftMargin;
      for (final TextBox box in boxes) {
        rects.add(
          Rect.fromLTRB(
            box.left + leftOffset,
            paragraph.top + box.top,
            box.right + leftOffset,
            paragraph.top + box.bottom,
          ),
        );
      }
    }
    return rects;
  }

  /// 某个偏移处的光标左上角（内容坐标系），用于选区手柄与气泡定位。
  Offset caretTopLeft(int offset) {
    for (final LaidOutParagraph paragraph in paragraphs) {
      final int paragraphEnd = paragraph.startOffset + paragraph.text.length;
      if (offset <= paragraphEnd) {
        final int inParagraph = (offset - paragraph.startOffset).clamp(
          0,
          paragraph.text.length,
        );
        final Offset caret = paragraph.painter.getOffsetForCaret(
          TextPosition(offset: inParagraph + paragraph.prefixLength),
          Rect.zero,
        );
        return Offset(caret.dx + (_leftMargin), paragraph.top + caret.dy);
      }
    }
    return Offset(_leftMargin, contentHeight);
  }

  /// 光标处行高：优先用排版后的真实行高（已含系统字号缩放与标题行高），
  /// 取不到时才按字号 × 行距 × 缩放估算。
  double lineHeightAt(int offset) {
    final ReaderLayout? layout = _layout;
    if (layout != null && layout.lines.isNotEmpty) {
      ReaderLine nearest = layout.lines.first;
      for (final ReaderLine line in layout.lines) {
        if (offset >= line.startOffset && offset <= line.endOffset) {
          return line.height;
        }
        if (line.startOffset <= offset) {
          nearest = line;
        } else {
          break;
        }
      }
      return nearest.height;
    }
    final double size = _style?.fontSize ?? 16;
    final TextScaler scaler = _style?.textScaler ?? TextScaler.noScaling;
    final double scale = scaler.scale(14) / 14;
    return size * (_style?.lineHeight ?? 1.7) * scale;
  }

  /// 按词边界扩展：[offset] 落在的西文单词或单个中日韩字符。
  (int start, int end) wordBoundsAt(int offset, String text) {
    if (text.isEmpty) {
      return (0, 0);
    }
    int clamped = offset.clamp(0, text.length - 1);
    // 偏移是 UTF-16 码元下标：落在代理对中间时回退到高代理，
    // 否则 emoji、扩展 B 汉字会被拆成半个字符，选区整体错位。
    if (clamped > 0 &&
        _isLowSurrogate(text.codeUnitAt(clamped)) &&
        _isHighSurrogate(text.codeUnitAt(clamped - 1))) {
      clamped -= 1;
    }
    final int code = text.codeUnitAt(clamped);
    if (_isHighSurrogate(code) &&
        clamped + 1 < text.length &&
        _isLowSurrogate(text.codeUnitAt(clamped + 1))) {
      return (clamped, clamped + 2);
    }
    final bool isCjk =
        (code >= 0x4E00 && code <= 0x9FFF) ||
        (code >= 0x3400 && code <= 0x4DBF) ||
        (code >= 0x3040 && code <= 0x30FF) ||
        (code >= 0xAC00 && code <= 0xD7AF);
    if (isCjk) {
      return (clamped, clamped + 1);
    }
    if (!_isWordUnit(code)) {
      // 落在空白或标点上：选中该字符本身，避免空选区。
      // 必须先判落点再扩展：中日韩标点的码位也在 0xC0 以上，
      // 直接扩展会把左右相邻的汉字一起圈进来（长按逗号选中整句）。
      return (clamped, clamped + 1);
    }

    int start = clamped;
    int end = clamped;
    while (start > 0 && _isWordUnit(text.codeUnitAt(start - 1))) {
      start--;
    }
    while (end < text.length && _isWordUnit(text.codeUnitAt(end))) {
      end++;
    }
    return (start, end);
  }

  static bool _isHighSurrogate(int code) => code >= 0xD800 && code <= 0xDBFF;

  static bool _isLowSurrogate(int code) => code >= 0xDC00 && code <= 0xDFFF;

  /// 单个 UTF-16 码元能否并入西文单词。
  ///
  /// 只放行数字、拉丁字母、撇号、连字符、拉丁扩展与其他非标点文字；
  /// 汉字/假名/谚文单独成词（落点命中时已按单字返回），空白与标点一律断开。
  static bool _isWordUnit(int code) {
    if ((code >= 0x30 && code <= 0x39) ||
        (code >= 0x41 && code <= 0x5A) ||
        (code >= 0x61 && code <= 0x7A) ||
        code == 0x27 ||
        code == 0x2D) {
      return true;
    }
    if (code < 0xC0) {
      return false;
    }
    // 常用西文标点：弯引号 “ ” ‘ ’、破折号 —、省略号 … 等都在 2000–206F。
    // 这些码位比 0xC0 大，不能靠「非 ASCII 即字母」放行，否则会把标点并进单词。
    if (code >= 0x2000 && code <= 0x206F) {
      return false;
    }
    // 汉字、假名、谚文：单独成词，不并入相邻西文。
    if ((code >= 0x4E00 && code <= 0x9FFF) ||
        (code >= 0x3400 && code <= 0x4DBF) ||
        (code >= 0x3040 && code <= 0x30FF) ||
        (code >= 0xAC00 && code <= 0xD7AF)) {
      return false;
    }
    if (_isFullWidthSpaceOrPunctuation(code)) {
      return false;
    }
    return true;
  }

  /// 全角空格与中日韩 / 全角标点：词边界要在这里断开。
  ///
  /// 只排空白与标点，不动全角字母、假名、注音等真正的文字码位。
  static bool _isFullWidthSpaceOrPunctuation(int code) {
    if (code == 0x00A0 || code == 0x3000) {
      return true;
    }
    // CJK 符号与标点：、。〈〉《》「」【】〜…
    if (code >= 0x3001 && code <= 0x303F) {
      return true;
    }
    // 全角标点：！＂＃…（不含全角字母与数字）
    if ((code >= 0xFF01 && code <= 0xFF0F) ||
        (code >= 0xFF1A && code <= 0xFF20) ||
        (code >= 0xFF3B && code <= 0xFF40) ||
        (code >= 0xFF5B && code <= 0xFF65)) {
      return true;
    }
    return false;
  }

  /// 段落是否以中日韩字符开头（决定是否加首行缩进）。
  bool _startsWithCjk(String text) {
    if (text.isEmpty) {
      return false;
    }
    final int rune = text.runes.first;
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x3040 && rune <= 0x30FF);
  }

  void dispose() {
    for (final LaidOutParagraph paragraph in paragraphs) {
      paragraph.painter.dispose();
    }
    paragraphs.clear();
    _layout = null;
    _lastText = null;
    _lastNoteParagraph = -1;
    _lastNoteHeight = 0;
  }
}
