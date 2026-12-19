import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/review_card.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/library/vocab.dart';
import 'package:dogearpage/core/review/answer_judge.dart';
import 'package:dogearpage/core/review/fsrs.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/core/utils/app_log.dart';
import 'package:dogearpage/core/utils/id.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 「判定对 / 接近 / 不对」反馈图标的视觉尺寸。
const double _gradeIconSize = 32;

/// 排期冲突提示。
///
/// `lib/l10n` 不在本次可改范围（不新增 ARB 键），所以复用复习域已有的
/// 「这张重新出」提示：冲突时那一次操作没有写入，卡片按库里的最新排期重出；
/// 如果它已经被别处评到未来或暂停，就直接从会话里跳过。
String _conflictNotice(AppLocalizations l10n) => l10n.reviewUndone;

/// 复习会话：先出卡面，显示答案后评分；每张卡在本次会话只出一次，
/// 学习步的卡按 FSRS 排期到期后再来，不在会话内循环重出。
class ReviewSessionPage extends StatefulWidget {
  const ReviewSessionPage({super.key});

  @override
  State<ReviewSessionPage> createState() => _ReviewSessionPageState();
}

class _ReviewSessionPageState extends State<ReviewSessionPage> {
  ReviewCardRepository? _repository;
  SettingsRepository? _settings;
  late List<ReviewItem> _queue = <ReviewItem>[];
  int _index = 0;
  bool _showAnswer = false;
  bool _loading = true;
  bool _failed = false;
  bool _started = false;

  /// 本次会话评过分的卡片 id，按评分顺序记录。
  ///
  /// 结束页的「本次 N 张」按去重后的 card.id 计。
  final List<String> _ratedCardIds = <String>[];

  int get _reviewedCount => _ratedCardIds.toSet().length;
  List<VocabSource> _sources = const <VocabSource>[];
  int _sourceIndex = 0;

  /// 输入题（回忆/填空）的作答与判定结果。
  final TextEditingController _answerController = TextEditingController();
  AnswerGrade? _grade;

  /// 本次会话 id：撤销按会话过滤，不会撤到别处刚评的分。
  late final String _sessionId = Id.next('sess');

  final List<ReviewRating> _sessionRatings = <ReviewRating>[];
  DateTime _startedAt = DateTime.now();

  /// 写入期间的互斥：评分与暂停共用同一把锁。
  bool _busy = false;

  /// 撤销簿记：评分与暂停的回退方式不同。
  final List<_UndoRecord> _undoStack = <_UndoRecord>[];

