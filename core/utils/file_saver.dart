import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

/// 保存文件到用户选的位置。
///
/// Android 走原生通道（`ACTION_CREATE_DOCUMENT` + `ContentResolver`）：
/// `file_picker` 在部分系统上拿到的 Uri 没有写权限，写字节会静默失败，
/// 只留下一个 0 字节文件。桌面端继续用 `file_picker` 的保存对话框。
class FileSaver {
  const FileSaver._();

  static const MethodChannel _channel = MethodChannel('dogearpage/files');

  /// 返回保存后的位置（Android 是 Uri，桌面是路径）；用户取消返回 null。
  /// 写入失败时抛 [PlatformException]，由调用方提示。
  static Future<String?> save({
    required String fileName,
    required Uint8List bytes,
    String mime = 'text/markdown',
    String? dialogTitle,
  }) async {
    if (Platform.isAndroid) {
      return _channel.invokeMethod<String>('saveFile', <String, Object?>{
        'fileName': fileName,
        'bytes': bytes,
        'mime': mime,
      });
    }
    final Uri? saved = await FilePicker.saveFile(
      dialogTitle: dialogTitle ?? fileName,
      fileName: fileName,
      bytes: bytes,
    );
    return saved?.toString();
  }
}
