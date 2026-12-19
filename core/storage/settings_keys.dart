import 'package:dogearpage/design/tokens/reader_defaults.dart';

/// 主题模式：三选一单选，不设"跟随下的临时切换"。见《策划书》12.1。
enum ThemeModeSetting { system, light, dark }

/// 界面语言：首次启动跟随系统，可强制切换。见《策划书》6.8。
enum InterfaceLanguage { system, zh, en }

/// 阅读方式：上下滑动 / 翻页。见《策划书》6.6。
enum ReadingFlow { scroll, page }

/// 阅读正文字体：内置西文 Inter 或内置精简宋体。
enum ReaderFontSetting { inter, serif }

/// 分窗方向：左右并排 / 上下叠放。
enum SplitDirection { side, stack }

/// 副窗内容：笔记 / 原文章 / 其他文章 / 浏览器。
enum SplitContent { notes, chapter, other, browser }

/// 分窗浏览器提交网址时的打开方式：内嵌 WebView / 系统默认浏览器。
enum BrowserOpenMode { embedded, external }

/// 副窗显示：仅原文 / 原文与译文对照 / 仅译文。
enum SplitDisplay { original, paired, translated }

/// 两窗滚动关系：独立 / 按段落联动 / 按比例联动。
enum SplitScroll { independent, paragraph, ratio }

/// 对照粒度：逐段配对 / 逐句配对。
enum SplitGranularity { paragraph, sentence }

/// 对照排列：原文与译文上下成对 / 译文直接替换原文。
enum SplitPairLayout { stacked, replace }

/// 阅读背景：跟随主题 / 预设色 / 自定义色。
enum ReaderBackgroundSetting { theme, paper, sepia, gray, dark, black, custom }

/// 背景材质：纯色 / 纸纹。
enum ReaderTextureSetting { none, paper }

/// 翻译来源：先免费公共接口，再用户自填 Key 的商业接口。
enum TranslateProviderSetting { mymemory, deepl, azure }

/// 译文目标语言。首版只做中文与英文两种。
enum TranslateTargetSetting { zh, en, ja, ko, fr, de, es, ru }

extension TranslateTargetSettingX on TranslateTargetSetting {
  /// 目标语言代码；DeepL 要大写，Azure 要 BCP-47，取用时再转换。
  String get code => name;
}

/// 界面语言取值工具。
extension InterfaceLanguageX on InterfaceLanguage {
  /// 语言代码；跟随系统时为 null。
  String? get languageCode => switch (this) {
    InterfaceLanguage.system => null,
    InterfaceLanguage.zh => 'zh',
    InterfaceLanguage.en => 'en',
  };
}

/// 值编解码：数据库里只存字符串，类型信息由 [SettingKey] 携带。
abstract class SettingCodec<T> {
  const SettingCodec();

  String encode(T value);

  T decode(String raw);

  /// 宽松解析：认不出值时返回 null，由调用方回落到该键的默认值。
  ///
  /// 默认实现认为 [decode] 自己带回落（字符串原样、枚举与布尔都能给出
  /// 确定值）；数值类覆盖它，否则坏行会被读成 0——在「每日上限」里 0 是
  /// 「不限」、在背景色里是透明，都是最危险的方向。
  T? tryDecode(String raw) => decode(raw);
}

/// 字符串原样存取。
class StringCodec extends SettingCodec<String> {
  const StringCodec();

  @override
  String encode(String value) => value;

  @override
  String decode(String raw) => raw;
}

/// 布尔：存 `true` / `false`。
class BoolCodec extends SettingCodec<bool> {
  const BoolCodec();

  @override
  String encode(bool value) => value ? 'true' : 'false';

  @override
  bool decode(String raw) => raw == 'true';

  /// 只认 `true` / `false`。库里的坏值（手工改过、旧版本写过）返回 `null`，
  /// 由调用方回落该键默认值——默认 true 的项不能因为一个坏行被读成 false。
  @override
  bool? tryDecode(String raw) {
    if (raw == 'true') {
      return true;
    }
    if (raw == 'false') {
      return false;
    }
    return null;
  }
}

/// 浮点：按十进制文本存取，避免精度噪声进入设置。
class DoubleCodec extends SettingCodec<double> {
  const DoubleCodec();

  @override
  String encode(double value) => value.toStringAsFixed(2);

  @override
  double decode(String raw) => tryDecode(raw) ?? 0;

