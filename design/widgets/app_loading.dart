import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 加载态：列表用三行骨架，行内 / 浮层用 160×2 细条。
///
/// 不再用居中 16 转圈，也不留纯空白：前者每页位置不同，后者看不出在加载。
class AppLoading extends StatelessWidget {
  /// 三行骨架：每行 44 高、圆角 6、bgSunken 底。
  const AppLoading.list({super.key}) : _inline = false;

  /// 160×2 细条：用于详情页首屏、浮层里的短等待。
  const AppLoading.inline({super.key}) : _inline = true;

  final bool _inline;

  /// 骨架行高。
  static const double rowHeight = 44;

  /// 行内细条宽度。
  static const double inlineWidth = 160;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    if (_inline) {
      return SizedBox(
        width: inlineWidth,
        child: LinearProgressIndicator(
          minHeight: AppStroke.progressBar,
          backgroundColor: tokens.colors.bgSunken,
          color: tokens.colors.accent,
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < 3; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.x2),
          Container(
            height: rowHeight,
            decoration: BoxDecoration(
              color: tokens.colors.bgSunken,
              borderRadius: AppRadius.borderLarge,
            ),
          ),
        ],
      ],
    );
  }
}
