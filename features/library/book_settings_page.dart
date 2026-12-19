import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/router.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/tokens/reader_defaults.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/design/widgets/settings_widgets.dart';
import 'package:dogearpage/features/settings/reader_preview.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// 本书设置：为单本书覆盖全局的阅读与翻译设置。
///
/// 覆盖按 key 逐项存在 `book_settings` 里；页面只在进入时读一次覆盖表，
/// 之后每次写入都同步更新本地快照，避免逐次重读存储。
/// 没有覆盖的行显示「跟随全局」，有覆盖的行显示「已单独设置」。
class BookSettingsPage extends StatefulWidget {
  const BookSettingsPage({super.key, required this.bookId});

  final String bookId;

  @override
  State<BookSettingsPage> createState() => _BookSettingsPageState();
}

class _BookSettingsPageState extends State<BookSettingsPage> {
  SettingsRepository? _settings;

  /// key.id → 存储里的原始字符串；只在本页读写，不需要每次回库。
  Map<String, String> _overrides = <String, String>{};

  bool _started = false;
  bool _loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _settings = AppScope.of(context).settings;
    _load();
  }

  @override
  void didUpdateWidget(BookSettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId == widget.bookId) {
      return;
    }
    // 同一个 State 换了书：覆盖表必须重读，否则显示上一本书的值。
    _overrides = <String, String>{};
    _loading = true;
    _load();
  }

  Future<void> _load() async {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      setState(() => _loading = false);
      return;
    }
    final Map<String, String> overrides = await settings.bookOverrides(
      widget.bookId,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _overrides = overrides;
      _loading = false;
    });
  }

  /// 当前生效值：有覆盖取覆盖，否则取全局值。
  T _valueOf<T>(SettingKey<T> key) {
    final String? raw = _overrides[key.id];
    if (raw == null) {
      return _settings!.get(key);
    }
    // 坏行按「没有覆盖」处理：回落默认值而不是 codec 的 0。
    return key.codec.tryDecode(raw) ?? key.defaultValue;
  }

  bool _isOverridden<T>(SettingKey<T> key) => _overrides.containsKey(key.id);

  Future<void> _setOverride<T>(SettingKey<T> key, T value) async {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return;
    }
    // 点已选中项不写覆盖：值没变，却会把它从「跟随全局」变成「已单独设置」。
    if (_valueOf(key) == value) {
      return;
    }
    await settings.setBookOverride<T>(widget.bookId, key, value);
    if (!mounted) {
      return;
    }
    setState(() => _overrides[key.id] = key.codec.encode(value));
  }

  Future<void> _clearOverride<T>(SettingKey<T> key) async {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return;
    }
    await settings.clearBookOverride(widget.bookId, key.id);
    if (!mounted) {
      return;
    }
    setState(() => _overrides.remove(key.id));
  }

  Future<void> _resetAll() async {
    if (_overrides.isEmpty) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.bookSettingsResetAll),
        content: Text(l10n.bookSettingsFollowGlobal),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            // 一次清掉本书全部覆盖：破坏性动作，用 danger 底。
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.bg,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return;
    }
    await settings.clearAllBookOverrides(widget.bookId);
    if (!mounted) {
      return;
    }
    setState(() => _overrides.clear());
    showMessage(context, l10n.bookSettingsResetHint);
  }

  @override
  Widget build(BuildContext context) {
    final SettingsRepository? settings = _settings;
    if (settings == null) {
      return const SizedBox.shrink();
    }
    // 全局默认值可能在本页之外被改（AppBar 的「阅读默认值」入口）：整页跟着
    // 设置重建，否则预览已经是新字号，行里的数值与「跟随全局」标记仍是旧值。
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) => _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    return Scaffold(
      backgroundColor: tokens.colors.bg,
      appBar: AppBar(
        backgroundColor: tokens.colors.bg,
        title: Text(l10n.bookSettingsTitle),
        actions: <Widget>[
          // 从阅读器底栏进来后也能一键回到全局默认值。
          TextButton(
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.reader),
            child: Text(l10n.settingsReaderDefaults),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? Center(
                child: SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(
                    minHeight: AppStroke.progressBar,
                    backgroundColor: tokens.colors.line,
                    color: tokens.colors.accent,
                  ),
                ),
              )
            : Column(
                children: <Widget>[
                  // 预览与全局阅读设置页共用同一套换算，改哪一项都能立刻看到。
                  // 预览固定在顶部，不随下方分组滚动。
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: horizontal),
                    child: ReaderPreview(
                      settings: _settings!,
                      overrides: _overrides,
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        horizontal,
                        0,
                        horizontal,
                        AppSpacing.sectionLarge,
                      ),
                      children: <Widget>[
                        _buildOverrideCount(tokens, l10n),
                        CollapsibleSection(
                          title: l10n.readerSettings,
                          child: _buildReadingGroup(l10n),
                        ),
                        CollapsibleSection(
                          title: l10n.settingsSectionTranslate,
                          initiallyExpanded: false,
                          child: _buildTranslateGroup(l10n),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildOverrideCount(AppTokens tokens, AppLocalizations l10n) {
    final int count = _overrides.length;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '${l10n.bookSettingsOverridden} $count',
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: count == 0 ? null : _resetAll,
            style: _compactTextButton,
            child: Text(l10n.bookSettingsResetAll),
          ),
        ],
      ),
    );
  }

  Widget _buildReadingGroup(AppLocalizations l10n) {
    final ReadingFlow flow = _valueOf(SettingsKeys.readerFlow);
    final ReaderFontSetting font = _valueOf(SettingsKeys.readerFont);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ListGroup(
          children: <Widget>[
            _BookChoiceRow(
              label: l10n.readerSettingsFlowScroll,
              selected: flow == ReadingFlow.scroll,
              overridden: _isOverridden(SettingsKeys.readerFlow),
              onTap: () =>
                  _setOverride(SettingsKeys.readerFlow, ReadingFlow.scroll),
              onReset: () => _clearOverride(SettingsKeys.readerFlow),
            ),
            _BookChoiceRow(
              label: l10n.readerSettingsFlowPage,
              selected: flow == ReadingFlow.page,
              overridden: _isOverridden(SettingsKeys.readerFlow),
              onTap: () =>
                  _setOverride(SettingsKeys.readerFlow, ReadingFlow.page),
              onReset: () => _clearOverride(SettingsKeys.readerFlow),
            ),
            _BookChoiceRow(
              label: l10n.readerFontInter,
              selected: font == ReaderFontSetting.inter,
              overridden: _isOverridden(SettingsKeys.readerFont),
              onTap: () => _setOverride(
                SettingsKeys.readerFont,
                ReaderFontSetting.inter,
              ),
              onReset: () => _clearOverride(SettingsKeys.readerFont),
            ),
            _BookChoiceRow(
              label: l10n.readerFontSerif,
              selected: font == ReaderFontSetting.serif,
              overridden: _isOverridden(SettingsKeys.readerFont),
              onTap: () => _setOverride(
                SettingsKeys.readerFont,
                ReaderFontSetting.serif,
              ),
              onReset: () => _clearOverride(SettingsKeys.readerFont),
            ),
          ],
        ),
        _BookSlider(
          title: l10n.readerSettingsFontSize,
          value: _valueOf(SettingsKeys.readerFontSize),
          min: ReaderDefaults.fontSizeMin,
          max: ReaderDefaults.fontSizeMax,
          step: ReaderDefaults.fontSizeStep,
          label: (double value) => value.toStringAsFixed(0),
          overridden: _isOverridden(SettingsKeys.readerFontSize),
          onChangedEnd: (double value) =>
              _setOverride(SettingsKeys.readerFontSize, value),
          onReset: () => _clearOverride(SettingsKeys.readerFontSize),
        ),
        _BookSlider(
          title: l10n.readerSettingsLineHeight,
          value: _valueOf(SettingsKeys.readerLineHeight),
          min: ReaderDefaults.lineHeightMin,
          max: ReaderDefaults.lineHeightMax,
          step: ReaderDefaults.lineHeightStep,
          label: (double value) => value.toStringAsFixed(2),
          overridden: _isOverridden(SettingsKeys.readerLineHeight),
          onChangedEnd: (double value) =>
              _setOverride(SettingsKeys.readerLineHeight, value),
          onReset: () => _clearOverride(SettingsKeys.readerLineHeight),
        ),
        _BookSlider(
          title: l10n.readerSettingsMargin,
          value: _valueOf(SettingsKeys.readerMargin),
          min: ReaderDefaults.marginMin,
          max: ReaderDefaults.marginMax,
          // ReaderDefaults 只定义了页边距的范围，没有步进；与全局设置页一致按 2 走。
          step: 2,
          label: (double value) => value.toStringAsFixed(0),
          overridden: _isOverridden(SettingsKeys.readerMargin),
          onChangedEnd: (double value) =>
              _setOverride(SettingsKeys.readerMargin, value),
          onReset: () => _clearOverride(SettingsKeys.readerMargin),
        ),
      ],
    );
  }

  Widget _buildTranslateGroup(AppLocalizations l10n) {
    final TranslateTargetSetting target = _valueOf(
      SettingsKeys.translateTarget,
    );
    return ListGroup(
      children: <Widget>[
        for (final TranslateTargetSetting option
            in TranslateTargetSetting.values)
          _BookChoiceRow(
            label: _targetLabel(l10n, option),
            selected: target == option,
            overridden: _isOverridden(SettingsKeys.translateTarget),
            onTap: () => _setOverride(SettingsKeys.translateTarget, option),
            onReset: () => _clearOverride(SettingsKeys.translateTarget),
          ),
      ],
    );
  }

  /// 目标语言的显示名。语言名用各自写法，不翻译。
  String _targetLabel(AppLocalizations l10n, TranslateTargetSetting value) {
    return switch (value) {
      TranslateTargetSetting.zh => l10n.translateTargetZh,
      TranslateTargetSetting.en => l10n.translateTargetEn,
      TranslateTargetSetting.ja => l10n.translateTargetJa,
      TranslateTargetSetting.ko => l10n.translateTargetKo,
      TranslateTargetSetting.fr => l10n.translateTargetFr,
      TranslateTargetSetting.de => l10n.translateTargetDe,
      TranslateTargetSetting.es => l10n.translateTargetEs,
      TranslateTargetSetting.ru => l10n.translateTargetRu,
    };
  }
}

