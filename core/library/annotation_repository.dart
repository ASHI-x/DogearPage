import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:dogearpage/core/utils/text_anchor.dart';
import 'package:sqflite/sqflite.dart';

/// 标注与笔记本读写。
///
/// 规则：划线默认落到本书自动同名笔记本（[Notebook.autoNamed]）；也可以用
/// [createNotebook] 手动建本，并在 [createAnnotation] 里指定归属。
/// 标注与笔记本条目在同一个事务里写；删除为软删除（`deleted_at`），
/// 30 天内可恢复（笔记本删除见 [deleteNotebook]）。
class AnnotationRepository {
  AnnotationRepository({
    required this.database,
    required this.clock,
    this.cards,
  });

  final Database database;
  final Clock clock;

  /// 卡片仓储：条目内容改了之后同步句子卡快照。
  ///
  /// 可空：只看标注/笔记本的单测不注入；生产由 `AppServices` 传进来。
  final ReviewCardRepository? cards;

  /// 幽灵注释过滤：清空后仍留在库里的 `type='note'` 空行不参与计数/查询。
  ///
  /// 迁移 v15 与 [updateNote] 都会把这类行软删；这里再兜一层，避免旧库、
  /// 手工数据或并发写让空注释重新出现在书架和笔记本里。
  static const String _notGhostNote =
      "NOT (type = 'note' AND (note_text IS NULL OR trim(note_text) = ''))";

  /// 某章的全部标注，按起始偏移排序。
  Future<List<Annotation>> annotationsOfChapter(
    String bookId,
    String chapterId,
  ) async {
    final List<Map<String, Object?>> rows = await database.query(
      'annotations',
      where:
          'book_id = ? AND chapter_id = ? AND deleted_at IS NULL '
          'AND $_notGhostNote',
      whereArgs: <Object?>[bookId, chapterId],
      orderBy: 'start_offset ASC',
    );
    return rows.map(Annotation.fromRow).toList(growable: false);
  }

  /// 与区间有交集的独立注释（`type='note'`），按起始偏移排序。
  ///
  /// 语义是「交集」而不是「完全包含」：注释只要有一部分落在
  /// `[startOffset, endOffset)` 里就会返回，首尾正好相接不算。
  /// 跨章的注释即使偏移重合也不会混进来；已软删除的注释不返回。
  ///
  /// 这些注释属于原文，不随笔记本条目的删除而删除。
  Future<List<Annotation>> notesInRange({
    required String bookId,
    required String chapterId,
    required int startOffset,
    required int endOffset,
  }) async {
    final int start = startOffset <= endOffset ? startOffset : endOffset;
    final int end = startOffset <= endOffset ? endOffset : startOffset;
    if (start == end) {
      return const <Annotation>[];
    }
    final List<Map<String, Object?>> rows = await database.query(
      'annotations',
      where:
          'book_id = ? AND chapter_id = ? AND type = ? AND deleted_at IS NULL '
          'AND note_text IS NOT NULL AND trim(note_text) != \'\' '
          'AND start_offset < ? AND end_offset > ?',
      whereArgs: <Object?>[bookId, chapterId, 'note', end, start],
      orderBy: 'start_offset ASC',
    );
    return rows.map(Annotation.fromRow).toList(growable: false);
  }

