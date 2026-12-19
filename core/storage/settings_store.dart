import 'package:sqflite/sqflite.dart';

/// 设置的持久化后端。
///
/// 只负责存取字符串，类型与默认值由 [SettingKey] 决定；
/// 生产环境用 SQLite，测试用内存实现，界面逻辑不感知差异。
abstract interface class SettingsStore {
  Future<Map<String, String>> readAll();

  Future<void> write(String key, String value, {required String updatedAt});

  Future<void> delete(String key);

  Future<Map<String, String>> readBookOverrides(String bookId);

  Future<void> writeBookOverride(
    String bookId,
    String key,
    String value, {
    required String updatedAt,
  });

  Future<void> deleteBookOverride(String bookId, String key);

  Future<void> deleteBookOverrides(String bookId);

  Future<void> close();
}

/// SQLite 实现：settings 与 book_settings 两张表。
class SqliteSettingsStore implements SettingsStore {
  SqliteSettingsStore(this.database);

  final Database database;

  @override
  Future<Map<String, String>> readAll() async {
    final List<Map<String, Object?>> rows = await database.query('settings');
    return <String, String>{
      for (final Map<String, Object?> row in rows)
        row['key']! as String: row['value']! as String,
    };
  }

  @override
  Future<void> write(
    String key,
    String value, {
    required String updatedAt,
  }) async {
    await database.insert('settings', <String, Object?>{
      'key': key,
      'value': value,
      'updated_at': updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> delete(String key) async {
    await database.delete(
      'settings',
      where: 'key = ?',
      whereArgs: <Object?>[key],
    );
  }

  @override
  Future<Map<String, String>> readBookOverrides(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'book_settings',
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
    );
    return <String, String>{
      for (final Map<String, Object?> row in rows)
        row['key']! as String: row['value']! as String,
    };
  }

  @override
  Future<void> writeBookOverride(
    String bookId,
    String key,
    String value, {
    required String updatedAt,
  }) async {
    await database.insert('book_settings', <String, Object?>{
      'book_id': bookId,
      'key': key,
      'value': value,
      'updated_at': updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> deleteBookOverride(String bookId, String key) async {
    await database.delete(
      'book_settings',
      where: 'book_id = ? AND key = ?',
      whereArgs: <Object?>[bookId, key],
    );
  }

  @override
  Future<void> deleteBookOverrides(String bookId) async {
    await database.delete(
      'book_settings',
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
    );
  }

  @override
  Future<void> close() => database.close();
}

/// 内存实现，供界面测试使用，避免真实 I/O 进入测试的伪异步环境。
class MemorySettingsStore implements SettingsStore {
  final Map<String, String> _global = <String, String>{};
  final Map<String, Map<String, String>> _book =
      <String, Map<String, String>>{};

  @override
  Future<Map<String, String>> readAll() async =>
      Map<String, String>.from(_global);

  @override
  Future<void> write(
    String key,
    String value, {
    required String updatedAt,
  }) async {
    _global[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _global.remove(key);
  }

  @override
  Future<Map<String, String>> readBookOverrides(String bookId) async =>
      Map<String, String>.from(_book[bookId] ?? const <String, String>{});

  @override
  Future<void> writeBookOverride(
    String bookId,
    String key,
    String value, {
    required String updatedAt,
  }) async {
    (_book[bookId] ??= <String, String>{})[key] = value;
  }

  @override
  Future<void> deleteBookOverride(String bookId, String key) async {
    _book[bookId]?.remove(key);
  }

  @override
  Future<void> deleteBookOverrides(String bookId) async {
    _book.remove(bookId);
  }

  @override
  Future<void> close() async {}
}
