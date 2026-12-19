import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dogearpage/core/storage/app_paths.dart';
import 'package:dogearpage/core/storage/migrations.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 一次备份的结果。
class BackupResult {
  const BackupResult({required this.path, required this.bytes});

  /// 生成的文件路径。
  final String path;

  /// 文件大小（字节）。
  final int bytes;

  String get sizeLabel => bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(0)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// 备份/恢复失败，携带能直接展示给用户的短句。
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 一次恢复的统计。数据库替换延后到下次启动，见 [applyPendingRestore]。
class RestoreReport {
  const RestoreReport({required this.files, required this.databaseBytes});

  final int files;
  final int databaseBytes;
}

/// 备份内容：整个数据目录（数据库 + 正文 + 封面 + 资源包）。
///
/// 备份是一个 zip：`dogearpage.db` 放在根目录，其余按 `books/`、`covers/`、
/// `resources/` 原样收录；`backups/`、`logs/`、`ocr/` 这些临时产物不进包。
class BackupService {
  BackupService({required this.paths, required this.database, required this.clock});

  final AppPaths paths;

  /// 备份前先把 WAL 合并回主库，避免备份到一半的写入。
  final Database database;

  final Clock clock;

  /// 待替换的数据库：恢复时先落到这里，下次启动再换上去。
  static const String pendingDatabaseName = 'dogearpage.db.restore';

  /// 参与备份的子目录（相对数据根目录）。
  static const List<String> includedDirectories = <String>[
    'books',
    'covers',
    'resources',
    'fonts',
  ];

  /// 导出到 [targetDirectory]，文件名形如 `dogearpage-backup-20261201-1345.zip`。
  Future<BackupResult> export(Directory targetDirectory) async {
    await targetDirectory.create(recursive: true);
    // WAL 里的内容先落回主库，否则备份出来的库可能少最后几次改动。
    try {
      await database.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // 内存库或不支持 WAL 时忽略。
    }
    final Archive archive = Archive();
    await _addFile(archive, paths.databaseFile.path, 'dogearpage.db');
    for (final String name in includedDirectories) {
      final Directory dir = Directory('${paths.dataDirectory.path}/$name');
      if (!await dir.exists()) {
        continue;
      }
      await for (final FileSystemEntity entity in dir.list(recursive: true)) {
        if (entity is! File) {
          continue;
        }
        // 用 path 包算相对路径：数据目录末尾带分隔符时，按字符下标截断会
        // 多切一位，生成 `ooks/...` 这类坏条目名。
        final String relative = p
            .relative(entity.path, from: paths.dataDirectory.path)
            .replaceAll('\\', '/');
        await _addFile(archive, entity.path, relative);
      }
    }
    final List<int> bytes = ZipEncoder().encode(archive);
    final String stamp = _stamp(clock.now());
    final File output = File(
      '${targetDirectory.path}/dogearpage-backup-$stamp.zip',
    );
    await output.writeAsBytes(bytes, flush: true);
    return BackupResult(path: output.path, bytes: bytes.length);
  }

