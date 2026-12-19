import 'dart:io';

import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

/// 可选资源包的类别：字体、词典、翻译模型、OCR 模型。
///
/// 这些包体量大，不随应用分发，由用户按需下载；下载后落在数据目录里，
/// 应用只记"装没装、装在哪"，删掉应用也不影响已下载文件。
enum ResourcePackKind { font, dictionary, translation, ocr }

/// 目录里的一个可选包（静态描述，不含安装状态）。
class ResourcePack {
  const ResourcePack({
    required this.id,
    required this.kind,
    required this.name,
    required this.description,
    required this.url,
    required this.sizeBytes,
    required this.license,
    this.fontFamily,
  });

  final String id;
  final ResourcePackKind kind;
  final String name;
  final String description;

  /// 下载地址（HTTPS）。
  final String url;

  /// 预期体积（字节），下载后按它校验。
  final int sizeBytes;

  /// 许可说明，界面上如实写。
  final String license;

  /// 字体包专用：注册到 Flutter 时用的字体族名。
  final String? fontFamily;

  /// 落盘文件名，由完整 id 推导：只用末段会让 font.local 与
  /// dictionary.local 都落到 local.pack，互相覆盖。
  String get fileName => '${id.replaceAll('.', '_')}.pack';

  String get sizeLabel =>
      '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// 内置可选包目录。地址指向可公开再分发的来源（OFL 字体）。
class ResourcePackCatalog {
  const ResourcePackCatalog._();

  static const ResourcePack notoSerifSc = ResourcePack(
    id: 'font.noto-serif-sc',
    kind: ResourcePackKind.font,
    name: '思源宋体（Noto Serif SC）',
    description: '中文衬线正文，适合长时间阅读；西文仍用内置 Inter。',
    url:
        'https://raw.githubusercontent.com/google/fonts/main/ofl/'
        'notoserifsc/NotoSerifSC%5Bwght%5D.ttf',
    sizeBytes: 25125512,
    license: 'SIL OFL 1.1',
    fontFamily: 'DogearSerif',
  );

  static const List<ResourcePack> all = <ResourcePack>[notoSerifSc];

  static ResourcePack? byId(String id) {
    for (final ResourcePack pack in all) {
      if (pack.id == id) {
        return pack;
      }
    }
    return null;
  }
}

/// 安装状态。
enum PackState { missing, downloading, installed, failed }

/// 一条安装记录。
class ResourcePackRecord {
  const ResourcePackRecord({
    required this.packId,
    required this.kind,
    required this.state,
    this.localPath,
    this.installedAt,
    this.error,
  });

  final String packId;
  final ResourcePackKind kind;
  final PackState state;
  final String? localPath;
  final DateTime? installedAt;
  final String? error;

  bool get isInstalled => state == PackState.installed;

  factory ResourcePackRecord.fromRow(Map<String, Object?> row) {
    final String rawState = row['state'] as String? ?? 'missing';
    return ResourcePackRecord(
      packId: row['pack_id'] as String? ?? '',
      kind: ResourcePackKind.values.firstWhere(
        (ResourcePackKind k) => k.name == (row['kind'] as String? ?? ''),
        orElse: () => ResourcePackKind.font,
      ),
      state: PackState.values.firstWhere(
        (PackState s) => s.name == rawState,
        orElse: () => PackState.missing,
      ),
      localPath: row['local_path'] as String?,
      installedAt: row['installed_at'] == null
          ? null
          : DateTime.tryParse(row['installed_at'] as String),
      error: row['error'] as String?,
    );
  }
}

/// 安装记录的读写。
class ResourcePackRepository {
  ResourcePackRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  Future<List<ResourcePackRecord>> list() async {
    final List<Map<String, Object?>> rows = await database.query(
      'resource_packs',
      orderBy: 'pack_id ASC',
    );
    return rows.map(ResourcePackRecord.fromRow).toList(growable: false);
  }

  Future<ResourcePackRecord?> find(String packId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'resource_packs',
      where: 'pack_id = ?',
      whereArgs: <Object?>[packId],
      limit: 1,
    );
    return rows.isEmpty ? null : ResourcePackRecord.fromRow(rows.first);
  }

