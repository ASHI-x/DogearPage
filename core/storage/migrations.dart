import 'package:dogearpage/core/utils/clock.dart';
import 'package:sqflite/sqflite.dart';

/// 一次结构迁移。迁移脚本只增不改：已发布的版本永不修改，只追加新条目。
class Migration {
  const Migration({required this.version, required this.statements});

  /// 目标 schema 版本，从 1 开始连续递增。
  final int version;

  /// 该版本要执行的 SQL。
  final List<String> statements;
}

/// 迁移表。新增结构变更时在末尾追加，不得修改既有条目。
const List<Migration> appMigrations = <Migration>[
  Migration(
    version: 1,
    statements: <String>[
      // 书。软删除保留 30 天可恢复。
      '''
      CREATE TABLE books (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        author TEXT,
        lang TEXT,
        cover_path TEXT,
        source TEXT,
        format TEXT,
        chapter_count INTEGER NOT NULL DEFAULT 0,
        word_count INTEGER NOT NULL DEFAULT 0,
        progress_percent REAL NOT NULL DEFAULT 0,
        draft INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        last_read_at TEXT,
        deleted_at TEXT
      )
      ''',
      // 章节。content_ref 指向数据目录里的正文文件，正文不进数据库。
      '''
      CREATE TABLE chapters (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id),
        idx INTEGER NOT NULL,
        title TEXT,
        content_ref TEXT NOT NULL,
        char_offset INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE INDEX idx_chapters_book ON chapters(book_id, idx)',
      // 标注：划线或备注。一个选区只有一个标签，改标签即改色。
      '''
      CREATE TABLE annotations (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id),
        chapter_id TEXT NOT NULL REFERENCES chapters(id),
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        selected_text TEXT NOT NULL,
        text_hash TEXT NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('highlight', 'note')),
        color TEXT,
        label TEXT,
        note_text TEXT,
        marker_index INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE INDEX idx_annotations_book_chapter ON annotations(book_id, chapter_id)',
      // 笔记本：每本书一个，自动同名。
      '''
      CREATE TABLE notebooks (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        book_id TEXT REFERENCES books(id),
        auto_named INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE INDEX idx_notebooks_book ON notebooks(book_id)',
      // 笔记本条目：原文句 + 译文 + 条目备注 + 位置锚点。
      '''
      CREATE TABLE notebook_entries (
        id TEXT PRIMARY KEY,
        notebook_id TEXT NOT NULL REFERENCES notebooks(id),
        annotation_id TEXT REFERENCES annotations(id),
        text TEXT NOT NULL,
        translation TEXT,
        note TEXT,
        chapter_id TEXT NOT NULL,
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        text_hash TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE INDEX idx_entries_notebook ON notebook_entries(notebook_id)',
      // 书签：位置标记，与划线、备注、生词互相独立。
      '''
      CREATE TABLE bookmarks (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id),
        chapter_id TEXT NOT NULL REFERENCES chapters(id),
        char_offset INTEGER NOT NULL,
        text_hash TEXT NOT NULL,
        first_sentence TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE INDEX idx_bookmarks_book ON bookmarks(book_id, chapter_id)',
      // 设置：全局唯一一份定义，默认值在代码里（SettingsKeys），不写进库。
      '''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''',
      // 单书覆盖：按 key 逐项覆盖，不整组替换。
      '''
      CREATE TABLE book_settings (
        book_id TEXT NOT NULL REFERENCES books(id),
        key TEXT NOT NULL,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (book_id, key)
      )
      ''',
    ],
  ),
  Migration(
    version: 2,
    statements: <String>[
      // 阅读位置：一本书一条，锚点为章节 ID + 字符偏移 + 文本哈希（见策划书 6.9.1）。
      // 进度另有 books.progress_percent 供书架展示，两者职责分开。
      '''
      CREATE TABLE reading_positions (
        book_id TEXT PRIMARY KEY REFERENCES books(id),
        chapter_id TEXT NOT NULL REFERENCES chapters(id),
        char_offset INTEGER NOT NULL DEFAULT 0,
        text_hash TEXT NOT NULL DEFAULT '',
        percent REAL NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_reading_positions_chapter ON reading_positions(chapter_id)',
    ],
  ),
  Migration(
    version: 3,
    statements: <String>[
      // 生词库：全局一个，按 term + 词性 + 语言去重（见 8.4.1）。
      '''
      CREATE TABLE vocab (
        id TEXT PRIMARY KEY,
        term TEXT NOT NULL,
        lemma TEXT,
        reading TEXT,
        lang TEXT NOT NULL DEFAULT 'en',
        pos TEXT NOT NULL DEFAULT '',
        meanings TEXT,
        source_book_id TEXT,
        state TEXT NOT NULL DEFAULT 'new',
        lookup_count INTEGER NOT NULL DEFAULT 0,
        first_lookup_at TEXT,
        last_lookup_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT
      )
      ''',
      'CREATE UNIQUE INDEX idx_vocab_term ON vocab(term, pos, lang)',
      // 生词出处：一句话 + 位置锚点，复习时反查（见 8.5）。
      '''
      CREATE TABLE vocab_sources (
        id TEXT PRIMARY KEY,
        vocab_id TEXT NOT NULL REFERENCES vocab(id),
        sentence_text TEXT NOT NULL,
        translation TEXT,
        book_id TEXT NOT NULL,
        chapter_id TEXT NOT NULL,
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        text_hash TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_vocab_sources_vocab ON vocab_sources(vocab_id)',
      // 复习状态：本地按日志重算，同步时只同步 review_log（见 3.4.4）。
      '''
      CREATE TABLE review_state (
        vocab_id TEXT PRIMARY KEY REFERENCES vocab(id),
        stability REAL NOT NULL DEFAULT 0,
        difficulty REAL NOT NULL DEFAULT 0,
        reps INTEGER NOT NULL DEFAULT 0,
        lapses INTEGER NOT NULL DEFAULT 0,
        last_review_at TEXT,
        due_at TEXT,
        updated_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_review_state_due ON review_state(due_at)',
      // 复习日志：追加型，评分与间隔留痕。
      '''
      CREATE TABLE review_log (
        id TEXT PRIMARY KEY,
        vocab_id TEXT NOT NULL REFERENCES vocab(id),
        rating INTEGER NOT NULL,
        reviewed_at TEXT NOT NULL,
        elapsed_ms INTEGER,
        interval_days INTEGER NOT NULL DEFAULT 0
      )
      ''',
      'CREATE INDEX idx_review_log_vocab ON review_log(vocab_id, reviewed_at)',
    ],
  ),
  Migration(
    version: 4,
    statements: <String>[
      // 查词/翻译缓存：同一词句二次查询直接命中（见《策划书》7.4）。
      // body 存已经排好版的纯文本，来源固定为 dict / offline / ai 三者之一。
      '''
      CREATE TABLE translation_cache (
        id TEXT PRIMARY KEY,
        scope TEXT NOT NULL,
        cache_key TEXT NOT NULL,
        source TEXT NOT NULL,
        body TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''',
      'CREATE UNIQUE INDEX idx_translation_cache_key '
          'ON translation_cache(scope, cache_key)',
      // 正文标记：翻过的词句在正文里能认出来（见《策划书》7.5）。
      // 位置按「章节 id + 字符区间」锚定，与标注同一套规则。
      '''
      CREATE TABLE translation_marks (
        id TEXT PRIMARY KEY,
        book_id TEXT NOT NULL REFERENCES books(id),
        chapter_id TEXT NOT NULL REFERENCES chapters(id),
        scope TEXT NOT NULL,
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        created_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_translation_marks_chapter '
          'ON translation_marks(chapter_id, start_offset)',
    ],
  ),
  Migration(
    version: 5,
    statements: <String>[
      // 复习日志带上"复习前"的快照，撤销上一张时按快照原样还原（见《策划书》8.4）。
      // 第一次复习的词没有前态，快照全为 NULL，撤销时删掉 review_state 行即可。
      'ALTER TABLE review_log ADD COLUMN prev_state TEXT',
      'ALTER TABLE review_log ADD COLUMN prev_stability REAL',
      'ALTER TABLE review_log ADD COLUMN prev_difficulty REAL',
      'ALTER TABLE review_log ADD COLUMN prev_reps INTEGER',
      'ALTER TABLE review_log ADD COLUMN prev_lapses INTEGER',
      'ALTER TABLE review_log ADD COLUMN prev_last_review_at TEXT',
      'ALTER TABLE review_log ADD COLUMN prev_due_at TEXT',
    ],
  ),
  Migration(
    version: 6,
    statements: <String>[
      // 可选资源包（字体 / 词典 / 翻译模型 / OCR）的安装记录。
      // 文件本身落在数据目录里，这里只记状态与路径，删库不影响已下载文件。
      '''
      CREATE TABLE resource_packs (
        id TEXT PRIMARY KEY,
        pack_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        state TEXT NOT NULL,
        local_path TEXT,
        installed_at TEXT,
        error TEXT,
        updated_at TEXT NOT NULL
      )
      ''',
      'CREATE UNIQUE INDEX idx_resource_packs_pack ON resource_packs(pack_id)',
    ],
  ),
  Migration(
    version: 7,
    statements: <String>[
      // 阅读统计：按天累计读过的字符数，进度每前进一点就记一笔。
      '''
      CREATE TABLE reading_stats (
        day TEXT PRIMARY KEY,
        chars INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
      ''',
    ],
  ),
  Migration(
    version: 8,
    statements: <String>[
      // 笔记标签：一条笔记可挂多个标签，标签可复用（同库内去重）。
      '''
      CREATE TABLE notebook_tags (
        id TEXT PRIMARY KEY,
        entry_id TEXT NOT NULL REFERENCES notebook_entries(id),
        tag TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
      ''',
      'CREATE UNIQUE INDEX idx_notebook_tags_entry ON notebook_tags(entry_id, tag)',
      'CREATE INDEX idx_notebook_tags_tag ON notebook_tags(tag)',
      // 笔记关联：可以指向另一条笔记，也可以是一条外部链接。
      '''
      CREATE TABLE notebook_links (
        id TEXT PRIMARY KEY,
        from_entry_id TEXT NOT NULL REFERENCES notebook_entries(id),
        to_entry_id TEXT,
        kind TEXT NOT NULL DEFAULT 'entry',
        label TEXT,
        url TEXT,
        created_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_notebook_links_from ON notebook_links(from_entry_id)',
      'CREATE INDEX idx_notebook_links_to ON notebook_links(to_entry_id)',
    ],
  ),
  Migration(
    version: 9,
    statements: <String>[
      // 书架分类：用户自建，书可归入一个分类或留在未分类。
      '''
      CREATE TABLE shelf_categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''',
      'ALTER TABLE books ADD COLUMN category_id TEXT',
      'CREATE INDEX idx_books_category ON books(category_id)',
    ],
  ),
  Migration(
    version: 10,
    statements: <String>[
      // 条目备注与正文备注分离：note 仍是正文角标的镜像，entry_note 只用于整理。
      // 迁移期 entry_note 留空，用户之后写的内容不再覆盖正文角标。
      'ALTER TABLE notebook_entries ADD COLUMN entry_note TEXT',
      // 同步前提：没有 updated_at 无法做 LWW 比对。
      "ALTER TABLE notebook_tags ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE notebook_links ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''",
      // 跨章排序（JOIN chapters.idx）的辅助索引。
      'CREATE INDEX idx_entries_chapter ON notebook_entries(chapter_id, start_offset)',
    ],
  ),
  Migration(
    version: 11,
    statements: <String>[
      // 卡片层：一个「可回答的问题」。当前只有词卡，句子/语法卡以后直接进来。
      '''
      CREATE TABLE review_card (
        id          TEXT PRIMARY KEY,
        kind        TEXT NOT NULL CHECK (kind IN ('word','sentence','grammar')),
        lang        TEXT NOT NULL DEFAULT 'en',
        ref_type    TEXT NOT NULL,
        ref_id      TEXT,
        exercise    TEXT NOT NULL,
        front       TEXT NOT NULL DEFAULT '',
        back        TEXT NOT NULL DEFAULT '',
        answer      TEXT,
        payload     TEXT,
        created_at  TEXT NOT NULL,
        updated_at  TEXT NOT NULL,
        deleted_at  TEXT
      )
      ''',
      'CREATE INDEX idx_review_card_kind ON review_card(kind, lang)',
      '''
      CREATE UNIQUE INDEX idx_review_card_ref
        ON review_card(ref_type, ref_id, exercise) WHERE deleted_at IS NULL
      ''',
      // 调度层：阶段机 + FSRS 数值。phase 是进度的唯一真源。
      '''
      CREATE TABLE review_sched (
        card_id        TEXT PRIMARY KEY REFERENCES review_card(id),
        phase          TEXT NOT NULL DEFAULT 'new',
        step           INTEGER NOT NULL DEFAULT 0,
        stability      REAL NOT NULL DEFAULT 0,
        difficulty     REAL NOT NULL DEFAULT 0,
        reps           INTEGER NOT NULL DEFAULT 0,
        lapses         INTEGER NOT NULL DEFAULT 0,
        leech          INTEGER NOT NULL DEFAULT 0,
        due_at         TEXT,
        last_review_at TEXT,
        updated_at     TEXT NOT NULL
      )
      ''',
      'CREATE INDEX idx_review_sched_due ON review_sched(phase, due_at)',
      // 日志补两列：撤销按会话、按卡片过滤，不再取全局最后一行。
      'ALTER TABLE review_log ADD COLUMN card_id TEXT',
      'ALTER TABLE review_log ADD COLUMN session_id TEXT',
      // 撤销要还原阶段与学习步，旧快照只存了 vocab.state。
      'ALTER TABLE review_log ADD COLUMN prev_phase TEXT',
      'ALTER TABLE review_log ADD COLUMN prev_step INTEGER',
      'ALTER TABLE review_log ADD COLUMN prev_leech INTEGER',
      // 回填：每个未删除的生词一张「认词」卡，id 由 vocab.id 推导，可重复执行。
      '''
      INSERT INTO review_card
        (id, kind, lang, ref_type, ref_id, exercise, front, back, created_at, updated_at)
      SELECT 'card_' || v.id, 'word', COALESCE(v.lang, 'en'), 'vocab', v.id, 'recognize',
             v.term, COALESCE(v.meanings, ''), v.created_at, v.updated_at
      FROM vocab v
      WHERE v.deleted_at IS NULL
      ''',
      // 回填调度：有旧状态的沿用数值，没有的就是新卡。
      '''
      INSERT INTO review_sched
        (card_id, phase, step, stability, difficulty, reps, lapses, leech, due_at, last_review_at, updated_at)
      SELECT 'card_' || v.id,
             CASE WHEN s.vocab_id IS NULL OR s.reps = 0 THEN 'new' ELSE 'review' END,
             0,
             COALESCE(s.stability, 0),
             COALESCE(s.difficulty, 0),
             COALESCE(s.reps, 0),
             COALESCE(s.lapses, 0),
             0,
             s.due_at,
             s.last_review_at,
             COALESCE(s.updated_at, v.updated_at)
      FROM vocab v
      LEFT JOIN review_state s ON s.vocab_id = v.id
      WHERE v.deleted_at IS NULL
      ''',
      // 旧「暂停」语义搬到 phase 上。
      '''
      UPDATE review_sched SET phase = 'suspended'
      WHERE card_id IN (SELECT 'card_' || id FROM vocab WHERE state = 'suspended')
      ''',
      "UPDATE review_log SET card_id = 'card_' || vocab_id WHERE card_id IS NULL",
    ],
  ),
  Migration(
    version: 12,
    statements: <String>[
      // 句子卡等非生词卡没有 vocab 行，旧表的 vocab_id 是 NOT NULL + 外键，
      // 写日志会直接违反约束（0.33.0 点评分报「未预期的错误」）。重建为可空。
      '''
      CREATE TABLE review_log_new (
        id TEXT PRIMARY KEY,
        vocab_id TEXT REFERENCES vocab(id),
        rating INTEGER NOT NULL,
        reviewed_at TEXT NOT NULL,
        elapsed_ms INTEGER,
        interval_days INTEGER NOT NULL DEFAULT 0,
        prev_state TEXT,
        prev_stability REAL,
        prev_difficulty REAL,
        prev_reps INTEGER,
        prev_lapses INTEGER,
        prev_last_review_at TEXT,
        prev_due_at TEXT,
        card_id TEXT,
        session_id TEXT,
        prev_phase TEXT,
        prev_step INTEGER,
        prev_leech INTEGER
      )
      ''',
      '''
      INSERT INTO review_log_new
        (id, vocab_id, rating, reviewed_at, elapsed_ms, interval_days,
         prev_state, prev_stability, prev_difficulty, prev_reps, prev_lapses,
         prev_last_review_at, prev_due_at, card_id, session_id, prev_phase,
         prev_step, prev_leech)
      SELECT id, vocab_id, rating, reviewed_at, elapsed_ms, interval_days,
             prev_state, prev_stability, prev_difficulty, prev_reps, prev_lapses,
             prev_last_review_at, prev_due_at, card_id, session_id, prev_phase,
             prev_step, prev_leech
      FROM review_log
      ''',
      'DROP TABLE review_log',
      'ALTER TABLE review_log_new RENAME TO review_log',
      'CREATE INDEX idx_review_log_vocab ON review_log(vocab_id, reviewed_at)',
      'CREATE INDEX idx_review_log_card ON review_log(card_id, reviewed_at)',
    ],
  ),
  Migration(
    version: 13,
    statements: <String>[
      // 0.36.0 起「备注 ≠ 划线」：备注只在正文显示角标，不再自动进笔记本。
      // 历史上备注也被写成了笔记本条目，这里把那些误收的条目清掉；划线条目保留。
      // notebook 的条目数由查询实时统计，不在这里改 notebooks 行。
      // 先清标签/关联子行：两表外键指向 notebook_entries 且没有级联删除，
      // 备注条目一旦被贴过标签，直接删父行会让整个迁移失败。
      '''
      DELETE FROM notebook_tags
      WHERE entry_id IN (
        SELECT id FROM notebook_entries
        WHERE annotation_id IN (
          SELECT id FROM annotations WHERE type = 'note'
        )
      )
      ''',
      '''
      DELETE FROM notebook_links
      WHERE from_entry_id IN (
        SELECT id FROM notebook_entries
        WHERE annotation_id IN (
          SELECT id FROM annotations WHERE type = 'note'
        )
      ) OR to_entry_id IN (
        SELECT id FROM notebook_entries
        WHERE annotation_id IN (
          SELECT id FROM annotations WHERE type = 'note'
        )
      )
      ''',
      '''
      DELETE FROM notebook_entries
      WHERE annotation_id IN (
        SELECT id FROM annotations WHERE type = 'note'
      )
      ''',
    ],
  ),
  Migration(
    version: 14,
    statements: <String>[
      // 0.39.0 起角标只属于独立注释（type='note'）。历史上给「划线 + 笔记」
      // 也分配过 marker_index，正文会多出划线角标；这里统一清空。
      // 划线的 note_text 保留：它是笔记内容，镜像在 notebook_entries.note。
      "UPDATE annotations SET marker_index = NULL "
          "WHERE type = 'highlight' AND marker_index IS NOT NULL",
    ],
  ),
  Migration(
    version: 15,
    statements: <String>[
      // 0.40.0 收口：句子卡引用的笔记条目可能已被 v13 硬删、或在笔记本里被
      // 软删，卡仍留在 review_card 里继续出题。这里统一软删孤儿句子卡；
      // 保留 review_log / review_sched 行，撤销与统计仍能读到历史。
      '''
      UPDATE review_card
      SET deleted_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
          updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
      WHERE ref_type = 'notebook_entry'
        AND deleted_at IS NULL
        AND NOT EXISTS (
          SELECT 1 FROM notebook_entries e
          WHERE e.id = review_card.ref_id AND e.deleted_at IS NULL
        )
      ''',
      // 首页今日统计按 reviewed_at 扫全表，补索引。
      'CREATE INDEX IF NOT EXISTS idx_review_log_reviewed '
          'ON review_log(reviewed_at)',
      // 幽灵注释：清空后仍留下 type='note' 的空行，正文画 ●、书架也计数。
      // 软删而不是硬删，保留 selected_text 供排查；marker_index 一并清掉。
      '''
      UPDATE annotations
      SET deleted_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
          updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now'),
          marker_index = NULL
      WHERE type = 'note'
        AND deleted_at IS NULL
        AND (note_text IS NULL OR trim(note_text) = '')
      ''',
    ],
  ),
  Migration(
    version: 16,
    statements: <String>[
      // 浏览器收藏夹：按 folder 分组，folder 为空串表示未分类。
      '''
      CREATE TABLE IF NOT EXISTS web_bookmarks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        url TEXT NOT NULL,
        folder TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
      ''',
      'CREATE INDEX IF NOT EXISTS idx_web_bookmarks_folder '
          'ON web_bookmarks(folder, created_at)',
      'CREATE INDEX IF NOT EXISTS idx_web_bookmarks_url '
          'ON web_bookmarks(url)',
    ],
  ),
];

/// 当前代码期望的 schema 版本。
int get currentSchemaVersion => appMigrations.last.version;

/// 打开数据库并执行迁移。
///
/// - 新库：按顺序执行全部迁移；
/// - 旧库：只执行高出版本的迁移，事务内执行，失败回滚；
/// - 库版本高于代码：拒绝启动，避免旧版本写坏新结构。
Future<Database> openAppDatabase({
  required DatabaseFactory factory,
  required String path,
  required Clock clock,
  List<Migration> migrations = appMigrations,
}) async {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: migrations.last.version,
      onConfigure: (Database db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA busy_timeout = 5000');
      },
      onCreate: (Database db, int version) async {
        for (final Migration migration in migrations) {
          for (final String statement in migration.statements) {
            await db.execute(statement);
          }
        }
        await db.execute('PRAGMA user_version = ${migrations.last.version}');
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        for (final Migration migration in migrations) {
          if (migration.version <= oldVersion) {
            continue;
          }
          for (final String statement in migration.statements) {
            await db.execute(statement);
          }
        }
        await db.execute('PRAGMA user_version = $newVersion');
      },
      onDowngrade: (Database db, int oldVersion, int newVersion) {
        // 库比代码新：旧代码不认识新列，继续写只会把数据写坏。
        throw StateError('数据库版本 $oldVersion 高于当前代码支持的 $newVersion，请升级应用。');
      },
      onOpen: (Database db) async {
        // WAL 只在真实文件上生效；内存库忽略失败。
        try {
          await db.execute('PRAGMA journal_mode = WAL');
        } on DatabaseException {
          // 内存数据库不支持 WAL，忽略。
        }
      },
    ),
  );
}
