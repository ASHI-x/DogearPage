import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/shell/app_destination.dart';
import 'package:dogearpage/app/shell/app_shell.dart';
import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/features/notebook/notebook_detail_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 笔记：所有笔记本（自动同名本 + 手动新建本）。
class NotebookPage extends StatefulWidget {
  const NotebookPage({super.key, this.reloadSignal});

  /// Shell 切回笔记时自增的通知；为 null 时页面只在首帧加载。
  final Listenable? reloadSignal;

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  AnnotationRepository? _repository;
  List<Notebook> _notebooks = const <Notebook>[];
  bool _loading = true;
  bool _failed = false;
  String? _selectedId;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    widget.reloadSignal?.addListener(_onReloadSignal);
    _repository = AppScope.of(context).annotations;
    if (_repository == null) {
      _loading = false;
      return;
    }
    _reload();
  }

  @override
  void didUpdateWidget(NotebookPage oldWidget) {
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

  /// Shell 发来的「笔记重新可见」通知：重查笔记本与条目计数。
  void _onReloadSignal() {
    if (!mounted) {
      return;
    }
    _reload();
  }

  Future<void> _reload() async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final List<Notebook> notebooks = await repository.listNotebooks();
      if (!mounted) {
        return;
      }
      setState(() {
        _notebooks = notebooks;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // 读库失败要留重试入口，不能让首屏一直空白。
      if (!mounted) {
        return;
      }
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

  /// 列表骨架：首屏没有数据时也要有「正在加载」的信号。
  Widget _buildLoading() {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        AppSpacing.x3,
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        0,
      ),
      child: const AppLoading.list(),
    );
  }

  /// 加载失败：给出可读原因与重试按钮。
  Widget _buildError(AppLocalizations l10n) {
    return AppErrorState(reason: l10n.errorUnknownBody, onRetry: _retry);
  }

  Future<void> _rename(Notebook notebook) async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: notebook.name,
    );
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookRenameTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.notebookRenameHint,
            isDense: true,
          ),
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
    if (name == null || !mounted) {
      return;
    }
    await repository.renameNotebook(notebook.id, name);
    if (!mounted) {
      return;
    }
    await _reload();
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.notebookRenamed);
  }

  /// 新建手动笔记本：只输名称，不绑定书；空名字不允许提交。
  Future<void> _createNotebook() async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController();
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookCreate),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.notebookRenameHint,
            isDense: true,
          ),
          onSubmitted: (String value) {
            final String clean = value.trim();
            if (clean.isNotEmpty) {
              Navigator.of(dialogContext).pop(clean);
            }
          },
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              final String clean = controller.text.trim();
              if (clean.isEmpty) {
                return;
              }
              Navigator.of(dialogContext).pop(clean);
            },
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    // 退场动画期间输入框还在监听，这里不主动 dispose 控制器。
    if (name == null || !mounted) {
      return;
    }
    await repository.createNotebook(name);
    if (!mounted) {
      return;
    }
    await _reload();
  }

  Future<void> _showNotebookActions(Notebook notebook) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final _NotebookAction? action = await showModalBottomSheet<_NotebookAction>(
      context: context,
      showDragHandle: true,
      backgroundColor: tokens.colors.bgElev,
      builder: (BuildContext sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x1,
                AppSpacing.x4,
                AppSpacing.x2,
              ),
              child: Text(
                notebook.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.title,
              ),
            ),
            ListTile(
              leading: const Icon(
                LucideIcons.pencil,
                size: AppSizes.iconVisual,
              ),
              title: Text(l10n.notebookRename),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_NotebookAction.rename),
            ),
            ListTile(
              leading: Icon(
                LucideIcons.trash2,
                size: AppSizes.iconVisual,
                color: tokens.colors.danger,
              ),
              title: Text(
                l10n.notebookDelete,
                style: TextStyle(color: tokens.colors.danger),
              ),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_NotebookAction.delete),
            ),
            const SizedBox(height: AppSpacing.x2),
          ],
        ),
      ),
    );
    if (action == null || !mounted) {
      return;
    }
    switch (action) {
      case _NotebookAction.rename:
        await _rename(notebook);
      case _NotebookAction.delete:
        await _deleteNotebook(notebook);
    }
  }

  /// 删除整个笔记本（先确认）；内容清理口径见 [AnnotationRepository.deleteNotebook]。
  Future<void> _deleteNotebook(Notebook notebook) async {
    final AnnotationRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookDeleteConfirm),
        content: Text(
          notebook.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.tokens.colors.danger,
              foregroundColor: context.tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await repository.deleteNotebook(notebook.id);
    if (!mounted) {
      return;
    }
    setState(() {
      if (_selectedId == notebook.id) {
        _selectedId = null;
      }
    });
    await _reload();
    if (!mounted) {
      return;
    }
    showMessage(context, l10n.notebookDeleted);
  }

  /// 空态：主操作是新建手动笔记本，同时保留回书架阅读的次入口。
  Widget _buildEmpty(AppLocalizations l10n, AppTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.pageHorizontal(
                isDesktop: tokens.isDesktop,
              ),
            ),
            child: EmptyState(
              icon: LucideIcons.highlighter,
              description: l10n.notebookEmptyDescription,
              actionLabel: l10n.notebookCreate,
              onAction: _repository == null ? null : _createNotebook,
            ),
          ),
        ),
        Center(
          child: TextButton(
            // 本页是 Shell 的内嵌页，不压在自己的路由上：pop 会弹掉整个
            // AppShell 根路由（黑屏），所以改为请求 Shell 切到书架。
            onPressed: () =>
                ShellNavigation.maybeOf(context)
                    ?.onSelect(AppDestination.library),
            child: Text(l10n.notebookEmptyAction),
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    // 桌面分栏里「当前这本」= 用户点过的那本，没点过就是第一本；封面卡要能
    // 看出选中，否则左栏点完没有任何反馈。
    final String? activeId = !tokens.isDesktop || _notebooks.isEmpty
        ? null
        : _selectedId ?? _notebooks.first.id;

    final Widget body = SafeArea(
      top: false,
      child: _loading
          ? _buildLoading()
          : _failed
          ? _buildError(l10n)
          : _notebooks.isEmpty
          ? _buildEmpty(l10n, tokens)
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                // 列数按列表自身宽度算，不再看窗口宽度：桌面左栏只有 320，
                // 套用窗口断点会恒定 2 列、每卡 112 宽。
                final double width = constraints.maxWidth;
                final EdgeInsets padding = EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.x3,
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.sectionLarge,
                );
                // 窄于 360 的栏放封面墙会把书名压成一行 4-5 字，改单列行。
                final bool asRows = width < 360;
                if (asRows) {
                  return ListView.separated(
                    padding: padding,
                    itemCount: _notebooks.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        Divider(
                          height: AppStroke.regular,
                          thickness: AppStroke.regular,
                          color: tokens.colors.line,
                          indent: AppSpacing.dividerIndent,
                        ),
                    itemBuilder: (BuildContext context, int index) {
                      final Notebook notebook = _notebooks[index];
                      return SizedBox(
                        // 行高 72：窄栏单列时是「一行一本」，不是压扁的封面卡。
                        height: AppSizes.listItemTwoLine,
                        child: _NotebookCard(
                          notebook: notebook,
                          compact: true,
                          selected: notebook.id == activeId,
                          onTap: () => _openNotebook(notebook),
                          onLongPress: () => _showNotebookActions(notebook),
                        ),
                      );
                    },
                  );
                }
                final int columns = width >= 640 ? 2 : 1;
                final double usable =
                    width -
                    padding.left -
                    padding.right -
                    AppSpacing.x2 * (columns - 1);
                final double cellWidth = usable / columns;
                // 封面卡保持竖版比例；单列窄栏时别把卡片拉成一整屏高。
                final double cellHeight = (cellWidth * 0.85)
                    .clamp(AppSizes.listItemCover, 240.0)
                    .toDouble();
                return GridView.builder(
                  padding: padding,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: AppSpacing.x2,
                    crossAxisSpacing: AppSpacing.x2,
                    mainAxisExtent: cellHeight,
                  ),
                  itemCount: _notebooks.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Notebook notebook = _notebooks[index];
                    return _NotebookCard(
                      notebook: notebook,
                      selected: notebook.id == activeId,
                      onTap: () => _openNotebook(notebook),
                      onLongPress: () => _showNotebookActions(notebook),
                    );
                  },
                );
              },
            ),
    );

    if (tokens.isDesktop && !_loading && !_failed && _notebooks.isNotEmpty) {
      final Notebook selected = _notebooks.firstWhere(
        (Notebook n) => n.id == _selectedId,
        orElse: () => _notebooks.first,
      );
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.notebookTitle),
          actions: _appBarActions(l10n),
        ),
        body: SafeArea(
          top: false,
          child: Row(
            children: <Widget>[
              // 280 会让书名只剩一行四五个字；320 才够放下封面卡。
              SizedBox(width: 320, child: body),
              VerticalDivider(
                width: AppStroke.regular,
                thickness: AppStroke.regular,
                color: tokens.colors.line,
              ),
              Expanded(
                child: NotebookDetailPage(
                  notebookId: selected.id,
                  title: selected.name,
                  embedded: true,
                  // 详情里删条目不经过本页 setState：把左侧计数一起刷新，
                  // 否则分栏左栏会停在旧的「N 条」。
                  onChanged: _reload,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notebookTitle),
        actions: _appBarActions(l10n),
      ),
      body: body,
    );
  }

  List<Widget> _appBarActions(AppLocalizations l10n) {
    return <Widget>[
      IconButton(
        tooltip: l10n.notebookCreate,
        onPressed: _repository == null ? null : _createNotebook,
        icon: const Icon(LucideIcons.plus, size: AppSizes.iconVisual),
      ),
    ];
  }

  /// 点封面卡：桌面切右侧分栏，移动端压栈进详情。
  Future<void> _openNotebook(Notebook notebook) async {
    if (context.tokens.isDesktop) {
      setState(() => _selectedId = notebook.id);
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            NotebookDetailPage(notebookId: notebook.id, title: notebook.name),
      ),
    );
    await _reload();
  }
}

