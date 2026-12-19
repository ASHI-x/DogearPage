import 'dart:math' as math;

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/stats/reading_stats_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_section_header.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 阅读统计：今日字数 + 区间柱状 + 累计。
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  /// 柱状图一格的最小宽度：30/90 天时靠横向滚动保证柱子还看得清。
  static const double _minCellWidth = 24;

  List<DailyChars> _days = const <DailyChars>[];
  int _total = 0;
  int _range = 7;
  bool _loading = true;

  /// 切区间时保留旧数据，只显示一条小进度条；整页 spinner 只在首屏出现。
  bool _refreshing = false;
  bool _failed = false;
  bool _started = false;

  /// 请求序号：快速连点 7→30→90 时只让最后一次查询落进界面。
  int _loadToken = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // AppScope 是 InheritedWidget，只能在依赖解析阶段取；initState 里取会触发断言。
    if (_started) {
      return;
    }
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final ReadingStatsRepository? stats = AppScope.of(context).stats;
    if (stats == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _refreshing = false;
      });
      return;
    }
    final int token = ++_loadToken;
    try {
      final List<DailyChars> days = await stats.recentDays(days: _range);
      final int total = await stats.totalChars();
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _days = days;
        _total = total;
        _loading = false;
        _refreshing = false;
        _failed = false;
      });
    } catch (_) {
      // 查询异常要留下重试入口，否则页面永久停在加载态或空白。
      if (!mounted || token != _loadToken) {
        return;
      }
      setState(() {
        _loading = false;
        _refreshing = false;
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

  /// 切区间：柱状图按新区间重新取数。
  ///
  /// 旧数据保留在界面上，只在区间按钮下面走一条细进度条，避免整页闪 spinner。
  void _selectRange(int days) {
    if (days == _range) {
      return;
    }
    setState(() {
      _range = days;
      _refreshing = true;
      _failed = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );
    final int today = _days.isEmpty ? 0 : _days.last.chars;
    final int peak = _days.fold<int>(
      0,
      (int max, DailyChars d) => d.chars > max ? d.chars : max,
    );
    // 柱状图高度跟随系统字号：字号放大后固定 140 会贴边/溢出。
    final double chartHeight =
        (140 * MediaQuery.textScalerOf(context).scale(14) / 14)
            .clamp(140.0, 200.0)
            .toDouble();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.statsTitle)),
      body: SafeArea(
        top: false,
        child: _loading
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontal,
                  AppSpacing.x4,
                  horizontal,
                  0,
                ),
                child: const AppLoading.list(),
              )
            : _failed
            ? AppErrorState(reason: l10n.errorUnknownBody, onRetry: _retry)
            : ListView(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
                children: <Widget>[
                  const SizedBox(height: AppSpacing.x6),
                  AppSectionHeader(l10n.statsTodayLabel),
                  Text(
                    l10n.statsChars(today),
                    style: tokens.typography.display.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x6),
                  Wrap(
                    spacing: AppSpacing.x2,
                    children: <Widget>[
                      AppFilterChip(
                        label: l10n.statsRange7,
                        selected: _range == 7,
                        onTap: () => _selectRange(7),
                      ),
                      AppFilterChip(
                        label: l10n.statsRange30,
                        selected: _range == 30,
                        onTap: () => _selectRange(30),
                      ),
                      AppFilterChip(
                        label: l10n.statsRange90,
                        selected: _range == 90,
                        onTap: () => _selectRange(90),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x2),
                  // 切换区间时不整页闪：高度固定，只在取数期间画一条细进度条。
                  SizedBox(
                    height: AppStroke.progressBar,
                    child: _refreshing
                        ? LinearProgressIndicator(
                            minHeight: AppStroke.progressBar,
                            backgroundColor: tokens.colors.line,
                            color: tokens.colors.accent,
                          )
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints constraints) {
                      final int count = _days.length;
                      // 30/90 天时格子会很窄：给每格一个最小宽度，超出就横向滚动，
                      // 否则柱子挤成一条线、日期也读不出来。
                      final double cellWidth = math.max(
                        count == 0
                            ? constraints.maxWidth
                            : constraints.maxWidth / count,
                        _minCellWidth,
                      );
                      final double barWidth = (cellWidth * 0.55)
                          .clamp(2.0, 40.0)
                          .toDouble();
                      // 长区间只标一部分日期，否则标签会糊在一起。
                      final int labelStep = count <= 7 ? 1 : (count / 6).ceil();
                      return SizedBox(
                        height: chartHeight,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: cellWidth * count,
                            height: chartHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                for (int i = 0; i < count; i++)
                                  SizedBox(
                                    width: cellWidth,
                                    child: InkWell(
                                      // 点柱子看当天字数：日期 + 字数，复用 statsDayChars。
                                      onTap: () => showMessage(
                                        context,
                                        l10n.statsDayChars(
                                          _days[i].dayLabel,
                                          _days[i].chars,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.x1,
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: <Widget>[
                                            Text(
                                              // 30/90 天格子太窄，柱顶数字只会被省略号吃掉；
                                              // 只保留 7 天，长区间靠点柱看具体值。
                                              _range != 7 || _days[i].chars == 0
                                                  ? ''
                                                  : '${_days[i].chars}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: tokens.typography.caption2
                                                  .copyWith(
                                                    color: tokens
                                                        .colors
                                                        .textTertiary,
                                                  ),
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.x1,
                                            ),
                                            Expanded(
                                              child: Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: FractionallySizedBox(
                                                  heightFactor: peak == 0
                                                      ? 0.02
                                                      : (_days[i].chars / peak)
                                                            .clamp(0.02, 1.0)
                                                            .toDouble(),
                                                  child: Container(
                                                    width: barWidth,
                                                    decoration: BoxDecoration(
                                                      color: _days[i].chars == 0
                                                          ? tokens.colors.line
                                                          : tokens
                                                                .colors
                                                                .accent,
                                                      borderRadius:
                                                          const BorderRadius.vertical(
                                                            top:
                                                                Radius.circular(
                                                                  2,
                                                                ),
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.x2,
                                            ),
                                            Text(
                                              i % labelStep == 0 ||
                                                      i == count - 1
                                                  ? _days[i].dayLabel
                                                  : '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: tokens.typography.caption2
                                                  .copyWith(
                                                    color: tokens
                                                        .colors
                                                        .textTertiary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (peak == 0) ...<Widget>[
                    const SizedBox(height: AppSpacing.x2),
                    EmptyState.compact(
                      icon: LucideIcons.barChart3,
                      title: l10n.statsChars(0),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.x6),
                  // 数据卡按「卡片 6」的圆角，8 只留给浮层/面板。
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.x4),
                    decoration: BoxDecoration(
                      color: tokens.colors.bgSunken,
                      borderRadius: AppRadius.borderLarge,
                      border: Border.all(
                        color: tokens.colors.line,
                        width: AppStroke.regular,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Text(
                          l10n.statsTotalLabel,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          l10n.statsChars(_total),
                          style: tokens.typography.title,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
