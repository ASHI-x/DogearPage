import 'dart:convert';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/review_card_repository.dart';
import 'package:dogearpage/core/library/vocab.dart';
import 'package:dogearpage/core/library/vocab_repository.dart';
import 'package:dogearpage/core/review/cloze.dart';
import 'package:dogearpage/core/review/vocab_export.dart';
import 'package:dogearpage/core/utils/app_log.dart';
import 'package:dogearpage/core/utils/file_saver.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 生词库：全部词条、状态与删除。
class VocabPage extends StatefulWidget {
  const VocabPage({super.key});

  @override
  State<VocabPage> createState() => _VocabPageState();
}

class _VocabPageState extends State<VocabPage> {
  VocabRepository? _repository;
  List<Vocab> _items = const <Vocab>[];
  VocabState? _filter;
  String _query = '';
  bool _loading = true;
  bool _failed = false;
  bool _started = false;

  /// 写操作（批量暂停 / 导出）在途：按钮禁用，AppBar 下挂一条线性进度。
  bool _busy = false;

  /// 进度值 0–1；null 表示不确定进度（只转条）。
  double? _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _repository = AppScope.of(context).vocab;
    _reload();
  }

  Future<void> _reload() async {
    final VocabRepository? repository = _repository;
    if (repository == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      // 生词库要能看到暂停词，否则「已暂停」筛选与恢复入口都没有数据。
      final List<Vocab> items = await repository.listVocab(
        includeSuspended: true,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _items = items;
        _loading = false;
        _failed = false;
      });
    } catch (error, stackTrace) {
      AppLog.error('生词库加载失败', error, stackTrace);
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

  String _stateLabel(VocabState state, AppLocalizations l10n) {
    return switch (state) {
      VocabState.newWord => l10n.vocabStateNew,
      VocabState.learning => l10n.vocabStateLearning,
      VocabState.mastered => l10n.vocabStateMastered,
      // 暂停不是「已掌握」；现有文案里最接近的是「不再复习这张」。
      VocabState.suspended => l10n.vocabStateSuspended,
    };
  }

  /// 给一个词再加一种问法：回忆（义→词）或填空（语境挖空）。
  Future<void> _addExercise(Vocab vocab, String exercise) async {
    final ReviewCardRepository? cards = AppScope.of(context).reviewCards;
    final VocabRepository? repository = _repository;
    if (cards == null || repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<VocabSource> sources = await repository.sourcesOf(vocab.id);
    if (!mounted) {
      return;
    }
    try {
      if (exercise == 'produce') {
        final String meaning = (vocab.meaning ?? '').trim();
        if (meaning.isEmpty) {
          showMessage(context, l10n.reviewNeedMeaning);
          return;
        }
        final bool added = await cards.addExercise(
          vocabId: vocab.id,
          exercise: 'produce',
          front: meaning,
          back: vocab.term,
          answer: vocab.term,
        );
        if (!mounted) {
          return;
        }
        showMessage(
          context,
          added ? l10n.reviewExerciseAdded : l10n.reviewExerciseExists,
        );
      } else {
        if (sources.isEmpty) {
          showMessage(context, l10n.reviewNeedSource);
          return;
        }
        final String sentence = sources.first.sentenceText;
        // 词边界匹配；词形对不上（run vs running）时退回该句最长词，
        // 不误报「先加一条出处」——出处其实是有的。
        final ClozePick? pick = Cloze.blankTerm(sentence, vocab.term);
        if (pick == null) {
          showMessage(context, l10n.reviewNeedSource);
          return;
        }
        final bool added = await cards.addExercise(
          vocabId: vocab.id,
          exercise: 'cloze',
          front: pick.blanked,
          back: pick.target,
          answer: pick.target,
          payload: jsonEncode(<String, String>{
            'sentence': sentence,
            if ((vocab.meaning ?? '').trim().isNotEmpty)
              'hint': vocab.meaning!.trim(),
          }),
        );
        if (!mounted) {
          return;
        }
        showMessage(
          context,
          added ? l10n.reviewExerciseAdded : l10n.reviewExerciseExists,
        );
      }
      await _reload();
    } catch (error, stackTrace) {
      AppLog.error('生词加问法失败', error, stackTrace);
      if (mounted) {
        showMessage(context, l10n.vocabUpdateFailed);
      }
    }
  }

  /// 暂停/恢复这个词的所有卡片（词汇本身的状态）。
  ///
  /// 走仓储的批量方法：一次事务把该词全部卡片改完，中途失败不会留下
  /// 「一半暂停」的词（旧实现逐卡 update，一半成功时界面与队列对不上）。
  Future<void> _toggleSuspend(Vocab vocab) async {
    final ReviewCardRepository? cards = AppScope.of(context).reviewCards;
    if (cards == null || _busy) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _progress = null;
    });
    try {
      if (vocab.state == VocabState.suspended) {
        await cards.resumeAllForVocab(vocab.id);
      } else {
        await cards.suspendAllForVocab(vocab.id);
      }
      await _reload();
    } catch (error, stackTrace) {
      AppLog.error('生词暂停切换失败', error, stackTrace);
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.vocabUpdateFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _delete(Vocab vocab) async {
    final VocabRepository? repository = _repository;
    if (repository == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.vocabDelete),
        content: Text(vocab.term),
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
    if (confirmed != true) {
      return;
    }
    try {
      await repository.deleteVocab(vocab.id);
      await _reload();
      if (!mounted) {
        return;
      }
      // 软删除没有确认感：删除后至少给一条提示，别让词条无声消失。
      showMessage(context, l10n.vocabDeleted);
    } catch (error, stackTrace) {
      AppLog.error('删除生词失败', error, stackTrace);
      if (mounted) {
        showMessage(context, l10n.vocabUpdateFailed);
      }
    }
  }

  /// 导出 Anki TSV：正面、背面、例句、出处四列。
  ///
  /// 只导出当前筛选/搜索下看得见的词（`_visible`），并一次批量取全部出处；
  /// 旧实现逐词 `sourcesOf` 是 N+1 查询，500 词要 500 次往返。
  Future<void> _exportAnki() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final VocabRepository? repository = _repository;
    if (repository == null || _busy) {
      return;
    }
    final List<Vocab> items = _visible;
    if (items.isEmpty) {
      showMessage(context, l10n.reviewExportEmpty);
      return;
    }
    setState(() {
      _busy = true;
      _progress = 0;
    });
    try {
      final Map<String, List<VocabSource>> sources = await repository
          .sourcesOfMany(items.map((Vocab item) => item.id));
      if (!mounted) {
        return;
      }
      setState(() => _progress = 0.6);
      final String tsv = VocabExport.ankiTsv(items, sources);
      // 组装完就满格：后面的系统保存对话框不进我们的进度。
      setState(() => _progress = 1);
      final String? saved = await FileSaver.save(
        fileName: VocabExport.fileName(DateTime.now()),
        // 带 UTF-8 BOM：Anki 能读，Windows 上用 Excel 打开中文也不乱码。
        bytes: VocabExport.tsvBytes(tsv),
        mime: 'text/tab-separated-values',
        dialogTitle: l10n.reviewExportAnki,
      );
      if (!mounted) {
        return;
      }
      if (saved != null) {
        showMessage(context, l10n.reviewExportDone);
      }
    } catch (error, stackTrace) {
      AppLog.error('生词导出失败', error, stackTrace);
      if (!mounted) {
        return;
      }
      showMessage(context, l10n.reviewExportFailed);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _editMeaning(Vocab vocab) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController(
      text: vocab.meaning ?? '',
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.vocabEditMeaningTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(hintText: l10n.vocabMeaningHint),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: Text(l10n.readerSaveNote),
          ),
        ],
      ),
    );
    // 退场动画期间输入框还在监听，立即 dispose 会抛 used-after-disposed。
    if (result == null || !mounted) {
      return;
    }
    try {
      await _repository?.updateMeaning(vocab.id, result);
      await _reload();
    } catch (error, stackTrace) {
      AppLog.error('保存释义失败', error, stackTrace);
      if (mounted) {
        showMessage(context, l10n.vocabUpdateFailed);
      }
    }
  }

  List<Vocab> get _visible {
    final String query = _query.trim().toLowerCase();
    return _items
        .where((Vocab v) {
          if (_filter != null && v.state != _filter) {
            return false;
          }
          if (query.isEmpty) {
            return true;
          }
          return v.term.toLowerCase().contains(query) ||
              (v.meaning ?? '').toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.vocabListTitle),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.reviewExportAnki,
            onPressed: _busy ? null : _exportAnki,
            icon: const Icon(LucideIcons.download),
          ),
        ],
        // 导出走文件对话框，可能停在系统弹窗里几秒：明确给一条进度，
        // 不让「点了没反应」变成重复点击。
        bottom: _busy
            ? PreferredSize(
                preferredSize: const Size.fromHeight(AppStroke.progressBar),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: AppStroke.progressBar,
                ),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? _buildLoading()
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
                  icon: LucideIcons.bookMarked,
                  description: l10n.vocabEmpty,
                  actionLabel: l10n.commonBack,
                  onAction: () => Navigator.of(context).pop(),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.x4,
                      AppSpacing.x2,
                      AppSpacing.x4,
                      0,
                    ),
                    child: TextField(
                      onChanged: (String value) =>
                          setState(() => _query = value),
                      style: tokens.typography.body,
                      decoration: InputDecoration(
                        hintText: l10n.vocabSearchHint,
                        isDense: true,
                        prefixIcon: const Icon(
                          LucideIcons.search,
                          size: AppSizes.iconVisual,
                        ),
                      ),
                    ),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    // 与搜索框隔 12：筛选行是独立的一组，不能贴着输入框。
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.x4,
                      AppSpacing.x3,
                      AppSpacing.x4,
                      0,
                    ),
                    child: Row(
                      children: <Widget>[
                        AppFilterChip(
                          label: l10n.vocabFilterAll,
                          selected: _filter == null,
                          onTap: () => setState(() => _filter = null),
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        for (final VocabState state in <VocabState>[
                          VocabState.newWord,
                          VocabState.learning,
                          VocabState.mastered,
                          VocabState.suspended,
                        ])
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.x2,
                            ),
                            child: AppFilterChip(
                              label: _stateLabel(state, l10n),
                              selected: _filter == state,
                              onTap: () => setState(() => _filter = state),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(child: _buildList(tokens, l10n)),
                ],
              ),
      ),
    );
  }

  Widget _buildList(AppTokens tokens, AppLocalizations l10n) {
    final List<Vocab> items = _visible;
    if (items.isEmpty) {
      return EmptyState.compact(
        icon: LucideIcons.search,
        title: l10n.vocabFilterEmpty,
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        AppSpacing.x2,
        AppSpacing.pageHorizontal(isDesktop: tokens.isDesktop),
        AppSpacing.sectionLarge,
      ),
      itemCount: items.length,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: AppStroke.regular,
        thickness: AppStroke.regular,
        color: tokens.colors.line,
        indent: AppSpacing.x4,
      ),
      itemBuilder: (BuildContext context, int index) {
        final Vocab vocab = items[index];
        final String meaning = (vocab.meaning ?? '').trim();
        return InkWell(
          onTap: () => _editMeaning(vocab),
          // 行高统一 72（含副标题的列表档），与设置/笔记的行节奏一致。
          child: SizedBox(
            height: AppSizes.listItemTwoLine,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          // 长词（uncharacteristically）与放大字号下必须能省略，
                          // 否则整行会黄黑溢出。
                          Flexible(
                            flex: 3,
                            child: Text(
                              vocab.term,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typography.title,
                            ),
                          ),
                          if (meaning.isNotEmpty) ...<Widget>[
                            const SizedBox(width: AppSpacing.x2),
                            Flexible(
                              flex: 2,
                              child: Text(
                                meaning,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typography.caption.copyWith(
                                  color: tokens.colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(
                        <String>[
                          _stateLabel(vocab.state, l10n),
                          if (vocab.sourceCount > 0)
                            l10n.notebookEntryCount(vocab.sourceCount),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.caption2.copyWith(
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                PopupMenuButton<_VocabAction>(
                  tooltip: l10n.vocabActions,
                  icon: const Icon(LucideIcons.moreVertical),
                  onSelected: (_VocabAction action) {
                    switch (action) {
                      case _VocabAction.editMeaning:
                        _editMeaning(vocab);
                      case _VocabAction.addProduce:
                        _addExercise(vocab, 'produce');
                      case _VocabAction.addCloze:
                        _addExercise(vocab, 'cloze');
                      case _VocabAction.toggleSuspend:
                        _toggleSuspend(vocab);
                      case _VocabAction.delete:
                        _delete(vocab);
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<_VocabAction>>[
                        PopupMenuItem<_VocabAction>(
                          value: _VocabAction.editMeaning,
                          child: Text(l10n.vocabEditMeaningTitle),
                        ),
                        PopupMenuItem<_VocabAction>(
                          value: _VocabAction.addProduce,
                          child: Text(l10n.reviewAddProduce),
                        ),
                        PopupMenuItem<_VocabAction>(
                          value: _VocabAction.addCloze,
                          child: Text(l10n.reviewAddCloze),
                        ),
                        PopupMenuItem<_VocabAction>(
                          value: _VocabAction.toggleSuspend,
                          child: Text(
                            vocab.state == VocabState.suspended
                                ? l10n.reviewResume
                                : l10n.reviewSuspend,
                          ),
                        ),
                        PopupMenuItem<_VocabAction>(
                          value: _VocabAction.delete,
                          child: Text(
                            l10n.vocabDelete,
                            style: TextStyle(color: tokens.colors.danger),
                          ),
                        ),
                      ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 生词条目的操作。
enum _VocabAction { editMeaning, addProduce, addCloze, toggleSuspend, delete }
