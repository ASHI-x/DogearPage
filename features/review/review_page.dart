import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/router.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/features/review/review_session_page.dart';
import 'package:dogearpage/features/review/vocab_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 复习：今日到期 / 已复习 / 新增，下面是入口。
class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, this.reloadSignal});

  /// Shell 切回复习时自增的通知；为 null 时页面只在首帧加载。
  final Listenable? reloadSignal;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  ReviewCardRepository? _repository;
  SettingsRepository? _settings;
  int _due = 0;
  int _doneToday = 0;
  int _addedToday = 0;

  /// 今日队列实际能取出的张数（已扣每日上限），决定「开始复习」是否可点。
  int _queueCount = 0;
  bool _started = false;
  bool _loading = true;
  bool _failed = false;

  /// 进会话页的互斥：连点两次会叠出两个会话，第二个会话拿旧快照覆盖排期。
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    widget.reloadSignal?.addListener(_onReloadSignal);
    _repository = AppScope.of(context).reviewCards;
    _settings = AppScope.of(context).settings;
    _reload();
  }

  @override
  void didUpdateWidget(ReviewPage oldWidget) {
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

  /// Shell 发来的「复习重新可见」通知：重查到期数与今日队列。
  void _onReloadSignal() {
    if (!mounted) {
      return;
    }
    _reload();
  }

  Future<void> _reload() async {
    final ReviewCardRepository? repository = _repository;
    if (repository == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      // 配额要一起算：只有 dueCount 会让「配额已满」时仍能进空会话。
      final int dailyNew =
          _settings?.get(SettingsKeys.reviewDailyNew) ??
          SettingsKeys.reviewDailyNew.defaultValue;
      final int dailyReview =
          _settings?.get(SettingsKeys.reviewDailyReview) ??
          SettingsKeys.reviewDailyReview.defaultValue;
      // 四个数字并行取：以前串行跑 6 条查询，其中两条还把整队连卡面 join
      // 出来只为 `.length`。现在全是只读聚合，串行时首屏要白等 5 个来回。
      final List<int> counts = await Future.wait(<Future<int>>[
        repository.dueCount(),
        repository.reviewedToday(),
        repository.addedToday(),
        repository.plannedCount(dailyNew: dailyNew, dailyReview: dailyReview),
      ]);
      if (!mounted) {
        return;
      }
      setState(() {
        _due = counts[0];
        _doneToday = counts[1];
        _addedToday = counts[2];
        _queueCount = counts[3];
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // 读库失败要留重试入口，不能让首屏停在空白上。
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
        AppSpacing.x4,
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

  Future<void> _startReview() async {
    // 防重入：上一张会话还没关时再点一次是空操作。
    if (_busy) {
      return;
    }
    final ReviewCardRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    // 队列为空就不再进会话页：配额已满时进去只会「复习完成 0 / 0」。
    if (_queueCount == 0) {
      showMessage(context, _due == 0 ? l10n.reviewEmptyHint : l10n.reviewDone);
      return;
    }
    _busy = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const ReviewSessionPage()),
      );
      await _reload();
    } finally {
      _busy = false;
    }
  }

  /// 空态的主操作：去复习设置调额度/模式，回来重算今日队列。
  Future<void> _openReviewSettings() async {
    await Navigator.of(context).pushNamed(AppRoutes.review);
    if (!mounted) {
      return;
    }
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reviewTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.vocabListTitle,
            onPressed: () async {
              await Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => const VocabPage()),
              );
              await _reload();
            },
            icon: const Icon(LucideIcons.bookMarked),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? _buildLoading()
            : _failed
            ? _buildError(l10n)
            // 0 到期：不再摆三张 0 计数卡 + 一个灰按钮，直接用现成的空态文案。
            : _due == 0
            ? Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal(
                    isDesktop: tokens.isDesktop,
                  ),
                ),
                child: EmptyState(
                  icon: LucideIcons.circleCheck,
                  description: l10n.reviewEmptyDescription,
                  actionLabel: l10n.reviewEmptyAction,
                  onAction: _openReviewSettings,
                ),
              )
            : Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpacing.pageHorizontal(
                    isDesktop: tokens.isDesktop,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: AppSpacing.x4),
                    // 三张卡等高、数字底线对齐：标签换行或放大字号时也不会错位。
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            child: _CountTile(
                              label: l10n.reviewDueToday,
                              value: _due,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.x2),
                          Expanded(
                            child: _CountTile(
                              label: l10n.reviewDoneToday,
                              value: _doneToday,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.x2),
                          Expanded(
                            child: _CountTile(
                              label: l10n.reviewNewToday,
                              value: _addedToday,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    SizedBox(
                      height: AppSizes.buttonLarge,
                      child: FilledButton(
                        // 配额已满 / 没有到期的词时按钮禁用，并在下面说明原因。
                        onPressed: _queueCount == 0 ? null : _startReview,
                        child: Text(l10n.reviewStart),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    if (_queueCount == 0)
                      Text(
                        _due == 0 ? l10n.reviewEmptyHint : l10n.reviewDone,
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      )
                    else
                      // 到期数可能大于今日额度：把「计划」单独写出来，
                      // 用户能对上首页数字与进入后实际出的张数。
                      Text(
                        l10n.reviewPlannedCount(_queueCount),
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    const Spacer(),
                  ],
                ),
              ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.bgSunken,
        borderRadius: AppRadius.borderLarge,
        border: Border.all(color: tokens.colors.line, width: AppStroke.regular),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            // 数字压到卡片底部：三张卡等高后数字底线自然对齐。
            const Spacer(),
            Text(
              '$value',
              style: tokens.typography.headline.copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
