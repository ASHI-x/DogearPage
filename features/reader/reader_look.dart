import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// 阅读底色与墨色的单一真源：阅读器、预览与背景设置共用这一套换算。
///
/// 预设色是产品固定值，只在这里出现一次；墨色按背景对比度选，深浅底都保证可读。
class ReaderLook {
  const ReaderLook._();

  static const Color paper = Color(0xFFFAF7F0);
  static const Color sepia = Color(0xFFF5EBD8);
  static const Color gray = Color(0xFFE9E9E6);
  static const Color dark = Color(0xFF1F1F1F);
  static const Color black = Color(0xFF000000);

  /// 深底用浅字、浅底用深字；两种都试一遍，取对比度更高的那个。
  static const Color inkLight = Color(0xFFEDEDED);
  static const Color inkDark = Color(0xFF1B1B1B);

  /// WCAG 相对亮度与对比度。
  static double contrastRatio(Color a, Color b) {
    final double la = a.computeLuminance();
    final double lb = b.computeLuminance();
    final double hi = la > lb ? la : lb;
    final double lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 正文墨色：谁与背景的对比度高用谁。
  static Color inkFor(Color background) {
    final double dark = contrastRatio(inkDark, background);
    final double light = contrastRatio(inkLight, background);
    return light > dark ? inkLight : inkDark;
  }

  /// 次要文字：同墨色降透明度，避免另起一套色。
  static Color secondaryInkFor(Color background) =>
      inkFor(background).withValues(alpha: 0.66);

  /// 选区底色：跟墨色走，浅底深底都看得见。
  static Color selectionFor(Color background) =>
      inkFor(background).withValues(alpha: 0.16);

  /// 「查过」虚线与备注角标：比正文弱一档。
  static Color markFor(Color background) =>
      inkFor(background).withValues(alpha: 0.42);

  static Color noteFor(Color background) =>
      inkFor(background).withValues(alpha: 0.72);

  /// 背景图之上的遮罩：深底压重一点，浅底压轻一点，保证压字可读。
  static double imageScrimFor(Color background) =>
      background.computeLuminance() < 0.4 ? 0.72 : 0.45;

  /// 划线色：主题给的色相在阅读背景上对比不足 3:1 时，向墨色混合直到可辨。
  static Color markerOn(Color base, Color background) {
    if (contrastRatio(base, background) >= 3) {
      return base;
    }
    final Color ink = inkFor(background);
    for (double t = 0.2; t <= 0.8; t += 0.1) {
      final Color mixed = Color.lerp(base, ink, t)!;
      if (contrastRatio(mixed, background) >= 3) {
        return mixed;
      }
    }
    return ink;
  }

  /// 预设色 → 实际底色；主题背景取当前主题的底色。
  static Color backgroundFor(
    AppColors colors,
    ReaderBackgroundSetting setting,
    int customColor,
  ) {
    return switch (setting) {
      ReaderBackgroundSetting.theme => colors.bg,
      ReaderBackgroundSetting.paper => paper,
      ReaderBackgroundSetting.sepia => sepia,
      ReaderBackgroundSetting.gray => gray,
      ReaderBackgroundSetting.dark => dark,
      ReaderBackgroundSetting.black => black,
      ReaderBackgroundSetting.custom => Color(customColor),
    };
  }
}
