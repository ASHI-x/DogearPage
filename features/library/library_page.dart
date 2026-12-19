import 'dart:typed_data';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/library/shelf_category_repository.dart';
import 'package:dogearpage/core/stats/reading_stats_repository.dart';
import 'package:dogearpage/core/text/book_format_parser.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_section_header.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/features/library/book_detail_page.dart';
import 'package:dogearpage/features/library/import/book_importer.dart';
import 'package:dogearpage/features/library/import/import_draft_page.dart';
import 'package:dogearpage/features/library/import/ocr_import_page.dart';
import 'package:dogearpage/features/library/import/text_draft_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 「移出分类」在底部菜单里的哨兵值。分类 ID 都以 `shelf_` 开头，不会撞车。
const String _uncategorizedValue = '__uncategorized__';

/// 书架行封面宽度。分隔线缩进要对齐书行文字起点（封面宽 + 间距 12）。
const double _bookCoverWidth = 40;

/// 书架行封面高度。行高按 token 96 档（[AppSizes.listItemCover]），
/// 封面上下一共留 16 的内边距，剩余高度由行内容居中吸收。
const double _bookCoverHeight = 48;

/// 分类名输入对话框：分类管理页与分类 chip 长按重命名共用。
Future<String?> _askCategoryName(
  BuildContext context, {
  required String title,
  String initial = '',
}) async {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final TextEditingController controller = TextEditingController(text: initial);
  final String? result = await showDialog<String>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: ShelfCategoryRepository.maxNameLength,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: l10n.shelfCategoryName),
        onSubmitted: (String value) => Navigator.of(dialogContext).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: Text(l10n.commonConfirm),
        ),
      ],
    ),
  );
  // 对话框退场动画还没结束，输入框仍在监听这个 controller；立刻 dispose
  // 会抛「used after disposed」，短命控制器交给 GC。
  return result;
}

