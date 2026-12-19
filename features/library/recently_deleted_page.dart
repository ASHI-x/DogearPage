import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 最近删除：软删除的书集中在这里，可逐本恢复。
///
/// 删除只是把 `deleted_at` 写上一行，正文与章节都还在，所以这里是「恢复」而不是
/// 「重新导入」——书架上看不到的书不应变成永久丢失。
class RecentlyDeletedPage extends StatefulWidget {
  const RecentlyDeletedPage({super.key});

  @override
  State<RecentlyDeletedPage> createState() => _RecentlyDeletedPageState();
}

class _RecentlyDeletedPageState extends State<RecentlyDeletedPage> {
  BookRepository? _repository;
  List<DeletedBook> _items = const <DeletedBook>[];
  bool _loading = true;
  bool _failed = false;
  bool _started = false;

  /// 正在恢复的书 ID：恢复要写库，重复点会重复弹提示。
  final Set<String> _restoring = <String>{};

  /// 正在彻底删除的书 ID：删除不可撤销，防止连点重复执行。
  final Set<String> _purging = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = AppScope.of(context).books;
    if (_repository == null) {
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    final BookRepository? repository = _repository;
    if (repository == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    try {
      final List<DeletedBook> items = await repository.listDeleted();
      if (!mounted) {
        return;
      }
      setState(() {
        _items = items;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // 读库失败要留重试入口，否则页面永远停在空白上。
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
    _load();
  }

  Future<void> _restore(DeletedBook item) async {
    final BookRepository? repository = _repository;
    if (repository == null || _restoring.contains(item.book.id)) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _restoring.add(item.book.id));
    try {
      await repository.restore(item.book.id);
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.libraryRestored);
      // 恢复后重新取一遍：这一行必须从列表里消失，不能靠本地删元素糊过去。
      await _load();
    } catch (_) {
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.errorUnknownBody);
    } finally {
      if (mounted) {
        setState(() => _restoring.remove(item.book.id));
      }
    }
  }

  /// 彻底删除：二次确认后删文件与全部关联行，不可恢复。
  Future<void> _deleteForever(DeletedBook item) async {
    final BookRepository? repository = _repository;
    if (repository == null ||
        _purging.contains(item.book.id) ||
        _restoring.contains(item.book.id)) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.libraryDeleteForever),
        content: Text(l10n.libraryDeleteForeverBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: tokens.colors.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.libraryDeleteForever),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _purging.add(item.book.id));
    try {
      await repository.deleteForever(item.book.id);
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.libraryDeleteForeverDone);
      await _load();
    } catch (_) {
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.errorUnknownBody);
    } finally {
      if (mounted) {
        setState(() => _purging.remove(item.book.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.libraryRecentlyDeleted)),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(
                child: SizedBox(
                  width: AppSpacing.x4,
                  height: AppSpacing.x4,
                  child: CircularProgressIndicator(
                    strokeWidth: AppStroke.focused,
                  ),
                ),
              )
            : _failed
            ? _buildError(l10n)
            : _items.isEmpty
            ? Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal(
                    isDesktop: tokens.isDesktop,
                  ),
                ),
                child: EmptyState(
                  icon: LucideIcons.archiveRestore,
                  description: l10n.libraryRecentlyDeletedEmpty,
                  actionLabel: l10n.commonBack,
                  onAction: () => Navigator.of(context).pop(),
                ),
              )
            : ListView.separated(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.x2,
                  AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
                  AppSpacing.sectionLarge,
                ),
                itemCount: _items.length,
                separatorBuilder: (BuildContext context, int index) => Divider(
                  height: AppStroke.regular,
                  thickness: AppStroke.regular,
                  color: tokens.colors.line,
                  indent: AppSpacing.x4,
                ),
                itemBuilder: (BuildContext context, int index) {
                  final DeletedBook item = _items[index];
                  return _DeletedBookRow(
                    item: item,
                    remainingDays: _remainingDays(item),
                    restoring: _restoring.contains(item.book.id),
                    purging: _purging.contains(item.book.id),
                    onRestore: () => _restore(item),
                    onDeleteForever: () => _deleteForever(item),
                  );
                },
              ),
      ),
    );
  }

  /// 30 天窗口还剩几天；刚删的书显示 30，到期当天显示 0。
  int _remainingDays(DeletedBook item) {
    final DateTime expireAt = item.deletedAt.add(const Duration(days: 30));
    final int seconds = expireAt.difference(DateTime.now().toUtc()).inSeconds;
    if (seconds <= 0) {
      return 0;
    }
    final int days = (seconds / Duration.secondsPerDay).ceil();
    return days > 30 ? 30 : days;
  }

  /// 加载失败：给出可读原因与重试按钮。
  Widget _buildError(AppLocalizations l10n) {
    final AppTokens tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              l10n.errorUnknownBody,
              textAlign: TextAlign.center,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            FilledButton(onPressed: _retry, child: Text(l10n.commonRetry)),
          ],
        ),
      ),
    );
  }
}

/// 一行：书名 + 删除时间 + 剩余天数 + 恢复 / 彻底删除。
class _DeletedBookRow extends StatelessWidget {
  const _DeletedBookRow({
    required this.item,
    required this.remainingDays,
    required this.restoring,
    required this.purging,
    required this.onRestore,
    required this.onDeleteForever,
  });

  final DeletedBook item;
  final int remainingDays;
  final bool restoring;
  final bool purging;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool busy = restoring || purging;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.listItemTwoLine),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        item.book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.body.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(
                        _deletedAtLabel(item.deletedAt),
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(
                        l10n.libraryDeleteDaysLeft(remainingDays),
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: busy ? null : onRestore,
                  child: Text(l10n.libraryRestoreAction),
                ),
                const SizedBox(width: AppSpacing.x2),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.colors.danger,
                  ),
                  onPressed: busy ? null : onDeleteForever,
                  child: Text(l10n.libraryDeleteForever),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 删除时间：本地时区 `yyyy-MM-dd HH:mm`，与书籍详情页的日期写法一致。
  String _deletedAtLabel(DateTime deletedAt) {
    final DateTime local = deletedAt.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
