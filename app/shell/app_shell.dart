import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/shell/app_destination.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/features/library/library_page.dart';
import 'package:dogearpage/features/notebook/notebook_page.dart';
import 'package:dogearpage/features/review/review_page.dart';
import 'package:dogearpage/features/settings/settings_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 应用主框架。
///
/// - 窄屏：底部导航，图标在上、文字标签在下；
/// - 宽屏：左侧导航，可展开显示文字，展开状态记忆；
/// - 当前项以描边与字重区分，不使用填充色块。
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppDestination _current = AppDestination.library;

  /// 切 tab 的失效信号：保活页不会重建，页面在挂载时订阅自己的信号，
  /// 被选中时自增一次并触发 `_reload()`，解决「冷启动后划线，笔记 tab 仍是
  /// 空态」「设置里恢复书，书架不刷新」这类保活页看不到新数据的问题。
  final ValueNotifier<int> _librarySignal = ValueNotifier<int>(0);
  final ValueNotifier<int> _notebookSignal = ValueNotifier<int>(0);
  final ValueNotifier<int> _reviewSignal = ValueNotifier<int>(0);

  /// 四个目的页只构建一次：切 tab 时用 [IndexedStack] 保活，
  /// 滚动位置与筛选状态不会因为换页被 dispose 掉。
  ///
  /// 顺序与 [AppDestination.values] 一致，`index` 直接用枚举下标。
  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = <Widget>[
      LibraryPage(reloadSignal: _librarySignal),
      NotebookPage(reloadSignal: _notebookSignal),
      ReviewPage(reloadSignal: _reviewSignal),
      const SettingsPage(),
    ];
  }

  @override
  void dispose() {
    _librarySignal.dispose();
    _notebookSignal.dispose();
    _reviewSignal.dispose();
    super.dispose();
  }

  void _select(AppDestination destination) {
    if (_current == destination) {
      return;
    }
    // 先发信号再切页：目标页在下一帧 build 之前就拿到通知开始刷新。
    // 设置页不需要信号（设置仓库自己是 ChangeNotifier）。
    switch (destination) {
      case AppDestination.library:
        _librarySignal.value++;
      case AppDestination.notebook:
        _notebookSignal.value++;
      case AppDestination.review:
        _reviewSignal.value++;
      case AppDestination.settings:
        break;
    }
    setState(() => _current = destination);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final AppWindowClass windowClass = AppBreakpoints.of(
          constraints.maxWidth,
        );
        final bool useRail = windowClass != AppWindowClass.compact;
        final int activeIndex = _current.index;

        return Scaffold(
          body: Row(
            children: <Widget>[
              if (useRail)
                _NavRail(
                  current: _current,
                  onSelect: _select,
                  allowExpanded: windowClass == AppWindowClass.expanded,
                ),
              if (useRail) const _VerticalHairline(),
              Expanded(
                child: ShellNavigation(
                  current: _current,
                  onSelect: _select,
                  child: IndexedStack(
                    index: activeIndex,
                    sizing: StackFit.expand,
                    children: <Widget>[
                      for (int index = 0; index < _pages.length; index++)
                        // Offstage 让未选中的页不参与命中与语义树，
                        // 同时保留 Element/State，滚动位置与筛选才不会丢。
                        Offstage(
                          offstage: index != activeIndex,
                          child: _pages[index],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: useRail
              ? null
              : _NavBar(current: _current, onSelect: _select),
        );
      },
    );
  }
}

/// 1px 竖直分隔线。
class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppStroke.regular,
      child: ColoredBox(color: context.tokens.colors.line),
    );
  }
}

/// 左侧导航。
class _NavRail extends StatelessWidget {
  const _NavRail({
    required this.current,
    required this.onSelect,
    required this.allowExpanded,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;
  final bool allowExpanded;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SettingsRepositoryAccess access = SettingsRepositoryAccess(context);

    // 监听设置仓库，展开状态变化时立即重建侧栏，不依赖根节点刷新。
    return ListenableBuilder(
      listenable: AppScope.of(context).settings,
      builder: (BuildContext context, Widget? _) {
        final bool expanded = access.expanded;
        return SizedBox(
          width: expanded
              ? AppSizes.navRailExpanded
              : AppSizes.navRailCollapsed,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: MediaQuery.paddingOf(context).top + AppSpacing.x2,
              ),
              if (allowExpanded)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.x2,
                  ),
                  child: _RailToggle(
                    expanded: expanded,
                    onTap: () => access.toggleExpanded(),
                  ),
                ),
              const SizedBox(height: AppSpacing.x2),
              for (final AppDestination destination in AppDestination.values)
                _RailItem(
                  destination: destination,
                  selected: destination == current,
                  expanded: expanded,
                  onTap: () => onSelect(destination),
                ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.x2),
                child: Text(
                  expanded ? l10n.appName : '',
                  style: tokens.typography.caption2,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 导航展开 / 收起。
class _RailToggle extends StatelessWidget {
  const _RailToggle({required this.expanded, required this.onTap});

  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Tooltip(
      message: expanded ? l10n.navCollapse : l10n.navExpand,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(
          expanded ? LucideIcons.panelLeftClose : LucideIcons.panelLeftOpen,
        ),
      ),
    );
  }
}

/// 侧栏单项。
class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.destination,
    required this.selected,
    required this.expanded,
    required this.onTap,
  });

  final AppDestination destination;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String label = destination.label(l10n);
    final Color color = selected
        ? tokens.colors.text
        : tokens.colors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.x2,
        vertical: AppSpacing.x1,
      ),
      child: Tooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.borderMedium,
            child: Container(
              height: AppSizes.buttonLarge,
              padding: EdgeInsets.symmetric(
                horizontal: expanded ? AppSpacing.x3 : 0,
              ),
              decoration: BoxDecoration(
                borderRadius: AppRadius.borderMedium,
                border: Border.all(
                  color: selected
                      ? tokens.colors.lineStrong
                      : const Color(0x00000000),
                  width: AppStroke.regular,
                ),
              ),
              child: Row(
                mainAxisAlignment: expanded
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    destination.icon,
                    size: AppSizes.iconVisual,
                    color: color,
                  ),
                  if (expanded) ...<Widget>[
                    const SizedBox(width: AppSpacing.x3),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.body.copyWith(
                          color: color,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部导航：图标在上、文字标签在下，图标画布不超过 [AppSizes.navBarHeight]。
class _NavBar extends StatelessWidget {
  const _NavBar({required this.current, required this.onSelect});

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Container(
      decoration: BoxDecoration(
        color: tokens.colors.bgElev,
        border: Border(
          top: BorderSide(color: tokens.colors.line, width: AppStroke.regular),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: AppSizes.navBarHeight,
          child: Row(
            children: <Widget>[
              for (final AppDestination destination in AppDestination.values)
                Expanded(
                  child: _NavBarItem(
                    destination: destination,
                    label: destination.label(l10n),
                    selected: destination == current,
                    onTap: () => onSelect(destination),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.destination,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppDestination destination;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color color = selected
        ? tokens.colors.text
        : tokens.colors.textSecondary;

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Container(
                width: AppSizes.buttonSmall,
                height: AppSizes.buttonSmall,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(
                    color: selected
                        ? tokens.colors.lineStrong
                        : const Color(0x00000000),
                    width: AppStroke.regular,
                  ),
                ),
                child: Icon(
                  destination.icon,
                  size: AppSizes.iconVisual,
                  color: color,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              // 文字标签：窄屏靠它认入口；系统字号放大时让文字自身收缩，
              // 不把 56 高的导航栏顶出溢出警告。语义名已由外层 Semantics 给出，
              // 这里不重复朗读。
              Flexible(
                child: ExcludeSemantics(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.caption2.copyWith(color: color),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 导航展开状态的读取与记忆。
class SettingsRepositoryAccess {
  SettingsRepositoryAccess(this._context);

  final BuildContext _context;

  bool get expanded =>
      AppScope.of(_context).settings.get(SettingsKeys.navExpanded);

  void toggleExpanded() {
    final settings = AppScope.of(_context).settings;
    settings.set(SettingsKeys.navExpanded, !expanded);
  }
}

/// 让页面能够切换导航入口（例如"返回阅读"）。
class ShellNavigation extends InheritedWidget {
  const ShellNavigation({
    required this.current,
    required this.onSelect,
    required super.child,
    super.key,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;

  static ShellNavigation? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellNavigation>();

  @override
  bool updateShouldNotify(ShellNavigation oldWidget) =>
      oldWidget.current != current || oldWidget.onSelect != onSelect;
}