/// 紧凑文字按钮：标题行里的「恢复默认 / 跟随全局」不撑高整行。
final ButtonStyle _compactTextButton = TextButton.styleFrom(
  minimumSize: const Size(0, AppSizes.buttonSmall),
  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
  visualDensity: VisualDensity.compact,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// 单选项行：复用 [ChoiceRow]，在行尾补「当前是否覆盖」与恢复入口。
///
/// 状态只画在当前选中的那一行：未选中的选项不代表这本书的当前取值，
/// 逐行重复「跟随全局」只会变成噪声。
class _BookChoiceRow extends StatelessWidget {
  const _BookChoiceRow({
    required this.label,
    required this.selected,
    required this.overridden,
    required this.onTap,
    required this.onReset,
  });

  final String label;
  final bool selected;
  final bool overridden;
  final VoidCallback onTap;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Row(
      children: <Widget>[
        Expanded(
          child: ChoiceRow(label: label, selected: selected, onTap: onTap),
        ),
        if (selected)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.x4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  overridden
                      ? l10n.bookSettingsOverridden
                      : l10n.bookSettingsFollowGlobal,
                  style: overridden
                      ? tokens.typography.caption.copyWith(
                          color: tokens.colors.textTertiary,
                        )
                      : tokens.typography.caption2.copyWith(
                          color: tokens.colors.textTertiary,
                        ),
                ),
                if (overridden)
                  TextButton(
                    onPressed: onReset,
                    style: _compactTextButton,
                    child: Text(l10n.bookSettingsUseGlobal),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 数值行：标题 + 当前值 + 状态 + （有覆盖时）恢复默认，下面是滑杆。
///
/// 拖动只改 [_dragging]，抬手（`onChangeEnd`）才写单书覆盖。
class _BookSlider extends StatefulWidget {
  const _BookSlider({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.label,
    required this.overridden,
    required this.onChangedEnd,
    required this.onReset,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final double step;
  final String Function(double value) label;
  final bool overridden;
  final ValueChanged<double> onChangedEnd;
  final VoidCallback onReset;

  @override
  State<_BookSlider> createState() => _BookSliderState();
}

class _BookSliderState extends State<_BookSlider> {
  /// 拖动中的临时值；为空时显示传入的当前值。
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final double value = (_dragging ?? widget.value)
        .clamp(widget.min, widget.max)
        .toDouble();
    final int divisions = ((widget.max - widget.min) / widget.step)
        .round()
        .clamp(1, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x2,
            AppSpacing.x4,
            AppSpacing.x2,
            AppSpacing.x1,
          ),
          child: Row(
            children: <Widget>[
              Text(
                widget.title,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                widget.label(value),
                style: tokens.typography.body.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
              Text(
                widget.overridden
                    ? l10n.bookSettingsOverridden
                    : l10n.bookSettingsFollowGlobal,
                style: widget.overridden
                    ? tokens.typography.caption.copyWith(
                        color: tokens.colors.textTertiary,
                      )
                    : tokens.typography.caption2.copyWith(
                        color: tokens.colors.textTertiary,
                      ),
              ),
              if (widget.overridden)
                TextButton(
                  onPressed: widget.onReset,
                  style: _compactTextButton,
                  // 这个按钮的动作是「跟随全局」，不是「恢复默认」。
                  child: Text(l10n.bookSettingsUseGlobal),
                ),
            ],
          ),
        ),
        ListGroup(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
              child: Slider(
                value: value,
                min: widget.min,
                max: widget.max,
                divisions: divisions,
                label: widget.label(value),
                onChanged: (double next) => setState(() => _dragging = next),
                onChangeEnd: (double next) {
                  setState(() => _dragging = null);
                  widget.onChangedEnd(
                    next.clamp(widget.min, widget.max).toDouble(),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
