import 'package:material_ui/material_ui.dart' show TextAlign;

/// 阅读正文默认值与取值范围。定义见《动工原则与 UI 规范》3.3。
///
/// 这里是唯一真源：设置页的默认值、滑杆范围、阅读器的排版参数都从这里取。
class ReaderDefaults {
  const ReaderDefaults._();

  /// 字号：默认 18，范围 14–32，步进 1。
  static const double fontSize = 18;
  static const double fontSizeMin = 14;
  static const double fontSizeMax = 32;
  static const double fontSizeStep = 1;

  /// 行高：默认 1.75，范围 1.2–2.2，步进 0.05。
  static const double lineHeight = 1.75;
  static const double lineHeightMin = 1.2;
  static const double lineHeightMax = 2.2;
  static const double lineHeightStep = 0.05;

  /// 段间距：默认 0.8em，范围 0–2em。
  static const double paragraphSpacingEm = 0.8;
  static const double paragraphSpacingEmMin = 0;
  static const double paragraphSpacingEmMax = 2;

  /// 首行缩进：中文 2em，西文 0，可关。
  static const double firstLineIndentZhEm = 2;
  static const double firstLineIndentLatinEm = 0;

  /// 页边距：左右 24（移动）、上下 32；范围 8–64。
  static const double marginHorizontalMobile = 24;
  static const double marginVertical = 32;
  static const double marginMin = 8;
  static const double marginMax = 64;

  /// 最大行宽：西文约 65 字符（≈680px），中文 36 字。
  static const double maxLineWidthLatin = 680;
  static const double maxCharsChinese = 36;

  /// 对齐：左对齐，不使用两端对齐。
  static const TextAlign textAlign = TextAlign.left;

  /// 划线视觉线宽 2px，距基线 2px。
  static const double highlightStroke = 2;
  static const double highlightBaselineGap = 2;

  /// 备注角标：字号 0.6 倍正文，垂直偏移 -0.35em，热区 24×24。
  static const double noteMarkerScale = 0.6;
  static const double noteMarkerOffsetEm = -0.35;
  static const double noteMarkerTapTarget = 24;

  /// 选区两端手柄 8px；手指抬起后延迟 200ms 弹出菜单。
  static const double selectionHandleSize = 8;
  static const Duration selectionMenuDelay = Duration(milliseconds: 200);

  /// 翻译气泡：让位最多推正文 30%，关闭后 180ms 回弹。
  static const double bubbleShiftMax = 0.3;
  static const Duration bubbleShiftRestore = Duration(milliseconds: 180);
}
