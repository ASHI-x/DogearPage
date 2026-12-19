import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 空状态。
///
/// 默认是「48 图标 + 一行说明 + 一个主要操作」的主空态；[EmptyState.compact]
/// 是轻一档的「24 图标 + 一行 + 可选动作」，用于筛选后为空、章节里没有内容
/// 这类局部空态。不做插画。
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.description,
    required this.actionLabel,
    required this.onAction,
    super.key,
  }) : action = null;

  /// 轻量空态：24 图标 + 一行文案，[action] 可选。
  const EmptyState.compact({
    required this.icon,
    required String title,
    this.action,
    super.key,
  }) : description = title,
       actionLabel = null,
       onAction = null;

  final IconData icon;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 轻量空态的自定义动作（如「全部」入口）；[actionLabel] 非空时忽略。
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool compact = actionLabel == null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.x4 : AppSpacing.x6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: compact ? AppSizes.iconCanvas : AppSizes.iconCanvas * 2,
                color: tokens.colors.textTertiary,
              ),
              SizedBox(height: compact ? AppSpacing.x2 : AppSpacing.x4),
              Text(
                description,
                textAlign: TextAlign.center,
                style: tokens.typography.body.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              if (action != null) ...<Widget>[
                const SizedBox(height: AppSpacing.x1),
                action!,
              ] else if (actionLabel != null) ...<Widget>[
                const SizedBox(height: AppSpacing.x6),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