  /// 一本书的标注数量（书架上可显示）。
  Future<int> countOfBook(String bookId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      'SELECT COUNT(*) AS c FROM annotations '
      'WHERE book_id = ? AND deleted_at IS NULL AND $_notGhostNote',
      <Object?>[bookId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  /// 新建一条划线或备注。划线默认自动落到同名笔记本，备注只留角标。
  ///
  /// [notebookId] 非空时，划线写入指定的已有笔记本（手动本或自动本都行），
  /// 不再自动建书同名本，并把该本顶到列表最前。[addToNotebook] 为 false 时
  /// 只保存标注本身，不写 `notebook_entries`（此时即使给了 [notebookId] 也
  /// 不入本）。两者都不传时保持原有「自动同名笔记本」行为。备注
  /// （`type='note'`）永远不进笔记本，这两个参数对备注没有影响。
  ///
  /// [notebookId] 指向不存在或已删除的笔记本时抛 [ArgumentError]，整个事务
  /// 回滚（不会留下半条标注）。
  ///
  /// 划线以区间覆盖为准：同书同章内已有未删除的划线若与新区间有重叠
  /// （`start < old.end && end > old.start`，含完全相同、部分交叉、包含），
  /// 就更新那条旧划线及其笔记条目，不再新增第二条；相邻不相交才新建。
  /// 覆盖时条目归属以本次参数为准：目标笔记本与旧条目的不同就把旧条目
  /// 移到新本；[addToNotebook] 为 false 则软删旧条目；目标相同则就地更新。
  /// 备注（`type='note'`）可以多条，不参与覆盖。
  Future<Annotation> createAnnotation({
    required Book book,
    required String chapterId,
    required String chapterText,
    required int startOffset,
    required int endOffset,
    required HighlightColor color,
    AnnotationType type = AnnotationType.highlight,
    String? label,
    String? noteText,
    String? notebookId,
    bool addToNotebook = true,
  }) async {
    final int start = startOffset.clamp(0, chapterText.length);
    final int end = endOffset.clamp(start, chapterText.length);
    final String selected = chapterText.substring(start, end);
    final String now = _iso(clock.now());
    String annotationId = Id.next('anno');

    await database.transaction((Transaction txn) async {
      if (type == AnnotationType.highlight) {
        final List<Map<String, Object?>> overlaps = await txn.query(
          'annotations',
          columns: <String>['id'],
          where:
              'book_id = ? AND chapter_id = ? AND type = ? '
              'AND deleted_at IS NULL '
              'AND start_offset < ? AND end_offset > ?',
          whereArgs: <Object?>[book.id, chapterId, 'highlight', end, start],
          orderBy: 'start_offset ASC, created_at ASC',
        );
        if (overlaps.isNotEmpty) {
          annotationId = overlaps.first['id']! as String;
          // 旧数据可能在同一区间留着多条重叠划线：并入第一条，其余连同
          // 笔记本条目一起软删，保证重叠范围内只剩一条划线、一个条目。
          for (final Map<String, Object?> extra in overlaps.skip(1)) {
            final String extraId = extra['id']! as String;
            await txn.update(
              'annotations',
              <String, Object?>{'deleted_at': now, 'updated_at': now},
              where: 'id = ?',
              whereArgs: <Object?>[extraId],
            );
            await txn.update(
              'notebook_entries',
              <String, Object?>{'deleted_at': now, 'updated_at': now},
              where: 'annotation_id = ? AND deleted_at IS NULL',
              whereArgs: <Object?>[extraId],
            );
          }
          await txn.update(
            'annotations',
            <String, Object?>{
              'start_offset': start,
              'end_offset': end,
              'selected_text': selected,
              'text_hash': TextAnchor.hashText(selected),
              'color': color.id,
              'label': label,
              'note_text': noteText,
              'updated_at': now,
            },
            where: 'id = ?',
            whereArgs: <Object?>[annotationId],
          );
          await _syncHighlightEntry(
            txn,
            annotationId: annotationId,
            book: book,
            chapterId: chapterId,
            selected: selected,
            start: start,
            end: end,
            noteText: noteText,
            now: now,
            notebookId: notebookId,
            addToNotebook: addToNotebook,
          );
          return;
        }
      }
      final int? markerIndex = type == AnnotationType.note
          ? await _nextMarkerIndex(txn, book.id)
          : null;
      await txn.insert('annotations', <String, Object?>{
        'id': annotationId,
        'book_id': book.id,
        'chapter_id': chapterId,
        'start_offset': start,
        'end_offset': end,
        'selected_text': selected,
        'text_hash': TextAnchor.hashText(selected),
        'type': type == AnnotationType.note ? 'note' : 'highlight',
        'color': color.id,
        'label': label,
        'note_text': noteText,
        'marker_index': markerIndex,
        'created_at': now,
        'updated_at': now,
      });

      // 只有划线进笔记本（默认自动同名本，也可指定已有本或选择不入）。
      // 备注只是正文里的角标，永远不写 notebook_entries。
      if (type == AnnotationType.highlight) {
        await _syncHighlightEntry(
          txn,
          annotationId: annotationId,
          book: book,
          chapterId: chapterId,
          selected: selected,
          start: start,
          end: end,
          noteText: noteText,
          now: now,
          notebookId: notebookId,
          addToNotebook: addToNotebook,
        );
      }
    });

    final List<Map<String, Object?>> rows = await database.query(
      'annotations',
      where: 'id = ?',
      whereArgs: <Object?>[annotationId],
      limit: 1,
    );
    return Annotation.fromRow(rows.first);
  }

  /// 改标注颜色（在阅读页点已有标注时用）。
  Future<void> updateColor(String annotationId, HighlightColor color) async {
    final String now = _iso(clock.now());
    // 颜色只存在 annotations 上，笔记本条目只记文字。
    // 写 `id` 而不是 `name`：`defaultColor` 的 name 与落库 token（`default`）不同。
    await database.update(
      'annotations',
      <String, Object?>{'color': color.id, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[annotationId],
    );
  }

  /// 改一条标注的正文内容，传空串表示清空。
  ///
  /// - `type='note'`：内容就是独立注释（角标）的正文；清空时撤掉角标序号，
  ///   还没有序号的老数据补一个，正文才能显示角标。
  /// - `type='highlight'`：内容是该划线的「笔记」，镜像到
  ///   `notebook_entries.note` 供列表展示与搜索；划线不分配角标，
  ///   历史遗留的 `marker_index` 一并清掉。
  ///
  /// 条目自己的整理备注在 `entry_note`，不受影响。
  ///
  /// 句子卡的提示里带着这条笔记，所以事务提交后要同步卡面（同步自己开事务，
  /// 不能嵌在事务里调用）。
  Future<void> updateNote(String annotationId, String note) async {
    final String now = _iso(clock.now());
    final String text = note.trim();
    String? entryId;
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> annotationRows = await txn.query(
        'annotations',
        columns: <String>['type', 'marker_index', 'book_id'],
        where: 'id = ?',
        whereArgs: <Object?>[annotationId],
        limit: 1,
      );
      final Map<String, Object?>? annotation = annotationRows.isEmpty
          ? null
          : annotationRows.first;
      final bool isNote = annotation?['type'] == 'note';
      final bool isHighlight = annotation?['type'] == 'highlight';
      final bool needsMarker =
          isNote && text.isNotEmpty && annotation?['marker_index'] == null;
      final int? markerIndex = needsMarker
          ? await _nextMarkerIndex(txn, annotation!['book_id']! as String)
          : null;

      final Map<String, Object?> changes = <String, Object?>{
        'note_text': text.isEmpty ? null : text,
        'updated_at': now,
      };
      if (isNote) {
        if (text.isEmpty) {
          // 清空注释即软删该行：不再留一个点开只有原文的空角标，也不会被
          // 书架计数/笔记本范围查询当成一条注释。
          changes['marker_index'] = null;
          changes['deleted_at'] = now;
        } else if (markerIndex != null) {
          changes['marker_index'] = markerIndex;
        }
      } else if (isHighlight && annotation?['marker_index'] != null) {
        // 角标只属于独立注释；划线的笔记不占角标。历史值在这里顺手清掉。
        changes['marker_index'] = null;
      }

      await txn.update(
        'annotations',
        changes,
        where: 'id = ?',
        whereArgs: <Object?>[annotationId],
      );

      if (!isHighlight) {
        return;
      }

      final List<Map<String, Object?>> rows = await txn.rawQuery(
        'SELECT id, notebook_id FROM notebook_entries '
        'WHERE annotation_id = ? AND deleted_at IS NULL LIMIT 1',
        <Object?>[annotationId],
      );
      await txn.update(
        'notebook_entries',
        <String, Object?>{
          'note': text.isEmpty ? null : text,
          'updated_at': now,
        },
        // 只镜像当前有效条目：把划线改成「不加入笔记本」后，旧条目已软删，
        // 不应该再被更新、也不应该去顶旧笔记本。
        where: 'annotation_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[annotationId],
      );
      if (rows.isNotEmpty) {
        entryId = rows.first['id'] as String?;
        await _touchNotebook(txn, rows.first['notebook_id']! as String, now);
      }
    });
    // 笔记是句子卡提示的一部分：条目改完把卡面快照同步过去。
    if (entryId != null) {
      await cards?.syncSentenceCardFor(entryId!);
    }
  }

  /// 改条目的整理备注（`entry_note`），不碰正文角标。
  ///
  /// 同 [updateNote]：整理备注会进句子卡提示，提交后同步卡面。
  Future<void> updateEntryNote(String entryId, String note) async {
    final String now = _iso(clock.now());
    final String text = note.trim();
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.query(
        'notebook_entries',
        columns: <String>['notebook_id'],
        where: 'id = ?',
        whereArgs: <Object?>[entryId],
        limit: 1,
      );
      await txn.update(
        'notebook_entries',
        <String, Object?>{
          'entry_note': text.isEmpty ? null : text,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: <Object?>[entryId],
      );
      if (rows.isNotEmpty) {
        await _touchNotebook(txn, rows.first['notebook_id']! as String, now);
      }
    });
    await cards?.syncSentenceCardFor(entryId);
  }

