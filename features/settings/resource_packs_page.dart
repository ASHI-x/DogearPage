import 'dart:io';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/app_services.dart';
import 'package:dogearpage/core/resources/resource_pack.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/app_typography.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_section_header.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 可选资源包：字体、词典、翻译模型、OCR 模型的下载、导入与卸载。
///
/// 包体量大不随应用分发；下载后落在数据目录，删应用不删包。
class ResourcePacksPage extends StatefulWidget {
  const ResourcePacksPage({super.key});

  @override
  State<ResourcePacksPage> createState() => _ResourcePacksPageState();
}

class _ResourcePacksPageState extends State<ResourcePacksPage> {
  /// 页面生命周期内只从 InheritedWidget 取一次服务。
  ///
  /// 异步回调与 `finally` 里不再访问 context：下载中返回上一页后，
  /// 已经卸载的 element 取 `AppScope` 会在 debug 断言、release 空指针。
  AppServices? _services;
  Map<String, ResourcePackRecord> _records = <String, ResourcePackRecord>{};
  final Set<String> _busy = <String>{};
  double _progress = 0;
  int _speedBytes = 0;
  bool _started = false;

  /// 首屏读安装记录期间显示骨架，避免先闪一屏「未安装」再翻成「已安装」。
  bool _loading = true;

  /// 本地导入的包不在 [ResourcePackCatalog] 里，用固定描述把它们画进列表。
  static const ResourcePack _localFont = ResourcePack(
    id: 'font.local',
    kind: ResourcePackKind.font,
    name: '本地字体',
    description: '',
    url: '',
    sizeBytes: 0,
    license: '',
    fontFamily: 'DogearUserFont',
  );

  static const ResourcePack _localDictionary = ResourcePack(
    id: 'dictionary.local',
    kind: ResourcePackKind.dictionary,
    name: '本地词典包',
    description: '',
    url: '',
    sizeBytes: 0,
    license: '',
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services = AppScope.of(context);
    if (_started) {
      return;
    }
    _started = true;
    _reload();
  }

  Future<void> _reload() async {
    if (!mounted) {
      return;
    }
    final ResourcePackRepository? packs = _services?.packs;
    if (packs == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    try {
      final List<ResourcePackRecord> list = await packs.list();
      if (!mounted) {
        return;
      }
      setState(() {
        _records = <String, ResourcePackRecord>{
          for (final ResourcePackRecord record in list) record.packId: record,
        };
        _loading = false;
      });
    } catch (_) {
      // 读不到安装记录时不把整页卡死：按「未安装」继续渲染，用户仍能重装。
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// 装完后把字体包接进正文回退链：不设置的话，下载了也"看不出变化"。
  Future<void> _activateFont(ResourcePack pack) async {
    final AppServices? services = _services;
    final String? family = pack.fontFamily;
    if (services == null || family == null) {
      return;
    }
    final ResourcePackRecord? record = await services.packs?.find(pack.id);
    final String? path = record?.localPath;
    if (path == null) {
      return;
    }
    final String? registered = await registerFontPack(path, family);
    if (registered == null) {
      return;
    }
    AppFonts.setSerifFallback(<String>[registered]);
    _refreshFonts();
  }

  /// 字体回退链是静态可变值，本身不会发通知。
  ///
  /// 装 / 卸字体包后让当前页与所有监听设置的页面（含设置页的预览）重建一次，
  /// 否则返回后仍按旧回退链渲染。
  void _refreshFonts() {
    if (!mounted) {
      return;
    }
    setState(() {});
    _services?.settings.refresh();
  }

  Future<void> _install(ResourcePack pack) async {
    final PackInstaller? installer = _services?.packInstaller;
    if (installer == null) {
      return;
    }
    final DateTime startedAt = DateTime.now();
    setState(() {
      _busy.add(pack.id);
      _progress = 0;
      _speedBytes = 0;
    });
    try {
      await installer.install(
        pack,
        onProgress: (int received, int total) {
          if (!mounted) {
            return;
          }
          final int base = total > 0 ? total : pack.sizeBytes;
          final int elapsedMs = DateTime.now()
              .difference(startedAt)
              .inMilliseconds;
          setState(() {
            _progress = base > 0 ? (received / base).clamp(0.0, 1.0) : 0;
            _speedBytes = elapsedMs > 300
                ? (received * 1000 / elapsedMs).round()
                : 0;
          });
        },
      );
      if (pack.kind == ResourcePackKind.font) {
        await _activateFont(pack);
      }
      if (!mounted) {
        return;
      }
      showMessage(context, AppLocalizations.of(context).packsInstalled);
    } catch (_) {
      if (mounted) {
        showMessage(context, AppLocalizations.of(context).packsFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(pack.id));
      }
      await _reload();
    }
  }

  /// 从本地文件装词典包：用户自己下 ECDICT 的 sqlite，选进来即可。
  Future<void> _importDictionary() async {
    await _installLocal(_localDictionary, <String>['db', 'sqlite', 'sqlite3']);
  }

  /// 从本地文件装字体：ttf / otf。
  Future<void> _importFont() async {
    await _installLocal(_localFont, <String>['ttf', 'otf']);
  }

  Future<void> _installLocal(ResourcePack pack, List<String> extensions) async {
    final PackInstaller? installer = _services?.packInstaller;
    if (installer == null) {
      return;
    }
    final PlatformFile? picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    final String? path = picked?.path;
    if (path == null || !mounted) {
      return;
    }
    setState(() => _busy.add(pack.id));
    try {
      await installer.installFromFile(pack, File(path));
      if (pack.kind == ResourcePackKind.font) {
        await _activateFont(pack);
      }
      if (!mounted) {
        return;
      }
      showMessage(context, AppLocalizations.of(context).packsInstalled);
    } catch (_) {
      if (mounted) {
        showMessage(context, AppLocalizations.of(context).packsFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(pack.id));
      }
      await _reload();
    }
  }

  Future<void> _uninstall(ResourcePack pack) async {
    final PackInstaller? installer = _services?.packInstaller;
    if (installer == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    // 卸载会删掉下载好的包体（换设备得重新下载），误触代价高：先二次确认。
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.packsRemove),
        content: Text(l10n.packsHint),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 卸载会删掉包体且不可撤销：填充按钮 + danger 底。
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.packsRemove),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy.add(pack.id));
    try {
      await installer.uninstall(pack);
      if (pack.kind == ResourcePackKind.font) {
        AppFonts.setSerifFallback(const <String>[]);
      }
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.packsRemoved);
    } catch (_) {
      // 卸载失败必须让用户看到，不能只是取消忙碌态。
      if (mounted) {
        showMessage(context, l10n.packsFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(pack.id));
      }
      if (pack.kind == ResourcePackKind.font) {
        _refreshFonts();
      }
      await _reload();
    }
  }