/// 书架：图书馆全量视图。
///
/// 空状态 → 导入；有书 → 分类筛选 + 列表（封面占位、标题、作者/章数、进度）。
/// 长按书籍打开操作菜单：移动到分类 / 删除（软删除，30 天内可恢复）。
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.reloadSignal});

  /// Shell 切回书架时自增的通知；为 null 时页面只在首帧加载。
  final Listenable? reloadSignal;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  BookRepository? _repository;
  ShelfCategoryRepository? _shelf;
  List<Book> _books = const <Book>[];
  List<ShelfCategory> _categories = const <ShelfCategory>[];

  /// 每本书的标注数（书架行尾展示）。
  Map<String, int> _noteCounts = const <String, int>{};

  /// null = 全部；否则为选中的分类 ID。
  String? _selectedCategoryId;

  int _todayChars = 0;
  bool _loading = true;
  bool _failed = false;
  bool _importing = false;
  bool _started = false;

  /// 请求序号：快速切分类时只让最后一次查询落进界面，避免「选 B 显示 A」。
  int _reloadToken = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    widget.reloadSignal?.addListener(_onReloadSignal);
    _repository = AppScope.of(context).books;
    _shelf = AppScope.of(context).shelf;
    _reload();
  }

  @override
  void didUpdateWidget(LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloadSignal != widget.reloadSignal) {
      oldWidget.reloadSignal?.removeListener(_onReloadSignal);
      widget.reloadSignal?.addListener(_onReloadSignal);
    }
  }

  @override
  void dispose() {
    widget.reloadSignal?.removeListener(_onReloadSignal);
    super.dispose();
  }

  /// Shell 发来的「书架重新可见」通知：静默重查，保留筛选与滚动。
  void _onReloadSignal() {
    if (!mounted) {
      return;
    }
    _reload();
  }

  Future<void> _reload() async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final int token = ++_reloadToken;
    final ShelfCategoryRepository? shelf = _shelf;
    final ReadingStatsRepository? stats = AppScope.of(context).stats;
    final String? requested = _selectedCategoryId;
    try {
      // 三条查询并发：分类、书、今日字数互不依赖，串行会白等两轮。
      final List<Object?> results = await Future.wait(<Future<Object?>>[
        shelf?.listCategories() ??
            Future<List<ShelfCategory>>.value(const <ShelfCategory>[]),
        repository.listBooks(categoryId: requested),
        stats?.todayChars() ?? Future<int>.value(0),
        AppScope.of(context).annotations?.annotationCountsByBook() ??
            Future<Map<String, int>>.value(const <String, int>{}),
      ]);
      if (!mounted || token != _reloadToken) {
        return;
      }
      final List<ShelfCategory> categories = results[0]! as List<ShelfCategory>;
      // 选中的分类被删除后回落到「全部」。
      String? selected = requested;
      if (selected != null &&
          !categories.any((ShelfCategory c) => c.id == selected)) {
        selected = null;
      }
      List<Book> books = results[1]! as List<Book>;
      if (selected != requested) {
        // 分类已经没了：刚才按旧分类查出来的结果不能用，重查全部。
        books = await repository.listBooks();
        if (!mounted || token != _reloadToken) {
          return;
        }
      }
      setState(() {
        _selectedCategoryId = selected;
        _categories = categories;
        _books = books;
        _todayChars = results[2]! as int;
        _noteCounts = results[3]! as Map<String, int>;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted || token != _reloadToken) {
        return;
      }
      // 读库失败不能停在空白页，给错误态与重试入口。
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _reload();
  }

  Future<void> _selectCategory(String? categoryId) async {
    if (_selectedCategoryId == categoryId) {
      return;
    }
    setState(() => _selectedCategoryId = categoryId);
    await _reload();
  }

  /// 导入入口：文本文件 / 图片识别，二选一。
  Future<void> _chooseImport() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(LucideIcons.fileText),
                title: Text(l10n.libraryImportTitle),
                subtitle: Text(l10n.libraryImportFormatsHint),
                onTap: () => Navigator.of(sheetContext).pop('text'),
              ),
              ListTile(
                leading: const Icon(LucideIcons.scanText),
                title: Text(l10n.ocrTitle),
                onTap: () => Navigator.of(sheetContext).pop('ocr'),
              ),
              ListTile(
                leading: const Icon(LucideIcons.penLine),
                title: Text(l10n.textDraftTitle),
                onTap: () => Navigator.of(sheetContext).pop('draft'),
              ),
              const SizedBox(height: AppSpacing.x2),
            ],
          ),
        );
      },
    );
    if (!mounted || choice == null) {
      return;
    }
    if (choice == 'draft') {
      final Book? created = await Navigator.of(context).push<Book>(
        MaterialPageRoute<Book>(builder: (_) => const TextDraftPage()),
      );
      if (created != null && mounted) {
        await _reload();
      }
      return;
    }
    if (choice == 'ocr') {
      final Book? created = await Navigator.of(context).push<Book>(
        MaterialPageRoute<Book>(builder: (_) => const OcrImportPage()),
      );
      if (created != null && mounted) {
        await _reload();
      }
      return;
    }
    await _import();
  }

  Future<void> _import() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BookRepository? repository = _repository;
    if (repository == null) {
      showMessage(context, l10n.libraryImportUnavailable);
      return;
    }

    final PlatformFile? picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: BookImporter.supportedExtensions,
    );
    if (picked == null) {
      return;
    }

    // 重复导入：先按 sourcePath 比对；Android content URI 下 path 为空时退回文件名。
    // 移动 / 改名后的同名文件也要能命中，避免同一本书反复入库。
    final String? pickedPath = picked.path?.trim();
    final String sourcePath = (pickedPath == null || pickedPath.isEmpty)
        ? picked.name
        : pickedPath;
    final Book? duplicated = await repository.findBySource(
      sourcePath: sourcePath,
      fileName: picked.name,
    );
    if (!mounted) {
      return;
    }
    if (duplicated != null) {
      showMessage(context, l10n.importDuplicate);
      return;
    }

    // 大文件在 readAsBytes 之前拦截，避免把超大文件读进内存。
    // 当前 file_picker 的 PlatformFile 没有 size，优先用 lengthSync()。
    int? size;
    try {
      size = picked.lengthSync() ?? await picked.length();
    } catch (_) {
      size = null;
    }
    if (!mounted) {
      return;
    }
    if (size != null && size > BookImporter.maxImportBytes) {
      showMessage(context, l10n.importTooLarge);
      return;
    }

    setState(() => _importing = true);
    ImportParseResult? result;
    try {
      final Uint8List bytes = await picked.readAsBytes();
      result = const BookImporter().parseBytes(
        bytes,
        displayName: picked.name,
        sourcePath: sourcePath,
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, l10n.libraryImportEmpty);
      }
      return;
    } finally {
      // 任何异常都不能让进度条与导入按钮永久停在忙碌态。
      if (mounted) {
        setState(() => _importing = false);
      }
    }
    if (!mounted) {
      return;
    }

    if (!result.isOk) {
      showMessage(context, _importErrorText(l10n, result));
      return;
    }

    final BookDraft draft = result.draft!;
    final Book? created = await Navigator.of(context).push<Book>(
      MaterialPageRoute<Book>(
        builder: (_) => ImportDraftPage(draft: draft, repository: repository),
      ),
    );
    if (created != null && mounted) {
      await _reload();
    }
  }

  /// 解析失败原因转成本地化短句；解析器给的是固定中文，不能直接展示给英文界面。
  String _importErrorText(AppLocalizations l10n, ImportParseResult result) {
    final String? message = result.errorMessage;
    if (message == null ||
        message == BookImporter.emptyMessage ||
        message == BookImporter.noTextMessage) {
      return l10n.libraryImportEmpty;
    }
    if (message == BookImporter.unsupportedMessage) {
      return l10n.importUnsupportedFormat;
    }
    if (message == BookFormatParser.epubNoTextMessage) {
      return l10n.importEpubNoText;
    }
    if (message == BookFormatParser.epubEncryptedMessage) {
      return l10n.importEpubEncrypted;
    }
    if (message == BookImporter.tooLargeMessage) {
      return l10n.importTooLarge;
    }
    if (message == BookFormatParser.corruptMessage) {
      return l10n.importFailedFormat;
    }
    return message;
  }

  /// 点书先进详情页：继续阅读、目录、书籍信息、删除都在那里。
  void _open(Book book) {
    Navigator.of(context)
        .push<void>(
          MaterialPageRoute<void>(
            builder: (_) => BookDetailPage(bookId: book.id),
          ),
        )
        .then((_) => _reload());
  }

  /// 长按书籍：移动到分类 / 删除。
  Future<void> _showBookActions(Book book) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        final AppTokens tokens = sheetContext.tokens;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x4,
                  AppSpacing.x4,
                  AppSpacing.x4,
                  AppSpacing.x2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.title,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(LucideIcons.folderInput),
                title: Text(l10n.shelfMoveTo),
                onTap: () => Navigator.of(sheetContext).pop('move'),
              ),
              ListTile(
                leading: const Icon(LucideIcons.trash2),
                title: Text(l10n.commonDelete),
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
              const SizedBox(height: AppSpacing.x2),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) {
      return;
    }
    if (action == 'delete') {
      await _confirmDelete(book);
      return;
    }
    await _moveToCategory(book);
  }

  Future<void> _moveToCategory(Book book) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BookRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        final AppTokens tokens = sheetContext.tokens;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.shelfMoveTo,
                    style: tokens.typography.subtitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(LucideIcons.folderOpen),
                      title: Text(
                        l10n.shelfUncategorized,
                        style: tokens.typography.body,
                      ),
                      trailing: book.categoryId == null
                          ? Icon(
                              LucideIcons.check,
                              size: AppSizes.iconVisual,
                              color: tokens.colors.accent,
                            )
                          : null,
                      onTap: () =>
                          Navigator.of(sheetContext).pop(_uncategorizedValue),
                    ),
                    for (final ShelfCategory category in _categories)
                      ListTile(
                        leading: Icon(
                          LucideIcons.folder,
                          color: book.categoryId == category.id
                              ? tokens.colors.accent
                              : tokens.colors.textSecondary,
                        ),
                        title: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.body,
                        ),
                        trailing: book.categoryId == category.id
                            ? Icon(
                                LucideIcons.check,
                                size: AppSizes.iconVisual,
                                color: tokens.colors.accent,
                              )
                            : null,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(category.id),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
            ],
          ),
        );
      },
    );
    if (!mounted || picked == null) {
      return;
    }
    final String? target = picked == _uncategorizedValue ? null : picked;
    await repository.setCategory(book.id, target);
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.shelfCategorySaved);
    await _reload();
  }

  Future<void> _openCategoryManager() async {
    final ShelfCategoryRepository? shelf = _shelf;
    if (shelf == null) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) =>
          _CategoryManagerSheet(repository: shelf, onChanged: _reload),
    );
    if (mounted) {
      await _reload();
    }
  }

  /// 长按分类 chip：重命名 / 删除，不离开书架。
  Future<void> _showCategoryActions(ShelfCategory category) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.colors.bgElev,
      builder: (BuildContext sheetContext) {
        final AppTokens tokens = sheetContext.tokens;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x4,
                  AppSpacing.x4,
                  AppSpacing.x4,
                  AppSpacing.x2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.title,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(LucideIcons.pencil),
                title: Text(l10n.shelfCategoryRename),
                onTap: () => Navigator.of(sheetContext).pop('rename'),
              ),
              ListTile(
                leading: Icon(LucideIcons.trash2, color: tokens.colors.danger),
                title: Text(
                  l10n.shelfCategoryDelete,
                  style: tokens.typography.body.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
              const SizedBox(height: AppSpacing.x2),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) {
      return;
    }
    if (action == 'rename') {
      await _renameCategory(category);
      return;
    }
    await _deleteCategory(category);
  }

  Future<void> _renameCategory(ShelfCategory category) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ShelfCategoryRepository? shelf = _shelf;
    if (shelf == null) {
      return;
    }
    final String? name = await _askCategoryName(
      context,
      title: l10n.shelfCategoryRename,
      initial: category.name,
    );
    if (!mounted || name == null || name.trim().isEmpty) {
      return;
    }
    final bool renamed = await shelf.renameCategory(category.id, name);
    if (!mounted) {
      return;
    }
    if (!renamed) {
      showMessage(context, l10n.shelfCategoryFailed);
      return;
    }
    showMessage(context, l10n.shelfCategorySaved);
    await _reload();
  }

  Future<void> _deleteCategory(ShelfCategory category) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final ShelfCategoryRepository? shelf = _shelf;
    if (shelf == null) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.shelfCategoryDelete),
        content: Text(l10n.shelfCategoryDeleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 删除分类不可撤销：填充按钮 + danger 底。
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }
    await shelf.deleteCategory(category.id);
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.shelfCategoryRemoved);
    // 删掉的正是当前筛选时立刻回「全部」，不等重查回来。
    if (_selectedCategoryId == category.id) {
      setState(() => _selectedCategoryId = null);
    }
    await _reload();
  }

  Future<void> _confirmDelete(Book book) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.libraryDeleteConfirmTitle),
        content: Text(l10n.libraryDeleteConfirmBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 删除书是危险动作：填充按钮 + danger 底。
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || _repository == null) {
      return;
    }
    final BookRepository repository = _repository!;
    await repository.softDelete(book.id);
    await _reload();
    if (!mounted) {
      return;
    }
    // 删除只软删记录，正文还在：给一条带「撤销」的提示，比让用户去设置 →
    // 最近删除里翻更直接。
    showMessageAction(
      context,
      l10n.libraryDeleteConfirmBody,
      actionLabel: l10n.libraryRestoreAction,
      onAction: () async {
        try {
          await repository.restore(book.id);
          await _reload();
          if (mounted) {
            showMessage(context, l10n.libraryRestored);
          }
        } catch (_) {
          // 恢复失败保持现状：书仍在最近删除里，用户还能从那里再试。
          await _reload();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.libraryTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.libraryImportTitle,
            onPressed: _importing ? null : _chooseImport,
            icon: const Icon(LucideIcons.plus),
          ),
        ],
        bottom: _importing
            ? PreferredSize(
                preferredSize: const Size.fromHeight(AppStroke.progressBar),
                child: LinearProgressIndicator(
                  minHeight: AppStroke.progressBar,
                  backgroundColor: tokens.colors.line,
                  color: tokens.colors.accent,
                ),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.x4,
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  0,
                ),
                child: const AppLoading.list(),
              )
            : _failed
            ? AppErrorState(reason: l10n.errorUnknownBody, onRetry: _retry)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _buildCategoryBar(l10n, tokens),
                  Expanded(
                    child: _books.isEmpty
                        ? _buildEmptyState(l10n, tokens)
                        : _buildBookList(l10n, tokens),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCategoryBar(AppLocalizations l10n, AppTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x2, bottom: AppSpacing.x1),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        ),
        child: Row(
          children: <Widget>[
            AppFilterChip(
              label: l10n.shelfAll,
              selected: _selectedCategoryId == null,
              onTap: () => _selectCategory(null),
            ),
            for (final ShelfCategory category in _categories) ...<Widget>[
              const SizedBox(width: AppSpacing.x2),
              AppFilterChip(
                label: category.name,
                selected: _selectedCategoryId == category.id,
                onTap: () => _selectCategory(category.id),
                onLongPress: () => _showCategoryActions(category),
              ),
            ],
            const SizedBox(width: AppSpacing.x2),
            // 管理入口用同一套筛选胶囊，用户更容易发现。
            AppFilterChip(
              label: l10n.shelfManageShort,
              selected: false,
              onTap: _openCategoryManager,
              tooltip: l10n.shelfManage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppLocalizations l10n, AppTokens tokens) {
    final EdgeInsets pagePadding = EdgeInsets.symmetric(
      horizontal: AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
    );
    if (_selectedCategoryId != null) {
      return _buildCategoryEmptyState(
        l10n,
        pagePadding,
        () => _selectCategory(null),
      );
    }
    return Padding(
      padding: pagePadding,
      child: EmptyState(
        icon: LucideIcons.library,
        description: l10n.libraryEmptyDescription,
        actionLabel: l10n.libraryEmptyAction,
        onAction: _import,
      ),
    );
  }

  Widget _buildBookList(AppLocalizations l10n, AppTokens tokens) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        AppSpacing.x2,
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        AppSpacing.sectionLarge,
      ),
      itemCount: _books.length + 1,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: AppStroke.regular,
        thickness: AppStroke.regular,
        color: tokens.colors.line,
        // 与书行文字对齐：封面宽 + 封面与文字间距，而不是从封面后半个行宽起。
        indent: _bookCoverWidth + AppSpacing.x3,
      ),
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.x2),
            child: AppSectionHeader(l10n.libraryTodayRead(_todayChars)),
          );
        }
        final Book book = _books[index - 1];
        return _BookRow(
          book: book,
          noteCount: _noteCounts[book.id] ?? 0,
          onTap: () => _open(book),
          onLongPress: () => _showBookActions(book),
        );
      },
    );
  }
}

