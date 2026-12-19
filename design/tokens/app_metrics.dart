import 'package:material_ui/material_ui.dart';

/// 间距。基准 4，见《动工原则与 UI 规范》3.9。
class AppSpacing {
  const AppSpacing._();

  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x12 = 48;

  /// 组件内边距。
  static const double componentTight = 8;
  static const double component = 12;
  static const double componentLoose = 16;

  /// 区块间距。
  static const double section = 24;
  static const double sectionLarge = 32;

  /// 页面左右边距：移动 16，桌面 24。
  static double pageHorizontal({required bool isDesktop}) =>
      isDesktop ? 24 : 16;

  /// 列表中分隔线自内容起点起的缩进。
  static const double dividerIndent = 16;
}

/// 圆角。上限 8，见 3.4。任何组件不得超出。
class AppRadius {
  const AppRadius._();

  /// 上限。超过即为规范违反。
  static const double max = 8;

  static const double none = 0;
  static const double small = 2;
  static const double medium = 4;
  static const double large = 6;
  static const double panel = 8;

  static const BorderRadius borderSmall = BorderRadius.all(
    Radius.circular(small),
  );
  static const BorderRadius borderMedium = BorderRadius.all(
    Radius.circular(medium),
  );
  static const BorderRadius borderLarge = BorderRadius.all(
    Radius.circular(large),
  );
  static const BorderRadius borderPanel = BorderRadius.all(
    Radius.circular(panel),
  );
  static const BorderRadius borderNone = BorderRadius.zero;
}

/// 描边厚度。统一 1px；输入框聚焦 1.5px。
class AppStroke {
  const AppStroke._();

  static const double regular = 1;
  static const double focused = 1.5;

  /// 底部进度条高度。
  static const double progressBar = 2;
}

/// 动效时长与曲线，见 3.7。系统开启「减弱动效」时全部改为无过渡。
class AppMotion {
  const AppMotion._();

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 240);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeInOutCubic;

  /// 桌面端动效缩短约 30%。
  static Duration forPlatform(Duration duration, {required bool isDesktop}) {
    if (!isDesktop) {
      return duration;
    }
    return Duration(milliseconds: (duration.inMilliseconds * 0.7).round());
  }

  /// 遵守系统「减弱动效」设置。
  static Duration respectingSystem(BuildContext context, Duration duration) {
    final MediaQueryData media =
        MediaQuery.maybeOf(context) ?? const MediaQueryData();
    return media.disableAnimations ? Duration.zero : duration;
  }
}

/// 阴影。仅用于浮层，见 3.6。
class AppShadows {
  const AppShadows._();

  static const List<BoxShadow> shadow1 = <BoxShadow>[
    BoxShadow(color: Color(0x0F000000), offset: Offset(0, 1), blurRadius: 2),
  ];

  static const List<BoxShadow> shadow2 = <BoxShadow>[
    BoxShadow(color: Color(0x1A000000), offset: Offset(0, 4), blurRadius: 16),
  ];

  /// 高对比与「减弱动效」以外的情况下取对应层级阴影。
  static List<BoxShadow> level1({required bool highContrast}) =>
      highContrast ? const <BoxShadow>[] : shadow1;

  static List<BoxShadow> level2({required bool highContrast}) =>
      highContrast ? const <BoxShadow>[] : shadow2;
}

/// 尺寸与热区。
class AppSizes {
  const AppSizes._();

  /// 图标画布与视觉尺寸。
  static const double iconCanvas = 24;
  static const double iconVisual = 20;
  static const double iconStroke = 1.5;

  /// 按钮高度：48 / 40 / 32。
  static const double buttonLarge = 48;
  static const double buttonMedium = 40;
  static const double buttonSmall = 32;

  /// 图标按钮热区：移动 44，桌面 32。
  static double iconTapTarget({required bool isDesktop}) => isDesktop ? 32 : 44;

  /// 相邻可点元素最小间距。
  static const double minTapGap = 8;

  /// 列表项高度：单行 56，含副标题 72，含封面 96。
  static const double listItemSingle = 56;
  static const double listItemTwoLine = 72;
  static const double listItemCover = 96;

  /// 开关行高度。
  static const double switchRow = 56;

  /// 导航栏宽度。
  static const double navRailCollapsed = 56;
  static const double navRailExpanded = 200;
  static const double navBarHeight = 56;

  /// 阅读页顶栏 / 底栏高度。
  static const double readerBar = 56;

  /// 对话框最大宽度。
  static const double dialogMaxWidth = 420;

  /// 翻译气泡最大宽度。
  static const double bubbleMaxWidth = 360;
}

/// 断点，见 4.1。
class AppBreakpoints {
  const AppBreakpoints._();

  static const double compactMax = 600;
  static const double mediumMax = 1000;

  static AppWindowClass of(double width) {
    if (width < compactMax) {
      return AppWindowClass.compact;
    }
    if (width <= mediumMax) {
      return AppWindowClass.medium;
    }
    return AppWindowClass.expanded;
  }
}

/// 窗口宽度档位。
enum AppWindowClass {
  /// 单栏，底部导航。
  compact,

  /// 双栏，无底部导航。
  medium,

  /// 侧栏 + 内容区。
  expanded,
}