  String _speedLabel() {
    if (_speedBytes <= 0) {
      return '';
    }
    final double kb = _speedBytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(0)} KB/s';
    }
    return '${(kb / 1024).toStringAsFixed(1)} MB/s';
  }

  /// 只在安装记录里、不在目录里的包：本地导入的字体/词典。
  static bool _isLocalOnly(ResourcePackRecord record) =>
      record.isInstalled && ResourcePackCatalog.byId(record.packId) == null;

  /// 把一条安装记录还原成可渲染的包描述。
  static ResourcePack _packForRecord(ResourcePackRecord record) {
    if (record.packId == _localFont.id) {
      return _localFont;
    }
    if (record.packId == _localDictionary.id) {
      return _localDictionary;
    }
    // 目录没有、又不是已知的本地包：至少让它可见、可删，名称退回 id。
    return ResourcePack(
      id: record.packId,
      kind: record.kind,
      name: record.packId,
      description: '',
      url: '',
      sizeBytes: 0,
      license: '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );
    // 目录 ∪ 已安装记录：本地导入的包不在目录里，只看目录会「看不见、卸不掉」。
    final List<ResourcePack> all = <ResourcePack>[
      ...ResourcePackCatalog.all,
      for (final ResourcePackRecord record in _records.values)
        if (_isLocalOnly(record)) _packForRecord(record),
    ];
    final List<ResourcePack> fonts = all
        .where((ResourcePack p) => p.kind == ResourcePackKind.font)
        .toList(growable: false);
    final List<ResourcePack> others = all
        .where((ResourcePack p) => p.kind != ResourcePackKind.font)
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.packsTitle)),
      body: SafeArea(
        top: false,
        child: _loading
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontal,
                  AppSpacing.x4,
                  horizontal,
                  0,
                ),
                child: const AppLoading.list(),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
                children: <Widget>[
                  const SizedBox(height: AppSpacing.x4),
                  AppSectionHeader(l10n.packsFontsSection),
                  for (final ResourcePack pack in fonts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                      child: _PackCard(
                        pack: pack,
                        record: _records[pack.id],
                        busy: _busy.contains(pack.id),
                        progress: _progress,
                        speed: _busy.contains(pack.id) ? _speedLabel() : '',
                        onInstall: () => _install(pack),
                        onUninstall: () => _uninstall(pack),
                      ),
                    ),
                  _localRow(
                    tokens: tokens,
                    label: l10n.packsImportFont,
                    onTap: _importFont,
                  ),
                  const SizedBox(height: AppSpacing.x6),
                  AppSectionHeader(l10n.packsDictSection),
                  for (final ResourcePack pack in others)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                      child: _PackCard(
                        pack: pack,
                        record: _records[pack.id],
                        busy: _busy.contains(pack.id),
                        progress: _progress,
                        speed: _busy.contains(pack.id) ? _speedLabel() : '',
                        onInstall: () => _install(pack),
                        onUninstall: () => _uninstall(pack),
                      ),
                    ),
                  _localRow(
                    tokens: tokens,
                    label: l10n.packsImportDict,
                    onTap: _importDictionary,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _localRow({
    required AppTokens tokens,
    required String label,
    required VoidCallback onTap,
  }) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: _busy.isEmpty ? onTap : null,
        icon: const Icon(LucideIcons.folderOpen, size: AppSizes.iconVisual),
        label: Text(label),
      ),
    );
  }
}

