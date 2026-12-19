import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/backup_service.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 执行中标记：两个入口（设置总览、备份页）共用同一份实现，忙碌期间
/// 再点不会叠第二个对话框，也不会并发删两次缓存。
bool _running = false;

/// 清除缓存：确认 → 清翻译缓存与封面 → 报结果。
///
/// 设置总览页与备份页共用这一处实现，避免同一次不可撤销操作出现两套
/// 规格（一份用危险色确认 + 忙碌锁，一份两个普通按钮）。
Future<void> confirmClearCache(BuildContext context) async {
  if (_running) {
    return;
  }
  final AppLocalizations l10n = AppLocalizations.of(context);
  final BackupService? backup = AppScope.of(context).backup;
  if (backup == null) {
    showMessage(context, l10n.settingsClearCacheUnavailable);
    return;
  }
  final AppTokens tokens = context.tokens;

  _running = true;
  try {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.settingsClearCache),
        content: Text(l10n.clearCacheSubtitle),
        actions: <Widget>[
          // 取消保持轻量文字按钮；确认是危险动作，用 danger 填充按钮。
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    try {
      final int bytes = await backup.clearCache();
      if (!context.mounted) {
        return;
      }
      showMessage(context, l10n.cacheCleared(_sizeLabel(bytes)));
    } catch (_) {
      // 失败要明确告知，不能让用户以为已经清掉了。
      if (!context.mounted) {
        return;
      }
      showMessage(context, l10n.backupFailed);
    }
  } finally {
    _running = false;
  }
}

/// 字节数转可读大小；只用于提示，不引入额外依赖。
String _sizeLabel(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(0)} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
