import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 全站统一的筛选胶囊（分类、区间、可选筛选）。
///
/// 视觉：高 32、圆角 4、左右内边距 12、caption 12、1px 描边、不做填充。
/// 选中只靠 `accent` 描边 + w600 字重表达，不填充、不加阴影，因此高对比
/// 主题（黑白描边）下仍然能看出当前项。
/// 热区：外包 44 高的最小触控区，移动端不用再加 `MaterialTapTargetSize`。
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.tooltip,
    super.key,
  });

  /// 胶囊文字。请传已本地化的短标签（「全部」「7 天」「管理」…）。
  final String label;

  /// 是否为当前选中项。
  final bool selected;

  /// 点击回调。选中态切换由调用方负责，本组件只负责展示与语义。
  final VoidCallback onTap;

  /// 长按回调（如分类 chip 的重命名 / 删除菜单）。
  final VoidCallback? onLongPress;

  /// 可选的悬停提示；为 null 时不包 [Tooltip]。
  final String? tooltip;

  /// 视觉高度。
  static const double visualHeight = AppSizes.buttonSmall;

  /// 最小触控热区高度。
  static const double minTapTarget = 44;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color borderColor = selected
        ? tokens.colors.accent
        : tokens.colors.line;
    final Color textColor = selected
        ? tokens.colors.text
        : tokens.colors.textSecondary;

    final Widget chip = Semantics(
      selected: selected,
      button: true,
      container: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: AppRadius.borderMedium,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minTapTarget),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              height: visualHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3),
              decoration: BoxDecoration(
                borderRadius: AppRadius.borderMedium,
                border: Border.all(
                  color: borderColor,
                  width: AppStroke.regular,
                ),
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.caption.copyWith(
                    color: textColor,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final String? message = tooltip;
    if (message == null) {
      return chip;
    }
    return Tooltip(message: message, child: chip);
  }
}
