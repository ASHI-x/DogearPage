import 'package:flutter/foundation.dart';

/// 失败分类。界面按 code 取文案，不拼接技术细节。
enum FailureCode {
  /// 数据库无法打开或迁移失败。
  storageInit,

  /// 写入失败（磁盘满、只读目录）。
  storageWrite,

  /// 文件无法读取。
  fileRead,

  /// 文件格式无法解析。
  fileFormat,

  /// 权限被拒绝。
  permissionDenied,

  /// 网络不可用或请求失败。
  network,

  /// 该语言 / 该能力尚未安装资源。
  resourceMissing,

  /// 能力存在但当前未开放。
  notImplemented,

  /// 未归类。
  unknown,
}

/// 领域失败。只携带"发生了什么"，不携带面向用户的句子。
///
/// 文案由界面层按 [code] 取本地化资源（见《文案规范》：发生了什么、为什么、可以怎么做）。
@immutable
class AppFailure implements Exception {
  const AppFailure({required this.code, this.detail, this.cause});

  final FailureCode code;

  /// 技术细节，仅用于日志，不进界面。
  final String? detail;

  /// 原始异常，仅用于日志。
  final Object? cause;

  /// 常见失败的便捷构造。
  const AppFailure.storageInit({String? detail, Object? cause})
    : this(code: FailureCode.storageInit, detail: detail, cause: cause);

  const AppFailure.notImplemented({String? detail})
    : this(code: FailureCode.notImplemented, detail: detail);

  @override
  String toString() => 'AppFailure($code${detail == null ? '' : ': $detail'})';
}