/// 分类筛选空态：24 图标 + 一行说明 + 「全部」入口。
///
/// 比主空态（48 图标 + 主按钮 + 导入）轻一档：这里只是「这个分类还没书」，
/// 不是「整个书架还没书」。
Widget _buildCategoryEmptyState(
  AppLocalizations l10n,
  EdgeInsets pagePadding,
  VoidCallback onShowAll,
) {
  return Padding(
    padding: pagePadding,
    child: EmptyState.compact(
      icon: LucideIcons.inbox,
      title: l10n.shelfCategoryEmptyBooks,
      action: TextButton.icon(
        onPressed: onShowAll,
        // 行内图标 16，与列表行文字同高（图标例外清单见规范 5.x）。
        icon: const Icon(LucideIcons.arrowRight, size: 16),
        label: Text(l10n.shelfAll),
      ),
    ),
  );
}

/// 分类管理页：新建 / 重命名 / 删除，每次写库后通知书架刷新。
class _CategoryManagerSheet extends StatefulWidget {
  const _CategoryManagerSheet({
    required this.repository,
    required this.onChanged,
  });

  final ShelfCategoryRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<_CategoryManagerSheet> createState() => _CategoryManagerSheetState();
}

class _CategoryManagerSheetState extends State<_CategoryManagerSheet> {
  List<ShelfCategory> _categories = const <ShelfCategory>[];
  Map<String, int> _counts = const <String, int>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final List<ShelfCategory> categories = await widget.repository
        .listCategories();
    final Map<String, int> counts = await widget.repository.bookCounts();
    if (!mounted) {
      return;
    }
    setState(() {
      _categories = categories;
      _counts = counts;
      _loading = false;
    });
  }

  Future<String?> _askName({required String title, String initial = ''}) =>
      _askCategoryName(context, title: title, initial: initial);

  Future<void> _create() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? name = await _askName(title: l10n.shelfNewCategory);
    if (!mounted || name == null || name.trim().isEmpty) {
      return;
    }
    final ShelfCategory? created = await widget.repository.createCategory(name);
    if (!mounted) {
      return;
    }
    if (created == null) {
      showMessage(context, l10n.shelfCategoryFailed);
      return;
    }
    showMessage(context, l10n.shelfCategorySaved);
    await _load();
    await widget.onChanged();
  }

  Future<void> _rename(ShelfCategory category) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? name = await _askName(
      title: l10n.shelfCategoryRename,
      initial: category.name,
    );
    if (!mounted || name == null || name.trim().isEmpty) {
      return;
    }
    final bool renamed = await widget.repository.renameCategory(
      category.id,
      name,
    );
    if (!mounted) {
      return;
    }
    if (!renamed) {
      showMessage(context, l10n.shelfCategoryFailed);
      return;
    }
    showMessage(context, l10n.shelfCategorySaved);
    await _load();
    await widget.onChanged();
  }

  Future<void> _delete(ShelfCategory category) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.shelfCategoryDelete),
        content: Text(l10n.shelfCategoryDeleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }
    await widget.repository.deleteCategory(category.id);
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.shelfCategoryRemoved);
    await _load();
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4,
              AppSpacing.x4,
              AppSpacing.x2,
              AppSpacing.x2,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.shelfManage,
                    style: tokens.typography.subtitle.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _create,
                  icon: const Icon(LucideIcons.plus, size: AppSizes.iconVisual),
                  label: Text(l10n.shelfNewCategory),
                ),
              ],
            ),
          ),
          Flexible(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.x4),
                    child: AppLoading.list(),
                  )
                : _categories.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x6,
                      vertical: AppSpacing.x6,
                    ),
                    child: Text(
                      l10n.shelfCategoryEmpty,
                      textAlign: TextAlign.center,
                      style: tokens.typography.body.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: _categories.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        Divider(
                          height: AppStroke.regular,
                          thickness: AppStroke.regular,
                          color: tokens.colors.line,
                        ),
                    itemBuilder: (BuildContext context, int index) {
                      final ShelfCategory category = _categories[index];
                      return ListTile(
                        title: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.body,
                        ),
                        subtitle: Text(
                          l10n.shelfCategoryBooks(_counts[category.id] ?? 0),
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: l10n.shelfCategoryRename,
                              onPressed: () => _rename(category),
                              icon: const Icon(
                                LucideIcons.pencil,
                                size: AppSizes.iconVisual,
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.shelfCategoryDelete,
                              onPressed: () => _delete(category),
                              icon: Icon(
                                LucideIcons.trash2,
                                size: AppSizes.iconVisual,
                                color: tokens.colors.danger,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: AppSpacing.x2),
        ],
      ),
    );
  }
}