  /// 从备份包恢复。
  ///
  /// 数据库不能直接盖到正在使用的连接上（旧连接、旧 WAL 都会把新库写坏），
  /// 所以先校验、落到 `dogearpage.db.restore`，由下次启动时的
  /// [applyPendingRestore] 完成替换；正文与封面可以立即解出来。
  Future<RestoreReport> restore(File archiveFile) async {
    final Uint8List bytes;
    try {
      bytes = await archiveFile.readAsBytes();
    } catch (_) {
      throw const BackupException('选中的文件无法读取。');
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const BackupException('不是有效的备份包。');
    }

    ArchiveFile? databaseEntry;
    final List<ArchiveFile> others = <ArchiveFile>[];
    const String databaseName = 'dogearpage.db';
    for (final ArchiveFile entry in archive) {
      if (!entry.isFile) {
        continue;
      }
      final String name = entry.name.replaceAll('\\', '/');
      // 防目录穿越：只接受相对路径。
      if (name.startsWith('/') || name.contains('..')) {
        continue;
      }
      if (name == databaseName) {
        databaseEntry = entry;
        continue;
      }
      // 备份包不能自带数据库旁文件或「待替换库」：旁文件会在数据库仍打开时
      // 覆盖正在使用的 WAL；待替换库会绕过本次的头部与版本校验，在下次启动
      // 被直接换上去。这两类名字一律不落地。
      if (_isReservedDataFileName(name)) {
        continue;
      }
      others.add(entry);
    }
    if (databaseEntry == null) {
      throw const BackupException('不是本应用的备份包：缺少数据库文件。');
    }
    final List<int> databaseBytes = databaseEntry.content as List<int>;
    const String sqliteHeader = 'SQLite format 3';
    if (databaseBytes.length < 32 ||
        String.fromCharCodes(databaseBytes.take(sqliteHeader.length)) !=
            sqliteHeader) {
      throw const BackupException('备份里的数据库已损坏。');
    }
    // 更高 schema 的备份会让旧代码 onDowngrade 抛错，必须在落盘前拒绝。
    if (_readUserVersion(databaseBytes) > currentSchemaVersion) {
      throw const BackupException('备份来自更新版本，无法恢复。');
    }

    // 先整包解到暂存目录：中途失败时现有正文、封面与数据库都不动。
    final Directory staging = BackupService.tempDirectoryFor(paths);
    final List<String> relativeNames = <String>[];
    try {
      await staging.create(recursive: true);
      for (final ArchiveFile entry in others) {
        final String name = entry.name.replaceAll('\\', '/');
        final File target = File('${staging.path}/$name');
        await target.parent.create(recursive: true);
        await target.writeAsBytes(entry.content as List<int>, flush: true);
        relativeNames.add(name);
      }
      // 数据库先落待替换文件；正文/封面随后合并，顺序与原实现一致。
      final File pending = File(
        '${paths.dataDirectory.path}/$pendingDatabaseName',
      );
      await pending.parent.create(recursive: true);
      await pending.writeAsBytes(databaseBytes, flush: true);
    } catch (_) {
      await _deleteQuietly(staging);
      // 待替换库可能只写了一半；恢复没成功就不能留到下次启动生效。
      await _deleteQuietly(
        File('${paths.dataDirectory.path}/$pendingDatabaseName'),
      );
      throw const BackupException('备份写入失败，现有数据未改动。');
    }

    // 合并正文 / 封面：目标文件先改名成回滚副本，任一步失败按相反顺序换回。
    final List<_MergedFile> merged = <_MergedFile>[];
    try {
      for (final String name in relativeNames) {
        final File staged = File('${staging.path}/$name');
        final File target = File('${paths.dataDirectory.path}/$name');
        await target.parent.create(recursive: true);
        File? rollback;
        if (await target.exists()) {
          rollback = File('${staging.path}/.rollback/$name');
          await rollback.parent.create(recursive: true);
          await target.rename(rollback.path);
        }
        try {
          await staged.rename(target.path);
        } catch (_) {
          if (rollback != null && await rollback.exists()) {
            await rollback.rename(target.path);
          }
          rethrow;
        }
        merged.add(_MergedFile(target: target, rollback: rollback));
      }
    } catch (_) {
      bool rollbackFailed = false;
      for (final _MergedFile item in merged.reversed) {
        await _deleteQuietly(item.target);
        final File? rollback = item.rollback;
        if (rollback != null && await rollback.exists()) {
          try {
            await rollback.rename(item.target.path);
          } catch (_) {
            // 单个文件换不回去也要继续回滚其余文件。
            rollbackFailed = true;
          }
        }
      }
      // 恢复失败时不能留下半套数据在下次启动被应用。
      await _deleteQuietly(
        File('${paths.dataDirectory.path}/$pendingDatabaseName'),
      );
      // 回滚不完全时保留暂存目录里的 .rollback 副本，留给人工救援。
      if (!rollbackFailed) {
        await _deleteQuietly(staging);
      }
      throw BackupException(
        rollbackFailed ? '备份写入失败，部分文件未能自动还原。' : '备份写入失败，现有数据未改动。',
      );
    }
    await _deleteQuietly(staging);
    return RestoreReport(
      files: relativeNames.length,
      databaseBytes: databaseBytes.length,
    );
  }

  /// 只清缓存：翻译缓存与封面，不动标注、生词、正文与「查过」标记。
  ///
  /// 返回释放的字节数（缓存正文长度 + 封面文件大小），不再混进行数。
  Future<int> clearCache() async {
    int removed = 0;
    try {
      final List<Map<String, Object?>> rows = await database.query(
        'translation_cache',
        columns: <String>['body'],
      );
      for (final Map<String, Object?> row in rows) {
        removed += (row['body'] as String?)?.length ?? 0;
      }
      await database.delete('translation_cache');
    } catch (_) {
      // 表不存在时忽略。
    }
    final Directory covers = paths.coversDirectory;
    if (await covers.exists()) {
      await for (final FileSystemEntity entity in covers.list()) {
        if (entity is File) {
          final int length = await entity.length();
          await entity.delete();
          removed += length;
        }
      }
    }
    return removed;
  }

