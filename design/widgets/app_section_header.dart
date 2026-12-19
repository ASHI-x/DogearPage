import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 分组标题：caption 12 / text-tertiary，下方留 8。
///
/// 页面里不再手写「12 号灰字 + 任意上下间距」的组头；需要右侧动作时传
/// [trailing]（如计数、入口按钮），不做成两行。
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader(this.text, {this.trailing, super.key});

  final String text;

  /// 可选的右侧内容，与标题同一条基线。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: AppSpacing.x2),
            trailing!,
          ],
        ],
      ),
    );
  }
}
