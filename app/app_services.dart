import 'dart:ffi';
import 'dart:io';

import 'package:dogearpage/core/dict/dict_provider.dart';
import 'package:dogearpage/core/dict/lookup_repository.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/library/bookmark_repository.dart';
import 'package:dogearpage/core/library/notebook_meta_repository.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/library/shelf_category_repository.dart';
import 'package:dogearpage/core/library/vocab_repository.dart';
import 'package:dogearpage/core/library/web_bookmark_repository.dart';
import 'package:dogearpage/core/resources/resource_pack.dart';
import 'package:dogearpage/core/stats/reading_stats_repository.dart';
import 'package:dogearpage/core/storage/app_paths.dart';
import 'package:dogearpage/core/storage/backup_service.dart';
import 'package:dogearpage/core/storage/migrations.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/core/storage/settings_store.dart';
import 'package:dogearpage/core/translate/translator.dart';
import 'package:dogearpage/core/utils/app_log.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqlite3/open.dart';

/// 应用运行期的服务容器。
///
/// 只在启动时构建一次，通过 `AppScope` 向下传递；
/// 不做全局可变单例，测试可以注入内存存储。
class AppServices {
  AppServices({
    required this.paths,
    required this.settings,
    required this.clock,
    this.books,
    this.annotations,
    this.vocab,
    this.reviewCards,
    this.bookmarks,
    this.dict,
    this.lookups,
    this.translate,
    this.packs,
    this.packInstaller,
    this.backup,
    this.stats,
    this.notebookMeta,
    this.shelf,
    this.webBookmarks,
  });

  final AppPaths paths;
  final SettingsRepository settings;
  final Clock clock;

  /// 书库。界面测试可置空，页面按"没有书库"处理而不是去碰真实数据库。
  final BookRepository? books;

  /// 标注与笔记本。同上，测试可置空。
  final AnnotationRepository? annotations;

  /// 生词内容（词条、出处、释义）。同上，测试可置空。
  final VocabRepository? vocab;

  /// 卡片与调度：复习的唯一入口。同上，测试可置空。
  final ReviewCardRepository? reviewCards;

  /// 书签。同上，测试可置空。
  final BookmarkRepository? bookmarks;

  /// 内置词典。测试或未装词典时为空，界面按"查不到"处理。
  final DictProvider? dict;

  /// 查词缓存与正文标记。同上，测试可置空。
  final LookupRepository? lookups;

  /// 翻译入口。默认接免费公共接口，离线模型包后续接同一个接口。
  final TranslateService? translate;

  /// 可选资源包的安装记录。
  final ResourcePackRepository? packs;

  /// 可选资源包下载器。
  final PackInstaller? packInstaller;

  /// 备份导出 / 恢复 / 清缓存。
  final BackupService? backup;

  /// 阅读统计。
  final ReadingStatsRepository? stats;

  /// 笔记标签与关联。
  final NotebookMetaRepository? notebookMeta;

  /// 书架分类。测试可置空，页面按"没有分类"处理。
  final ShelfCategoryRepository? shelf;

  /// 浏览器收藏夹。测试可置空，此时浏览器面板不显示收藏入口。
  final WebBookmarkRepository? webBookmarks;

