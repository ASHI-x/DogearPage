import 'package:dogearpage/design/tokens/app_colors.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:material_ui/material_ui.dart';

/// 由 token 生成 Material 主题。
///
/// 硬性约束来自《动工原则与 UI 规范》第二部分：无渐变、圆角不超过 8、
/// 无装饰性元素、单一强调色 + 中性灰阶、阴影只用于浮层。
class AppTheme {
  const AppTheme._();

  /// 主题缓存上限：亮/暗 × 高对比 × 移动/桌面，再加字号缩放留一点余量。
  static const int _cacheLimit = 6;

  /// 最近的几份主题。键含系统字号缩放，值相等才算命中。
  static final Map<_ThemeCacheKey, ThemeData> _cache =
      <_ThemeCacheKey, ThemeData>{};

  /// 构建整套 ThemeData。所有色值均来自 [AppTokens]。
  ///
  /// [AppTokens] / [AppColors] / [AppTypography] 已实现值相等，同样的参数会
  /// 命中同一份 ThemeData；否则 `ThemeData.==` 每次都判不等，`MaterialApp`
  /// 会把每次设置写入都当成换主题、重跑一遍 180ms 交叉淡入。
  static ThemeData build(AppTokens tokens, {double textScale = 1}) {
    final _ThemeCacheKey key = _ThemeCacheKey(tokens, textScale);
    final ThemeData? cached = _cache.remove(key);
    if (cached != null) {
      // 命中后重新插入队尾，淘汰时从最久未用的开始。
      _cache[key] = cached;
      return cached;
    }
    final ThemeData theme = _build(tokens);
    _cache[key] = theme;
    if (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
    return theme;
  }

  static ThemeData _build(AppTokens tokens) {
    final AppColors c = tokens.colors;
    final AppTypography t = tokens.typography;
    final ColorScheme scheme = _colorScheme(tokens);
    final TextTheme textTheme = t.toTextTheme();

    return ThemeData(
      useMaterial3: true,
      brightness: tokens.brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryColor: c.accent,
      canvasColor: c.bg,
      scaffoldBackgroundColor: c.bg,
      dividerColor: c.line,
      shadowColor: c.shadow,
      fontFamily: AppFonts.ui,
      // 只保留按下时的水波反馈，不做装饰：无阴影、无渐变、无高亮色块，
      // 状态仍主要靠描边与字重表达。水波取 accent 的 7%，深浅主题都能看见。
      splashFactory: InkRipple.splashFactory,
      splashColor: c.accent.withValues(alpha: 0.07),
      highlightColor: c.accent.withValues(alpha: 0.07),
      hoverColor: c.accentWeak,
      focusColor: c.accentWeak,
      visualDensity: tokens.isDesktop
          ? VisualDensity.compact
          : VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: <ThemeExtension<dynamic>>[tokens, c, t],
      iconTheme: IconThemeData(
        color: c.text,
        size: AppSizes.iconVisual,
        opticalSize: AppSizes.iconVisual,
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: c.bgElev,
        foregroundColor: c.text,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        // 标题缩进跟页面内容边距走：桌面 24，移动 16，标题与正文同一条左对齐线。
        titleSpacing: AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        // 页面标题统一 20（subtitle），不再用 16/17 的 title。
        titleTextStyle: t.subtitle,
        iconTheme: IconThemeData(color: c.text, size: AppSizes.iconVisual),
        actionsIconTheme: IconThemeData(
          color: c.text,
          size: AppSizes.iconVisual,
        ),
        shape: Border(
          bottom: BorderSide(color: c.line, width: AppStroke.regular),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.line,
        thickness: AppStroke.regular,
        space: AppStroke.regular,
      ),
      // 表单：输入框高 44、圆角 4；边框统一走 lineStrong（≥3:1），
      // 聚焦只加粗到 1.5px，不再另换颜色。
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.bgElev,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x3,
        ),
        hintStyle: t.body.copyWith(color: c.textTertiary),
        labelStyle: t.body.copyWith(color: c.textSecondary),
        floatingLabelStyle: t.caption.copyWith(color: c.textSecondary),
        border: OutlineInputBorder(
          borderRadius: AppRadius.borderMedium,
          borderSide: BorderSide(color: c.lineStrong, width: AppStroke.regular),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderMedium,
          borderSide: BorderSide(color: c.lineStrong, width: AppStroke.regular),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderMedium,
          borderSide: BorderSide(color: c.lineStrong, width: AppStroke.focused),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderMedium,
          borderSide: BorderSide(color: c.danger, width: AppStroke.regular),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.borderMedium,
          borderSide: BorderSide(color: c.danger, width: AppStroke.focused),
        ),
        constraints: const BoxConstraints(minHeight: 44),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.textSecondary,
        textColor: c.text,
        titleTextStyle: t.body,
        subtitleTextStyle: t.caption,
        minVerticalPadding: 0,
        horizontalTitleGap: AppSpacing.x3,
        minLeadingWidth: AppSizes.iconVisual,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.borderNone),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) {
            return c.textTertiary;
          }
          return states.contains(WidgetState.selected) ? c.bg : c.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) {
            return c.bgSunken;
          }
          return states.contains(WidgetState.selected) ? c.accent : c.bgSunken;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((
          Set<WidgetState> states,
        ) {
          return states.contains(WidgetState.selected)
              ? c.accent
              : c.lineStrong;
        }),
        trackOutlineWidth: const WidgetStatePropertyAll<double>(
          AppStroke.regular,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          return states.contains(WidgetState.selected)
              ? c.accent
              : c.lineStrong;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.line,
        thumbColor: c.accent,
        overlayColor: c.accentWeak,
        trackHeight: 2,
        showValueIndicator: ShowValueIndicator.never,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.line,
        linearMinHeight: AppStroke.progressBar,
        circularTrackColor: c.line,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.text,
        selectionColor: c.selection,
        selectionHandleColor: c.text,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.text,
          borderRadius: AppRadius.borderMedium,
        ),
        textStyle: t.caption.copyWith(color: c.bg),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x2,
          vertical: AppSpacing.x1,
        ),
        waitDuration: tokens.isDesktop
            ? const Duration(milliseconds: 400)
            : null,
        exitDuration: AppMotion.fast,
        preferBelow: false,
        verticalOffset: AppSpacing.x2,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.bgElev,
        contentTextStyle: t.body.copyWith(color: c.text),
        actionTextColor: c.text,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.all(AppSpacing.x4),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderMedium,
          side: BorderSide(color: c.line, width: AppStroke.regular),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.bgElev,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderPanel,
          side: BorderSide(color: c.line, width: AppStroke.regular),
        ),
        titleTextStyle: t.subtitle,
        contentTextStyle: t.body,
        insetPadding: const EdgeInsets.all(AppSpacing.x6),
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.bgElev,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        modalBarrierColor: c.shadow.withValues(alpha: 0.32),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.panel),
          ),
          side: BorderSide(color: c.line, width: AppStroke.regular),
        ),
      ),
      cardTheme: CardThemeData(
        // 卡片与 ListGroup 统一用 bgSunken：对 bg ≥1.2:1，深色同步。
        color: c.bgSunken,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.borderLarge,
          side: BorderSide(color: c.line, width: AppStroke.regular),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _primaryButtonStyle(tokens),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _secondaryButtonStyle(tokens),
      ),
      textButtonTheme: TextButtonThemeData(style: _tertiaryButtonStyle(tokens)),
      iconButtonTheme: IconButtonThemeData(style: _iconButtonStyle(tokens)),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll<Color>(c.lineStrong),
        thickness: const WidgetStatePropertyAll<double>(6),
        radius: const Radius.circular(AppRadius.medium),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: QuietPageTransitionsBuilder(),
          TargetPlatform.windows: QuietPageTransitionsBuilder(),
          TargetPlatform.linux: QuietPageTransitionsBuilder(),
          TargetPlatform.macOS: QuietPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ColorScheme _colorScheme(AppTokens tokens) {
    final AppColors c = tokens.colors;
    return ColorScheme(
      brightness: tokens.brightness,
      primary: c.accent,
      onPrimary: c.bg,
      // 容器色全部由 token 推导：M3 组件不显式给值时不会落下默认紫。
      primaryContainer: c.accentWeak,
      onPrimaryContainer: c.text,
      secondary: c.textSecondary,
      onSecondary: c.bg,
      error: c.danger,
      onError: c.bg,
      errorContainer: Color.alphaBlend(c.danger.withValues(alpha: 0.12), c.bg),
      onErrorContainer: c.danger,
      surface: c.bg,
      onSurface: c.text,
      surfaceDim: c.bgSunken,
      surfaceBright: c.bgElev,
      surfaceContainerLowest: c.bg,
      surfaceContainerLow: c.bg,
      surfaceContainer: c.bgSunken,
      surfaceContainerHigh: c.bgSunken,
      surfaceContainerHighest: c.bgSunken,
      onSurfaceVariant: c.textSecondary,
      outline: c.line,
      outlineVariant: c.line,
      shadow: c.shadow,
      scrim: c.shadow,
      inverseSurface: c.text,
      onInverseSurface: c.bg,
      inversePrimary: c.bg,
      surfaceTint: const Color(0x00000000),
    );
  }

  /// 按下 / 聚焦态的统一叠色：accent 7%，其余状态透明。
  ///
  /// 不用 `WidgetStatePropertyAll` 是为了让悬停与静止态保持"无底色"，
  /// 反馈只出现在真正按住或键盘聚焦时。
  static WidgetStateProperty<Color> _pressOverlay(AppTokens tokens) {
    final Color pressed = tokens.colors.accent.withValues(alpha: 0.07);
    return WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.focused)) {
        return pressed;
      }
      return const Color(0x00000000);
    });
  }

  /// primary：accent 填充，bg 文字，每屏最多一个。
  static ButtonStyle _primaryButtonStyle(AppTokens tokens) {
    final AppColors c = tokens.colors;
    final AppTypography t = tokens.typography;
    return ButtonStyle(
      // 忙碌/不可用时换成浅底 + 弱前景，否则禁用态与可用态同色，看不出点不动。
      backgroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        return states.contains(WidgetState.disabled) ? c.line : c.accent;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        return states.contains(WidgetState.disabled) ? c.textTertiary : c.bg;
      }),
      overlayColor: _pressOverlay(tokens),
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Color(0x00000000)),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        t.body.copyWith(fontWeight: FontWeight.w500),
      ),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.x4),
      ),
      minimumSize: const WidgetStatePropertyAll<Size>(
        Size(0, AppSizes.buttonLarge),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderMedium),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
  }

  /// secondary：1px line-strong 描边，text 文字。
  static ButtonStyle _secondaryButtonStyle(AppTokens tokens) {
    final AppColors c = tokens.colors;
    final AppTypography t = tokens.typography;
    return ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        return states.contains(WidgetState.hovered) ? c.accentWeak : c.bgElev;
      }),
      foregroundColor: WidgetStatePropertyAll<Color>(c.text),
      overlayColor: _pressOverlay(tokens),
      elevation: const WidgetStatePropertyAll<double>(0),
      textStyle: WidgetStatePropertyAll<TextStyle>(t.body),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.x4),
      ),
      minimumSize: const WidgetStatePropertyAll<Size>(
        Size(0, AppSizes.buttonMedium),
      ),
      side: WidgetStatePropertyAll<BorderSide>(
        BorderSide(color: c.lineStrong, width: AppStroke.regular),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderMedium),
      ),
    );
  }

  /// tertiary：无边框，默认 text-secondary 文字；禁用态降到 text-tertiary。
  ///
  /// 危险操作用页面内的 `TextButton.styleFrom(foregroundColor: danger)` 局部覆盖，
  /// 不在这里为按钮引入语义分类。
  static ButtonStyle _tertiaryButtonStyle(AppTokens tokens) {
    final AppColors c = tokens.colors;
    final AppTypography t = tokens.typography;
    return ButtonStyle(
      backgroundColor: const WidgetStatePropertyAll<Color>(Color(0x00000000)),
      foregroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        return states.contains(WidgetState.disabled)
            ? c.textTertiary
            : c.textSecondary;
      }),
      overlayColor: _pressOverlay(tokens),
      elevation: const WidgetStatePropertyAll<double>(0),
      textStyle: WidgetStatePropertyAll<TextStyle>(t.body),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.x3),
      ),
      minimumSize: const WidgetStatePropertyAll<Size>(
        Size(0, AppSizes.buttonSmall),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderMedium),
      ),
    );
  }

  static ButtonStyle _iconButtonStyle(AppTokens tokens) {
    final AppColors c = tokens.colors;
    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        if (states.contains(WidgetState.disabled)) {
          return c.textTertiary;
        }
        return states.contains(WidgetState.hovered) ? c.text : c.textSecondary;
      }),
      overlayColor: _pressOverlay(tokens),
      iconSize: const WidgetStatePropertyAll<double>(AppSizes.iconVisual),
      minimumSize: WidgetStatePropertyAll<Size>(
        Size.square(AppSizes.iconTapTarget(isDesktop: tokens.isDesktop)),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: AppRadius.borderMedium),
      ),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.all(tokens.isDesktop ? AppSpacing.x1 : AppSpacing.x3),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

/// 页面切换：240ms 淡入 + 8px 上移，只做状态表达，不做装饰性动效。
class QuietPageTransitionsBuilder extends PageTransitionsBuilder {
  const QuietPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.slow;

  @override
  Duration get reverseTransitionDuration => AppMotion.slow;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.emphasized,
      reverseCurve: AppMotion.emphasized.flipped,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// 主题缓存的键：token 值 + 系统字号缩放。
///
/// token 已实现值相等，(brightness, highContrast, isDesktop) 相同的两次
/// 构建会得到相等的 [AppTokens]，因此这里可以整体比对 token。
@immutable
class _ThemeCacheKey {
  const _ThemeCacheKey(this.tokens, this.textScale);

  final AppTokens tokens;
  final double textScale;

  @override
  bool operator ==(Object other) {
    return other is _ThemeCacheKey &&
        other.tokens == tokens &&
        other.textScale == textScale;
  }

  @override
  int get hashCode => Object.hash(tokens, textScale);
}