  @override
  double? tryDecode(String raw) {
    final double? parsed = double.tryParse(raw);
    return parsed != null && parsed.isFinite ? parsed : null;
  }
}

/// 整数。
class IntCodec extends SettingCodec<int> {
  const IntCodec();

  @override
  String encode(int value) => value.toString();

  @override
  int decode(String raw) => tryDecode(raw) ?? 0;

  @override
  int? tryDecode(String raw) => int.tryParse(raw);
}

/// 枚举：存枚举名；无法识别时回落默认值。
class EnumCodec<E extends Enum> extends SettingCodec<E> {
  const EnumCodec(this.values, this.fallback);

  final List<E> values;
  final E fallback;

  @override
  String encode(E value) => value.name;

  @override
  E decode(String raw) {
    for (final E value in values) {
      if (value.name == raw) {
        return value;
      }
    }
    return fallback;
  }
}

/// 一个设置项的定义：标识、默认值、编解码。
///
/// 默认值只在这里出现一次，界面与逻辑共同读取（单一真源）。
class SettingKey<T> {
  const SettingKey({
    required this.id,
    required this.defaultValue,
    required this.codec,
  });

  final String id;
  final T defaultValue;
  final SettingCodec<T> codec;
}

/// 全部设置项。
class SettingsKeys {
  const SettingsKeys._();

  // 外观
  static const SettingKey<ThemeModeSetting> themeMode =
      SettingKey<ThemeModeSetting>(
        id: 'appearance.theme_mode',
        defaultValue: ThemeModeSetting.system,
        codec: EnumCodec<ThemeModeSetting>(
          ThemeModeSetting.values,
          ThemeModeSetting.system,
        ),
      );

  static const SettingKey<bool> highContrast = SettingKey<bool>(
    id: 'appearance.high_contrast',
    defaultValue: false,
    codec: BoolCodec(),
  );

  // 界面
  static const SettingKey<InterfaceLanguage> interfaceLanguage =
      SettingKey<InterfaceLanguage>(
        id: 'interface.language',
        defaultValue: InterfaceLanguage.system,
        codec: EnumCodec<InterfaceLanguage>(
          InterfaceLanguage.values,
          InterfaceLanguage.system,
        ),
      );

  static const SettingKey<bool> navExpanded = SettingKey<bool>(
    id: 'interface.nav_expanded',
    defaultValue: false,
    codec: BoolCodec(),
  );

  // 复习
  // 0 表示不限。默认值按《策划书》8.6 的建议：每天新词 20、复习 100。
  static const SettingKey<int> reviewDailyNew = SettingKey<int>(
    id: 'review.daily_new',
    defaultValue: 20,
    codec: IntCodec(),
  );

  static const SettingKey<int> reviewDailyReview = SettingKey<int>(
    id: 'review.daily_review',
    defaultValue: 100,
    codec: IntCodec(),
  );

  static const SettingKey<bool> reviewSimpleMode = SettingKey<bool>(
    id: 'review.simple_mode',
    defaultValue: false,
    codec: BoolCodec(),
  );

  /// 卡片背面是否显示出处句。原先与「简单模式」绑在一起，现在拆开单独控制。
  static const SettingKey<bool> reviewShowSource = SettingKey<bool>(
    id: 'review.show_source',
    defaultValue: true,
    codec: BoolCodec(),
  );

  // 翻译
  // 默认关闭：翻译会把选中的句子发到第三方接口，必须由用户明确打开。
  static const SettingKey<bool> translateOnline = SettingKey<bool>(
    id: 'translate.online',
    defaultValue: false,
    codec: BoolCodec(),
  );

  static const SettingKey<TranslateProviderSetting> translateProvider =
      SettingKey<TranslateProviderSetting>(
        id: 'translate.provider',
        defaultValue: TranslateProviderSetting.mymemory,
        codec: EnumCodec<TranslateProviderSetting>(
          TranslateProviderSetting.values,
          TranslateProviderSetting.mymemory,
        ),
      );

  static const SettingKey<TranslateTargetSetting> translateTarget =
      SettingKey<TranslateTargetSetting>(
        id: 'translate.target',
        defaultValue: TranslateTargetSetting.zh,
        codec: EnumCodec<TranslateTargetSetting>(
          TranslateTargetSetting.values,
          TranslateTargetSetting.zh,
        ),
      );

