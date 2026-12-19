import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 分组标题：caption，text-tertiary。
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x1,
        AppSpacing.section,
        AppSpacing.x1,
        AppSpacing.x2,
      ),
      child: Text(
        text,
        style: tokens.typography.caption.copyWith(
          color: tokens.colors.textTertiary,
        ),
      ),
    );
  }
}

/// 分组容器：bg-sunken 底 + 1px 描边 + 圆角 6，内部用分隔线。
///
/// 与 `cardTheme` 同一底色；对 bg ≥1.2:1，32 处列表不再只靠一条淡线区分。
class ListGroup extends StatelessWidget {
  const ListGroup({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: AppStroke.regular,
            thickness: AppStroke.regular,
            color: tokens.colors.line,
            indent: AppSpacing.dividerIndent,
          ),
        );
      }
      rows.add(children[i]);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderLarge,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      child: Column(children: rows),
    );
  }
}

/// 可点行：单行 56，含副标题 72。
class AppListTile extends StatelessWidget {
  const AppListTile({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool twoLine = subtitle != null;
    // 整行合成一个语义节点：读屏只念一次标题与副标题，点按落在同一行上。
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: twoLine
                ? AppSizes.listItemTwoLine
                : AppSizes.listItemSingle,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x4,
              vertical: AppSpacing.x2,
            ),
            child: Row(
              children: <Widget>[
                if (leading != null) ...<Widget>[
                  leading!,
                  const SizedBox(width: AppSpacing.x3),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(title, style: tokens.typography.body),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          subtitle!,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...<Widget>[
                  const SizedBox(width: AppSpacing.x3),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 开关行：行高 56，标题左、开关右，副标题 caption。
class SettingSwitchRow extends StatelessWidget {
  const SettingSwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.switchRow),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x4,
              vertical: AppSpacing.x2,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(title, style: tokens.typography.body),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          subtitle!,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 单选项行：自绘单选圈 + 文案，当前项以字重区分。
///
/// 不使用 Material 的填充底与系统单选控件，保持"描边区分层级"的视觉原则。
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // 整行合成一个可选中节点：读屏播报「已选中」与互斥分组，不重复念文案。
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: subtitle == null
                  ? AppSizes.listItemSingle
                  : AppSizes.listItemTwoLine,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.x4,
                vertical: AppSpacing.x2,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          label,
                          style: tokens.typography.body.copyWith(
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (subtitle != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.x1),
                          Text(
                            subtitle!,
                            style: tokens.typography.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  RadioDot(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 可折叠分组：标题行点击展开/收起，右侧 chevron 旋转。
///
/// 标题行高 44；收起时 [child] 完全不占高度。展开状态由本组件自己持有，
/// 页面重建不会把用户收起的组重新打开（`initiallyExpanded` 只作初值）。
class CollapsibleSection extends StatefulWidget {
  const CollapsibleSection({
    required this.title,
    required this.child,
    this.initiallyExpanded = true,
    super.key,
  });

  final String title;
  final Widget child;
  final bool initiallyExpanded;

  @override
  State<CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<CollapsibleSection> {
  /// 标题行高度。
  static const double _headerHeight = 44;

  /// 右侧 chevron 的视觉尺寸。
  static const double _chevronSize = 16;

  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.x2),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              expanded: _expanded,
              child: InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: SizedBox(
                  height: _headerHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x1,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            widget.title,
                            style: tokens.typography.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration: AppMotion.base,
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: _chevronSize,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_expanded) widget.child,
      ],
    );
  }
}

/// 自绘单选圈：1px 描边 + 选中实心点。
class RadioDot extends StatelessWidget {
  const RadioDot({required this.selected, super.key});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return SizedBox(
      width: 20,
      height: 20,
      child: Center(
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? tokens.colors.accent : tokens.colors.lineStrong,
              width: AppStroke.regular,
            ),
          ),
          child: selected
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.colors.accent,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