  Future<void> save({
    required String packId,
    required ResourcePackKind kind,
    required PackState state,
    String? localPath,
    String? error,
  }) async {
    final String now = clock.now().toUtc().toIso8601String();
    await database.insert('resource_packs', <String, Object?>{
      'id': Id.next('pack'),
      'pack_id': packId,
      'kind': kind.name,
      'state': state.name,
      'local_path': localPath,
      'installed_at': state == PackState.installed ? now : null,
      'error': error,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> remove(String packId) async {
    await database.delete(
      'resource_packs',
      where: 'pack_id = ?',
      whereArgs: <Object?>[packId],
    );
  }
}

/// 下载并落盘一个资源包。
///
/// 下载到 `.part` → 校验体积 → 改名 → 写记录；中途失败只留 `.part`，
/// 下次下载覆盖，不会把坏文件当成品。
class PackInstaller {
  PackInstaller({
    required this.repository,
    required this.targetDirectory,
    Future<void> Function(
      Uri uri,
      File target,
      int startAt,
      void Function(int, int)? onProgress,
    )?
    download,
  }) : _download = download ?? _httpDownload;

  final ResourcePackRepository repository;

  /// 落盘根目录，通常是数据目录下的 `resources`。
  final Directory targetDirectory;

  final Future<void> Function(
    Uri uri,
    File target,
    int startAt,
    void Function(int, int)? onProgress,
  )
  _download;

  Future<File> install(
    ResourcePack pack, {
    void Function(int received, int total)? onProgress,
  }) async {
    await targetDirectory.create(recursive: true);
    final File target = File('${targetDirectory.path}/${pack.fileName}');
    final File part = File('${target.path}.part');
    // 已经下过一半就从断点续，省一次全量下载。
    final int startAt = await part.exists() ? await part.length() : 0;
    await repository.save(
      packId: pack.id,
      kind: pack.kind,
      state: PackState.downloading,
    );
    try {
      await _download(Uri.parse(pack.url), part, startAt, onProgress);
      final int size = await part.length();
      if (pack.sizeBytes > 0 && size != pack.sizeBytes) {
        throw const FormatException('体积不符');
      }
      final File installed = await part.rename(target.path);
      await repository.save(
        packId: pack.id,
        kind: pack.kind,
        state: PackState.installed,
        localPath: installed.path,
      );
      return installed;
    } catch (error) {
      // 保留 .part，下次可以续传；只把状态记成失败。
      await repository.save(
        packId: pack.id,
        kind: pack.kind,
        state: PackState.failed,
        error: '$error',
      );
      rethrow;
    }
  }

  Future<void> uninstall(ResourcePack pack) async {
    final ResourcePackRecord? record = await repository.find(pack.id);
    final String? path = record?.localPath;
    if (path != null) {
      final File file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
    await repository.remove(pack.id);
  }

  /// 从本地文件安装一个包（用户自己下载的词典 / 字体）。
  ///
  /// 拷贝到数据目录并按 [packId] 记一条已安装记录；文件格式由调用方保证。
  Future<File> installFromFile(
    ResourcePack pack,
    File source,
  ) async {
    await targetDirectory.create(recursive: true);
    final File target = File('${targetDirectory.path}/${pack.fileName}');
    await source.copy(target.path);
    await repository.save(
      packId: pack.id,
      kind: pack.kind,
      state: PackState.installed,
      localPath: target.path,
    );
    return target;
  }

  /// Appends to [target]，支持 HTTP Range 续传；服务器不认 Range 时从头来。
  static Future<void> _httpDownload(
    Uri uri,
    File target,
    int startAt,
    void Function(int, int)? onProgress,
  ) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      if (startAt > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$startAt-');
      }
      final HttpClientResponse response = await request.close();
      final bool resumed = startAt > 0 && response.statusCode == 206;
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final int receivedStart = resumed ? startAt : 0;
      final IOSink sink = target.openWrite(
        mode: resumed ? FileMode.append : FileMode.write,
      );
      int received = receivedStart;
      final int total = response.contentLength > 0
          ? receivedStart + response.contentLength
          : 0;
      try {
        await for (final List<int> chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
    } finally {
      client.close(force: true);
    }
  }
}

/// 把已安装的字体包注册成可用字体族，返回字体族名；失败返回 null。
///
/// 注册失败不影响阅读：界面继续用内置 Inter。
Future<String?> registerFontPack(String path, String family) async {
  try {
    final File file = File(path);
    if (!await file.exists()) {
      return null;
    }
    final Uint8List bytes = await file.readAsBytes();
    final FontLoader loader = FontLoader(family)
      ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
    return family;
  } catch (_) {
    return null;
  }
}