  /// 卡面滚动位置。换卡时连同 `key: ValueKey(_index)` 一起复位到顶部。
  final ScrollController _scrollController = ScrollController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = AppScope.of(context).reviewCards;
    _settings = AppScope.of(context).settings;
    _load();
  }

  bool get _simpleMode =>
      _settings?.get(SettingsKeys.reviewSimpleMode) ?? false;

  bool get _showSourceSetting =>
      _settings?.get(SettingsKeys.reviewShowSource) ?? true;

  Future<void> _load() async {
    final ReviewCardRepository? repository = _repository;
    if (repository == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final SettingsRepository? settings = _settings;
      final int dailyNew =
          settings?.get(SettingsKeys.reviewDailyNew) ??
          SettingsKeys.reviewDailyNew.defaultValue;
      final int dailyReview =
          settings?.get(SettingsKeys.reviewDailyReview) ??
          SettingsKeys.reviewDailyReview.defaultValue;
      final List<ReviewItem> due = await repository.todayQueue(
        dailyNew: dailyNew,
        dailyReview: dailyReview,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _queue = due;
        _loading = false;
        _failed = false;
        _startedAt = DateTime.now();
      });
      await _loadSources();
    } catch (error, stackTrace) {
      AppLog.error('复习队列加载失败', error, stackTrace);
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

  Future<void> _loadSources() async {
    final ReviewCardRepository? repository = _repository;
    if (repository == null || _queue.isEmpty || _index >= _queue.length) {
      return;
    }
    final List<VocabSource> sources = await repository.sourcesOf(
      _queue[_index].card,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _sources = sources;
      _sourceIndex = 0;
    });
  }

  Future<void> _rate(ReviewRating rating) async {
    if (_busy) {
      return;
    }
    final ReviewCardRepository? repository = _repository;
    if (repository == null || _queue.isEmpty || _index >= _queue.length) {
      return;
    }
    _busy = true;
    try {
      final ReviewItem item = _queue[_index];
      await repository.rate(item: item, rating: rating, sessionId: _sessionId);
      if (!mounted) {
        return;
      }
      setState(() {
        _ratedCardIds.add(item.card.id);
        _index++;
        _showAnswer = false;
        _sources = const <VocabSource>[];
        _sourceIndex = 0;
        _grade = null;
        _answerController.clear();
        _sessionRatings.add(rating);
        _undoStack.add(const _UndoRecord.rated());
      });
      _resetScroll();
      await _loadSources();
    } on ReviewSchedConflictException catch (error, stackTrace) {
      // 这张卡在别处（另一会话 / 阅读器）已经更新过：手里的快照作废，
      // 重取当前卡并按最新排期让用户再评一次，不能停在原地报「未预期错误」。
      AppLog.error('复习评分撞到排期冲突', error, stackTrace);
      if (!mounted) {
        return;
      }
      await _refreshCurrentCard(_conflictNotice(AppLocalizations.of(context)));
    } catch (error, stackTrace) {
      AppLog.error('复习评分失败', error, stackTrace);
      if (!mounted) {
        return;
      }
      showMessage(context, AppLocalizations.of(context).errorUnknownBody);
    } finally {
      _busy = false;
    }
  }

  /// 冲突后重取某张卡：换成库里的最新排期；卡已经不是「现在该出」的
  /// （被别处暂停 / 删除 / 推到未来）就从会话里去掉，绝不拿旧快照再评一次。
  ///
  /// 去掉卡时只动队列、不动 `_index`：已处理前缀的长度不变，撤销栈与
  /// `_index` 的对应关系不会被破坏。
  Future<void> _refreshCardAt(int position, String notice) async {
    final ReviewCardRepository? repository = _repository;
    if (repository == null || position < 0 || position >= _queue.length) {
      return;
    }
    final ReviewItem? fresh = await repository.dueItemOf(
      _queue[position].card.id,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      final List<ReviewItem> next = List<ReviewItem>.of(_queue);
      if (fresh == null) {
        next.removeAt(position);
      } else {
        next[position] = fresh;
      }
      _queue = next;
      _showAnswer = false;
      _grade = null;
      _answerController.clear();
      _sources = const <VocabSource>[];
      _sourceIndex = 0;
    });
    showMessage(context, notice);
    _resetScroll();
    await _loadSources();
  }

  /// 冲突后重取当前卡。
  Future<void> _refreshCurrentCard(String notice) =>
      _refreshCardAt(_index, notice);

  /// 撤销记录永久失效（日志已被别处撤掉 / 排期已被别处更新）：把这条记录
  /// 出栈并退回这张卡，按库里最新排期重取或跳过 —— 撤销按钮不能一直点不动。
  Future<void> _abandonUndoRecord(String notice) async {
    setState(() {
      _undoStack.removeLast();
      _index--;
      _showAnswer = false;
      _grade = null;
      _answerController.clear();
      _sources = const <VocabSource>[];
      _sourceIndex = 0;
    });
    await _refreshCardAt(_index, notice);
  }

  /// 暂停后的排期快照：只把 phase 换成 suspended，其余字段原样保留。
  ///
  /// `suspend` 只改 phase，所以撤销暂停时用暂停前的快照就能构造出期望值，
  /// 交给 `resume` 过与 `rate` 同一把乐观锁。
  ReviewSched _suspendedSnapshot(ReviewSched before) => ReviewSched(
    cardId: before.cardId,
    phase: CardPhase.suspended,
    step: before.step,
    stability: before.stability,
    difficulty: before.difficulty,
    reps: before.reps,
    lapses: before.lapses,
    leech: before.leech,
    dueAt: before.dueAt,
    lastReviewAt: before.lastReviewAt,
  );

  /// 提交输入题：判「对 / 接近 / 不对」后翻面，评分仍由用户定。
  void _submit() {
    if (_queue.isEmpty || _index >= _queue.length) {
      return;
    }
    final ReviewCard card = _queue[_index].card;
    final AnswerGrade grade = AnswerJudge.judge(
      _answerController.text,
      card.answer ?? card.back,
    );
    setState(() {
      _grade = grade;
      _showAnswer = true;
    });
  }

  @override
  void dispose() {
    _answerController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 换卡后把卡面滚回顶部：长卡向下滚过再评分，下一张不能从中段开始。
  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.jumpTo(0);
    });
  }

  /// 撤销上一张：评分删本条会话日志并还原调度，暂停只恢复。
  ///
  /// 记录在写库成功之后才出栈：异常、`!mounted` 或冲突都补回来，
  /// 一次失败不能把撤销入口整个丢掉。真撤不了（日志已被别处撤掉 / 排期已被
  /// 别处更新）则出栈并退回这张卡，避免撤销按钮永久点不动。
  Future<void> _undo() async {
    final ReviewCardRepository? repository = _repository;
    if (repository == null || _busy || _undoStack.isEmpty) {
      return;
    }
    if (_index == 0) {
      // 队列已退到第一张：没有可回退的步骤，给一次明确反馈而不是静默。
      showMessage(context, AppLocalizations.of(context).reviewUndoEmpty);
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    _busy = true;
    try {
      final _UndoRecord last = _undoStack.last;
      final ReviewItem previous = _queue[_index - 1];
      if (last.isRated) {
        final bool undone = await repository.undo(
          cardId: previous.card.id,
          sessionId: _sessionId,
        );
        if (!mounted) {
          return;
        }
        if (!undone) {
          // 日志已被别处撤掉，或这张卡在别处又评过（排期不再是那次评分的结果）：
          // 这条记录永久不可撤销，出栈并退回这张卡按最新排期重取。
          await _abandonUndoRecord(l10n.reviewUndoEmpty);
          return;
        }
        setState(() {
          _undoStack.removeLast();
          _index--;
          if (_ratedCardIds.isNotEmpty) {
            _ratedCardIds.removeLast();
          }
          _showAnswer = false;
          _sources = const <VocabSource>[];
          _sourceIndex = 0;
          _grade = null;
          _answerController.clear();
          if (_sessionRatings.isNotEmpty) {
            _sessionRatings.removeLast();
          }
          // 只回退评分与索引：队列里的卡每张只出一次，撤销不增删队列。
        });
      } else {
        final bool resumed = await repository.resume(
          cardId: previous.card.id,
          expected: _suspendedSnapshot(last.beforeSuspend!),
        );
        if (!mounted) {
          return;
        }
        if (!resumed) {
          // 暂停之后又被别处动过：这条撤销同样不可完成，出栈并重取。
          await _abandonUndoRecord(l10n.reviewUndoEmpty);
          return;
        }
        setState(() {
          _undoStack.removeLast();
          _index--;
          _showAnswer = false;
          _sources = const <VocabSource>[];
          _sourceIndex = 0;
        });
      }
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.reviewUndone);
      _resetScroll();
      await _loadSources();
    } catch (error, stackTrace) {
      AppLog.error('复习撤销失败', error, stackTrace);
      if (!mounted) {
        return;
      }
      showMessage(context, AppLocalizations.of(context).errorUnknownBody);
    } finally {
      _busy = false;
    }
  }

  /// 不再复习：暂停并跳过这一张。
  ///
  /// 暂停也过乐观锁：卡在别处已经变了就重取（或跳过），不能把别人的新进度
  /// 盖成暂停，也不记撤销记录。
  Future<void> _suspendCurrent() async {
    if (_busy) {
      return;
    }
    final ReviewCardRepository? repository = _repository;
    if (repository == null || _queue.isEmpty || _index >= _queue.length) {
      return;
    }
    _busy = true;
    try {
      final ReviewItem current = _queue[_index];
      final bool suspended = await repository.suspend(
        cardId: current.card.id,
        expected: current.sched,
      );
      if (!mounted) {
        return;
      }
      if (!suspended) {
        await _refreshCurrentCard(
          _conflictNotice(AppLocalizations.of(context)),
        );
        return;
      }
      setState(() {
        _index++;
        _showAnswer = false;
        _sources = const <VocabSource>[];
        _sourceIndex = 0;
        _grade = null;
        _answerController.clear();
        _undoStack.add(_UndoRecord.suspended(beforeSuspend: current.sched));
      });
      _resetScroll();
      await _loadSources();
    } catch (error, stackTrace) {
      AppLog.error('复习暂停失败', error, stackTrace);
      if (!mounted) {
        return;
      }
      showMessage(context, AppLocalizations.of(context).errorUnknownBody);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool finished = !_loading && _index >= _queue.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reviewSessionTitle),
        actions: <Widget>[
          if (_undoStack.isNotEmpty)
            IconButton(
              onPressed: _undo,
              icon: const Icon(LucideIcons.undo2),
              tooltip: l10n.reviewUndo,
              iconSize: 18,
            ),
          if (!finished)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.x2),
              child: Center(
                child: Text(
                  l10n.reviewProgress(_index + 1, _queue.length),
                  style: tokens.typography.caption.copyWith(
                    color: tokens.colors.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
          // 暂停是低频、近似不可逆的动作：收进 AppBar 菜单，不再贴着评分行。
          if (!finished)
            PopupMenuButton<_SessionAction>(
              tooltip: l10n.reviewSuspend,
              icon: const Icon(LucideIcons.moreHorizontal),
              onSelected: (_SessionAction action) {
                switch (action) {
                  case _SessionAction.suspend:
                    _suspendCurrent();
                }
              },
              itemBuilder: (BuildContext context) =>
                  <PopupMenuEntry<_SessionAction>>[
                    PopupMenuItem<_SessionAction>(
                      value: _SessionAction.suspend,
                      child: Text(l10n.reviewSuspend),
                    ),
                  ],
            ),
        ],
      ),
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: SafeArea(
          top: false,
          child: _loading
              ? _buildLoading()
              : _failed
              ? _buildError(l10n)
              : finished
              ? _buildFinished(l10n, tokens)
              : _buildCard(l10n, tokens),
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: SizedBox(
        width: AppSpacing.x4,
        height: AppSpacing.x4,
        child: CircularProgressIndicator(strokeWidth: AppStroke.focused),
      ),
    );
  }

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

  Widget _buildFinished(AppLocalizations l10n, AppTokens tokens) {
    final int minutes = DateTime.now().difference(_startedAt).inMinutes;
    int count(ReviewRating rating) =>
        _sessionRatings.where((ReviewRating r) => r == rating).length;
    final List<String> breakdown = <String>[
      if (count(ReviewRating.again) > 0)
        '${l10n.reviewAgain} ${count(ReviewRating.again)}',
      if (count(ReviewRating.hard) > 0)
        '${l10n.reviewHard} ${count(ReviewRating.hard)}',
      if (count(ReviewRating.good) > 0)
        '${l10n.reviewGood} ${count(ReviewRating.good)}',
      if (count(ReviewRating.easy) > 0)
        '${l10n.reviewEasy} ${count(ReviewRating.easy)}',
    ];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              LucideIcons.checkCircle,
              size: 48,
              color: tokens.colors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.x4),
            Text(l10n.reviewDone, style: tokens.typography.body),
            const SizedBox(height: AppSpacing.x2),
            Text(
              l10n.reviewSessionSummary(_reviewedCount, minutes),
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            if (breakdown.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.x1),
              Text(
                breakdown.join(' · '),
                textAlign: TextAlign.center,
                style: tokens.typography.caption2.copyWith(
                  color: tokens.colors.textTertiary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.x6),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonConfirm),
            ),
          ],
        ),
      ),
    );
  }

  /// 键盘：空格出答案、1–4 评分、Ctrl+Z 撤销、Esc 退出（桌面端用）。
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final bool finished = !_loading && _index >= _queue.length;
    if (HardwareKeyboard.instance.isControlPressed &&
        event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (_undoStack.isNotEmpty) {
        _undo();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (finished || _loading || _failed) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      final bool inputCard =
          _index < _queue.length && _queue[_index].card.exercise != 'recognize';
      // 输入题里空格是打字，不抢去当「显示答案」。
      if (!inputCard && !_showAnswer) {
        setState(() => _showAnswer = true);
      }
      return KeyEventResult.handled;
    }
    if (!_showAnswer) {
      return KeyEventResult.ignored;
    }
    final bool simple = _simpleMode;
    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.digit1) {
      _rate(ReviewRating.again);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit2) {
      _rate(simple ? ReviewRating.good : ReviewRating.hard);
      return KeyEventResult.handled;
    }
    if (!simple && key == LogicalKeyboardKey.digit3) {
      _rate(ReviewRating.good);
      return KeyEventResult.handled;
    }
    if (!simple && key == LogicalKeyboardKey.digit4) {
      _rate(ReviewRating.easy);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildCard(AppLocalizations l10n, AppTokens tokens) {
    final ReviewItem item = _queue[_index];
    final ReviewCard card = item.card;
    final VocabSource? source = _sources.isEmpty
        ? null
        : _sources[_sourceIndex.clamp(0, _sources.length - 1)];
    final bool showSource = _showSourceSetting;
    final bool inputExercise = card.exercise != 'recognize';
    final String expected = card.answer ?? card.back;
    final CardHints hints = CardHints.parse(card.payload);

    // 卡面字号按题型分档：认词卡是单个词，用 display（32 已是上限）；
    // 回忆 / 填空 / 句子是长文本，用 title(17) 左对齐，别让一句占满首屏。
    final TextStyle frontStyle =
        (inputExercise ? tokens.typography.title : tokens.typography.display)
            .copyWith(color: tokens.colors.text);
    final TextAlign frontAlign = inputExercise
        ? TextAlign.left
        : TextAlign.center;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                return SingleChildScrollView(
                  // 换卡换 key：配合 controller 让下一张从卡面顶部开始。
                  key: ValueKey<int>(_index),
                  controller: _scrollController,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.x6,
                      ),
                      child: Align(
                        // 短卡垂直居中；长卡从顶部开始滚。
                        alignment: Alignment.center,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 560),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(AppSpacing.x6),
                                decoration: BoxDecoration(
                                  color: tokens.colors.bgElev,
                                  borderRadius: AppRadius.borderLarge,
                                  border: Border.all(
                                    color: tokens.colors.line,
                                    width: AppStroke.regular,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: inputExercise
                                      ? CrossAxisAlignment.start
                                      : CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Text(
                                      card.front,
                                      textAlign: frontAlign,
                                      style: frontStyle,
                                    ),
                                    if (!_showAnswer &&
                                        (hints.hint ?? '')
                                            .isNotEmpty) ...<Widget>[
                                      const SizedBox(height: AppSpacing.x2),
                                      Text(
                                        '${l10n.reviewHint}：${hints.hint}',
                                        textAlign: frontAlign,
                                        style: tokens.typography.caption2
                                            .copyWith(
                                              color: tokens.colors.textTertiary,
                                            ),
                                      ),
                                    ],
                                    if (_showAnswer) ...<Widget>[
                                      const SizedBox(height: AppSpacing.x4),
                                      if (inputExercise) ...<Widget>[
                                        Semantics(
                                          label: switch (_grade) {
                                            AnswerGrade.right =>
                                              l10n.reviewAnswerRight,
                                            AnswerGrade.near =>
                                              l10n.reviewAnswerNear,
                                            AnswerGrade.wrong =>
                                              l10n.reviewAnswerWrong,
                                            null => '',
                                          },
                                          child: Icon(
                                            switch (_grade) {
                                              AnswerGrade.right =>
                                                LucideIcons.checkCircle2,
                                              AnswerGrade.near =>
                                                LucideIcons.alertCircle,
                                              AnswerGrade.wrong =>
                                                LucideIcons.xCircle,
                                              null => LucideIcons.circle,
                                            },
                                            size: _gradeIconSize,
                                            color: _grade == AnswerGrade.right
                                                ? tokens.colors.accent
                                                : _grade == AnswerGrade.near
                                                ? tokens.colors.textSecondary
                                                : tokens.colors.danger,
                                          ),
                                        ),
                                        const SizedBox(height: AppSpacing.x1),
                                        ..._buildAnswerLines(
                                          l10n,
                                          tokens,
                                          card,
                                          expected,
                                          hints,
                                        ),
                                      ] else
                                        Text(
                                          card.back.isEmpty
                                              ? l10n.reviewNoMeaning
                                              : card.back,
                                          textAlign: frontAlign,
                                          style: tokens.typography.body
                                              .copyWith(
                                                color: tokens.colors.text,
                                              ),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                              if (source != null && showSource) ...<Widget>[
                                const SizedBox(height: AppSpacing.x2),
                                // 出处只留顶部 1px 分隔线：一屏只有卡面一层描边。
                                Container(
                                  padding: const EdgeInsets.all(AppSpacing.x3),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      top: BorderSide(
                                        color: tokens.colors.line,
                                        width: AppStroke.regular,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Text(
                                              l10n.reviewSourceLine,
                                              style: tokens.typography.caption2
                                                  .copyWith(
                                                    color: tokens
                                                        .colors
                                                        .textTertiary,
                                                  ),
                                            ),
                                          ),
                                          if (_sources.length > 1) ...<Widget>[
                                            Text(
                                              '${_sourceIndex + 1}/${_sources.length}',
                                              style: tokens.typography.caption2
                                                  .copyWith(
                                                    color: tokens
                                                        .colors
                                                        .textTertiary,
                                                    fontFeatures:
                                                        const <FontFeature>[
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                  ),
                                            ),
                                            IconButton(
                                              tooltip: l10n.commonBack,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: _sourceIndex == 0
                                                  ? null
                                                  : () => setState(
                                                      () => _sourceIndex -= 1,
                                                    ),
                                              icon: const Icon(
                                                LucideIcons.chevronLeft,
                                                size: 16,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: l10n.commonConfirm,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed:
                                                  _sourceIndex >=
                                                      _sources.length - 1
                                                  ? null
                                                  : () => setState(
                                                      () => _sourceIndex += 1,
                                                    ),
                                              icon: const Icon(
                                                LucideIcons.chevronRight,
                                                size: 16,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.x1),
                                      Text(
                                        source.sentenceText,
                                        style: tokens.typography.caption
                                            .copyWith(height: 1.6),
                                      ),
                                      const SizedBox(height: AppSpacing.x2),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          onPressed: () =>
                                              Navigator.of(context).push<void>(
                                                MaterialPageRoute<void>(
                                                  builder: (_) => ReaderPage(
                                                    bookId: source.bookId,
                                                    initialChapterId:
                                                        source.chapterId,
                                                    initialOffset:
                                                        source.startOffset,
                                                  ),
                                                ),
                                              ),
                                          child: Text(l10n.notebookOpenBook),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          if (!_showAnswer)
            inputExercise
                ? Column(
                    children: <Widget>[
                      TextField(
                        controller: _answerController,
                        autofocus: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        style: tokens.typography.body,
                        decoration: InputDecoration(
                          hintText: l10n.reviewAnswerHint,
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      SizedBox(
                        height: AppSizes.buttonLarge,
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _submit,
                          child: Text(l10n.reviewSubmit),
                        ),
                      ),
                    ],
                  )
                : SizedBox(
                    height: AppSizes.buttonLarge,
                    child: FilledButton(
                      onPressed: () => setState(() => _showAnswer = true),
                      child: Text(l10n.reviewShowAnswer),
                    ),
                  )
          else
            _buildRatingButtons(l10n),
          const SizedBox(height: AppSpacing.x3),
        ],
      ),
    );
  }

  /// 背面内容：答案与背面相同时只显示一次，正面不再重复渲染 `back`。
  ///
  /// 回忆 / 填空卡的 `answer == back` 是常态，旧实现会在「正确答案：X」
  /// 下面再渲染一遍 X；现在合并成一行，并保留「正确答案」标签。
  List<Widget> _buildAnswerLines(
    AppLocalizations l10n,
    AppTokens tokens,
    ReviewCard card,
    String expected,
    CardHints hints,
  ) {
    final String back = card.back.isEmpty ? l10n.reviewNoMeaning : card.back;
    // 背面是答案本身，按正文级字号与 text 色显示，不再降级成灰字。
    final TextStyle backStyle = tokens.typography.body.copyWith(
      color: tokens.colors.text,
    );
    final String? sentence = hints.sentence;
    return <Widget>[
      if (expected.isEmpty)
        Text(back, style: backStyle)
      else if (expected == card.back)
        Text('${l10n.reviewCorrectAnswer}：$expected', style: backStyle)
      else ...<Widget>[
        Text(
          '${l10n.reviewCorrectAnswer}：$expected',
          style: tokens.typography.caption.copyWith(
            color: tokens.colors.textTertiary,
          ),
        ),
        const SizedBox(height: AppSpacing.x1),
        Text(back, style: backStyle),
      ],
      if ((sentence ?? '').isNotEmpty &&
          sentence != card.back &&
          sentence != expected)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.x2),
          child: Text(
            sentence!,
            style: tokens.typography.caption2.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
        ),
    ];
  }

  /// 评分行：默认四档并排；系统字号 ≥1.2 时改 2×2，避免被省略号截断。
  Widget _buildRatingButtons(AppLocalizations l10n) {
    final List<_RatingButton> buttons = <_RatingButton>[
      _RatingButton(
        label: l10n.reviewAgain,
        onTap: () => _rate(ReviewRating.again),
      ),
      if (!_simpleMode)
        _RatingButton(
          label: l10n.reviewHard,
          onTap: () => _rate(ReviewRating.hard),
        ),
      _RatingButton(
        label: l10n.reviewGood,
        onTap: () => _rate(ReviewRating.good),
      ),
      if (!_simpleMode)
        _RatingButton(
          label: l10n.reviewEasy,
          onTap: () => _rate(ReviewRating.easy),
        ),
    ];
    if (_simpleMode) {
      return Row(
        children: <Widget>[
          Expanded(child: buttons[0]),
          const SizedBox(width: AppSpacing.x2),
          Expanded(child: buttons[1]),
        ],
      );
    }
    if (MediaQuery.textScalerOf(context).scale(1) < 1.2) {
      return Row(
        children: <Widget>[
          Expanded(child: buttons[0]),
          const SizedBox(width: AppSpacing.x2),
          Expanded(child: buttons[1]),
          const SizedBox(width: AppSpacing.x2),
          Expanded(child: buttons[2]),
          const SizedBox(width: AppSpacing.x2),
          Expanded(child: buttons[3]),
        ],
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = (constraints.maxWidth - AppSpacing.x2) / 2;
        return Wrap(
          spacing: AppSpacing.x2,
          runSpacing: AppSpacing.x2,
          children: <Widget>[
            for (final _RatingButton button in buttons)
              SizedBox(width: width, child: button),
          ],
        );
      },
    );
  }
}

/// 撤销栈里的一步：评分走日志回退，暂停走恢复。
///
/// 暂停记录要留暂停前的排期快照：撤销暂停走 `resume` 的乐观锁，而锁比对的
/// 是「暂停后」的排期（phase=suspended），页面用这份快照构造期望值。
///
/// 恢复语义：记录只在写库成功后才出栈，失败（异常 / 冲突 / 页面已销毁）时
/// 留在栈里；真撤不了的记录由页面出栈并重取该卡，不会永久卡住撤销按钮。
class _UndoRecord {
  const _UndoRecord.rated() : beforeSuspend = null;

  const _UndoRecord.suspended({required this.beforeSuspend});

  /// 暂停前的排期快照；评分记录为 null。
  final ReviewSched? beforeSuspend;

  bool get isRated => beforeSuspend == null;
}

/// AppBar 菜单里的低频动作。
enum _SessionAction { suspend }

class _RatingButton extends StatelessWidget {
  const _RatingButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return SizedBox(
      height: AppSizes.buttonLarge,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          // 内边距 16 → 8：把宽度留给文字，360dp 上四档并排也不挤。
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
          side: BorderSide(
            color: tokens.colors.lineStrong,
            width: AppStroke.regular,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.borderMedium,
          ),
        ),
        // 字号放大或英文标签偏长时按比例缩小，不用省略号截断。
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1),
        ),
      ),
    );
  }
}