  Future<void> _addFile(Archive archive, String path, String name) async {
    final File file = File(path);
    if (!await file.exists()) {
      return;
    }
    final Uint8List data = await file.readAsBytes();
    archive.addFile(ArchiveFile(name, data.length, data));
  }

  String _stamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}';
  }

  /// 备份文件名前缀，供界面识别。
  static const String filePrefix = 'dogearpage-backup-';

  /// 生成一个不会撞名的临时备份目录（恢复/导入时解压用）。
  static Directory tempDirectoryFor(AppPaths paths) => Directory(
    '${paths.dataDirectory.path}/backups/${Id.next('restore')}',
  );
}

/// 一个已合并进数据目录的文件，以及它被覆盖前的回滚副本。
class _MergedFile {
  const _MergedFile({required this.target, required this.rollback});

  final File target;
  final File? rollback;
}

/// 恢复时不允许从备份包落地的数据根文件：数据库旁文件与待替换库。
bool _isReservedDataFileName(String name) {
  final String lower = name.toLowerCase();
  return lower == BackupService.pendingDatabaseName.toLowerCase() ||
      lower == '${BackupService.pendingDatabaseName.toLowerCase()}-wal' ||
      lower == '${BackupService.pendingDatabaseName.toLowerCase()}-shm' ||
      lower == 'dogearpage.db.restore-tmp' ||
      lower == 'dogearpage.db.restore-tmp-wal' ||
      lower == 'dogearpage.db.restore-tmp-shm' ||
      lower == 'dogearpage.db-wal' ||
      lower == 'dogearpage.db-shm';
}

/// 读 SQLite 文件头里的 `user_version`（偏移 60，大端 4 字节）。
///
/// 直接在字节上读，不必打开数据库；库文件前 64 字节不完整时按 0 处理。
int _readUserVersion(List<int> bytes) {
  if (bytes.length < 64) {
    return 0;
  }
  return (bytes[60] << 24) |
      (bytes[61] << 16) |
      (bytes[62] << 8) |
      bytes[63];
}

/// 删文件/目录，失败不抛（回滚路径上不能因为清理失败打断主流程）。
Future<void> _deleteQuietly(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) {
      await entity.delete(recursive: true);
    }
  } catch (_) {
    // 留给下次启动的孤儿目录清理。
  }
}

/// 全秒级时间戳的回滚点名；同一秒内多次恢复时加序号，绝不互相覆盖。
File _rollbackFile(Directory backups) {
  final DateTime now = DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  final String stamp =
      '${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  File file = File('${backups.path}/restore-backup-$stamp.db');
  int suffix = 2;
  while (file.existsSync()) {
    file = File('${backups.path}/restore-backup-$stamp-$suffix.db');
    suffix++;
  }
  return file;
}

