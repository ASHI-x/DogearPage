import 'dart:io';

import 'package:dogearpage/app/app.dart';
import 'package:dogearpage/app/app_services.dart';
import 'package:dogearpage/app/localizations.dart';
import 'package:dogearpage/core/resources/resource_pack.dart';
import 'package:dogearpage/core/storage/app_paths.dart';
import 'package:dogearpage/core/utils/app_log.dart';
import 'package:dogearpage/design/theme/app_theme.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 启动流程：准备数据目录、迁移数据库、载入设置，然后进入应用。
///
/// 失败时不白屏：显示可读原因与一个重试操作（三段式错误提示）。
class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key, this.initialize});

  /// 测试注入点。
  final Future<AppServices> Function()? initialize;

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  late Future<AppServices> _future;
  Object? _lastError;
  bool _hasRollbackPoint = false;

  @override
  void initState() {
    super.initState();
    _future = _run();
  }

  Future<AppServices> _run() async {
    try {
      final AppServices services =
          await (widget.initialize ?? _defaultInitialize)();
      await _registerInstalledFonts(services);
      return services;
    } catch (error, stackTrace) {
      AppLog.error('启动失败', error, stackTrace);
      // 落盘是异步的：等它写完再抛，用户看到的失败页与磁盘上的日志一致，
      // 不至于「反馈说附日志」但文件里什么都没有。
      await AppLog.flushed;
      _lastError = error;
      _hasRollbackPoint = await _findRollbackPoint() != null;
      rethrow;
    }
  }

  static Future<AppServices> _defaultInitialize() => AppServices.initialize();

  /// 启动时把已安装的字体包注册进来，注册失败就用内置 Inter，不打断启动。
  static Future<void> _registerInstalledFonts(AppServices services) async {
    final ResourcePackRepository? packs = services.packs;
    if (packs == null) {
      return;
    }
    try {
      for (final ResourcePackRecord record in await packs.list()) {
        if (!record.isInstalled || record.kind != ResourcePackKind.font) {
          continue;
        }
        final ResourcePack? pack = ResourcePackCatalog.byId(record.packId);
        final String? family = pack?.fontFamily;
        final String? path = record.localPath;
        if (family == null || path == null) {
          continue;
        }
        final String? registered = await registerFontPack(path, family);
        if (registered != null) {
          // 只补中文缺字，不抢西文字形。
          AppFonts.serifFallback = <String>[registered];
        }
      }
    } catch (error) {
      AppLog.warn('字体包注册失败：$error');
    }
  }

  void _retry() {
    setState(() {
      _hasRollbackPoint = false;
      _future = _run();
    });
  }

  /// 找最近的回滚点：备份恢复留下的 `restore-backup-*`，或迁移前自动生成的
  /// `pre-migrate-*` 快照。按修改时间取最新，避免旧快照盖掉新快照。
  Future<File?> _findRollbackPoint() async {
    try {
      final AppPaths paths = await AppPaths.resolve();
      final Directory dir = paths.backupsDirectory;
      if (!await dir.exists()) {
        return null;
      }
      final List<File> points = <File>[];
      await for (final FileSystemEntity entity in dir.list()) {
        if (entity is File &&
            (entity.path.contains('restore-backup-') ||
                entity.path.contains('pre-migrate-'))) {
          points.add(entity);
        }
      }
      if (points.isEmpty) {
        return null;
      }
      final Map<File, DateTime> modified = <File, DateTime>{};
      for (final File file in points) {
        try {
          modified[file] = (await file.stat()).modified;
        } catch (_) {
          modified[file] = DateTime.fromMillisecondsSinceEpoch(0);
        }
      }
      points.sort((File a, File b) => modified[b]!.compareTo(modified[a]!));
      return points.first;
    } catch (error) {
      AppLog.warn('查找回滚点失败：$error');
      return null;
    }
  }

  /// 启动失败时用最近的回滚点换回数据库：恢复备份把库换坏后，
  /// 用户还有一步自救，不必重装应用。迁移前快照也走同一个入口。
  Future<void> _restoreFromRollback() async {
    try {
      final File? point = await _findRollbackPoint();
      if (point == null) {
        return;
      }
      final AppPaths paths = await AppPaths.resolve();
      final File database = paths.databaseFile;
      for (final String suffix in <String>['-wal', '-shm']) {
        final File sidecar = File('${database.path}$suffix');
        if (await sidecar.exists()) {
          await sidecar.delete();
        }
      }
      await point.copy(database.path);
      _retry();
    } catch (error) {
      AppLog.warn('回滚点恢复失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<AppServices> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _LoadingShell();
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return _FailureShell(
            error: _lastError ?? snapshot.error,
            hasRollbackPoint: _hasRollbackPoint,
            onRetry: _retry,
            onRestore: _restoreFromRollback,
          );
        }
        return DogearApp(services: snapshot.data!);
      },
    );
  }
}

/// 启动中的空白壳：只有底色，不放 logo 与动画。
class _LoadingShell extends StatelessWidget {
  const _LoadingShell();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.resolve(
      brightness: Brightness.light,
      highContrast: false,
      isDesktop: false,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(tokens),
      home: Scaffold(
        backgroundColor: tokens.colors.bg,
        body: const SizedBox.expand(),
      ),
    );
  }
}

/// 启动失败页。
class _FailureShell extends StatelessWidget {
  const _FailureShell({
    required this.error,
    required this.hasRollbackPoint,
    required this.onRetry,
    required this.onRestore,
  });

  final Object? error;
  final bool hasRollbackPoint;
  final VoidCallback onRetry;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.resolve(
      brightness: Brightness.light,
      highContrast: false,
      isDesktop: false,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(tokens),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: Builder(
        builder: (BuildContext context) {
          final AppLocalizations l10n = AppLocalizations.of(context);
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.dialogMaxWidth,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.x6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          l10n.errorUnknownTitle,
                          style: tokens.typography.subtitle,
                        ),
                        const SizedBox(height: AppSpacing.x3),
                        Text(
                          // 版本不兼容时要说清楚，不能只喊「数据库打不开」。
                          error.toString().contains('数据库版本')
                              ? l10n.backupVersionTooNew
                              : l10n.errorStorageInit,
                          style: tokens.typography.body.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        if (hasRollbackPoint) ...<Widget>[
                          const SizedBox(height: AppSpacing.x2),
                          Text(
                            l10n.backupImportSubtitle,
                            style: tokens.typography.caption.copyWith(
                              color: tokens.colors.textTertiary,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.x6),
                        Row(
                          children: <Widget>[
                            FilledButton(
                              onPressed: onRetry,
                              child: Text(l10n.commonRetry),
                            ),
                            const SizedBox(width: AppSpacing.x3),
                            TextButton(
                              onPressed: onRestore,
                              child: Text(l10n.backupRestoreAction),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
