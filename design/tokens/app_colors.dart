import 'package:material_ui/material_ui.dart';

/// 语义色。定义见《折阅-动工原则与UI规范》3.1。
///
/// 规则：组件内只允许引用这里的语义 token，禁止出现十六进制色值。
/// 色值只在本文件出现一次，是颜色系统的唯一真源。
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.bgElev,
    required this.bgSunken,
    required this.line,
    required this.lineStrong,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentWeak,
    required this.danger,
    required this.selection,
    required this.selectionText,
    required this.markerWeak,
    required this.markerDefault,
    required this.markerEmphasis,
    required this.markerGood,
    required this.markerVocab,
    required this.shadow,
  });

  /// 正文背景。
  final Color bg;

  /// 浮层背景，配合 1px 描边使用。
  final Color bgElev;

  /// 卡片与下沉区域背景：卡片、骨架、字体预览都用它。
  ///
  /// 对 [bg] 保持 ≥1.2:1（亮 1.22、暗 1.21），卡片不再只靠一条淡线；
  /// 深色下比正文底亮一档，仍与浮层 [bgElev] 区分。
  final Color bgSunken;

  /// 常规描边。
  final Color line;

  /// 强调描边，用于需要区分的边界。
  ///
  /// 表单、开关、未选中单选的边界都走它，取值要保证在 bg 上「看得见」：
  /// 亮色 #8F8F8B 约 3.2:1、暗色 #6A6A6A 约 3.5:1，仍保持 1px 描边。
  final Color lineStrong;

  /// 正文与主要文字。
  final Color text;

  /// 次级文字。
  final Color textSecondary;

  /// 三级文字、角标。
  ///
  /// 时间戳、角标、辅助说明全用它，必须满足正文级对比度：
  /// 亮色 #676769 对白约 5.6:1、对卡片底约 4.6:1；暗色 #9A9A9A 对
  /// #121212 约 6.7:1、对卡片底约 5.5:1。
  final Color textTertiary;

  /// 唯一强调色。当前与正文同色，强调靠字重与描边。
  final Color accent;

  /// 强调色的弱化底。
  final Color accentWeak;

  /// 危险操作。
  final Color danger;

  /// 选区底色。
  final Color selection;

  /// 选区内的文字颜色（高对比下与底色反相）。
  final Color selectionText;

  /// 「已翻译」高亮底纹。
  final Color markerWeak;

  /// 划线四色：默认。
  final Color markerDefault;

  /// 划线四色：重点。
  final Color markerEmphasis;

  /// 划线四色：好句。
  final Color markerGood;

  /// 划线四色：生词。
  final Color markerVocab;

  /// 阴影颜色。仅浮层使用。
  final Color shadow;

  /// 浅色主题（默认）。
  static const AppColors light = AppColors(
    bg: Color(0xFFFFFFFF),
    bgElev: Color(0xFFFFFFFF),
    bgSunken: Color(0xFFE9E9E7),
    line: Color(0xFFE5E5E3),
    lineStrong: Color(0xFF8F8F8B),
    text: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF59595B),
    textTertiary: Color(0xFF676769),
    accent: Color(0xFF1A1A1A),
    accentWeak: Color(0xFFF0F0EF),
    danger: Color(0xFFB3261E),
    selection: Color(0x1F1A1A1A),
    selectionText: Color(0xFF1A1A1A),
    markerWeak: Color(0x1F1A1A1A),
    markerDefault: Color(0xFF6B6B6B),
    markerEmphasis: Color(0xFF8B3A3A),
    markerGood: Color(0xFF2F6B4F),
    markerVocab: Color(0xFF3B5B84),
    shadow: Color(0xFF000000),
  );

  /// 深色主题。
  static const AppColors dark = AppColors(
    bg: Color(0xFF121212),
    bgElev: Color(0xFF121212),
    bgSunken: Color(0xFF242424),
    line: Color(0xFF2A2A2A),
    lineStrong: Color(0xFF6A6A6A),
    text: Color(0xFFE8E8E8),
    textSecondary: Color(0xFFA0A0A0),
    textTertiary: Color(0xFF9A9A9A),
    accent: Color(0xFFE8E8E8),
    accentWeak: Color(0xFF1E1E1E),
    danger: Color(0xFFE06C60),
    selection: Color(0x24E8E8E8),
    selectionText: Color(0xFFE8E8E8),
    markerWeak: Color(0x24E8E8E8),
    markerDefault: Color(0xFF9A9A9A),
    markerEmphasis: Color(0xFFD08A8A),
    markerGood: Color(0xFF7FBF9A),
    markerVocab: Color(0xFF8FB0D8),
    shadow: Color(0xFF000000),
  );

  /// 高对比 · 亮。取消半透明与阴影，只用描边和字重分层。
  ///
  /// [danger] 仍保留红色相，否则危险操作与普通文字同色；
  /// [textTertiary] 用 #666666 达到 4.5:1 以上，还能与正文分出层级。
  static const AppColors highContrastLight = AppColors(
    bg: Color(0xFFFFFFFF),
    bgElev: Color(0xFFFFFFFF),
    bgSunken: Color(0xFFFFFFFF),
    line: Color(0xFF000000),
    lineStrong: Color(0xFF000000),
    text: Color(0xFF000000),
    textSecondary: Color(0xFF000000),
    textTertiary: Color(0xFF666666),
    accent: Color(0xFF000000),
    accentWeak: Color(0xFFFFFFFF),
    danger: Color(0xFFB3261E),
    selection: Color(0xFF000000),
    selectionText: Color(0xFFFFFFFF),
    markerWeak: Color(0x00000000),
    // 划线仍保留色相：黑白会让四种划线无法区分（用户实测反馈）。
    markerDefault: Color(0xFF4A4A4A),
    markerEmphasis: Color(0xFFB3261E),
    markerGood: Color(0xFF1B5E20),
    markerVocab: Color(0xFF0D47A1),
    shadow: Color(0x00000000),
  );

  /// 高对比 · 暗。
  ///
  /// 黑底上保留红相用浅红（同 [markerEmphasis]），#B3261E 在黑底对比度不足；
  /// [textTertiary] 用 #B3B3B3，弱于正文但仍可读。
  static const AppColors highContrastDark = AppColors(
    bg: Color(0xFF000000),
    bgElev: Color(0xFF000000),
    bgSunken: Color(0xFF000000),
    line: Color(0xFFFFFFFF),
    lineStrong: Color(0xFFFFFFFF),
    text: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFFFFFFF),
    textTertiary: Color(0xFFB3B3B3),
    accent: Color(0xFFFFFFFF),
    accentWeak: Color(0xFF000000),
    danger: Color(0xFFFF8A80),
    selection: Color(0xFFFFFFFF),
    selectionText: Color(0xFF000000),
    markerWeak: Color(0x00000000),
    markerDefault: Color(0xFFC8C8C8),
    markerEmphasis: Color(0xFFFF8A80),
    markerGood: Color(0xFFA5D6A7),
    markerVocab: Color(0xFF90CAF9),
    shadow: Color(0x00000000),
  );

  /// 按主题模式与对比度取对应配色。
  static AppColors resolve({
    required Brightness brightness,
    required bool highContrast,
  }) {
    if (highContrast) {
      return brightness == Brightness.dark
          ? highContrastDark
          : highContrastLight;
    }
    return brightness == Brightness.dark ? dark : light;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AppColors &&
        other.bg == bg &&
        other.bgElev == bgElev &&
        other.bgSunken == bgSunken &&
        other.line == line &&
        other.lineStrong == lineStrong &&
        other.text == text &&
        other.textSecondary == textSecondary &&
        other.textTertiary == textTertiary &&
        other.accent == accent &&
        other.accentWeak == accentWeak &&
        other.danger == danger &&
        other.selection == selection &&
        other.selectionText == selectionText &&
        other.markerWeak == markerWeak &&
        other.markerDefault == markerDefault &&
        other.markerEmphasis == markerEmphasis &&
        other.markerGood == markerGood &&
        other.markerVocab == markerVocab &&
        other.shadow == shadow;
  }

  /// 按字段值算哈希：`ThemeData.==` 会比较 extensions，
  /// 没有值相等时每次重建都会被当成「换主题」并重启动画。
  @override
  int get hashCode => Object.hashAll(<Object>[
    bg,
    bgElev,
    bgSunken,
    line,
    lineStrong,
    text,
    textSecondary,
    textTertiary,
    accent,
    accentWeak,
    danger,
    selection,
    selectionText,
    markerWeak,
    markerDefault,
    markerEmphasis,
    markerGood,
    markerVocab,
    shadow,
  ]);

  @override
  AppColors copyWith({
    Color? bg,
    Color? bgElev,
    Color? bgSunken,
    Color? line,
    Color? lineStrong,
    Color? text,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? accentWeak,
    Color? danger,
    Color? selection,
    Color? selectionText,
    Color? markerWeak,
    Color? markerDefault,
    Color? markerEmphasis,
    Color? markerGood,
    Color? markerVocab,
    Color? shadow,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      bgElev: bgElev ?? this.bgElev,
      bgSunken: bgSunken ?? this.bgSunken,
      line: line ?? this.line,
      lineStrong: lineStrong ?? this.lineStrong,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      accentWeak: accentWeak ?? this.accentWeak,
      danger: danger ?? this.danger,
      selection: selection ?? this.selection,
      selectionText: selectionText ?? this.selectionText,
      markerWeak: markerWeak ?? this.markerWeak,
      markerDefault: markerDefault ?? this.markerDefault,
      markerEmphasis: markerEmphasis ?? this.markerEmphasis,
      markerGood: markerGood ?? this.markerGood,
      markerVocab: markerVocab ?? this.markerVocab,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) {
      return this;
    }
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? b;
    return AppColors(
      bg: mix(bg, other.bg),
      bgElev: mix(bgElev, other.bgElev),
      bgSunken: mix(bgSunken, other.bgSunken),
      line: mix(line, other.line),
      lineStrong: mix(lineStrong, other.lineStrong),
      text: mix(text, other.text),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
      accent: mix(accent, other.accent),
      accentWeak: mix(accentWeak, other.accentWeak),
      danger: mix(danger, other.danger),
      selection: mix(selection, other.selection),
      selectionText: mix(selectionText, other.selectionText),
      markerWeak: mix(markerWeak, other.markerWeak),
      markerDefault: mix(markerDefault, other.markerDefault),
      markerEmphasis: mix(markerEmphasis, other.markerEmphasis),
      markerGood: mix(markerGood, other.markerGood),
      markerVocab: mix(markerVocab, other.markerVocab),
      shadow: mix(shadow, other.shadow),
    );
  }
}
