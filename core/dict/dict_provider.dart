import 'dart:io';

import 'package:dogearpage/core/dict/dict_entry.dart';
import 'package:dogearpage/core/storage/app_paths.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 内置词典。数据是随包分发的 SQLite 库（ECDICT 精简集）。
///
/// 首次使用时把资源拷到数据目录，之后只读打开；
/// 资源版本号变化（换了词典数据）会重新拷一份覆盖旧的。
class DictProvider {
  DictProvider({
    required this.factory,
    required this.paths,
    Future<ByteData> Function(String key)? loadAsset,
    this.overridePath,
  }) : _loadAsset = loadAsset ?? rootBundle.load;

  /// 已安装的词典包路径；给了就优先用它，跳过随包资源。
  final String? overridePath;

  /// 随包资源路径。
  static const String assetPath = 'assets/dict/dict.db';

  /// 资源版本。词典数据换版本时改这里，旧副本会被覆盖。
  static const String assetVersion = '1';

  final DatabaseFactory factory;
  final AppPaths paths;
  final Future<ByteData> Function(String key) _loadAsset;

  Database? _db;
  Future<Database>? _opening;

  /// 词典文件在数据目录里的位置。
  File get installedFile => File(p.join(paths.resourcesDirectory.path, 'dict.db'));

  /// 打开词典库（只读）。多次调用共用同一个连接。
  Future<Database> database() {
    final Database? open = _db;
    if (open != null) {
      return Future<Database>.value(open);
    }
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    try {
      await _install();
      final Database db = await factory.openDatabase(
        overridePath ?? installedFile.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: true),
      );
      _db = db;
      return db;
    } finally {
      _opening = null;
    }
  }

  Future<void> _install() async {
    if (overridePath != null) {
      return;
    }
    final File target = installedFile;
    final File marker = File('${target.path}.version');
    final bool ready =
        await target.exists() &&
        await marker.exists() &&
        (await marker.readAsString()).trim() == assetVersion;
    if (ready) {
      return;
    }
    await paths.resourcesDirectory.create(recursive: true);
    final ByteData data = await _loadAsset(assetPath);
    final Uint8List bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    await target.writeAsBytes(bytes, flush: true);
    await marker.writeAsString(assetVersion, flush: true);
  }

  /// 查词：先精确命中，再看屈折表，最后按词尾规则猜原形。
  Future<DictLookup> lookup(String raw) async {
    final String query = raw.trim();
    if (query.isEmpty) {
      return DictLookup.miss(query);
    }
    final String key = _normalize(query);
    final Database db = await database();

    final DictEntry? exact = await _entryOf(db, key);
    if (exact != null) {
      return DictLookup(query: query, entry: exact);
    }

    final String? lemma = await _lemmaOf(db, key);
    if (lemma != null) {
      final DictEntry? entry = await _entryOf(db, lemma);
      if (entry != null) {
        return DictLookup(query: query, entry: entry, formOf: lemma);
      }
    }

    for (final String candidate in stemsOf(key)) {
      final DictEntry? entry = await _entryOf(db, candidate);
      if (entry != null) {
        return DictLookup(query: query, entry: entry, formOf: candidate);
      }
    }
    return DictLookup.miss(query);
  }

  /// 前缀补全，给"查不到时猜一个"和后续搜索框用。
  Future<List<String>> suggest(String prefix, {int limit = 8}) async {
    final String key = _normalize(prefix);
    if (key.isEmpty) {
      return const <String>[];
    }
    final Database db = await database();
    final List<Map<String, Object?>> rows = await db.query(
      'words',
      columns: <String>['spelling'],
      where: 'word LIKE ?',
      whereArgs: <Object?>['$key%'],
      orderBy: 'freq = 0, freq',
      limit: limit,
    );
    return rows
        .map((Map<String, Object?> row) => row['spelling'] as String? ?? '')
        .where((String s) => s.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<DictEntry?> _entryOf(Database db, String key) async {
    final List<Map<String, Object?>> rows = await db.query(
      'words',
      where: 'word = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return DictEntry.fromRow(rows.first);
  }

  Future<String?> _lemmaOf(Database db, String key) async {
    final List<Map<String, Object?>> rows = await db.query(
      'lemmas',
      columns: <String>['lemma'],
      where: 'form = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['lemma'] as String?;
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'^[^a-z]+|[^a-z]+$'), '')
        .replaceAll('’', "'");
  }

  /// 按英语构词规则猜原形，顺序即优先级。
  ///
  /// 只做规则猜测，不查表——真正的屈折形在 `lemmas` 表里，
  /// 这里兜住表里没收录的不规则拼写。
  static List<String> stemsOf(String word) {
    final List<String> out = <String>[];
    void add(String value) {
      if (value.length >= 2 && !out.contains(value)) {
        out.add(value);
      }
    }

    void addWithDoubling(String base) {
      add(base);
      if (base.length >= 3 &&
          base.codeUnitAt(base.length - 1) == base.codeUnitAt(base.length - 2)) {
        add(base.substring(0, base.length - 1));
      }
      add('${base}e');
    }

    if (word.length > 3) {
      if (word.endsWith('ies')) {
        add('${word.substring(0, word.length - 3)}y');
      }
      if (word.endsWith('es')) {
        add(word.substring(0, word.length - 2));
      }
      if (word.endsWith('ied')) {
        add('${word.substring(0, word.length - 3)}y');
      }
      if (word.endsWith('ed')) {
        addWithDoubling(word.substring(0, word.length - 2));
      }
      if (word.endsWith('ing')) {
        addWithDoubling(word.substring(0, word.length - 3));
      }
      if (word.endsWith('ier')) {
        add('${word.substring(0, word.length - 3)}y');
      }
      if (word.endsWith('iest')) {
        add('${word.substring(0, word.length - 4)}y');
      }
      if (word.endsWith('est')) {
        addWithDoubling(word.substring(0, word.length - 3));
      }
      if (word.endsWith('er')) {
        addWithDoubling(word.substring(0, word.length - 2));
      }
      if (word.endsWith('ly')) {
        final String base = word.substring(0, word.length - 2);
        add(base);
        if (base.endsWith('i')) {
          add('${base.substring(0, base.length - 1)}y');
        }
        add('${base}le');
      }
      if (word.endsWith('s') && !word.endsWith('ss')) {
        add(word.substring(0, word.length - 1));
      }
    }
    return out;
  }
}