  // 用户自填的接口 Key，只存在本地库，不上传也不写日志。
  static const SettingKey<String> translateApiKey = SettingKey<String>(
    id: 'translate.api_key',
    defaultValue: '',
    codec: StringCodec(),
  );

  static const SettingKey<String> translateRegion = SettingKey<String>(
    id: 'translate.region',
    defaultValue: '',
    codec: StringCodec(),
  );

  // 阅读默认值（全局默认；单书可覆盖）
  static const SettingKey<double> readerFontSize = SettingKey<double>(
    id: 'reader.font_size',
    defaultValue: ReaderDefaults.fontSize,
    codec: DoubleCodec(),
  );

  /// 正文下方的行内备注字号：默认 13，范围 11–18。
  ///
  /// 与正文字号分开：备注是「看过的旁注」，放大正文时不该跟着把脚注撑开。
  static const SettingKey<double> readerNoteInlineSize = SettingKey<double>(
    id: 'reader.note_inline_size',
    defaultValue: 13,
    codec: DoubleCodec(),
  );

  static const SettingKey<double> readerLineHeight = SettingKey<double>(
    id: 'reader.line_height',
    defaultValue: ReaderDefaults.lineHeight,
    codec: DoubleCodec(),
  );

  static const SettingKey<double> readerParagraphSpacing = SettingKey<double>(
    id: 'reader.paragraph_spacing_em',
    defaultValue: ReaderDefaults.paragraphSpacingEm,
    codec: DoubleCodec(),
  );

  // 阅读正文用哪套内置字体（宋体只覆盖 GB2312 + 拉丁）。
  static const SettingKey<ReaderFontSetting> readerFont =
      SettingKey<ReaderFontSetting>(
        id: 'reader.font',
        defaultValue: ReaderFontSetting.inter,
        codec: EnumCodec<ReaderFontSetting>(
          ReaderFontSetting.values,
          ReaderFontSetting.inter,
        ),
      );

  // 页边距（左右）：小 16 / 中 24 / 大 32。
  static const SettingKey<double> readerMargin = SettingKey<double>(
    id: 'reader.horizontal_margin',
    defaultValue: 24,
    codec: DoubleCodec(),
  );

  static const SettingKey<ReadingFlow> readerFlow = SettingKey<ReadingFlow>(
    id: 'reader.flow',
    defaultValue: ReadingFlow.scroll,
    codec: EnumCodec<ReadingFlow>(ReadingFlow.values, ReadingFlow.scroll),
  );

  static const SettingKey<bool> readerFirstLineIndent = SettingKey<bool>(
    id: 'reader.first_line_indent',
    defaultValue: true,
    codec: BoolCodec(),
  );

  // 分窗对照
  static const SettingKey<bool> readerSplitOpen = SettingKey<bool>(
    id: 'reader.split_open',
    defaultValue: false,
    codec: BoolCodec(),
  );

  static const SettingKey<SplitDirection> readerSplitDirection =
      SettingKey<SplitDirection>(
        id: 'reader.split_direction',
        defaultValue: SplitDirection.side,
        codec: EnumCodec<SplitDirection>(
          SplitDirection.values,
          SplitDirection.side,
        ),
      );

  /// 副窗占比：0.25–0.75，默认对半。
  static const SettingKey<double> readerSplitFraction = SettingKey<double>(
    id: 'reader.split_fraction',
    defaultValue: 0.5,
    codec: DoubleCodec(),
  );

  static const SettingKey<BrowserOpenMode> browserOpenMode =
      SettingKey<BrowserOpenMode>(
        id: 'browser.open_mode',
        defaultValue: BrowserOpenMode.embedded,
        codec: EnumCodec<BrowserOpenMode>(
          BrowserOpenMode.values,
          BrowserOpenMode.embedded,
        ),
      );

  /// 分窗浏览器主页：打开浏览器且没有上次地址时自动加载。留空表示不自动
  /// 打开，停在输入网址的引导态；恢复默认回到 [browserHomePageDefault]。
  static const String browserHomePageDefault = 'https://example.com';

  static const SettingKey<String> browserHomePage = SettingKey<String>(
    id: 'browser.home_page',
    defaultValue: browserHomePageDefault,
    codec: StringCodec(),
  );

  static const SettingKey<SplitContent> readerSplitContent =
      SettingKey<SplitContent>(
        id: 'reader.split_content',
        defaultValue: SplitContent.chapter,
        codec: EnumCodec<SplitContent>(
          SplitContent.values,
          SplitContent.chapter,
        ),
      );

