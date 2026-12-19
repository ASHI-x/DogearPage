import 'package:material_ui/material_ui.dart'
    show Color, Offset, Rect, Size, TextAlign, TextScaler;

/// 排版参数。数值全部来自 token 与设置，不在实现里另设默认。
class ReaderStyle {
  const ReaderStyle({
    required this.fontSize,
    required this.lineHeight,
    required this.paragraphSpacingEm,
    required this.horizontalMargin,
    required this.verticalMargin,
    required this.firstLineIndent,
    required this.color,
    this.fontFamily,
    this.fontFamilyFallback = const <String>[],
    this.textAlign = TextAlign.left,
    this.vertical = false,
    this.textScaler = TextScaler.noScaling,
  });

  final double fontSize;

  /// 倍数，作用于 fontSize。
  final double lineHeight;

  /// 段间距，单位 em。
  final double paragraphSpacingEm;

  final double horizontalMargin;
  final double verticalMargin;

  /// 首行缩进，单位 em；0 表示不缩进。
  final double firstLineIndent;

  /// 正文颜色。由主题 token 提供，实现里不得硬编码。
  final Color color;

  final String? fontFamily;

  /// 字体回退链：西文用 [fontFamily]，中文等缺字按这里逐字回退。
  final List<String> fontFamilyFallback;
  final TextAlign textAlign;

  /// 竖排（自上而下、列自右向左）。
  final bool vertical;

  /// 系统字号缩放。界面允许放大时正文也要跟着放大，否则辅助功能只放大按钮。
  final TextScaler textScaler;

  @override
  bool operator ==(Object other) {
    return other is ReaderStyle &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.paragraphSpacingEm == paragraphSpacingEm &&
        other.horizontalMargin == horizontalMargin &&
        other.verticalMargin == verticalMargin &&
        other.firstLineIndent == firstLineIndent &&
        other.color == color &&
        other.fontFamily == fontFamily &&
        other.fontFamilyFallback.join('|') == fontFamilyFallback.join('|') &&
        other.textAlign == textAlign &&
        other.vertical == vertical &&
        other.textScaler == textScaler;
  }

  @override
  int get hashCode => Object.hash(
    fontSize,
    lineHeight,
    paragraphSpacingEm,
    horizontalMargin,
    verticalMargin,
    firstLineIndent,
    color,
    fontFamily,
    fontFamilyFallback.join('|'),
    textAlign,
    vertical,
    textScaler,
  );
}

/// 排版后的一行（横排）或一列（竖排）。
class ReaderLine {
  const ReaderLine({
    required this.startOffset,
    required this.endOffset,
    required this.top,
    required this.baseline,
    required this.height,
    required this.left,
    required this.width,
  });

  /// 行首字符偏移（含）。
  final int startOffset;

  /// 行尾字符偏移（不含）。
  final int endOffset;

  final double top;
  final double baseline;
  final double height;
  final double left;
  final double width;
}

/// 一次排版的结果。
class ReaderLayout {
  const ReaderLayout({
    required this.lines,
    required this.contentWidth,
    required this.contentHeight,
  });

  final List<ReaderLine> lines;
  final double contentWidth;
  final double contentHeight;
}

/// 命中测试结果，选区、双击取词的基础。
class ReaderHit {
  const ReaderHit({
    required this.offset,
    required this.lineIndex,
    this.wordStart,
    this.wordEnd,
    this.rect,
  });

  /// 落点字符偏移。
  final int offset;

  final int lineIndex;

  /// 落点所属词的起止偏移。落点为空白或标点时为空。
  final int? wordStart;
  final int? wordEnd;

  /// 落点字符的矩形，用于放置气泡。
  final Rect? rect;
}

/// 正文渲染层的唯一接口。
///
/// Plan A：Flutter CustomPainter 自绘（横排为主）。
/// Plan B：内嵌离线 WebView（竖排可选实现）。
/// 换实现不动调用方，见《策划书》3.3。
abstract interface class ReaderSurface {
  /// 排版：章节文本 + 参数 + 可视区域 → 行 / 字位置。
  ReaderLayout layout(String text, ReaderStyle style, Size viewport);

  /// 命中测试：坐标 → 字符区间。
  ReaderHit? hitTest(ReaderLayout layout, Offset position);
}
