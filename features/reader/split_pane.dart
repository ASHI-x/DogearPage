import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_filter_chip.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 按换行切段并去掉空段；返回的序号就是原文段落序号。
///
/// 副窗的排版与主窗共用「段落」这个单位，两窗按段联动靠的就是这份序号。
List<String> splitParagraphs(String text) {
  return text
      .split('\n')
      .map((String line) => line.trim())
      .where((String line) => line.isNotEmpty)
      .toList(growable: false);
}

/// 把一个段落切成句子，保留句末标点。
///
/// 逐句对照用；只按中日英的句末标点切，缩写里的点不单独处理，
/// 切多了也不影响阅读，切少了仍按整句配对。
List<String> splitSentences(String paragraph) {
  final List<String> sentences = <String>[];
  final RegExp pattern = RegExp(r'[^。！？!?\.]*[。！？!?\.]+|[^。！？!?\.]+$');
  for (final RegExpMatch match in pattern.allMatches(paragraph)) {
    final String text = match.group(0)?.trim() ?? '';
    if (text.isNotEmpty) {
      sentences.add(text);
    }
  }
  return sentences.isEmpty ? <String>[paragraph] : sentences;
}

/// 组装副窗要绘制的文本，同时给出「显示段序号 → 原文段序号」。
///
/// 译文以原文文本为键：逐句对照时一句一条译文，逐段对照时一段一条，
/// 换粒度只换组装方式，不动译文缓存。
(String, List<int>) buildSplitDisplay({
  required String source,
  required List<String> paragraphs,
  required Map<String, String> translations,
  required SplitDisplay display,
  SplitGranularity granularity = SplitGranularity.paragraph,
}) {
  if (display == SplitDisplay.original) {
    return (
      source,
      List<int>.generate(paragraphs.length, (int index) => index),
    );
  }
  final StringBuffer buffer = StringBuffer();
  final List<int> map = <int>[];
  for (int index = 0; index < paragraphs.length; index++) {
    final String paragraph = paragraphs[index];
    final List<String> units = granularity == SplitGranularity.sentence
        ? splitSentences(paragraph)
        : <String>[paragraph];
    for (final String unit in units) {
      final String translation = (translations[unit] ?? '').trim();
      if (display == SplitDisplay.paired) {
        buffer.writeln(unit);
        map.add(index);
        if (translation.isNotEmpty) {
          buffer.writeln(translation);
          map.add(index);
        }
      } else {
        buffer.writeln(translation.isEmpty ? unit : translation);
        map.add(index);
      }
    }
  }
  return (buffer.toString(), map);
}

/// 分窗设置里第三个方向选项的文字。设置键暂时只有左右/上下两个枚举值，
/// 悬浮态是阅读页 State 里的临时布局，不落盘，所以这里不新增 l10n 键。
const String splitFloatingLabel = '悬浮';

/// 悬浮窗落盘之外的最小尺寸（逻辑像素）。
const double splitFloatingMinWidth = 160;
const double splitFloatingMinHeight = 180;

const String splitFloatingDragHint = '拖动标题条移动悬浮窗';
const String splitFloatingResizeHint = '拖动右下角调整悬浮窗大小';

/// 分窗设置的当前值。只承载界面要显示的那几项，持久化由阅读页负责。
class SplitViewState {
  const SplitViewState({
    required this.direction,
    required this.fraction,
    required this.content,
    required this.display,
    required this.scroll,
    required this.granularity,
    required this.pair,
    this.floating = false,
  });

  final SplitDirection direction;

  /// 副窗占比，0.25–0.75。
  final double fraction;

  final SplitContent content;
  final SplitDisplay display;
  final SplitScroll scroll;
  final SplitGranularity granularity;
  final SplitPairLayout pair;

  /// 副窗是否为悬浮小窗（左右/上下之外的第三种布局，仅 State 保存）。
  final bool floating;
}

