import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 一个书架分类。字段与 `shelf_categories` 表一一对应。
class ShelfCategory {
  const ShelfCategory({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;

  /// 升序排列，越小越靠前。
  final int sortOrder;

  final DateTime createdAt;
  final DateTime updatedAt;

  factory ShelfCategory.fromRow(Map<String, Object?> row) {
    return ShelfCategory(
      id: row['id']! as String,
      name: row['name']! as String,
      sortOrder: (row['sort_order'] as int?) ?? 0,
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}

/// 书架分类读写。
///
/// 分类是纯本地数据（v9 才有），书籍归属存在 `books.category_id`：
/// 一本书最多属于一个分类，`NULL` 表示未分类。
/// 删除分类只删分类本身，书仍在书架并回落为未分类。
class ShelfCategoryRepository {
  ShelfCategoryRepository({required this.database, required this.clock});

  /// 分类名长度上限（按字符数计）。
  static const int maxNameLength = 20;

  final Database database;
  final Clock clock;

  String _now() => clock.now().toUtc().toIso8601String();

  /// 分类名是否可用：去空白后非空且不超长。
  static bool isValidName(String name) {
    final String clean = name.trim();
    return clean.isNotEmpty && clean.length <= maxNameLength;
  }

  /// 按展示顺序返回全部分类。
  Future<List<ShelfCategory>> listCategories() async {
    final List<Map<String, Object?>> rows = await database.query(
      'shelf_categories',
      orderBy: 'sort_order ASC, created_at ASC, name ASC',
    );
    return rows.map(ShelfCategory.fromRow).toList(growable: false);
  }

  Future<ShelfCategory?> findCategory(String id) async {
    final List<Map<String, Object?>> rows = await database.query(
      'shelf_categories',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : ShelfCategory.fromRow(rows.first);
  }

  /// 新建分类。名称为空、超长或与现有分类重名（忽略大小写与首尾空白）时返回 null。
  ///
  /// 查重与插入放在同一个事务里：分类名没有唯一索引，先查后插在并发调用下
  /// 会各插一行同名分类（20 个并发能建出 20 个「重名」）。事务把这段变成原子的，
  /// 第二个调用会看到第一个已提交的行并返回 null。
  Future<ShelfCategory?> createCategory(String name) async {
    final String clean = name.trim();
    if (!isValidName(clean)) {
      return null;
    }
    final String? id = await database.transaction<String?>((
      Transaction txn,
    ) async {
      if (await _nameTaken(clean, executor: txn)) {
        return null;
      }
      final String newId = Id.next('shelf');
      final String now = _now();
      await txn.insert('shelf_categories', <String, Object?>{
        'id': newId,
        'name': clean,
        'sort_order': await _nextSortOrder(txn),
        'created_at': now,
        'updated_at': now,
      });
      return newId;
    });
    return id == null ? null : findCategory(id);
  }

  /// 改名。无效名称、分类不存在或重名时返回 false，原值保持不变。
  Future<bool> renameCategory(String id, String name) async {
    final String clean = name.trim();
    if (!isValidName(clean)) {
      return false;
    }
    return database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.query(
        'shelf_categories',
        columns: <String>['name'],
        where: 'id = ?',
        whereArgs: <Object?>[id],
        limit: 1,
      );
      if (rows.isEmpty) {
        return false;
      }
      if (rows.first['name'] == clean) {
        return true;
      }
      if (await _nameTaken(clean, exceptId: id, executor: txn)) {
        return false;
      }
      await txn.update(
        'shelf_categories',
        <String, Object?>{'name': clean, 'updated_at': _now()},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      return true;
    });
  }

  /// 删除分类，同时把它名下的书（含软删除的书）移回未分类。
  Future<void> deleteCategory(String id) async {
    final String now = _now();
    await database.transaction((Transaction txn) async {
      await txn.update(
        'books',
        <String, Object?>{'category_id': null, 'updated_at': now},
        where: 'category_id = ?',
        whereArgs: <Object?>[id],
      );
      await txn.delete(
        'shelf_categories',
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  /// 每个分类下的书籍数（不含软删除的书）。没有书的分类不在结果里。
  Future<Map<String, int>> bookCounts() async {
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT category_id, COUNT(*) AS total
      FROM books
      WHERE deleted_at IS NULL AND category_id IS NOT NULL
      GROUP BY category_id
    ''');
    final Map<String, int> counts = <String, int>{};
    for (final Map<String, Object?> row in rows) {
      final String? categoryId = row['category_id'] as String?;
      if (categoryId == null) {
        continue;
      }
      counts[categoryId] = (row['total'] as num?)?.toInt() ?? 0;
    }
    return counts;
  }

  /// 单个分类下的书籍数（不含软删除的书）。
  Future<int> bookCount(String categoryId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) AS total FROM books '
      'WHERE deleted_at IS NULL AND category_id = ?',
      <Object?>[categoryId],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  Future<bool> _nameTaken(
    String name, {
    String? exceptId,
    DatabaseExecutor? executor,
  }) async {
    final String target = name.toLowerCase();
    final List<Map<String, Object?>> rows = await (executor ?? database).query(
      'shelf_categories',
      columns: <String>['id', 'name'],
      orderBy: 'sort_order ASC, created_at ASC, name ASC',
    );
    for (final Map<String, Object?> row in rows) {
      if (row['id'] == exceptId) {
        continue;
      }
      final String existing = (row['name'] as String?) ?? '';
      if (existing.toLowerCase() == target) {
        return true;
      }
    }
    return false;
  }

  Future<int> _nextSortOrder(DatabaseExecutor executor) async {
    final List<Map<String, Object?>> rows = await executor.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM shelf_categories',
    );
    return (rows.first['next'] as num?)?.toInt() ?? 0;
  }
}
