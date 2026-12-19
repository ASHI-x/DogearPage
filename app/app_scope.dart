import 'package:dogearpage/app/app_services.dart';
import 'package:material_ui/material_ui.dart';

/// 向下传递服务容器。
///
/// 只承载"整个应用共用"的对象；页面内部状态仍由页面自己持有，
/// 不引入重型状态管理框架（《动工原则》12）。
class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final AppScope? scope = context
        .dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, '找不到 AppScope，检查是否包在 DogearApp 内。');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}
