import 'package:dogearpage/core/result.dart';

/// 同步方向。
enum SyncDirection { push, pull, twoWay }

/// 可同步的数据域。书籍原文体积大，单独开关。
enum SyncDomain {
  annotations,
  notebooks,
  bookmarks,
  settings,
  reviewLog,
  statistics,
  books,
}

/// 一次同步的结果。
class SyncOutcome {
  const SyncOutcome({
    required this.direction,
    required this.applied,
    required this.conflicts,
    this.message,
  });

  final SyncDirection direction;

  /// 成功应用的记录数，按数据域统计。
  final Map<SyncDomain, int> applied;

  /// 两端都改过、需要人工确认的记录数。
  final int conflicts;

  final String? message;
}

/// 已配对设备。
class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.pairedAt,
    this.lastSeenAt,
  });

  final String id;
  final String name;
  final String platform;
  final DateTime pairedAt;
  final DateTime? lastSeenAt;
}

/// 同步接口。首版为局域网配对直连，本地备份包兜底，WebDAV 可选。
///
/// 规则：不做后台常驻自动同步；复习数据只同步日志，本地重算。
abstract interface class SyncProvider {
  String get name;

  List<PairedDevice> get pairedDevices;

  /// 生成一次性配对码（6 位数字 + 二维码内容）。
  Future<Result<String>> createPairingCode();

  /// 与已配对设备同步。
  Future<Result<SyncOutcome>> sync({
    required String deviceId,
    required SyncDirection direction,
    required Set<SyncDomain> domains,
  });

  /// 导出本地备份包。
  Future<Result<String>> exportBackup({
    required String targetPath,
    required bool includeBooks,
  });

  /// 从备份包恢复。
  Future<Result<SyncOutcome>> importBackup(String backupPath);
}