  /// 打开数据目录、迁移数据库、载入设置。
  ///
  /// 平台差异收在这里：安卓走 `sqflite`（系统 SQLite），
  /// Windows / Linux 走 `sqflite_common_ffi` + 随包分发的 sqlite 动态库。
  static Future<AppServices> initialize({
    DatabaseFactory? factory,
    AppPaths? paths,
    Clock clock = const SystemClock(),
  }) async {
    final AppPaths resolved = paths ?? await AppPaths.resolve();
    await resolved.ensureCreated();
    final DatabaseFactory dbFactory = factory ?? defaultFactoryForPlatform();
    // 恢复备份时新库先落成待替换文件；必须在打开连接前换上去，
    // 否则旧 WAL 会回放到新库、旧页缓存继续写。换库前先只读校验能打开.
    await applyPendingRestore(resolved, factory: dbFactory);
    // 迁移是破坏性操作：先留一份旧版本快照，失败也不阻塞迁移。
    try {
      await _snapshotBeforeMigration(
        paths: resolved,
        factory: dbFactory,
        clock: clock,
      );
    } catch (error) {
      AppLog.warn('迁移前快照失败，继续启动：$error');
    }
    final Database database = await openAppDatabase(
      factory: dbFactory,
      path: resolved.databaseFile.path,
      clock: clock,
    );
    final ResourcePackRepository packsPre = ResourcePackRepository(
      database: database,
      clock: clock,
    );
    String? dictPackPath;
    try {
      for (final ResourcePackRecord record in await packsPre.list()) {
        if (record.isInstalled &&
            record.kind == ResourcePackKind.dictionary &&
            record.localPath != null) {
          dictPackPath = record.localPath;
          break;
        }
      }
    } catch (_) {
      // 记录读不出来就用随包词典。
    }
    final SettingsRepository settings = SettingsRepository(
      store: SqliteSettingsStore(database),
      clock: clock,
    );
    await settings.load();
    final LookupRepository lookups = LookupRepository(
      database: database,
      clock: clock,
    );
    final ResourcePackRepository packs = ResourcePackRepository(
      database: database,
      clock: clock,
    );
    final ReviewCardRepository reviewCards = ReviewCardRepository(
      database: database,
      clock: clock,
    );
    final BookRepository books = BookRepository(
      database: database,
      clock: clock,
      paths: resolved,
    );
    // 回收半成品目录：导入中断或进程被杀时 books/ 下会留下没有记录的目录。
    try {
      await books.cleanupOrphanBookDirectories();
    } catch (_) {
      // 清理失败不阻塞启动。
    }
    // 回收站 30 天到期：先删文件再删行，失败不阻塞启动。
    try {
      await books.purgeExpired();
    } catch (_) {
      // 下次启动再试。
    }
    return AppServices(
      paths: resolved,
      settings: settings,
      clock: clock,
      books: books,
      annotations: AnnotationRepository(
        database: database,
        clock: clock,
        // 条目内容改了要同步句子卡快照，所以标注仓储要能摸到卡片仓储。
        cards: reviewCards,
      ),
      vocab: VocabRepository(
        database: database,
        clock: clock,
        cards: reviewCards,
      ),
      reviewCards: reviewCards,
      bookmarks: BookmarkRepository(database: database, clock: clock),
      dict: DictProvider(
        factory: dbFactory,
        paths: resolved,
        overridePath: dictPackPath,
      ),
      lookups: lookups,
      stats: ReadingStatsRepository(database: database, clock: clock),
      notebookMeta: NotebookMetaRepository(database: database, clock: clock),
      shelf: ShelfCategoryRepository(database: database, clock: clock),
      webBookmarks: WebBookmarkRepository(database: database, clock: clock),
      backup: BackupService(paths: resolved, database: database, clock: clock),
      packs: packs,
      packInstaller: PackInstaller(
        repository: packs,
        targetDirectory: resolved.resourcesDirectory,
      ),
      translate: TranslateService(
        translator: MyMemoryTranslator(),
        targetLang: 'zh',
        cache: lookups,
        // 来源与目标语言都在用到时现取，用户改完设置不用重启。
        translatorProvider: () => translatorFor(
          provider: settings.get(SettingsKeys.translateProvider),
          apiKey: settings.get(SettingsKeys.translateApiKey),
          region: settings.get(SettingsKeys.translateRegion),
          sourceLang: 'en',
        ),
        targetLangProvider: () =>
            settings.get(SettingsKeys.translateTarget).code,
      ),
    );
  }

