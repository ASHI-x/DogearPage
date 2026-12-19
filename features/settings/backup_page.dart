import 'dart:io';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/storage/backup_service.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/core/utils/file_saver.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/clear_cache_action.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// `restore()` 判定「备份来自更高 schema 版本」时的消息片段。
///
/// 版本判断本身在 core（`backup_service.dart` 由另一位同事改），界面只按
/// 片段把 core 的中文消息换成统一文案，不把实现细节直接抛给用户。
const List<String> _versionTooNewMarkers = <String>[
  '备份来自更新版本',
  '版本过新',
  'newer version',
];

/// 数据：导出备份、从备份恢复、清缓存。
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  Future<void> _export() async {
    final BackupService? service = AppScope.of(context).backup;
    if (service == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      // 先打到数据目录，再让用户挑选保存位置，避免 SAF 写字节失败丢数据。
      final BackupResult result = await service.export(
        Directory('${service.paths.dataDirectory.path}/backups'),
      );
      final File file = File(result.path);
      final String? saved = await FileSaver.save(
        fileName: result.path.split(RegExp(r'[\\/]')).last,
        bytes: await file.readAsBytes(),
        mime: 'application/zip',
        dialogTitle: l10n.backupExportTitle,
      );
      if (!mounted) {
        return;
      }
      showMessage(
        context,
        saved == null
            ? l10n.backupExportedLocal(result.sizeLabel)
            : l10n.backupExported,
      );
    } catch (error) {
      if (mounted) {
        showMessage(context, l10n.backupFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _import() async {
    final BackupService? service = AppScope.of(context).backup;
    if (service == null) {
      return;
    }
    // 恢复成功后要从备份库重读设置：这里先取好引用，异步之后不再碰 context。
    final SettingsRepository settings = AppScope.of(context).settings;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.backupImportTitle),
        content: Text(l10n.backupImportBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            // 覆盖正在使用的数据：确认按钮用危险色，并把动作写清楚，
            // 避免和普通「确定」混淆。
            style: TextButton.styleFrom(foregroundColor: tokens.colors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.backupRestoreAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final PlatformFile? picked = await FilePicker.pickFile(
      dialogTitle: l10n.backupImportTitle,
      type: FileType.any,
    );
    final String? path = picked?.path;
    if (path == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      await service.restore(File(path));
      // 恢复只落待替换库、正文与封面当场覆盖：设置必须立刻从备份库重读，
      // 否则设置页与阅读器还拿着恢复前的旧值。
      await settings.load();
      if (!mounted) {
        return;
      }
      await _confirmRestart(l10n);
    } on BackupException catch (error) {
      // 恢复失败要给具体原因：选错包、版本过新与磁盘写失败不是一回事。
      if (mounted) {
        showMessage(
          context,
          _isVersionTooNew(error.message)
              ? l10n.backupVersionTooNew
              : error.message,
        );
      }
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.backupFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// 恢复成功后的重启提示：不可自动消失，也不能点空白或返回键关掉。
  ///
  /// 待替换库要等重启才生效，继续使用会让正文与章节行错位、这期间写进旧库
  /// 的进度在下次启动被整体替换；所以它必须是阻塞式提示，不是 3 秒 SnackBar。
  Future<void> _confirmRestart(AppLocalizations l10n) async {
    final bool? restart = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l10n.backupRestored),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.backupRestartLater),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.backupRestartNow),
            ),
          ],
        ),
      ),
    );
    if (restart != true || !mounted) {
      return;
    }
    await _restartApp(l10n);
  }

  /// Android 用系统方式退出进程；桌面端没有等价入口，保留手动重启提示。
  Future<void> _restartApp(AppLocalizations l10n) async {
    if (Platform.isAndroid) {
      await SystemNavigator.pop();
      return;
    }
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.backupRestored);
  }

  /// core 判定版本过新时用统一文案，其余错误原样显示。
  bool _isVersionTooNew(String message) {
    for (final String marker in _versionTooNewMarkers) {
      if (message.contains(marker)) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.backupTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
          children: <Widget>[
            const SizedBox(height: AppSpacing.x4),
            ListGroup(
              children: <Widget>[
                AppListTile(
                  title: l10n.backupExportTitle,
                  leading: const Icon(
                    LucideIcons.download,
                    size: AppSizes.iconVisual,
                  ),
                  trailing: const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconVisual,
                  ),
                  onTap: _busy ? null : _export,
                ),
                AppListTile(
                  title: l10n.backupImportTitle,
                  leading: const Icon(
                    LucideIcons.upload,
                    size: AppSizes.iconVisual,
                  ),
                  trailing: const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconVisual,
                  ),
                  onTap: _busy ? null : _import,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x6),
            ListGroup(
              children: <Widget>[
                AppListTile(
                  title: l10n.settingsClearCache,
                  leading: const Icon(
                    LucideIcons.trash2,
                    size: AppSizes.iconVisual,
                  ),
                  trailing: const Icon(
                    LucideIcons.chevronRight,
                    size: AppSizes.iconVisual,
                  ),
                  onTap: _busy ? null : () => confirmClearCache(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