/// 启动时应用待替换的数据库。
///
/// 必须在打开数据库之前调用。顺序：待替换库写到独立临时文件 → 校验能打开且
/// 版本不高于当前代码 → 给现有库留回滚点 → 删旧 WAL/SHM → rename 换库。
/// 任一步失败都把回滚点换回原位，并清掉待替换文件，避免「每次启动都失败」。
/// 没有待替换文件时直接返回，正常启动不受影响。
Future<void> applyPendingRestore(
  AppPaths paths, {
  DatabaseFactory? factory,
}) async {
  final File pending = File(
    '${paths.dataDirectory.path}/${BackupService.pendingDatabaseName}',
  );
  if (!await pending.exists()) {
    return;
  }
  // 0 字节或残缺的待替换文件会被 SQLite 当成「一个空库」打开并通过版本校验，
  // 真换上去等于清空用户全部资料。先按文件头与最小长度拦一道，完全不碰现有库。
  if (!await _hasSqliteHeader(pending)) {
    await _deleteQuietly(pending);
    throw const BackupException('备份里的数据库已损坏，已保留原有资料。');
  }
  final File database = paths.databaseFile;
  final File staging = File('${database.path}.restore-tmp');

  // 1. 先写临时文件：连 pending 都读不出来时也不碰现有库。
  try {
    if (await staging.exists()) {
      await staging.delete();
    }
    await pending.copy(staging.path);
  } catch (_) {
    await _deleteQuietly(pending);
    await _deleteQuietly(staging);
    throw const BackupException('恢复文件写入失败，已保留原有资料。');
  }

  // 2. 校验可打开，并拒绝更高 schema 的库（否则 onDowngrade 会让启动死循环）。
  if (factory != null) {
    try {
      final int version = await _probeUserVersion(factory, staging.path);
      if (version > currentSchemaVersion) {
        throw const BackupException('备份来自更新版本，无法恢复。');
      }
    } catch (error) {
      await _deleteQuietly(pending);
      await _deleteQuietly(staging);
      if (error is BackupException) {
        rethrow;
      }
      // 打不开 / 结构损坏：换成可读原因，不再把 sqflite 异常抛给启动页。
      throw const BackupException('备份里的数据库无法打开，已保留原有资料。');
    }
  }

  // 3. 给现有库留回滚点（文件名带秒）。
  // 只读校验可能给临时库留下 -wal/-shm，换库前清掉，别把旧帧带过去。
  for (final String suffix in <String>['-wal', '-shm']) {
    await _deleteQuietly(File('${staging.path}$suffix'));
  }
  File? rollback;
  if (await database.exists()) {
    final Directory backups = paths.backupsDirectory;
    try {
      await backups.create(recursive: true);
      rollback = _rollbackFile(backups);
      await database.copy(rollback.path);
    } catch (_) {
      // 连回滚点都留不下时取消恢复，并且必须清掉待替换文件：
      // 留着它会让每次启动都在这一步失败（启动直接报错，用户无法进入应用）。
      await _deleteQuietly(staging);
      await _deleteQuietly(pending);
      throw const BackupException('无法备份现有数据库，已取消恢复。');
    }
  }

  // 4. 删旧 WAL/SHM，再用 rename 把临时库换到主库位（同目录，原子替换）。
  bool replaced = false;
  try {
    for (final String suffix in <String>['-wal', '-shm']) {
      final File sidecar = File('${database.path}$suffix');
      if (await sidecar.exists()) {
        await sidecar.delete();
      }
    }
    try {
      await staging.rename(database.path);
      replaced = true;
    } catch (_) {
      // 目标被占用时 rename 可能失败（桌面端仍有旧连接）：退回写覆盖，
      // 内容同样来自已校验的临时库，不会把半截字节写进主库。
      await database.parent.create(recursive: true);
      await database.writeAsBytes(await staging.readAsBytes(), flush: true);
      await _deleteQuietly(staging);
      replaced = true;
    }
  } catch (_) {
    replaced = false;
  }
  if (!replaced) {
    // 换库失败：把回滚点换回原位，并清掉待替换文件，避免下次启动再次失败。
    bool rolledBack = false;
    if (rollback != null && await rollback.exists()) {
      try {
        await rollback.copy(database.path);
        rolledBack = true;
      } catch (_) {
        // 回滚也失败时保留回滚点文件，留给人工处理。
      }
    }
    await _deleteQuietly(staging);
    await _deleteQuietly(pending);
    if (!rolledBack) {
      throw const BackupException('恢复失败，且旧数据库未能自动还原。');
    }
    throw const BackupException('恢复失败，已还原为原有资料。');
  }
  await _deleteQuietly(pending);
}

/// 待替换文件是否是 SQLite 库：文件头魔数 + 最小长度（与 [BackupService.restore]
/// 的判定一致）。读不出来按「不是」处理。
Future<bool> _hasSqliteHeader(File file) async {
  const String header = 'SQLite format 3\u0000';
  RandomAccessFile? reader;
  try {
    if (await file.length() < 32) {
      return false;
    }
    reader = await file.open();
    final Uint8List head = await reader.read(header.length);
    return String.fromCharCodes(head) == header;
  } catch (_) {
    return false;
  } finally {
    try {
      await reader?.close();
    } catch (_) {
      // 关闭失败不影响判定结果。
    }
  }
}

/// 只读打开一个库并读 `PRAGMA user_version`；打不开时抛异常。
Future<int> _probeUserVersion(DatabaseFactory factory, String path) async {
  Database? probe;
  try {
    probe = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        readOnly: true,
        singleInstance: false,
      ),
    );
    final List<Map<String, Object?>> rows = await probe.rawQuery(
      'PRAGMA user_version',
    );
    if (rows.isEmpty) {
      return 0;
    }
    final Object? value = rows.first.values.first;
    return value is int ? value : 0;
  } finally {
    await probe?.close();
  }
}