  /// 删除标注，同时软删除对应的笔记本条目。
  Future<void> deleteAnnotation(String annotationId) async {
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.rawQuery(
        'SELECT notebook_id FROM notebook_entries '
        'WHERE annotation_id = ? AND deleted_at IS NULL LIMIT 1',
        <Object?>[annotationId],
      );
      await txn.update(
        'annotations',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[annotationId],
      );
      await txn.update(
        'notebook_entries',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'annotation_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[annotationId],
      );
      if (rows.isNotEmpty) {
        await _touchNotebook(txn, rows.first['notebook_id']! as String, now);
      }
    });
  }

  /// 按 id 直查一条笔记（关联跳转用，避免逐本扫描）。
  Future<NotebookEntry?> entryById(String entryId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT e.*, c.title AS chapter_title, b.title AS book_title,
             n.book_id AS notebook_book_id, n.name AS notebook_name,
             a.type AS annotation_type, a.color AS annotation_color
      FROM notebook_entries e
      LEFT JOIN chapters c ON c.id = e.chapter_id
      LEFT JOIN notebooks n ON n.id = e.notebook_id
      LEFT JOIN books b ON b.id = n.book_id
      LEFT JOIN annotations a ON a.id = e.annotation_id
      WHERE e.id = ? AND e.deleted_at IS NULL
      LIMIT 1
    ''',
      <Object?>[entryId],
    );
    return rows.isEmpty ? null : NotebookEntry.fromRow(rows.first);
  }

  /// 全库笔记条目（跨笔记本），关联选择用。
  Future<List<NotebookEntry>> listAllEntries({int limit = 200}) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT e.*, c.title AS chapter_title, b.title AS book_title,
             b.id AS book_id
      FROM notebook_entries e
      LEFT JOIN chapters c ON c.id = e.chapter_id
      LEFT JOIN notebooks n ON n.id = e.notebook_id
      LEFT JOIN books b ON b.id = n.book_id
      WHERE e.deleted_at IS NULL
      ORDER BY e.created_at DESC
      LIMIT ?
    ''',
      <Object?>[limit],
    );
    return rows.map(NotebookEntry.fromRow).toList(growable: false);
  }

  /// 所有笔记本，按最近更新排序，带条目数。
  Future<List<Notebook>> listNotebooks() async {
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT n.*,
             (SELECT COUNT(*) FROM notebook_entries e
               WHERE e.notebook_id = n.id AND e.deleted_at IS NULL) AS entry_count
      FROM notebooks n
      WHERE n.deleted_at IS NULL
      ORDER BY n.updated_at DESC
    ''');
    return rows
        .map(
          (Map<String, Object?> row) => Notebook.fromRow(
            row,
            entryCount: (row['entry_count'] as int?) ?? 0,
          ),
        )
        .toList(growable: false);
  }

  /// 手动新建一个笔记本（`auto_named = 0`，不跟书名联动）。
  ///
  /// [bookId] 可空：不关联任何书的手动笔记本也能独立存在、打开与收纳划线；
  /// 给了就是挂在这本书下的手动本。默认划线仍优先落到本书的自动同名本；
  /// 书下没有自动本时才会沿用书下已有的本（与改过名的书同名本一致）。
  /// 名称去掉首尾空白后不能为空（否则抛 [ArgumentError]）。重名允许：
  /// 表里没有唯一约束，用户可以在不同书下各建一个「重点」，或故意同名分开整理。
  Future<Notebook> createNotebook(String name, {String? bookId}) async {
    final String clean = name.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(name, 'name', '笔记本名不能为空');
    }
    final String now = _iso(clock.now());
    final String id = Id.next('notebook');
    await database.insert('notebooks', <String, Object?>{
      'id': id,
      'name': clean,
      'book_id': bookId,
      'auto_named': 0,
      'created_at': now,
      'updated_at': now,
    });
    return Notebook(
      id: id,
      name: clean,
      autoNamed: false,
      bookId: bookId,
      updatedAt: DateTime.parse(now),
    );
  }

  /// 把浏览器里选中的文字收进指定笔记本（不依赖原文标注）。
  ///
  /// 条目挂到当前阅读章节的 0 偏移上以保证外键成立，本身是一段独立摘录；
  /// 不创建 annotation，也不改书籍进度。目标笔记本不存在或已删除时抛
  /// [ArgumentError]。
  Future<NotebookEntry> addClippedEntry({
    required String notebookId,
    required String chapterId,
    required String text,
    String? translation,
    String? note,
  }) async {
    final String clean = text.trim();
    if (clean.isEmpty) {
      throw ArgumentError.value(text, 'text', '摘录内容不能为空');
    }
    final String now = _iso(clock.now());
    final String id = Id.next('entry');
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> targets = await txn.query(
        'notebooks',
        columns: <String>['id'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[notebookId],
        limit: 1,
      );
      if (targets.isEmpty) {
        throw ArgumentError.value(notebookId, 'notebookId', '笔记本不存在');
      }
      await txn.insert('notebook_entries', <String, Object?>{
        'id': id,
        'notebook_id': notebookId,
        'annotation_id': null,
        'text': clean,
        'translation': translation,
        'note': note,
        'chapter_id': chapterId,
        'start_offset': 0,
        'end_offset': 0,
        'text_hash': TextAnchor.hashText(clean),
        'created_at': now,
        'updated_at': now,
      });
      await _touchNotebook(txn, notebookId, now);
    });
    return NotebookEntry(
      id: id,
      notebookId: notebookId,
      annotationId: null,
      text: clean,
      translation: translation,
      note: note,
      chapterId: chapterId,
      startOffset: 0,
      endOffset: 0,
      createdAt: DateTime.parse(now),
    );
  }

  /// 删除一个笔记本（软删）：笔记本自身与其全部条目打 `deleted_at`。
  ///
  /// 条目上的标签（`notebook_tags`）与关联（`notebook_links`，包括自己发出
  /// 的与指向这些条目的）直接硬删——这两张表没有 `deleted_at` 列，留着会
  /// 变成指向不可见条目的孤儿行。原文标注 `annotations` 保留：划线仍留在
  /// 书里，只是不再归属这个笔记本（与 [deleteEntry] 的口径一致）。
  /// 整个清理在一个事务里完成；id 不存在或已删除时是空操作。
  Future<void> deleteNotebook(String notebookId) async {
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> existing = await txn.query(
        'notebooks',
        columns: <String>['id'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[notebookId],
        limit: 1,
      );
      if (existing.isEmpty) {
        return;
      }
      // 已软删的旧条目也一起清理标签/关联，避免孤儿行。
      final List<Map<String, Object?>> entries = await txn.query(
        'notebook_entries',
        columns: <String>['id'],
        where: 'notebook_id = ?',
        whereArgs: <Object?>[notebookId],
      );
      final List<String> entryIds = entries
          .map((Map<String, Object?> row) => row['id']! as String)
          .toList(growable: false);
      for (final List<String> chunk in _chunks(entryIds)) {
        final String marks = List<String>.filled(chunk.length, '?').join(',');
        await txn.rawDelete(
          'DELETE FROM notebook_tags WHERE entry_id IN ($marks)',
          chunk,
        );
        await txn.rawDelete(
          'DELETE FROM notebook_links '
          'WHERE from_entry_id IN ($marks) OR to_entry_id IN ($marks)',
          <Object?>[...chunk, ...chunk],
        );
      }
      await txn.update(
        'notebook_entries',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'notebook_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[notebookId],
      );
      await txn.update(
        'notebooks',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[notebookId],
      );
    });
  }

  /// 笔记本条目，按书中位置排序。
  ///
  /// 章节 ID 是随机 hex，直接按 `chapter_id` 排会变成随机序；
  /// 这里 JOIN `chapters.idx` 取真实章节次序，缺章节的行排到最后。
  Future<List<NotebookEntry>> entriesOf(String notebookId) async {
    final List<Map<String, Object?>> rows = await database.rawQuery(
      '''
      SELECT e.*, c.title AS chapter_title, b.title AS book_title, n.book_id AS notebook_book_id,
             a.type AS annotation_type, a.color AS annotation_color
      FROM notebook_entries e
      LEFT JOIN chapters c ON c.id = e.chapter_id
      LEFT JOIN notebooks n ON n.id = e.notebook_id
      LEFT JOIN books b ON b.id = n.book_id
      LEFT JOIN annotations a ON a.id = e.annotation_id
      WHERE e.notebook_id = ? AND e.deleted_at IS NULL
      ORDER BY COALESCE(c.idx, 2147483647) ASC, e.start_offset ASC, e.created_at ASC
    ''',
      <Object?>[notebookId],
    );
    return rows.map(NotebookEntry.fromRow).toList(growable: false);
  }

  /// 全库每本书的标注数（书架角标用，一次 GROUP BY，避免逐本查）。
  ///
  /// 与 [countOfBook] 用同一套幽灵注释过滤，书架数字不会把空注释算进去。
  Future<Map<String, int>> annotationCountsByBook() async {
    final List<Map<String, Object?>> rows = await database.rawQuery('''
      SELECT book_id, COUNT(*) AS c
      FROM annotations
      WHERE deleted_at IS NULL AND $_notGhostNote
      GROUP BY book_id
    ''');
    return <String, int>{
      for (final Map<String, Object?> row in rows)
        row['book_id']! as String: (row['c'] as int?) ?? 0,
    };
  }

  /// 重命名笔记本；改过名之后不再跟随书名。
  Future<void> renameNotebook(String notebookId, String name) async {
    final String clean = name.trim();
    if (clean.isEmpty) {
      return;
    }
    await database.update(
      'notebooks',
      <String, Object?>{
        'name': clean,
        'auto_named': 0,
        'updated_at': _iso(clock.now()),
      },
      where: 'id = ?',
      whereArgs: <Object?>[notebookId],
    );
  }

  /// 书改名后，仍处于「自动同名」的笔记本跟着改。
  Future<void> syncNotebookName(String bookId, String title) async {
    final String clean = title.trim();
    if (clean.isEmpty) {
      return;
    }
    await database.update(
      'notebooks',
      <String, Object?>{'name': clean, 'updated_at': _iso(clock.now())},
      where: 'book_id = ? AND auto_named = 1',
      whereArgs: <Object?>[bookId],
    );
  }

  /// 单条 SQL 里最多带多少个 id。
  ///
  /// Android 8/9 自带 SQLite 的 `SQLITE_MAX_VARIABLE_NUMBER` 是 999，而这里每条
  /// 语句固定占 2 个参数；全选删除一本 1000+ 条笔记的笔记本会直接报
  /// `too many SQL variables`。400 条一批留足余量，桌面端（32766）也不受影响。
  static const int _idsPerStatement = 400;

  static Iterable<List<String>> _chunks(List<String> ids) sync* {
    for (int start = 0; start < ids.length; start += _idsPerStatement) {
      final int end = start + _idsPerStatement;
      yield ids.sublist(start, end > ids.length ? ids.length : end);
    }
  }

  /// 批量软删除条目：有标注的连同标注一起删，事务内一次完成。
  ///
  /// 大列表按 [_idsPerStatement] 分块，避免超过旧版 SQLite 的绑定参数上限。
  Future<void> deleteEntries(List<String> entryIds) async {
    if (entryIds.isEmpty) {
      return;
    }
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      for (final List<String> chunk in _chunks(entryIds)) {
        final String marks = List<String>.filled(chunk.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE annotations SET deleted_at = ?, updated_at = ? '
          'WHERE id IN (SELECT annotation_id FROM notebook_entries '
          'WHERE id IN ($marks) AND annotation_id IS NOT NULL)',
          <Object?>[now, now, ...chunk],
        );
        await txn.rawUpdate(
          'UPDATE notebook_entries SET deleted_at = ?, updated_at = ? '
          'WHERE id IN ($marks)',
          <Object?>[now, now, ...chunk],
        );
        await txn.rawUpdate(
          'UPDATE notebooks SET updated_at = ? WHERE id IN '
          '(SELECT DISTINCT notebook_id FROM notebook_entries '
          'WHERE id IN ($marks))',
          <Object?>[now, ...chunk],
        );
      }
    });
  }

  /// 撤销批量删除：条目与它对应的标注一起恢复。
  Future<void> restoreEntries(List<String> entryIds) async {
    if (entryIds.isEmpty) {
      return;
    }
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      for (final List<String> chunk in _chunks(entryIds)) {
        final String marks = List<String>.filled(chunk.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE annotations SET deleted_at = NULL, updated_at = ? '
          'WHERE id IN (SELECT annotation_id FROM notebook_entries '
          'WHERE id IN ($marks) AND annotation_id IS NOT NULL)',
          <Object?>[now, ...chunk],
        );
        await txn.rawUpdate(
          'UPDATE notebook_entries SET deleted_at = NULL, updated_at = ? '
          'WHERE id IN ($marks)',
          <Object?>[now, ...chunk],
        );
        await txn.rawUpdate(
          'UPDATE notebooks SET updated_at = ? WHERE id IN '
          '(SELECT DISTINCT notebook_id FROM notebook_entries '
          'WHERE id IN ($marks))',
          <Object?>[now, ...chunk],
        );
      }
    });
  }

  /// 某本书的笔记本（没有则返回 null）。
  Future<Notebook?> notebookOfBook(String bookId) async {
    final List<Map<String, Object?>> rows = await database.query(
      'notebooks',
      where: 'book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[bookId],
      limit: 1,
    );
    return rows.isEmpty ? null : Notebook.fromRow(rows.first);
  }

  /// 软删除一条笔记条目（不动原文标注时用）。
  Future<void> deleteEntry(String entryId) async {
    final String now = _iso(clock.now());
    await database.transaction((Transaction txn) async {
      final List<Map<String, Object?>> rows = await txn.query(
        'notebook_entries',
        columns: <String>['notebook_id'],
        where: 'id = ?',
        whereArgs: <Object?>[entryId],
        limit: 1,
      );
      await txn.update(
        'notebook_entries',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[entryId],
      );
      if (rows.isNotEmpty) {
        await _touchNotebook(txn, rows.first['notebook_id']! as String, now);
      }
    });
  }

  /// 条目变动后把所属笔记本顶到列表前面。
  Future<void> _touchNotebook(
    DatabaseExecutor executor,
    String notebookId,
    String now,
  ) {
    return executor.update(
      'notebooks',
      <String, Object?>{'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[notebookId],
    );
  }

  /// 让一条划线的笔记本条目与本次 [createAnnotation] 的归属参数保持一致。
  ///
  /// - `addToNotebook == false`：不写条目；旧条目（若曾入过本）软删并刷新原本。
  /// - 否则先解析目标本（显式 [notebookId] 优先，缺省回到本书自动同名本）：
  ///   没有有效条目就新建一条；有就更新第一条并把 `notebook_id` 改成目标本
  ///   （同一目标即就地更新）。旧本若不同也刷新 `updated_at`，目标本顶到最前。
  /// - 同一标注若有多条有效条目（异常旧数据），只留第一条，其余软删。
  Future<void> _syncHighlightEntry(
    Transaction txn, {
    required String annotationId,
    required Book book,
    required String chapterId,
    required String selected,
    required int start,
    required int end,
    required String? noteText,
    required String now,
    required String? notebookId,
    required bool addToNotebook,
  }) async {
    final List<Map<String, Object?>> entries = await txn.query(
      'notebook_entries',
      columns: <String>['id', 'notebook_id'],
      where: 'annotation_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[annotationId],
      orderBy: 'created_at ASC, id ASC',
    );
    if (!addToNotebook) {
      // 只保存标注本身：命中的旧条目要撤掉，不能留在原来的笔记本里。
      for (final Map<String, Object?> entry in entries) {
        await txn.update(
          'notebook_entries',
          <String, Object?>{'deleted_at': now, 'updated_at': now},
          where: 'id = ?',
          whereArgs: <Object?>[entry['id']],
        );
        await _touchNotebook(txn, entry['notebook_id']! as String, now);
      }
      return;
    }
    final String targetId = await _entryNotebookId(
      txn,
      book,
      now,
      notebookId: notebookId,
    );
    final String hash = TextAnchor.hashText(selected);
    if (entries.isEmpty) {
      await txn.insert('notebook_entries', <String, Object?>{
        'id': Id.next('entry'),
        'notebook_id': targetId,
        'annotation_id': annotationId,
        'text': selected,
        'translation': null,
        'note': noteText,
        'chapter_id': chapterId,
        'start_offset': start,
        'end_offset': end,
        'text_hash': hash,
        'created_at': now,
        'updated_at': now,
      });
      await _touchNotebook(txn, targetId, now);
      return;
    }
    final Map<String, Object?> first = entries.first;
    final String oldEntryId = first['id']! as String;
    await txn.update(
      'notebook_entries',
      <String, Object?>{
        'notebook_id': targetId,
        'text': selected,
        'note': noteText,
        'chapter_id': chapterId,
        'start_offset': start,
        'end_offset': end,
        'text_hash': hash,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[oldEntryId],
    );
    for (final Map<String, Object?> extra in entries.skip(1)) {
      await txn.update(
        'notebook_entries',
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[extra['id']],
      );
    }
    // 只有目标本刷新 `updated_at`：搬走 / 清掉的旧本不跟着刷新，否则它会
    // 和目标本同一时间戳，列表排序仍然可能把旧本排在前面，谈不上「顶置」。
    await _touchNotebook(txn, targetId, now);
  }

  /// 本次划线条目该落到哪个笔记本。显式指定时必须是未删除的已有本。
  Future<String> _entryNotebookId(
    Transaction txn,
    Book book,
    String now, {
    String? notebookId,
  }) async {
    if (notebookId == null) {
      return _ensureNotebook(txn, book, now);
    }
    final List<Map<String, Object?>> rows = await txn.query(
      'notebooks',
      columns: <String>['id'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[notebookId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw ArgumentError.value(notebookId, 'notebookId', '笔记本不存在或已删除');
    }
    return notebookId;
  }

  Future<String> _ensureNotebook(Transaction txn, Book book, String now) async {
    final List<Map<String, Object?>> existing = await txn.query(
      'notebooks',
      columns: <String>['id'],
      where: 'book_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[book.id],
      // 自动同名本优先；没有时沿用书下最早的那个本（改过名的自动本
      // auto_named 已变 0，但仍是这本书的笔记本，不能另起一个新同名本）。
      orderBy: 'auto_named DESC, created_at ASC, id ASC',
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return existing.first['id']! as String;
    }
    final String id = Id.next('notebook');
    await txn.insert('notebooks', <String, Object?>{
      'id': id,
      'name': book.title,
      'book_id': book.id,
      'auto_named': 1,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  /// 下一个角标序号：取书内未删除注释的最大序号 +1。
  ///
  /// 不直接信任 `MAX()`：旧库可能因并发或手工数据出现重复序号，所以把
  /// 已用序号读出来再显式找空位，保证新分配的号在本内绝不重复。
  /// 已软删的注释不占号，序号可以复用。
  Future<int> _nextMarkerIndex(Transaction txn, String bookId) async {
    final List<Map<String, Object?>> rows = await txn.rawQuery(
      'SELECT marker_index FROM annotations '
      'WHERE book_id = ? AND deleted_at IS NULL AND marker_index IS NOT NULL',
      <Object?>[bookId],
    );
    final Set<int> used = <int>{};
    for (final Map<String, Object?> row in rows) {
      final Object? value = row['marker_index'];
      if (value is int) {
        used.add(value);
      }
    }
    int candidate = 1;
    for (final int value in used) {
      if (value >= candidate) {
        candidate = value + 1;
      }
    }
    while (used.contains(candidate)) {
      candidate++;
    }
    return candidate;
  }

  String _iso(DateTime time) => time.toUtc().toIso8601String();
}