  static const SettingKey<SplitDisplay> readerSplitDisplay =
      SettingKey<SplitDisplay>(
        id: 'reader.split_display',
        defaultValue: SplitDisplay.original,
        codec: EnumCodec<SplitDisplay>(
          SplitDisplay.values,
          SplitDisplay.original,
        ),
      );

  static const SettingKey<SplitScroll> readerSplitScroll =
      SettingKey<SplitScroll>(
        id: 'reader.split_scroll',
        defaultValue: SplitScroll.paragraph,
        codec: EnumCodec<SplitScroll>(
          SplitScroll.values,
          SplitScroll.paragraph,
        ),
      );

  /// 副窗「其他文章」指向的章节；为空表示还没选。
  static const SettingKey<String> readerSplitChapter = SettingKey<String>(
    id: 'reader.split_chapter',
    defaultValue: '',
    codec: StringCodec(),
  );

  /// 阅读统计开关：关掉后不再累计每日字数。
  static const SettingKey<bool> statisticsEnabled = SettingKey<bool>(
    id: 'stats.enabled',
    defaultValue: true,
    codec: BoolCodec(),
  );

  // 阅读背景
  static const SettingKey<ReaderBackgroundSetting> readerBackground =
      SettingKey<ReaderBackgroundSetting>(
        id: 'reader.background',
        defaultValue: ReaderBackgroundSetting.theme,
        codec: EnumCodec<ReaderBackgroundSetting>(
          ReaderBackgroundSetting.values,
          ReaderBackgroundSetting.theme,
        ),
      );

  /// 自定义背景色，0xAARRGGBB。
  static const SettingKey<int> readerBackgroundColor = SettingKey<int>(
    id: 'reader.background_color',
    defaultValue: 0xFFFAF7F0,
    codec: IntCodec(),
  );

  /// 背景图片的本地路径；为空表示不用图片。
  static const SettingKey<String> readerBackgroundImage = SettingKey<String>(
    id: 'reader.background_image',
    defaultValue: '',
    codec: StringCodec(),
  );

  static const SettingKey<ReaderTextureSetting> readerTexture =
      SettingKey<ReaderTextureSetting>(
        id: 'reader.texture',
        defaultValue: ReaderTextureSetting.none,
        codec: EnumCodec<ReaderTextureSetting>(
          ReaderTextureSetting.values,
          ReaderTextureSetting.none,
        ),
      );

  /// 对照粒度，分窗对照用。
  static const SettingKey<SplitGranularity> readerSplitGranularity =
      SettingKey<SplitGranularity>(
        id: 'reader.split_granularity',
        defaultValue: SplitGranularity.paragraph,
        codec: EnumCodec<SplitGranularity>(
          SplitGranularity.values,
          SplitGranularity.paragraph,
        ),
      );

  static const SettingKey<SplitPairLayout> readerSplitPair =
      SettingKey<SplitPairLayout>(
        id: 'reader.split_pair',
        defaultValue: SplitPairLayout.stacked,
        codec: EnumCodec<SplitPairLayout>(
          SplitPairLayout.values,
          SplitPairLayout.stacked,
        ),
      );

  /// 全部设置项，供校验与遍历使用。
  ///
  /// 顺序与文件里的定义顺序一致；新增设置项必须同步加进来，否则校验与
  /// 备份恢复的遍历会漏掉它。
  static final List<SettingKey<Object>> all = <SettingKey<Object>>[
    themeMode,
    highContrast,
    interfaceLanguage,
    navExpanded,
    reviewDailyNew,
    reviewDailyReview,
    reviewSimpleMode,
    reviewShowSource,
    translateOnline,
    translateProvider,
    translateTarget,
    translateApiKey,
    translateRegion,
    readerFontSize,
    readerNoteInlineSize,
    readerLineHeight,
    readerParagraphSpacing,
    readerFont,
    readerMargin,
    readerFlow,
    readerFirstLineIndent,
    readerSplitOpen,
    readerSplitDirection,
    readerSplitFraction,
    readerSplitContent,
    browserOpenMode,
    browserHomePage,
    readerSplitDisplay,
    readerSplitScroll,
    readerSplitChapter,
    readerSplitGranularity,
    readerSplitPair,
    statisticsEnabled,
    readerBackground,
    readerBackgroundColor,
    readerBackgroundImage,
    readerTexture,
  ].cast<SettingKey<Object>>();
}
