import 'package:dogearpage/app/bootstrap.dart';
import 'package:dogearpage/core/utils/error_log.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 保留默认输出（调试期仍能在控制台看到），同时落一份文件供崩溃后排查。
  final FlutterExceptionHandler? previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    previous?.call(details);
    ErrorLog.write(details);
  };
  runApp(const BootstrapApp());
}
