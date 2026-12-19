import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 错误态：24 图标 + 可读原因 + 重试。
///
/// 原因由调用方给（本地化后的失败说明），重试统一走 TextButton；加载失败
/// 不再停在空白页或永久转圈上。
class AppErrorState extends StatelessWidget {
  const AppErrorState({required this.reason, required this.onRetry, super.key});

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                LucideIcons.alertCircle,
                size: AppSizes.iconCanvas,
                color: tokens.colors.textTertiary,
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                reason,
                textAlign: TextAlign.center,
                style: tokens.typography.body.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
              TextButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
            ],
          ),
        ),
      ),
    );
  }
}