/// 分窗设置面板。
///
/// 分组与阅读设置保持一致：一行一个选项，副标题一律不写，
/// 解释性文字只留在代码注释里。
class SplitSheet extends StatefulWidget {
  const SplitSheet({
    required this.initial,
    required this.onDirection,
    this.onFloating,
    required this.onContent,
    required this.onDisplay,
    required this.onScroll,
    required this.onGranularity,
    required this.onPair,
    required this.onFraction,
    required this.onSwap,
    required this.onCollapse,
    required this.onClose,
    required this.onPickOther,
    super.key,
  });

  final SplitViewState initial;
  final ValueChanged<SplitDirection> onDirection;

  /// 悬浮窗开关：true 选悬浮，false 选左右/上下时自动恢复普通分窗。
  final ValueChanged<bool>? onFloating;
  final ValueChanged<SplitContent> onContent;
  final ValueChanged<SplitDisplay> onDisplay;
  final ValueChanged<SplitScroll> onScroll;
  final ValueChanged<SplitGranularity> onGranularity;
  final ValueChanged<SplitPairLayout> onPair;
  final ValueChanged<double> onFraction;
  final VoidCallback onSwap;
  final VoidCallback onCollapse;
  final VoidCallback onClose;
  final VoidCallback onPickOther;

  @override
  State<SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<SplitSheet> {
  late SplitDirection _direction = widget.initial.direction;
  late bool _floating = widget.initial.floating;
  late double _fraction = widget.initial.fraction;
  late SplitContent _content = widget.initial.content;
  late SplitDisplay _display = widget.initial.display;
  late SplitScroll _scroll = widget.initial.scroll;
  late SplitGranularity _granularity = widget.initial.granularity;
  late SplitPairLayout _pair = widget.initial.pair;

  /// 预设比例：主窗 75%（副窗 25%）/ 副窗 75%（主窗 25%）。
  void _applyFraction(double value) {
    final double next = value.clamp(0.25, 0.75);
    if ((next - _fraction).abs() < 0.001) {
      return;
    }
    setState(() => _fraction = next);
    widget.onFraction(next);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool textContent =
        _content == SplitContent.chapter || _content == SplitContent.other;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x3, bottom: AppSpacing.x2),
      child: Text(
        text,
        style: tokens.typography.caption.copyWith(
          color: tokens.colors.textTertiary,
        ),
      ),
    );

    Widget chip(String text, bool selected, VoidCallback onTap) =>
        AppFilterChip(label: text, selected: selected, onTap: onTap);

    Widget wrap(List<Widget> children) => Wrap(
      spacing: AppSpacing.x2,
      runSpacing: AppSpacing.x2,
      children: children,
    );

