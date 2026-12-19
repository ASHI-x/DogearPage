import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:sqflite/sqflite.dart';

/// 一条网页收藏。`folder` 为空串表示未分类。
class WebBookmark {
  const WebBookmark({
    required this.id,
    required this.title,
    required this.url,
    required this.folder,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String url;
  final String folder;
  final DateTime createdAt;

  factory WebBookmark.fromRow(Map<String, Object?> row) {
    return WebBookmark(
      id: row['id']! as String,
      title: (row['title'] as String?) ?? '',
      url: (row['url'] as String?) ?? '',
      folder: (row['folder'] as String?) ?? '',
      createdAt: DateTime.parse(row['created_at']! as String),
    );
  }
}

/// 收藏夹里的一个文件夹分组；[folder] 为空串时是「未分类」。
class WebBookmarkGroup {
  const WebBookmarkGroup({required this.folder, required this.bookmarks});

  final String folder;
  final List<WebBookmark> bookmarks;
}

/// 浏览器收藏夹读写（v16 的 `web_bookmarks` 表）。
///
/// 文件夹不单独建表：文件夹名就是收藏行的 `folder` 列，因此只有保存了至少一条
/// 收藏的文件夹才会出现在 [folders] 里。同一网址只保存一条，再次 [add] 会更新
/// 标题与文件夹，便于把当前页重新归档到别的文件夹。
class WebBookmarkRepository {
  WebBookmarkRepository({required this.database, required this.clock});

  final Database database;
  final Clock clock;

  /// 收藏或更新一条网页。网址为空抛 [ArgumentError]；标题为空时回落网址。
  Future<WebBookmark> add({
    required String title,
    required String url,
    String folder = '',
  }) async {
    final String cleanUrl = url.trim();
    if (cleanUrl.isEmpty) {
      throw ArgumentError.value(url, 'url', '网址不能为空');
    }
    final String cleanTitle = title.trim().isEmpty ? cleanUrl : title.trim();
    final String cleanFolder = folder.trim();
    return database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.query(
        'web_bookmarks',
        where: 'url = ?',
        whereArgs: <Object?>[cleanUrl],
        orderBy: 'created_at ASC',
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final WebBookmark existing = WebBookmark.fromRow(rows.first);
        await txn.update(
          'web_bookmarks',
          <String, Object?>{'title': cleanTitle, 'folder': cleanFolder},
          where: 'id = ?',
          whereArgs: <Object?>[existing.id],
        );
        return WebBookmark(
          id: existing.id,
          title: cleanTitle,
          url: existing.url,
          folder: cleanFolder,
          createdAt: existing.createdAt,
        );
      }
      final DateTime now = clock.now().toUtc();
      final WebBookmark bookmark = WebBookmark(
        id: Id.next('wbm'),
        title: cleanTitle,
        url: cleanUrl,
        folder: cleanFolder,
        createdAt: now,
      );
      await txn.insert('web_bookmarks', <String, Object?>{
        'id': bookmark.id,
        'title': bookmark.title,
        'url': bookmark.url,
        'folder': bookmark.folder,
        'created_at': now.toIso8601String(),
      });
      return bookmark;
    });
  }

  /// 移除一条收藏；返回删除的行数。
  Future<int> remove(String id) async {
    return database.delete(
      'web_bookmarks',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 全部收藏：按文件夹升序（未分类为空串排最前），同文件夹内新的在前。
  Future<List<WebBookmark>> list() async {
    final List<Map<String, Object?>> rows = await database.query(
      'web_bookmarks',
      orderBy: "folder ASC, created_at DESC, id DESC",
    );
    return rows.map(WebBookmark.fromRow).toList(growable: false);
  }

  /// 按文件夹分组返回，组的顺序与 [list] 一致。
  ///
  /// Dart 的 Map 保持插入顺序，这里直接按查询顺序累积即可，不额外引入集合包。
  Future<List<WebBookmarkGroup>> grouped() async {
    final List<WebBookmark> all = await list();
    final Map<String, List<WebBookmark>> buckets =
        <String, List<WebBookmark>>{};
    for (final WebBookmark bookmark in all) {
      buckets.putIfAbsent(bookmark.folder, () => <WebBookmark>[]).add(bookmark);
    }
    return buckets.entries
        .map(
          (MapEntry<String, List<WebBookmark>> entry) => WebBookmarkGroup(
            folder: entry.key,
            bookmarks: List<WebBookmark>.unmodifiable(entry.value),
          ),
        )
        .toList(growable: false);
  }

  /// 已有收藏使用的非空文件夹名，按字典序排列。
  Future<List<String>> folders() async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      "SELECT DISTINCT folder FROM web_bookmarks WHERE folder <> '' "
      'ORDER BY folder ASC',
    );
    return rows
        .map((Map<String, Object?> row) => (row['folder'] as String?) ?? '')
        .where((String folder) => folder.isNotEmpty)
        .toList(growable: false);
  }

  /// 把 [from] 文件夹（含其全部收藏）改名为 [to]；[to] 已存在时合并。
  /// 返回受影响的行数。
  Future<int> renameFolder(String from, String to) async {
    final String source = from.trim();
    final String target = to.trim();
    if (source == target) {
      return 0;
    }
    return database.update(
      'web_bookmarks',
      <String, Object?>{'folder': target},
      where: 'folder = ?',
      whereArgs: <Object?>[source],
    );
  }

  /// 删除文件夹及其中的全部收藏；返回删除的行数。
  Future<int> deleteFolder(String folder) async {
    return database.delete(
      'web_bookmarks',
      where: 'folder = ?',
      whereArgs: <Object?>[folder.trim()],
    );
  }
}
