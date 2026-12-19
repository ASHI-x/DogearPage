import 'package:dogearpage/app/app_scope.dart';
import 'package:material_ui/material_ui.dart';

/// 订阅设置变化后重建子树。
///
/// 设置写入只更新内存并通知监听者，不会重建已挂载的页面；设置页里的数值、
/// 开关与单选圈都直接读仓库，必须跟着这里重建，否则显示的是写入前的旧值。
class SettingsListener extends StatelessWidget {
  const SettingsListener({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppScope.of(context).settings,
      builder: (BuildContext context, Widget? _) => builder(context),
    );
  }
}