    return SafeArea(
      child: ConstrainedBox(
        // 面板最多占屏幕六成，选项折叠后基本只有方向和内容两行。
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.62,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4,
            0,
            AppSpacing.x4,
            AppSpacing.x4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.readerSplitTitle,
                      style: tokens.typography.title,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.readerSplitClose,
                    color: tokens.colors.danger,
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onClose();
                    },
                    icon: const Icon(LucideIcons.x),
                  ),
                ],
              ),
              label(l10n.readerSplitDirection),
              wrap(<Widget>[
                chip(
                  l10n.readerSplitSide,
                  !_floating && _direction == SplitDirection.side,
                  () {
                    setState(() {
                      _direction = SplitDirection.side;
                      _floating = false;
                    });
                    widget.onFloating?.call(false);
                    widget.onDirection(SplitDirection.side);
                  },
                ),
                chip(
                  l10n.readerSplitStack,
                  !_floating && _direction == SplitDirection.stack,
                  () {
                    setState(() {
                      _direction = SplitDirection.stack;
                      _floating = false;
                    });
                    widget.onFloating?.call(false);
                    widget.onDirection(SplitDirection.stack);
                  },
                ),
                chip(splitFloatingLabel, _floating, () {
                  setState(() => _floating = true);
                  widget.onFloating?.call(true);
                }),
              ]),
              label(l10n.readerSplitContent),
              wrap(<Widget>[
                chip(l10n.readerSplitNotes, _content == SplitContent.notes, () {
                  setState(() => _content = SplitContent.notes);
                  widget.onContent(SplitContent.notes);
                }),
                chip(
                  l10n.readerSplitChapter,
                  _content == SplitContent.chapter,
                  () {
                    setState(() => _content = SplitContent.chapter);
                    widget.onContent(SplitContent.chapter);
                  },
                ),
                chip(
                  l10n.readerSplitBrowser,
                  _content == SplitContent.browser,
                  () {
                    setState(() => _content = SplitContent.browser);
                    widget.onContent(SplitContent.browser);
                  },
                ),
                chip(l10n.readerSplitOther, _content == SplitContent.other, () {
                  setState(() => _content = SplitContent.other);
                  widget.onContent(SplitContent.other);
                  Navigator.of(context).pop();
                  widget.onPickOther();
                }),
              ]),
              if (textContent)
                CollapsibleSection(
                  title: l10n.readerSplitDisplay,
                  initiallyExpanded: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      label(l10n.readerSplitDisplay),
                      wrap(<Widget>[
                        chip(
                          l10n.readerSplitOriginal,
                          _display == SplitDisplay.original,
                          () {
                            setState(() => _display = SplitDisplay.original);
                            widget.onDisplay(SplitDisplay.original);
                          },
                        ),
                        chip(
                          l10n.readerSplitPaired,
                          _display == SplitDisplay.paired,
                          () {
                            setState(() => _display = SplitDisplay.paired);
                            widget.onDisplay(SplitDisplay.paired);
                          },
                        ),
                        chip(
                          l10n.readerSplitTranslated,
                          _display == SplitDisplay.translated,
                          () {
                            setState(() => _display = SplitDisplay.translated);
                            widget.onDisplay(SplitDisplay.translated);
                          },
                        ),
                      ]),
                      if (_display == SplitDisplay.paired) ...<Widget>[
                        label(l10n.splitPairLayout),
                        wrap(<Widget>[
                          chip(
                            l10n.splitPairStacked,
                            _pair == SplitPairLayout.stacked,
                            () {
                              setState(() => _pair = SplitPairLayout.stacked);
                              widget.onPair(SplitPairLayout.stacked);
                            },
                          ),
                          chip(
                            l10n.splitPairReplace,
                            _pair == SplitPairLayout.replace,
                            () {
                              setState(() => _pair = SplitPairLayout.replace);
                              widget.onPair(SplitPairLayout.replace);
                            },
                          ),
                        ]),
                        label(l10n.splitGranularity),
                        wrap(<Widget>[
                          chip(
                            l10n.splitGranularityParagraph,
                            _granularity == SplitGranularity.paragraph,
                            () {
                              setState(
                                () => _granularity = SplitGranularity.paragraph,
                              );
                              widget.onGranularity(SplitGranularity.paragraph);
                            },
                          ),
                          chip(
                            l10n.splitGranularitySentence,
                            _granularity == SplitGranularity.sentence,
                            () {
                              setState(
                                () => _granularity = SplitGranularity.sentence,
                              );
                              widget.onGranularity(SplitGranularity.sentence);
                            },
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              if (textContent)
                CollapsibleSection(
                  title: l10n.readerSplitScroll,
                  initiallyExpanded: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      label(l10n.readerSplitScroll),
                      wrap(<Widget>[
                        chip(
                          l10n.readerSplitIndependent,
                          _scroll == SplitScroll.independent,
                          () {
                            setState(() => _scroll = SplitScroll.independent);
                            widget.onScroll(SplitScroll.independent);
                          },
                        ),
                        chip(
                          l10n.readerSplitParagraph,
                          _scroll == SplitScroll.paragraph,
                          () {
                            setState(() => _scroll = SplitScroll.paragraph);
                            widget.onScroll(SplitScroll.paragraph);
                          },
                        ),
                        chip(
                          l10n.readerSplitRatio,
                          _scroll == SplitScroll.ratio,
                          () {
                            setState(() => _scroll = SplitScroll.ratio);
                            widget.onScroll(SplitScroll.ratio);
                          },
                        ),
                      ]),
                    ],
                  ),
                ),
              if (!_floating) ...<Widget>[
                label(l10n.readerSplitSize),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Slider(
                        value: _fraction.clamp(0.25, 0.75),
                        min: 0.25,
                        max: 0.75,
                        divisions: 10,
                        label: '${(_fraction * 100).round()}%',
                        onChanged: _applyFraction,
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${(_fraction * 100).round()}%',
                        textAlign: TextAlign.right,
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.textSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              Row(
                children: <Widget>[
                  if (!_floating)
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onSwap();
                      },
                      child: Text(l10n.readerSplitSwap),
                    ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onCollapse();
                    },
                    child: Text(l10n.readerSplitCollapse),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 设置面板里的一枚选项：描边方角，选中用强调色。
/// 副窗里的笔记列表：一条一行，点一下跳回原文。
class SplitNotesPane extends StatelessWidget {
  const SplitNotesPane({
    required this.entries,
    required this.emptyText,
    required this.onTap,
    super.key,
  });

  final List<Annotation> entries;
  final String emptyText;
  final ValueChanged<Annotation> onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textTertiary,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x3,
        AppSpacing.x2,
        AppSpacing.x3,
        AppSpacing.x6,
      ),
      itemCount: entries.length,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: AppSpacing.x3,
        thickness: AppStroke.regular,
        color: tokens.colors.line,
      ),
      itemBuilder: (BuildContext context, int index) {
        final Annotation entry = entries[index];
        final String? note = entry.noteText;
        return InkWell(
          onTap: () => onTap(entry),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.x1),
                  child: Icon(
                    entry.isNote
                        ? LucideIcons.stickyNote
                        : LucideIcons.highlighter,
                    size: 14,
                    color: tokens.colors.textTertiary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        entry.text.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.caption.copyWith(
                          color: tokens.colors.text,
                          height: 1.5,
                        ),
                      ),
                      if (note != null && note.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          note.trim(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.caption.copyWith(
                            color: tokens.colors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 拖动条：沿分窗方向拖动时回调位移，命中区 24，视觉只有 1px 描边。
class SplitHandle extends StatelessWidget {
  const SplitHandle({
    required this.axis,
    required this.onDelta,
    required this.onEnd,
    this.color,
    super.key,
  });

  final Axis axis;
  final ValueChanged<double> onDelta;
  final VoidCallback onEnd;

  /// 分隔线颜色；为空时取主题的强描边色。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Widget line = Container(
      width: axis == Axis.horizontal ? AppStroke.regular : double.infinity,
      height: axis == Axis.horizontal ? double.infinity : AppStroke.regular,
      color: color ?? tokens.colors.lineStrong,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: axis == Axis.horizontal
          ? (DragUpdateDetails details) => onDelta(details.delta.dx)
          : null,
      onVerticalDragUpdate: axis == Axis.vertical
          ? (DragUpdateDetails details) => onDelta(details.delta.dy)
          : null,
      onHorizontalDragEnd: axis == Axis.horizontal
          ? (DragEndDetails details) => onEnd()
          : null,
      onVerticalDragEnd: axis == Axis.vertical
          ? (DragEndDetails details) => onEnd()
          : null,
      child: SizedBox(
        width: axis == Axis.horizontal ? 24 : double.infinity,
        height: axis == Axis.horizontal ? double.infinity : 24,
        child: Center(child: line),
      ),
    );
  }
}