  /// 迁移前给旧库留一份快照。
  ///
  /// 只在 `user_version < currentSchemaVersion` 时执行；快照用 `VACUUM INTO`
  /// 生成一致副本（会带上 WAL 里尚未 checkpoint 的数据），失败时退回复制主库
  /// 文件。任何失败都只 `AppLog.warn`，不阻挡后面的迁移。
  static Future<File?> _snapshotBeforeMigration({
    required AppPaths paths,
    required DatabaseFactory factory,
    required Clock clock,
  }) async {
    final File database = paths.databaseFile;
    if (!await database.exists()) {
      return null;
    }
    // 0 字节或明显不是 SQLite 的文件不碰，交给 migrate 自己报错。
    if (await database.length() < 100) {
      return null;
    }

    Database? probe;
    try {
      // 读写连接而不是只读：VACUUM INTO 不可用时，先 checkpoint WAL 再复制，
      // 否则崩溃残留的 WAL 数据不会进快照。这里不传 version，不会触发迁移。
      probe = await factory.openDatabase(
        database.path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      final List<Map<String, Object?>> rows = await probe.rawQuery(
        'PRAGMA user_version',
      );
      final Object? raw = rows.isEmpty ? null : rows.first.values.first;
      final int version = raw is int ? raw : 0;
      if (version >= currentSchemaVersion) {
        return null;
      }

      await paths.backupsDirectory.create(recursive: true);
      final String stamp = _snapshotStamp(clock.now());
      File target = File(
        p.join(paths.backupsDirectory.path, 'pre-migrate-$version-$stamp.db'),
      );
      int suffix = 2;
      while (await target.exists()) {
        target = File(
          p.join(
            paths.backupsDirectory.path,
            'pre-migrate-$version-$stamp-$suffix.db',
          ),
        );
        suffix++;
      }

      try {
        // 路径里可能有引号；SQLite 字符串字面量用两个单引号转义。
        final String escaped = target.path.replaceAll("'", "''");
        await probe.execute("VACUUM INTO '$escaped'");
        if (!await target.exists() || await target.length() < 100) {
          throw StateError('VACUUM INTO 没有生成有效快照');
        }
      } catch (error) {
        AppLog.warn('迁移前快照 VACUUM 失败，改用文件复制：$error');
        try {
          // 复制主库前把 WAL 落回主文件，避免快照缺最近一次写入。
          try {
            await probe.rawQuery('PRAGMA wal_checkpoint(FULL)');
          } catch (checkpointError) {
            AppLog.warn('迁移前快照 checkpoint 失败：$checkpointError');
          }
          if (await target.exists()) {
            await target.delete();
          }
          await database.copy(target.path);
        } catch (copyError) {
          try {
            if (await target.exists()) {
              await target.delete();
            }
          } catch (_) {
            // 半成品快照不影响旧库。
          }
          throw StateError('迁移前快照复制失败：$copyError');
        }
      }
      AppLog.info('已生成迁移前快照：${target.path}');
      return target;
    } catch (error) {
      AppLog.warn('迁移前快照失败，继续迁移：$error');
      return null;
    } finally {
      try {
        await probe?.close();
      } catch (_) {
        // 只读探针关闭失败不影响迁移。
      }
    }
  }

  static String _snapshotStamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }

  /// 测试用：注入内存设置与临时目录，书库与标注默认不提供。
  factory AppServices.forTesting({
    required AppPaths paths,
    SettingsRepository? settings,
    BookRepository? books,
    AnnotationRepository? annotations,
    VocabRepository? vocab,
    ReviewCardRepository? reviewCards,
    BookmarkRepository? bookmarks,
    DictProvider? dict,
    LookupRepository? lookups,
    TranslateService? translate,
    ResourcePackRepository? packs,
    PackInstaller? packInstaller,
    BackupService? backup,
    ReadingStatsRepository? stats,
    NotebookMetaRepository? notebookMeta,
    ShelfCategoryRepository? shelf,
    WebBookmarkRepository? webBookmarks,
    Clock clock = const SystemClock(),
  }) {
    return AppServices(
      paths: paths,
      settings:
          settings ??
          SettingsRepository(store: MemorySettingsStore(), clock: clock),
      clock: clock,
      books: books,
      annotations: annotations,
      vocab: vocab,
      reviewCards: reviewCards,
      bookmarks: bookmarks,
      dict: dict,
      lookups: lookups,
      translate: translate,
      packs: packs,
      packInstaller: packInstaller,
      backup: backup,
      stats: stats,
      notebookMeta: notebookMeta,
      shelf: shelf,
      webBookmarks: webBookmarks,
    );
  }

  /// 关闭设置存储（内部会关闭数据库）。
  Future<void> dispose() => settings.close();

  /// 按平台挑数据库实现：桌面走 ffi，移动端走平台 SQLite。
  ///
  /// Windows 上 sqlite3 动态库随应用目录分发（`sqlite3.dll`），
  /// 找不到时回落到系统查找路径；这样不依赖联网拉 sqlite 源码编译。
  static DatabaseFactory defaultFactoryForPlatform() {
    if (Platform.isWindows || Platform.isLinux) {
      if (Platform.isWindows) {
        final String dll = p.join(
          p.dirname(Platform.resolvedExecutable),
          'sqlite3.dll',
        );
        if (File(dll).existsSync()) {
          open.overrideFor(
            OperatingSystem.windows,
            () => DynamicLibrary.open(dll),
          );
        }
      }
      sqfliteFfiInit();
      return databaseFactoryFfi;
    }
    return databaseFactory;
  }
}