/// 笔记本卡片长按后的操作。
enum _NotebookAction { rename, delete }

/// 笔记本封面卡：左边一条装订脊，书名、条数与最近更新时间。
///
/// `compact` 用于窄栏（< 360）的单列行：封面墙会被压扁，改成 72 高的一行。
class _NotebookCard extends StatelessWidget {
  const _NotebookCard({
    required this.notebook,
    required this.onTap,
    required this.onLongPress,
    this.selected = false,
    this.compact = false,
  });

  final Notebook notebook;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// 是否为桌面分栏里当前打开的那本：1.5px accent 描边 + 书名 w600。
  final bool selected;

  /// 单列行（窄栏）而不是封面卡。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DateTime? updated = notebook.updatedAt?.toLocal();
    // 条数与日期保持两个 Text：读屏与既有测试都按「N 条」这一段找。
    final Widget meta = Row(
      children: <Widget>[
        Text(
          l10n.notebookEntryCount(notebook.entryCount),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.typography.caption2.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
        if (updated != null)
          Expanded(
            child: Text(
              ' · '
              '${updated.month.toString().padLeft(2, '0')}-'
              '${updated.day.toString().padLeft(2, '0')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typography.caption2.copyWith(
                color: tokens.colors.textTertiary,
              ),
            ),
          ),
      ],
    );

    return Material(
      color: tokens.colors.bgElev,
      borderRadius: AppRadius.borderLarge,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: AppRadius.borderLarge,
        child: Container(
          // 圆角容器必须裁切子节点，否则左侧装订脊的方角会压穿左下圆角。
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: AppRadius.borderLarge,
            border: Border.all(
              color: selected ? tokens.colors.accent : tokens.colors.line,
              width: selected ? AppStroke.focused : AppStroke.regular,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // 装订脊：书脊的位置，用一条比描边略重的线表示，不做装饰渐变。
              Container(width: 4, color: tokens.colors.lineStrong),
              Expanded(
                child: compact
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.x3,
                          vertical: AppSpacing.x2,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              LucideIcons.bookMarked,
                              size: AppSizes.iconVisual,
                              color: tokens.colors.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.x3),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    notebook.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.typography.body.copyWith(
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.x1),
                                  meta,
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.x3,
                          AppSpacing.x3,
                          AppSpacing.x3,
                          AppSpacing.x2,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Icon(
                              LucideIcons.bookMarked,
                              size: AppSizes.iconVisual,
                              color: tokens.colors.textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.x2),
                            Expanded(
                              child: Text(
                                notebook.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typography.body.copyWith(
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.x1),
                            meta,
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