class _PackCard extends StatelessWidget {
  const _PackCard({
    required this.pack,
    required this.record,
    required this.busy,
    required this.progress,
    required this.speed,
    required this.onInstall,
    required this.onUninstall,
  });

  final ResourcePack pack;
  final ResourcePackRecord? record;
  final bool busy;
  final double progress;
  final String speed;
  final VoidCallback onInstall;
  final VoidCallback onUninstall;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool installed = record?.isInstalled ?? false;
    final String host = Uri.tryParse(pack.url)?.host ?? '';
    // 本地导入的包没有体积/许可元数据，别显示「0.0 MB · 」这种半截文案。
    final String meta = <String>[
      if (pack.sizeBytes > 0) pack.sizeLabel,
      if (pack.license.isNotEmpty) pack.license,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(AppSpacing.x4),
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderLarge,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(pack.name, style: tokens.typography.title),
          if (pack.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x1),
            Text(
              pack.description,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
          if (pack.kind == ResourcePackKind.font && installed) ...[
            const SizedBox(height: AppSpacing.x3),
            // 字体预览：用装好的字体族渲染，避免"装了看不出变化"。
            Container(
              padding: const EdgeInsets.all(AppSpacing.x3),
              decoration: BoxDecoration(
                color: tokens.colors.bgSunken,
                borderRadius: AppRadius.borderLarge,
              ),
              child: Text(
                '阅读 Reader 永 灯笼 132',
                style: tokens.typography.title.copyWith(
                  fontFamily: pack.fontFamily,
                  // 字体预览用 20：比正文大一级，能看出字形差异。
                  fontSize: 20,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.x2),
          Text(
            host.isEmpty ? l10n.packsLocalSource : '${l10n.packsSource}: $host',
            style: tokens.typography.caption2.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
          if (meta.isNotEmpty)
            Text(
              meta,
              style: tokens.typography.caption2.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          if (busy) ...<Widget>[
            const SizedBox(height: AppSpacing.x3),
            LinearProgressIndicator(
              value: progress == 0 ? null : progress,
              minHeight: AppStroke.progressBar,
              backgroundColor: tokens.colors.line,
              color: tokens.colors.accent,
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              speed.isEmpty
                  ? '${(progress * 100).toStringAsFixed(0)}%'
                  : '${(progress * 100).toStringAsFixed(0)}% · $speed',
              style: tokens.typography.caption2.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.x3),
          Row(
            children: <Widget>[
              Text(
                installed ? l10n.packsInstalledState : l10n.packsMissingState,
                style: tokens.typography.caption.copyWith(
                  color: installed
                      ? tokens.colors.accent
                      : tokens.colors.textTertiary,
                ),
              ),
              const Spacer(),
              if (installed)
                TextButton(
                  // 卸载不可撤销：危险色，和普通文字按钮区分开。
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.colors.danger,
                  ),
                  onPressed: busy ? null : onUninstall,
                  child: Text(l10n.packsRemove),
                )
              else
                FilledButton(
                  onPressed: busy ? null : onInstall,
                  child: Text(l10n.packsDownload),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