/// 书架条目：封面占位 + 书名 + 作者/章数 + 进度。
class _BookRow extends StatelessWidget {
  const _BookRow({
    required this.book,
    required this.noteCount,
    required this.onTap,
    required this.onLongPress,
  });

  final Book book;
  final int noteCount;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        // 含封面的行按 96 档：48 封面 + 上下 16 内边距，视觉上比两行文字松一档。
        constraints: const BoxConstraints(minHeight: AppSizes.listItemCover),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.x4),
          child: Row(
            children: <Widget>[
              _CoverPlaceholder(book: book),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.body.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      <String>[
                        if (book.hasAuthor) book.author!,
                        '${book.chapterCount} ${l10n.libraryChapterUnit}',
                        '${l10n.libraryBookProgress} ${book.progressLabel}',
                        if (noteCount > 0) l10n.libraryNoteCount(noteCount),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 封面缺失时使用纯色占位 + 书名首字（见策划书 5.3）。
class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String initial = book.title.characters.isEmpty
        ? '书'
        : book.title.characters.first;
    return Container(
      width: _bookCoverWidth,
      height: _bookCoverHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderSmall,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      child: Text(
        initial,
        style: tokens.typography.title.copyWith(
          color: tokens.colors.textSecondary,
        ),
      ),
    );
  }
}
