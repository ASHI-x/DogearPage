import 'package:material_ui/material_ui.dart';

/// 轻提示：底部一条，3 秒消失，同时最多一条（见 5.2）。
void showMessage(BuildContext context, String message) {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
}

/// 带一个动作的轻提示：用于「删除后可撤销」这类需要留一条后路的操作。
///
/// 停留 5 秒而不是 3 秒，给用户看清并点到动作的时间；同时仍然最多一条。
void showMessageAction(
  BuildContext context,
  String message, {
  required String actionLabel,
  required VoidCallback onAction,
}) {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
}

/// 兼容旧名：未开放功能的提示。
void showNotAvailable(BuildContext context, String message) =>
    showMessage(context, message);
