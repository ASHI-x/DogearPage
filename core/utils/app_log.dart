import 'dart:async';

import 'package:dogearpage/core/utils/error_log.dart';
import 'package:flutter/foundation.dart';

/// 日志。三条硬规则：
/// 1. 写入前统一脱敏，路径中的用户名替换为 `<用户目录>`；
/// 2. 界面文案、构建产物与示例数据不出现个人信息；
/// 3. `error` 除了控制台还落一份文件，否则启动失败/崩溃后什么都没留下。
class AppLog {
  const AppLog._();

  static const String _prefix = 'DOGEAR';

  /// 落盘文件名；与 `flutter-errors.log` 同目录（应用支持目录）。
  static const String fileName = 'dogear-app.log';

  /// 串行写入队列：并发调用不会互相覆盖，[flushed] 能等到真正写完。
  static Future<void> _pending = Future<void>.value();

  /// 已排队的日志全部落盘（测试与退出前用）。
  static Future<void> get flushed => _pending;

  static void info(String message) => _write('I', message);

  static void warn(String message) => _write('W', message);

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    _write('E', error == null ? message : '$message | $error', persist: true);
    if (stackTrace != null && kDebugMode) {
      debugPrint('[$_prefix] $stackTrace');
    }
  }

  static void _write(String level, String message, {bool persist = false}) {
    final String line =
        '${DateTime.now().toUtc().toIso8601String()} [$_prefix][$level] '
        '${redact(message)}';
    debugPrint(line);
    // 只有 error 落盘：info/warn 量大、排查价值低。
    if (!persist) {
      return;
    }
    _pending = _pending.then((_) => ErrorLog.append(fileName, '$line\n'));
  }

  /// 脱敏：`C:\Users\<用户名>\`、`/home/<用户名>/`、`/Users/<用户名>/` 统一替换。
  static String redact(String input) {
    String output = input;
    output = output.replaceAllMapped(
      RegExp(r'([A-Za-z]:[\\/]+Users[\\/]+)([^\\/\s]+)'),
      (Match m) => '${m.group(1)}<用户目录>',
    );
    output = output.replaceAllMapped(
      RegExp(r'(/home/)([^/\s]+)'),
      (Match m) => '${m.group(1)}<用户目录>',
    );
    output = output.replaceAllMapped(
      RegExp(r'(/Users/)([^/\s]+)'),
      (Match m) => '${m.group(1)}<用户目录>',
    );
    return output;
  }
}
