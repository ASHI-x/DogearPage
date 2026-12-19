import 'package:material_ui/material_ui.dart';

/// 字体族。Inter 随包分发（SIL OFL 1.1），中文由系统字体逐字回退；
/// 思源宋体体量大，后续按"可选字体包"下载，届时只改 [serif]。
class AppFonts {
  const AppFonts._();

  /// 界面字体族（随包分发的 Inter）。
  static const String ui = 'Inter';

  /// 阅读正文字体族：西文固定用内置 Inter。
  static const String serif = 'Inter';

  /// 中文等缺字的回退链；装了字体包后由启动流程填入包里的字体族。
  static List<String> serifFallback = const <String>[];

  /// 回退链变更计数：字体包安装 / 卸载后自增，订阅者据此重建。
  ///
  /// 正文绘制每次排版都直接读 [serifFallback]，回退链是静态可变量、本身
  /// 不会发通知；这里只给设置页与预览一个「需要重建」的信号，不扩大 API。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 设置回退链并通知订阅者。
  static void setSerifFallback(List<String> families) {
    serifFallback = List<String>.unmodifiable(families);
    revision.value++;
  }
}

/// 界面字号阶梯。定义见《动工原则与 UI 规范》3.2。
///
/// 双端基准不同：Android 正文 15，Windows 正文 14。行高统一 1.4。
@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({
    required this.caption2,
    required this.caption,
    required this.body,
    required this.title,
    required this.subtitle,
    required this.headline,
    required this.display,
    required this.isDesktop,
  });

  /// 角标、时间。Android 11 / Windows 11。
  final TextStyle caption2;

  /// 辅助说明。12 / 12。
  final TextStyle caption;

  /// 列表项、正文控件。15 / 14。
  final TextStyle body;

  /// 卡片标题。17 / 16。
  final TextStyle title;

  /// 页面标题。20 / 20。
  final TextStyle subtitle;

  /// 大标题。24 / 26。
  final TextStyle headline;

  /// 空状态数字。32 / 32。
  final TextStyle display;

  /// 是否为桌面字号基准。
  final bool isDesktop;

  /// 界面行高。
  static const double lineHeight = 1.4;

  /// 按平台基准与颜色生成整套字号。
  factory AppTypography.resolve({
    required bool isDesktop,
    required Color text,
    required Color textSecondary,
    required Color textTertiary,
    required Color danger,
  }) {
    TextStyle style(
      double size, {
      FontWeight weight = FontWeight.w400,
      Color? color,
    }) {
      return TextStyle(
        fontFamily: AppFonts.ui,
        fontSize: size,
        height: lineHeight,
        fontWeight: weight,
        color: color ?? text,
      );
    }

    return AppTypography(
      caption2: style(11, color: textTertiary),
      caption: style(12, color: textSecondary),
      body: style(isDesktop ? 14 : 15),
      title: style(isDesktop ? 16 : 17, weight: FontWeight.w500),
      subtitle: style(20, weight: FontWeight.w500),
      headline: style(isDesktop ? 26 : 24, weight: FontWeight.w600),
      display: style(32, weight: FontWeight.w600),
      isDesktop: isDesktop,
    );
  }

  /// 转成 Material 的 TextTheme，供框架组件（列表、按钮、对话框）取用。
  TextTheme toTextTheme() {
    return TextTheme(
      displayLarge: display,
      displayMedium: headline,
      displaySmall: subtitle,
      headlineLarge: headline,
      headlineMedium: subtitle,
      headlineSmall: title,
      titleLarge: title,
      titleMedium: body.copyWith(fontWeight: FontWeight.w500),
      titleSmall: body,
      bodyLarge: body,
      bodyMedium: body,
      bodySmall: caption,
      labelLarge: body.copyWith(fontWeight: FontWeight.w500),
      labelMedium: caption,
      labelSmall: caption2,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AppTypography &&
        other.caption2 == caption2 &&
        other.caption == caption &&
        other.body == body &&
        other.title == title &&
        other.subtitle == subtitle &&
        other.headline == headline &&
        other.display == display &&
        other.isDesktop == isDesktop;
  }

  /// 值相等：主题缓存与 `ThemeData.==` 都依赖它，否则每次重建都算换主题。
  @override
  int get hashCode => Object.hash(
    caption2,
    caption,
    body,
    title,
    subtitle,
    headline,
    display,
    isDesktop,
  );

  @override
  AppTypography copyWith({
    TextStyle? caption2,
    TextStyle? caption,
    TextStyle? body,
    TextStyle? title,
    TextStyle? subtitle,
    TextStyle? headline,
    TextStyle? display,
    bool? isDesktop,
  }) {
    return AppTypography(
      caption2: caption2 ?? this.caption2,
      caption: caption ?? this.caption,
      body: body ?? this.body,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      headline: headline ?? this.headline,
      display: display ?? this.display,
      isDesktop: isDesktop ?? this.isDesktop,
    );
  }

  @override
  AppTypography lerp(covariant AppTypography? other, double t) {
    if (other == null) {
      return this;
    }
    TextStyle mix(TextStyle a, TextStyle b) => TextStyle.lerp(a, b, t) ?? b;
    return AppTypography(
      caption2: mix(caption2, other.caption2),
      caption: mix(caption, other.caption),
      body: mix(body, other.body),
      title: mix(title, other.title),
      subtitle: mix(subtitle, other.subtitle),
      headline: mix(headline, other.headline),
      display: mix(display, other.display),
      isDesktop: t < 0.5 ? isDesktop : other.isDesktop,
    );
  }
}
