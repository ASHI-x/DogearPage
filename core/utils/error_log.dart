import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 把未捕获的异常与启动失败日志写到文件里。
///
/// 手机上出了红屏/灰屏时没法带调试器，留一份日志才能事后定位；文件固定在
/// 应用支持目录，超过 64 KB 就整份重建（轮转），避免无限增长。
class ErrorLog {
  const ErrorLog._();

  /// 单文件上限：超过它在下一次写入前整份重建。
  static const int maxBytes = 64 * 1024;

  /// Flutter 未捕获异常的落盘文件。
  static const String flutterFileName = 'flutter-errors.log';

  /// 测试注入点：默认应用支持目录。
  ///
  /// 启动失败时数据目录可能还没解析出来（`AppPaths.resolve()` 本身就可能抛），
  /// 所以这里不复用 `AppPaths.logsDirectory`，只用平台支持目录。
  static Future<Directory> Function()? directoryProvider;

  static Future<void> write(FlutterErrorDetails details) async {
    final StringBuffer out = StringBuffer()
      ..writeln(DateTime.now().toIso8601String())
      ..writeln(details.exceptionAsString());
    final StackTrace? stack = details.stack;
    if (stack != null) {
      out.writeln(stack.toString());
    }
    out.writeln('---');
    await append(flutterFileName, out.toString());
  }

  /// 追加一段文本（调用方负责先脱敏）；64 KB 轮转与错误吞掉都在这里。
  static Future<void> append(String fileName, String text) async {
    try {
      final Directory dir =
          await (directoryProvider?.call() ?? getApplicationSupportDirectory());
      final File file = File(p.join(dir.path, fileName));
      if (file.existsSync() && file.lengthSync() > maxBytes) {
        file.deleteSync();
      }
      await file.writeAsString(text, mode: FileMode.append, flush: true);
    } catch (_) {
      // 日志写不进去不能反过来影响主流程。
    }
  }
}
