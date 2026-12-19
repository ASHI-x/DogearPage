import 'package:dogearpage/design/tokens/app_colors.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:material_ui/material_ui.dart';

/// 设计 token 的集合，随主题注入。
///
/// 组件只允许通过 `context.tokens` 取值；数值本身只在上面的 token 文件里出现一次。
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.colors,
    required this.typography,
    required this.brightness,
    required this.highContrast,
    required this.isDesktop,
  });

  final AppColors colors;
  final AppTypography typography;
  final Brightness brightness;

  /// 高对比模式：取消阴影与半透明，只用描边。
  final bool highContrast;

  /// 桌面端：使用桌面字号基准、悬停态与更短的动效。
  final bool isDesktop;

  /// 按主题模式与平台生成 token。
  factory AppTokens.resolve({
    required Brightness brightness,
    required bool highContrast,
    required bool isDesktop,
  }) {
    final AppColors colors = AppColors.resolve(
      brightness: brightness,
      highContrast: highContrast,
    );
    return AppTokens(
      colors: colors,
      typography: AppTypography.resolve(
        isDesktop: isDesktop,
        text: colors.text,
        textSecondary: colors.textSecondary,
        textTertiary: colors.textTertiary,
        danger: colors.danger,
      ),
      brightness: brightness,
      highContrast: highContrast,
      isDesktop: isDesktop,
    );
  }

  /// 当前 tokens。未注入时抛出，避免界面悄悄使用默认色。
  static AppTokens of(BuildContext context) {
    final AppTokens? tokens = Theme.of(context).extension<AppTokens>();
    assert(tokens != null, '主题未注入 AppTokens，请检查 AppTheme。');
    return tokens!;
  }

  /// 浮层阴影：高对比下为空。
  List<BoxShadow> get shadow1 => AppShadows.level1(highContrast: highContrast);
  List<BoxShadow> get shadow2 => AppShadows.level2(highContrast: highContrast);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AppTokens &&
        other.colors == colors &&
        other.typography == typography &&
        other.brightness == brightness &&
        other.highContrast == highContrast &&
        other.isDesktop == isDesktop;
  }

  /// 值相等：`ThemeData.==` 用 `mapEquals(extensions)` 比较，token 实例每次
  /// 重建都是新对象；不实现值相等就会把每次设置写入都当成换主题。
  @override
  int get hashCode =>
      Object.hash(colors, typography, brightness, highContrast, isDesktop);

  @override
  AppTokens copyWith({
    AppColors? colors,
    AppTypography? typography,
    Brightness? brightness,
    bool? highContrast,
    bool? isDesktop,
  }) {
    return AppTokens(
      colors: colors ?? this.colors,
      typography: typography ?? this.typography,
      brightness: brightness ?? this.brightness,
      highContrast: highContrast ?? this.highContrast,
      isDesktop: isDesktop ?? this.isDesktop,
    );
  }

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other == null) {
      return this;
    }
    return AppTokens(
      colors: colors.lerp(other.colors, t),
      typography: typography.lerp(other.typography, t),
      brightness: t < 0.5 ? brightness : other.brightness,
      highContrast: t < 0.5 ? highContrast : other.highContrast,
      isDesktop: t < 0.5 ? isDesktop : other.isDesktop,
    );
  }
}

/// 便捷取用：`context.tokens.colors.text`。
extension AppTokensContext on BuildContext {
  AppTokens get tokens => AppTokens.of(this);
}
