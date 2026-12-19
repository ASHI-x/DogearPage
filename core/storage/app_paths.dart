import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 数据目录布局。
///
/// 规则见《策划书》3.4.5：Windows 为 `%APPDATA%\DogearPage`，
/// 安卓为应用私有目录；两者都对用户可见、可整体拷走。
class AppPaths {
  const AppPaths._(this.dataDirectory);

  /// 数据根目录。
  final Directory dataDirectory;

  /// 数据库文件。
  File get databaseFile => File(p.join(dataDirectory.path, 'dogearpage.db'));

  /// 原书文件。
  Directory get booksDirectory =>
      Directory(p.join(dataDirectory.path, 'books'));

  /// 封面。
  Directory get coversDirectory =>
      Directory(p.join(dataDirectory.path, 'covers'));

  /// 用户导入的字体。
  Directory get fontsDirectory =>
      Directory(p.join(dataDirectory.path, 'fonts'));

  /// 词典、翻译、OCR 模型等资源。
  Directory get resourcesDirectory =>
      Directory(p.join(dataDirectory.path, 'resources'));

  /// OCR 原始图片。
  Directory get ocrDirectory => Directory(p.join(dataDirectory.path, 'ocr'));

  /// 备份包。
  Directory get backupsDirectory =>
      Directory(p.join(dataDirectory.path, 'backups'));

  /// 日志。
  Directory get logsDirectory => Directory(p.join(dataDirectory.path, 'logs'));

  /// 按平台解析数据目录。
  ///
  /// - Windows：`%APPDATA%\DogearPage`
  /// - 安卓：应用私有目录下的 `DogearPage`
  ///
  /// 桌面端可能因权限或安全软件拦截无法写 `%APPDATA%`，因此按候选顺序探测，
  /// 取第一个真正可写的目录（每次启动都会重新探测，用户换环境后自动恢复）。
  static Future<AppPaths> resolve() async {
    final List<Directory> candidates = <Directory>[];
    if (Platform.isWindows) {
      for (final String? root in <String?>[
        Platform.environment['APPDATA'],
        Platform.environment['LOCALAPPDATA'],
      ]) {
        if (root != null && root.isNotEmpty) {
          candidates.add(Directory(p.join(root, 'DogearPage')));
        }
      }
    }
    try {
      final Directory support = await getApplicationSupportDirectory();
      candidates.add(Directory(p.join(support.path, 'DogearPage')));
    } catch (_) {
      // 平台不支持 path_provider 时继续用临时目录兜底。
    }
    candidates.add(Directory(p.join(Directory.systemTemp.path, 'DogearPage')));

    for (final Directory candidate in candidates) {
      try {
        await candidate.create(recursive: true);
        final File probe = File(p.join(candidate.path, '.write-probe'));
        await probe.writeAsString('1');
        await probe.delete();
        return AppPaths._(candidate);
      } catch (_) {
        continue;
      }
    }
    return AppPaths._(candidates.first);
  }

  /// 测试用：直接指定目录。
  factory AppPaths.forTesting(Directory directory) => AppPaths._(directory);

  /// 建好所有子目录。
  Future<void> ensureCreated() async {
    for (final Directory dir in <Directory>[
      dataDirectory,
      booksDirectory,
      coversDirectory,
      fontsDirectory,
      resourcesDirectory,
      ocrDirectory,
      backupsDirectory,
      logsDirectory,
    ]) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }
  }

  /// 界面上展示用的绝对路径（唯一允许出现路径的位置是「关于」页）。
  String get displayPath => dataDirectory.path;
}
