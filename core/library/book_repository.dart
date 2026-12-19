import 'dart:io';

import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/storage/app_paths.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:dogearpage/core/utils/text_anchor.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 书库读写。
///
/// 规则：正文不进数据库，按章写入数据目录；删除为软删除；批量写入走事务。
class BookRepository {
  BookRepository({
    required this.database,
    required this.clock,
    required this.paths,
  });

  final Database database;
  final Clock clock;
  final AppPaths paths;

  /// 重算任务的串行队列。
  ///
  /// `_recountBook` 先读全部章节文件、再写计数；两次并发新增 / 编辑若交错，
  /// 后完成的那次可能用旧快照把 `chapter_count` 覆盖回去。所有重算排进同一条
  /// Future 链，保证读到的是前一次重算写完后的库。
  Future<void> _recountTail = Future<void>.value();

  /// 书架列表。排序：最近阅读 → 导入时间（见策划书 5.2）。
  ///
  /// - [categoryId] 非空时只返回该分类下的书；
  /// - [uncategorized] 为 true 时只返回未分类的书；
  /// - 两者都不给时返回全部（默认行为保持不变）。
  Future<List<Book>> listBooks({
    String? categoryId,
    bool uncategorized = false,
  }) async {
    final List<String> where = <String>['deleted_at IS NULL'];
    final List<Object?> whereArgs = <Object?>[];
    if (categoryId != null && categoryId.isNotEmpty) {
      where.add('category_id = ?');
      whereArgs.add(categoryId);
    } else if (uncategorized) {
      where.add('category_id IS NULL');
    }
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      where: where.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'COALESCE(last_read_at, created_at) DESC',
    );
    return rows.map(Book.fromRow).toList(growable: false);
  }

  /// 最近删除：`deleted_at` 非空的书，按删除时间倒序。
  ///
  /// 与 [listBooks] 互补——书架看不到的书在这里仍可恢复，所以删除时间必须一并
  /// 带出，界面才能告诉用户「什么时候删的」。
  Future<List<DeletedBook>> listDeleted() async {
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows
        .map(
          (Map<String, Object?> row) => DeletedBook(
            book: Book.fromRow(row),
            deletedAt: DateTime.parse(row['deleted_at']! as String),
          ),
        )
        .toList(growable: false);
  }

  /// 从最近删除里恢复一本书：清掉 `deleted_at`，同时刷新 `updated_at`。
  ///
  /// 正文文件与章节在软删除时本来就没动，所以只需改这一行记录。
  Future<void> restore(String bookId) async {
    final String now = _iso(clock.now());
    await database.update(
      'books',
      <String, Object?>{'deleted_at': null, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[bookId],
    );
  }

  Future<Book?> findBook(String id) async {
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isEmpty ? null : Book.fromRow(rows.first);
  }

  /// 按导入来源找书，用于重复导入检测。
  ///
  /// - [sourcePath] 先按原样、再忽略大小写比较；
  /// - [fileName] 匹配 source 的路径尾部（`/` 或 `\` 分隔），覆盖移动 / 改名后的
  ///   同名文件；Android content URI 下 `picked.path` 常为空，只能靠文件名。
  Future<Book?> findBySource({String? sourcePath, String? fileName}) async {
    final String? source = sourcePath?.trim();
    final String? name = fileName?.trim();
    final String? lowerSource = (source == null || source.isEmpty)
        ? null
        : source.toLowerCase();
    final String? lowerName = (name == null || name.isEmpty)
        ? null
        : name.toLowerCase();
    if (lowerSource == null && lowerName == null) {
      return null;
    }
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      where: 'deleted_at IS NULL AND source IS NOT NULL',
    );
    for (final Map<String, Object?> row in rows) {
      final String candidate = (row['source'] as String?)?.trim() ?? '';
      if (candidate.isEmpty) {
        continue;
      }
      final String lowerCandidate = candidate.toLowerCase();
      if (lowerSource != null && lowerCandidate == lowerSource) {
        return Book.fromRow(row);
      }
      if (lowerName != null &&
          (lowerCandidate == lowerName ||
              lowerCandidate.endsWith('/$lowerName') ||
              lowerCandidate.endsWith('\\$lowerName'))) {
        return Book.fromRow(row);
      }
    }
    return null;
  }

  /// 按章序返回章节。
  Future<List<Chapter>> chaptersOf(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'chapters',
      where: 'book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[bookId],
      orderBy: 'idx ASC',
    );
    return rows.map(Chapter.fromRow).toList(growable: false);
  }

  /// 读取一章正文。
  Future<String> readChapterText(Chapter chapter) async {
    final File file = File(
      p.join(paths.dataDirectory.path, chapter.contentRef),
    );
    if (!await file.exists()) {
      return '';
    }
    return file.readAsString();
  }

  /// 改写一章正文：写回文件、重算全书字数。
  ///
  /// 章节内的字符偏移会随之变化，已有标注/书签按旧偏移锚定，
  /// 界面需提示用户重新核对（见交接报告「正文编辑」）。
  Future<void> updateChapterText(Chapter chapter, String text) async {
    final File file = File(
      p.join(paths.dataDirectory.path, chapter.contentRef),
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(text, flush: true);

    final String now = _iso(clock.now());
    await database.update(
      'chapters',
      <String, Object?>{'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[chapter.id],
    );

    await _recountBook(chapter.bookId, now: now);
  }

  /// 新增一章：正文写进 `books/<bookId>/<chapterId>.txt`，`idx` 取现有最大章序 + 1。
  ///
  /// 文件名用章节 ID 而不是 `idx`：两次并发新增即使拿到同一个章序，也各有
  /// 独立正文文件，不会互相覆盖。`MAX(idx)`、写正文与 insert 放在同一个事务里，
  /// 事务串行执行保证章序唯一。章序不重排：软删除留下的空位继续占着编号；
  /// 界面按 `deleted_at IS NULL` 过滤，所以看不到空洞。写入后重算章节数、字数
  /// 与每章在全书里的起始字符偏移。
  Future<Chapter> addChapter(
    String bookId, {
    required String title,
    required String content,
  }) async {
    final String chapterId = Id.next('chap');
    final String relative = p.join('books', bookId, '$chapterId.txt');
    final File file = File(p.join(paths.dataDirectory.path, relative));
    final String now = _iso(clock.now());
    final String cleanTitle = title.trim();
    try {
      await database.transaction((Transaction txn) async {
        final List<Map<String, Object?>> rows = await txn.rawQuery(
          'SELECT MAX(idx) AS max_idx FROM chapters WHERE book_id = ?',
          <Object?>[bookId],
        );
        final int idx = ((rows.first['max_idx'] as num?)?.toInt() ?? -1) + 1;
        await file.parent.create(recursive: true);
        await file.writeAsString(content, flush: true);
        await txn.insert('chapters', <String, Object?>{
          'id': chapterId,
          'book_id': bookId,
          'idx': idx,
          'title': cleanTitle.isEmpty ? null : cleanTitle,
          'content_ref': relative,
          'char_offset': 0,
          'created_at': now,
          'updated_at': now,
        });
      });
    } catch (_) {
      // 行没写进去就不要留下孤儿正文文件。
      try {
        await file.delete();
      } catch (_) {
        // 删不掉留给启动时的目录清理。
      }
      rethrow;
    }

    await _recountBook(bookId, now: now);
    final List<Map<String, Object?>> created = await database.query(
      'chapters',
      where: 'id = ?',
      whereArgs: <Object?>[chapterId],
      limit: 1,
    );
    if (created.isEmpty) {
      throw StateError('写入后读不到章节 $chapterId');
    }
    return Chapter.fromRow(created.first);
  }

  /// 改一章的标题与正文。正文可省略（只改标题），写回与字数重算复用
  /// [updateChapterText]，标题在同一次操作里落库。
  Future<void> updateChapter(
    Chapter chapter, {
    String? title,
    String? content,
  }) async {
    if (content != null) {
      await updateChapterText(chapter, content);
    }

    final String now = _iso(clock.now());
    if (title != null) {
      final String cleanTitle = title.trim();
      await database.update(
        'chapters',
        <String, Object?>{
          'title': cleanTitle.isEmpty ? null : cleanTitle,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[chapter.id],
      );
    } else if (content == null) {
      return;
    }

    if (content == null) {
      // 只改标题时字数没变，但书籍的更新时间要跟着走。
      await database.update(
        'books',
        <String, Object?>{'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[chapter.bookId],
      );
    }
  }

  /// 删除一章：软删行、删掉正文文件，再重算全书计数。
  ///
  /// 不硬删行是因为标注、书签、笔记条目仍以章节 ID 为外键；软删后这些记录
  /// 仍能读出来，只是正文不再出现在目录里。
  ///
  /// 阅读位置指向被删章节时一并删除，避免详情页「继续阅读」拿旧章节 ID
  /// 静默回落到第 1 章却仍用旧偏移；删除后按剩余位置重算书架进度。
  Future<void> deleteChapter(Chapter chapter) async {
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      await txn.update(
        'chapters',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ? AND book_id = ?',
        whereArgs: <Object?>[chapter.id, chapter.bookId],
      );
      await txn.delete(
        'reading_positions',
        where: 'book_id = ? AND chapter_id = ?',
        whereArgs: <Object?>[chapter.bookId, chapter.id],
      );
    });

    final File file = File(
      p.join(paths.dataDirectory.path, chapter.contentRef),
    );
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 文件被占用时先让行消失；残留文件随书删除或启动清理收尾。
    }

    await _recountBook(chapter.bookId, now: now);
    await _refreshProgressFromPosition(chapter.bookId);
  }

  /// 把一章与相邻章交换位置。
  ///
  /// [delta] 为 `-1`（上移）或 `1`（下移）。只交换两行的 `idx`，正文文件与
  /// `content_ref` 都留在原章节上，内容不会被挪动；交换后按新章序重算全书的
  /// `char_offset` 与书籍更新时间。已经是首章 / 末章时什么也不做。
  ///
  /// 章序变化不算正文改动，因此不刷新章节的 `updated_at`——目录里的「最后编辑」
  /// 仍然指向真正的写作时间。
  Future<void> moveChapter(Chapter chapter, int delta) async {
    if (delta != -1 && delta != 1) {
      throw ArgumentError.value(delta, 'delta', '只支持 -1（上移）或 1（下移）');
    }
    final List<Chapter> chapters = await chaptersOf(chapter.bookId);
    final int from = chapters.indexWhere(
      (Chapter item) => item.id == chapter.id,
    );
    if (from < 0) {
      return;
    }
    final int to = from + delta;
    if (to < 0 || to >= chapters.length) {
      return;
    }
    final Chapter neighbor = chapters[to];
    // 交换后两条索引同时换位，中间态不唯一也无妨：`idx` 不设唯一约束，
    // 事务保证界面看不到只改了一半的顺序。
    await database.transaction((Transaction txn) async {
      await txn.update(
        'chapters',
        <String, Object?>{'idx': neighbor.index},
        where: 'id = ?',
        whereArgs: <Object?>[chapter.id],
      );
      await txn.update(
        'chapters',
        <String, Object?>{'idx': chapter.index},
        where: 'id = ?',
        whereArgs: <Object?>[neighbor.id],
      );
    });
    await _recountBook(chapter.bookId, now: _iso(clock.now()));
    await _refreshProgressFromPosition(chapter.bookId);
  }

  /// 按拖拽结果重排章节：`oldIndex` → `newIndex`。
  ///
  /// 下标口径与 `ReorderableListView.onReorderItem` 一致：`newIndex` 是**移除
  /// 被拖项之后**的最终位置（Flutter 3.41 起推荐的回调；老版 `onReorder` 的
  /// `newIndex` 是插入位置，调用方需先自行减一）。`newIndex` 等于章节数时按
  /// 「拖到末尾」处理；负下标、`oldIndex` 越界或原地不动时不做任何事。
  ///
  /// 事务内按新顺序重写全部 `idx`，再重算 `char_offset`、章节数与字数；正文
  /// 文件与 `content_ref` 仍挂在各自章节上，内容不挪动。章序变化不算正文改动，
  /// 因此不刷新章节的 `updated_at`。
  Future<void> reorderChapters(
    String bookId,
    int oldIndex,
    int newIndex,
  ) async {
    final List<Chapter> chapters = await chaptersOf(bookId);
    if (chapters.isEmpty ||
        oldIndex < 0 ||
        oldIndex >= chapters.length ||
        newIndex < 0 ||
        newIndex > chapters.length) {
      return;
    }
    int target = newIndex;
    if (target >= chapters.length) {
      target = chapters.length - 1;
    }
    if (target == oldIndex) {
      return;
    }

    final List<Chapter> next = List<Chapter>.of(chapters);
    final Chapter moved = next.removeAt(oldIndex);
    next.insert(target, moved);

    await database.transaction((Transaction txn) async {
      for (int i = 0; i < next.length; i++) {
        await txn.update(
          'chapters',
          <String, Object?>{'idx': i},
          where: 'id = ?',
          whereArgs: <Object?>[next[i].id],
        );
      }
    });
    await _recountBook(bookId, now: _iso(clock.now()));
    await _refreshProgressFromPosition(bookId);
  }

  /// 用给定章节硬替换一本书的章节行与正文文件。
  ///
  /// 用于内置说明升级：库与 asset 是两份同源数据，内容演进后需要整体替换。
  /// 与逐章增删不同，这里删掉 `chapters` 表里该书的全部行（含软删的），再按
  /// `0..n-1` 重写正文与章节行，最后重算字数、章节数与 `char_offset`。
  ///
  /// 正文先写进本书目录下一个新代次子目录（`<chapterId>` 风格），旧正文文件
  /// 完全不动；DB 事务提交成功后才删除旧代次文件。这样事务因外键/锁失败时，
  /// 章节行仍是旧的、正文也仍是旧的，不会出现「库旧文件新」的错位。
  ///
  /// - 保留书行本身的 id、`source`、书名与作者，只刷新计数；
  /// - 章节行被硬删后，引用它们的标注 / 书签 / 阅读位置与笔记本条目会失去
  ///   锚点，一并清掉（先删 notebook_tags/links/entries，再删 annotations，
  ///   避免 `notebook_entries.annotation_id` 的外键失败）；
  /// - 写入文件失败或事务失败时清掉新代次目录并抛出，旧数据不动。
  Future<Book> replaceChapters(
    String bookId,
    List<ChapterDraft> chapters,
  ) async {
    final Book? existing = await findBook(bookId);
    if (existing == null) {
      throw StateError('替换章节时找不到书籍 $bookId');
    }

    final String now = _iso(clock.now());
    final String generation = Id.next('rev');
    final Directory bookDir = Directory(
      p.join(paths.booksDirectory.path, bookId),
    );
    final Directory stagingDir = Directory(p.join(bookDir.path, generation));
    // 先记下旧行引用的文件，提交成功后再按这份清单删；不能扫目录全删：
    // 两次并发替换时另一代次的新文件可能刚落盘。
    final List<String> oldRefs = await _chapterContentRefs(bookId);
    final List<String> contentRefs = <String>[];
    try {
      await stagingDir.create(recursive: true);
      for (int i = 0; i < chapters.length; i++) {
        final String relative = p.join('books', bookId, generation, '$i.txt');
        await File(p.join(paths.dataDirectory.path, relative))
            .writeAsString(chapters[i].content, flush: true);
        contentRefs.add(relative);
      }
    } catch (_) {
      await _deleteQuietly(stagingDir);
      rethrow;
    }

    try {
      await database.transaction((Transaction txn) async {
        // notebook_entries.annotation_id 引用 annotations，必须先删子表。
        // 除本书笔记本下的条目外，其他笔记本里引用本书标注的条目也要一起删，
        // 否则删 annotations 时外键仍会失败。
        const String entriesOfBook =
            'SELECT id FROM notebook_entries WHERE notebook_id IN '
            '(SELECT id FROM notebooks WHERE book_id = ?) '
            'OR annotation_id IN '
            '(SELECT id FROM annotations WHERE book_id = ?)';
        await txn.delete(
          'notebook_tags',
          where: 'entry_id IN ($entriesOfBook)',
          whereArgs: <Object?>[bookId, bookId],
        );
        await txn.delete(
          'notebook_links',
          where:
              'from_entry_id IN ($entriesOfBook) OR '
              'to_entry_id IN ($entriesOfBook)',
          whereArgs: <Object?>[bookId, bookId, bookId, bookId],
        );
        await txn.delete(
          'notebook_entries',
          where: 'id IN ($entriesOfBook)',
          whereArgs: <Object?>[bookId, bookId],
        );
        // 章节 ID 变了，挂在旧 ID 上的定位数据不再有意义（外键 ON，必须先删）。
        for (final String table in <String>[
          'annotations',
          'bookmarks',
          'reading_positions',
          'translation_marks',
        ]) {
          await txn.delete(
            table,
            where: 'book_id = ?',
            whereArgs: <Object?>[bookId],
          );
        }
        await txn.delete(
          'chapters',
          where: 'book_id = ?',
          whereArgs: <Object?>[bookId],
        );
        for (int i = 0; i < chapters.length; i++) {
          final String title = (chapters[i].title ?? '').trim();
          await txn.insert('chapters', <String, Object?>{
            'id': Id.next('chap'),
            'book_id': bookId,
            'idx': i,
            'title': title.isEmpty ? null : title,
            'content_ref': contentRefs[i],
            'char_offset': 0,
            'created_at': now,
            'updated_at': now,
          });
        }
        await txn.update(
          'books',
          <String, Object?>{'progress_percent': 0},
          where: 'id = ?',
          whereArgs: <Object?>[bookId],
        );
      });
    } catch (_) {
      // 事务回滚后旧章节行仍指向旧文件；新代次是孤儿，直接删掉。
      await _deleteQuietly(stagingDir);
      rethrow;
    }

    // 提交成功后再清理旧代次正文：旧文件此时已没有任何章节行引用。
    await _cleanupOldChapterFiles(
      bookDir,
      oldRefs: oldRefs,
      keepRefs: contentRefs.toSet(),
    );

    // 计数与偏移统一走文件口径，避免硬替换这条路径单独算一套。升级是系统
    // 行为而不是用户编辑，保留 `updated_at`，否则说明会永久失去 pristine
    // 判定，后续版本的 asset 再变也无法自动升级。
    await _recountBook(bookId, now: now, touchBook: false);
    final Book? replaced = await findBook(bookId);
    if (replaced == null) {
      throw StateError('替换后读不到书籍 $bookId');
    }
    return replaced;
  }

  /// 推算出每章的字数，顺序与 [chapters] 一致。
  ///
  /// 口径与全书字数一致：非末章 = 下一章 `char_offset` − 本章 `char_offset`；
  /// 末章 = [bookWordCount] − 本章 `char_offset`，结果最小为 0。`char_offset`
  /// 与 [bookWordCount] 都按去掉空白后的字符数累加，因此空白不会再被算进
  /// 某一章（旧实现用原文长度累加偏移、用去空白字数做总数，末章会多出空白）。
  ///
  /// 旧库（`char_offset` 全为 0 且不止一章）没有可用的差值，统一返回 0，
  /// 不读正文文件兜底：目录页要为每章做一次磁盘 IO 不值得，界面显示「0 字」。
  List<int> chapterWordCounts(
    List<Chapter> chapters, {
    required int bookWordCount,
  }) {
    if (chapters.isEmpty) {
      return const <int>[];
    }
    final bool offsetsAvailable =
        chapters.length == 1 ||
        chapters.any((Chapter chapter) => chapter.charOffset > 0);
    if (!offsetsAvailable) {
      return List<int>.filled(chapters.length, 0);
    }
    final List<int> counts = <int>[];
    for (int i = 0; i < chapters.length; i++) {
      final int start = chapters[i].charOffset;
      final int end = i + 1 < chapters.length
          ? chapters[i + 1].charOffset
          : bookWordCount;
      final int diff = end - start;
      counts.add(diff < 0 ? 0 : diff);
    }
    return counts;
  }

  /// 重算一本书的章节数、字数与每章起始字符偏移。
  ///
  /// 字数与偏移共用同一口径：所有可见章节正文去掉空白后的字符数。偏移也必须
  /// 去空白，否则 [chapterWordCounts] 的差值与全书总数会差出一章空白。
  /// 串行执行一次重算，避免并发调用互相用旧快照覆盖计数。
  Future<void> _recountBook(
    String bookId, {
    String? now,
    bool touchBook = true,
  }) {
    final Future<void> run = _recountTail.then(
      (_) => _recountBookNow(bookId, now: now, touchBook: touchBook),
    );
    _recountTail = run.catchError((Object _) {});
    return run;
  }

  /// [touchBook] 为 false 时只更新计数，不动 `books.updated_at`：内置说明升级
  /// 属于系统重建，不是用户编辑，pristine 判定必须保持成立。
  Future<void> _recountBookNow(
    String bookId, {
    String? now,
    bool touchBook = true,
  }) async {
    final String stamp = now ?? _iso(clock.now());
    final List<Map<String, Object?>> rows = await database.query(
      'chapters',
      columns: <String>['id', 'content_ref'],
      where: 'book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[bookId],
      orderBy: 'idx ASC',
    );

    int chars = 0;
    int offset = 0;
    final List<Map<String, Object?>> offsets = <Map<String, Object?>>[];
    for (final Map<String, Object?> row in rows) {
      final String ref = row['content_ref'] as String? ?? '';
      final File file = File(p.join(paths.dataDirectory.path, ref));
      final String text = await file.exists() ? await file.readAsString() : '';
      chars += _countChars(text);
      offsets.add(<String, Object?>{'id': row['id'], 'char_offset': offset});
      offset += _countChars(text);
    }

    await database.transaction((Transaction txn) async {
      for (final Map<String, Object?> item in offsets) {
        await txn.update(
          'chapters',
          <String, Object?>{'char_offset': item['char_offset']},
          where: 'id = ?',
          whereArgs: <Object?>[item['id']],
        );
      }
      final Map<String, Object?> bookUpdate = <String, Object?>{
        'chapter_count': rows.length,
        'word_count': chars,
      };
      if (touchBook) {
        bookUpdate['updated_at'] = stamp;
      }
      await txn.update(
        'books',
        bookUpdate,
        where: 'id = ?',
        whereArgs: <Object?>[bookId],
      );
    });
  }

  /// 草稿入库：写正文文件 + 事务插入书与章节。
  Future<Book> createBook(BookDraft draft) async {
    final String bookId = Id.next('book');
    final String now = _iso(clock.now());
    final Directory bookDir = Directory(
      p.join(paths.booksDirectory.path, bookId),
    );
    await bookDir.create(recursive: true);

    final List<String> contentRefs = <String>[];
    final List<int> charOffsets = <int>[];
    int offset = 0;
    try {
      for (int i = 0; i < draft.chapters.length; i++) {
        final DraftChapter chapter = draft.chapters[i];
        final String relative = p.join('books', bookId, '$i.txt');
        await File(p.join(paths.dataDirectory.path, relative))
            .writeAsString(chapter.content);
        contentRefs.add(relative);
        charOffsets.add(offset);
        offset += _countChars(chapter.content);
      }
    } catch (_) {
      // 文件写失败时清掉半成品目录，不留孤儿。
      if (await bookDir.exists()) {
        await bookDir.delete(recursive: true);
      }
      rethrow;
    }

    try {
      await database.transaction((Transaction txn) async {
        await txn.insert('books', <String, Object?>{
          'id': bookId,
          'title': draft.title.trim(),
          'author': draft.author?.trim(),
          'lang': draft.language,
          'source': draft.sourcePath,
          'format': draft.format,
          'chapter_count': draft.chapters.length,
          'word_count': draft.chapters.fold<int>(
            0,
            (int sum, DraftChapter c) => sum + _countChars(c.content),
          ),
          'progress_percent': 0,
          'draft': 0,
          'created_at': now,
          'updated_at': now,
        });
        for (int i = 0; i < draft.chapters.length; i++) {
          await txn.insert('chapters', <String, Object?>{
            'id': Id.next('chap'),
            'book_id': bookId,
            'idx': i,
            'title': draft.chapters[i].title,
            'content_ref': contentRefs[i],
            'char_offset': charOffsets[i],
            'created_at': now,
            'updated_at': now,
          });
        }
      });
    } catch (_) {
      if (await bookDir.exists()) {
        await bookDir.delete(recursive: true);
      }
      rethrow;
    }

    final Book? created = await findBook(bookId);
    if (created == null) {
      throw StateError('写入后读不到书籍 $bookId');
    }
    return created;
  }

  /// 保存阅读位置。更新书架进度与最近阅读时间。
  ///
  /// 只刷新 `last_read_at`，不动 `books.updated_at`：阅读不是编辑，内置说明的
  /// 「用户是否改过」判定依赖 `created_at == updated_at`，一旦打开说明读书就
  /// 让 `updated_at` 前进，后续内容升级会永远失效。
  Future<void> savePosition({
    required String bookId,
    required String chapterId,
    required int charOffset,
    required String chapterText,
    required double percent,
  }) async {
    final String now = _iso(clock.now());
    final String hash = TextAnchor.hashText(
      _anchorSlice(chapterText, charOffset),
    );
    await database.transaction((Transaction txn) async {
      await txn.insert('reading_positions', <String, Object?>{
        'book_id': bookId,
        'chapter_id': chapterId,
        'char_offset': charOffset,
        'text_hash': hash,
        'percent': percent.clamp(0, 1),
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.update(
        'books',
        <String, Object?>{
          'progress_percent': percent.clamp(0, 1),
          'last_read_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[bookId],
      );
    });
  }

  /// 上次的阅读位置。
  Future<ReadingPosition?> lastPosition(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'reading_positions',
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
      limit: 1,
    );
    return rows.isEmpty ? null : ReadingPosition.fromRow(rows.first);
  }

  /// 改书名与作者（导入后常要修）。
  ///
  /// 标题为空时保留原名，而不是写死「未命名」：界面已先校验空标题，
  /// 这里只是兜底，避免英文界面出现中文占位名。
  Future<void> updateMeta(
    String bookId, {
    required String title,
    String? author,
  }) async {
    final String now = _iso(clock.now());
    final String cleanTitle = title.trim();
    final String? cleanAuthor = (author ?? '').trim().isEmpty
        ? null
        : author!.trim();
    String resolvedTitle = cleanTitle;
    if (resolvedTitle.isEmpty) {
      final Book? existing = await findBook(bookId);
      resolvedTitle = existing?.title ?? '';
    }
    await database.update(
      'books',
      <String, Object?>{
        'title': resolvedTitle,
        'author': cleanAuthor,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[bookId],
    );
  }

  /// 把书移动到某个分类；[categoryId] 为 null 表示移出分类（未分类）。
  Future<void> setCategory(String bookId, String? categoryId) async {
    final String? clean = (categoryId ?? '').trim().isEmpty
        ? null
        : categoryId!.trim();
    await database.update(
      'books',
      <String, Object?>{'category_id': clean, 'updated_at': _iso(clock.now())},
      where: 'id = ?',
      whereArgs: <Object?>[bookId],
    );
  }

  /// 清理没有对应书籍记录的目录：进程被杀、导入中断会留下半成品目录。
  /// 软删除的书仍然保留文件，等恢复或过期清理。
  Future<int> cleanupOrphanBookDirectories() async {
    final Directory root = paths.booksDirectory;
    if (!await root.exists()) {
      return 0;
    }
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      columns: <String>['id'],
    );
    final Set<String> known = rows
        .map((Map<String, Object?> row) => row['id'] as String)
        .toSet();
    int removed = 0;
    await for (final FileSystemEntity entity in root.list()) {
      if (entity is! Directory) {
        continue;
      }
      final String name = p.basename(entity.path);
      if (known.contains(name)) {
        continue;
      }
      try {
        await entity.delete(recursive: true);
        removed++;
      } catch (_) {
        // 删不掉就留着，下次启动再试。
      }
    }
    return removed;
  }

  /// 软删除，保留 30 天可恢复。
  Future<void> softDelete(String bookId) async {
    final String now = _iso(clock.now());
    await database.update(
      'books',
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[bookId],
    );
  }

  /// 彻底删除一本书：先删 `books/<id>/` 目录，再按外键顺序删关联行与书行。
  ///
  /// 文件删不掉也继续删行：残留目录由启动时的孤儿清理兜底，界面上不再出现。
  /// 生词与复习记录是全局数据，不随书删除。
  Future<void> deleteForever(String bookId) async {
    await _deleteBookDirectory(bookId);
    await database.transaction((Transaction txn) async {
      const String entriesOfBook =
          'SELECT id FROM notebook_entries WHERE notebook_id IN '
          '(SELECT id FROM notebooks WHERE book_id = ?)';
      await txn.delete(
        'notebook_tags',
        where: 'entry_id IN ($entriesOfBook)',
        whereArgs: <Object?>[bookId],
      );
      await txn.delete(
        'notebook_links',
        where:
            'from_entry_id IN ($entriesOfBook) OR '
            'to_entry_id IN ($entriesOfBook)',
        whereArgs: <Object?>[bookId, bookId],
      );
      // 句子卡挂在即将被删掉的笔记条目上。卡面内容虽然自足，但出处已经不存在，
      // 留着会一直出现在到期队列里；生词卡（ref_type='vocab'）是全局数据，不动。
      final String now = _iso(clock.now());
      await txn.rawUpdate(
        'UPDATE review_card SET deleted_at = ?, updated_at = ? '
        "WHERE ref_type = 'notebook_entry' AND ref_id IN ($entriesOfBook)",
        <Object?>[now, now, bookId],
      );
      await txn.delete(
        'notebook_entries',
        where:
            'notebook_id IN '
            '(SELECT id FROM notebooks WHERE book_id = ?)',
        whereArgs: <Object?>[bookId],
      );
      for (final String table in <String>[
        'bookmarks',
        'annotations',
        'reading_positions',
        'translation_marks',
        'book_settings',
      ]) {
        await txn.delete(
          table,
          where: 'book_id = ?',
          whereArgs: <Object?>[bookId],
        );
      }
      await txn.delete(
        'notebooks',
        where: 'book_id = ?',
        whereArgs: <Object?>[bookId],
      );
      await txn.delete(
        'chapters',
        where: 'book_id = ?',
        whereArgs: <Object?>[bookId],
      );
      await txn.delete('books', where: 'id = ?', whereArgs: <Object?>[bookId]);
    });
  }

  /// 回收站 30 天到期清理：先删文件再删行。
  ///
  /// 返回实际清理的书的数量。启动时调用一次，失败由调用方忽略不阻塞启动。
  Future<int> purgeExpired({int days = 30}) async {
    final DateTime cutoff = clock.now().toUtc().subtract(Duration(days: days));
    final List<Map<String, Object?>> rows = await database.query(
      'books',
      columns: <String>['id', 'deleted_at'],
      where: 'deleted_at IS NOT NULL',
    );
    int purged = 0;
    for (final Map<String, Object?> row in rows) {
      final String? deletedAt = row['deleted_at'] as String?;
      final DateTime? time = deletedAt == null
          ? null
          : DateTime.tryParse(deletedAt);
      if (time == null || time.toUtc().isAfter(cutoff)) {
        continue;
      }
      await deleteForever(row['id']! as String);
      purged++;
    }
    return purged;
  }

  /// 切章 / 替换失败后清理新代次目录；失败不抛（留给启动清理）。
  Future<void> _deleteQuietly(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // 残留目录不影响库内数据。
    }
  }

  /// 当前（含软删）章节行引用的正文文件。
  Future<List<String>> _chapterContentRefs(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'chapters',
      columns: <String>['content_ref'],
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
    );
    return rows
        .map((Map<String, Object?> row) => row['content_ref'] as String?)
        .whereType<String>()
        .toList(growable: false);
  }

  /// 提交成功后清掉旧代次正文，只删 [oldRefs] 里、且不再被 [keepRefs] 引用的文件。
  ///
  /// 不扫目录全删，避免两次并发替换时误删另一代次刚落盘的新文件。旧文件可能被
  /// 阅读器短暂占用（Windows 上删除会失败），失败时保留即可，不影响新内容。
  Future<void> _cleanupOldChapterFiles(
    Directory bookDir, {
    required List<String> oldRefs,
    required Set<String> keepRefs,
  }) async {
    final Set<Directory> touchedParents = <Directory>{};
    for (final String ref in oldRefs) {
      if (keepRefs.contains(ref)) {
        continue;
      }
      final File file = File(p.join(paths.dataDirectory.path, ref));
      if (!p.isWithin(bookDir.path, file.path)) {
        // content_ref 异常（绝对路径/越级）时不碰 book 目录外的文件。
        continue;
      }
      try {
        if (await file.exists()) {
          await file.delete();
        }
        final Directory parent = file.parent;
        if (p.equals(parent.path, bookDir.path)) {
          continue;
        }
        touchedParents.add(parent);
      } catch (_) {
        // 被占用就留着，不影响已提交的新章节。
      }
    }
    for (final Directory parent in touchedParents) {
      try {
        if (await parent.exists() && await parent.list().isEmpty) {
          await parent.delete();
        }
      } catch (_) {
        // 空目录删不掉也不影响数据。
      }
    }
  }

  /// 删掉一本书的正文目录；失败时留给启动清理，不阻断删行。
  Future<void> _deleteBookDirectory(String bookId) async {
    final Directory directory = Directory(
      p.join(paths.booksDirectory.path, bookId),
    );
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // 文件被占用时先删行，目录下次启动由 cleanupOrphanBookDirectories 清。
    }
  }

  /// 按当前阅读位置重算 `books.progress_percent`。
  ///
  /// 章序变化会改变每章在全书里的起始偏移，书架百分比必须跟着新章序走，否则
  /// 用户把已读章拖到前面后，书架仍显示旧进度。位置指向已删除章节时顺手清掉
  /// 该行并把进度归零，避免留下无法定位的锚点。
  Future<void> _refreshProgressFromPosition(String bookId) async {
    final List<Map<String, Object?>> positionRows = await database.query(
      'reading_positions',
      where: 'book_id = ?',
      whereArgs: <Object?>[bookId],
      limit: 1,
    );
    if (positionRows.isEmpty) {
      await database.update(
        'books',
        <String, Object?>{'progress_percent': 0},
        where: 'id = ?',
        whereArgs: <Object?>[bookId],
      );
      return;
    }

    final ReadingPosition position = ReadingPosition.fromRow(
      positionRows.first,
    );
    final List<Map<String, Object?>> bookRows = await database.query(
      'books',
      columns: <String>['word_count'],
      where: 'id = ?',
      whereArgs: <Object?>[bookId],
      limit: 1,
    );
    final int total = bookRows.isEmpty
        ? 0
        : (bookRows.first['word_count'] as int?) ?? 0;
    final List<Map<String, Object?>> chapterRows = await database.query(
      'chapters',
      columns: <String>[
        'id',
        'book_id',
        'idx',
        'content_ref',
        'title',
        'char_offset',
        'created_at',
        'updated_at',
      ],
      where: 'id = ? AND book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[position.chapterId, bookId],
      limit: 1,
    );
    if (chapterRows.isEmpty || total <= 0) {
      await database.transaction((Transaction txn) async {
        await txn.delete(
          'reading_positions',
          where: 'book_id = ?',
          whereArgs: <Object?>[bookId],
        );
        await txn.update(
          'books',
          <String, Object?>{'progress_percent': 0},
          where: 'id = ?',
          whereArgs: <Object?>[bookId],
        );
      });
      return;
    }

    final Chapter chapter = Chapter.fromRow(chapterRows.first);
    final String text = await readChapterText(chapter);
    final int offset = position.charOffset < 0
        ? 0
        : (position.charOffset > text.length
              ? text.length
              : position.charOffset);
    final int within = _countChars(text.substring(0, offset));
    final double percent = ((chapter.charOffset + within) / total).clamp(
      0.0,
      1.0,
    );
    await database.transaction((Transaction txn) async {
      await txn.update(
        'reading_positions',
        <String, Object?>{'percent': percent},
        where: 'book_id = ?',
        whereArgs: <Object?>[bookId],
      );
      await txn.update(
        'books',
        <String, Object?>{'progress_percent': percent},
        where: 'id = ?',
        whereArgs: <Object?>[bookId],
      );
    });
  }

  /// 字数统计（去空白）的公共入口：目录、创作台与入库共用同一口径。
  int countChars(String text) => _countChars(text);

  /// 去掉空白（空格、换行、制表符）后的字符数。
  ///
  /// 导入与编辑两条写入路径共用这一处口径，否则改一个字就会让书架字数大幅跳动。
  /// 与 `DraftChapter.wordCount`（`book_draft.dart`）的正则保持一致。
  int _countChars(String text) => text.replaceAll(_whitespace, '').length;

  static final RegExp _whitespace = RegExp(r'\s');

  /// 取锚点用的短片段：偏移起 64 个字符，足够做校验又不至于因长距离编辑失效。
  String _anchorSlice(String text, int offset) {
    if (text.isEmpty) {
      return '';
    }
    final int start = offset.clamp(0, text.length);
    final int end = (start + 64).clamp(start, text.length);
    return text.substring(start, end);
  }

  String _iso(DateTime time) => time.toUtc().toIso8601String();
}

/// 最近删除里的一条：书本体 + 删除时间。
///
/// `Book` 与 `books` 表一一对应但不含删除时间，所以恢复页另用这个壳携带，
/// 避免为了一个展示字段去改 `book.dart`。
@immutable
class DeletedBook {
  const DeletedBook({required this.book, required this.deletedAt});

  final Book book;
  final DateTime deletedAt;
}
