// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => '折阅';

  @override
  String get navLibrary => '书架';

  @override
  String get navNotebook => '笔记';

  @override
  String get navReview => '复习';

  @override
  String get navSettings => '设置';

  @override
  String get navExpand => '展开导航';

  @override
  String get navCollapse => '收起导航';

  @override
  String get libraryTitle => '书架';

  @override
  String get libraryEmptyDescription => '尚未导入任何书籍。';

  @override
  String get libraryEmptyAction => '导入书籍';

  @override
  String get libraryImportUnavailable => '导入功能尚未开放。';

  @override
  String get librarySortLabel => '排序';

  @override
  String get notebookTitle => '笔记';

  @override
  String get notebookEmptyDescription => '阅读时划线或添加备注后，条目将出现在此处。';

  @override
  String get notebookEmptyAction => '返回阅读';

  @override
  String get notebookLaterHint => '划线记录将在阅读功能完成后接入。';

  @override
  String get reviewTitle => '复习';

  @override
  String get reviewEmptyDescription => '今日复习已全部完成。';

  @override
  String get reviewEmptyAction => '调整计划';

  @override
  String get reviewDueToday => '今日到期';

  @override
  String get reviewDoneToday => '今日已复习';

  @override
  String get reviewNewToday => '今日新增';

  @override
  String get reviewLaterHint => '复习调度将在生词库完成后接入。';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSectionAppearance => '外观';

  @override
  String get settingsSectionReading => '阅读';

  @override
  String get settingsSectionData => '数据';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsThemeMode => '主题';

  @override
  String get settingsThemeModeSystem => '跟随系统';

  @override
  String get settingsThemeModeLight => '昼';

  @override
  String get settingsThemeModeDark => '夜';

  @override
  String get settingsHighContrast => '高对比度';

  @override
  String get settingsHighContrastSubtitle => '取消阴影与半透明，仅保留描边。';

  @override
  String get settingsUiLanguage => '界面语言';

  @override
  String get settingsSectionLanguage => '语言';

  @override
  String get settingsLanguageSystem => '跟随系统';

  @override
  String get settingsLanguageZh => '简体中文';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsReaderDefaults => '阅读默认值';

  @override
  String get settingsReaderDefaultsSubtitle => '字号、行距、页边距与阅读方式。';

  @override
  String get settingsReaderDefaultsOpening => '阅读默认值将在阅读器完成后开放。';

  @override
  String get settingsImportExport => '数据备份';

  @override
  String get settingsImportExportSubtitle => '导出或导入本地备份包。';

  @override
  String get settingsBackupUnavailable => '备份功能尚未开放。';

  @override
  String get settingsClearCache => '清除缓存';

  @override
  String get settingsClearCacheSubtitle => '清除翻译缓存与封面缓存，不影响标注数据。';

  @override
  String get settingsClearCacheUnavailable => '清除缓存功能尚未开放。';

  @override
  String get settingsAbout => '关于折阅';

  @override
  String get settingsAboutSubtitle => '版本、许可、项目地址与数据目录。';

  @override
  String get settingsUsage => '使用说明';

  @override
  String get settingsUsageSubtitle => '阅读操作、手势与快捷键、导入格式与常见问题。';

  @override
  String get settingsUsageUnavailable => '使用说明尚未编写。';

  @override
  String get appearanceTitle => '主题';

  @override
  String get appearanceModeSection => '模式';

  @override
  String get appearanceModeSubtitle => '三选一，改动立即生效。';

  @override
  String get appearanceHighContrastSection => '对比度';

  @override
  String get appearanceHighContrastEnabled => '已开启高对比度';

  @override
  String get appearanceHighContrastDisabled => '使用常规对比度';

  @override
  String get languageTitle => '界面语言';

  @override
  String get languageSystemSubtitle => '首次启动跟随系统语言，可在此强制切换。';

  @override
  String get aboutTitle => '关于折阅';

  @override
  String get aboutVersion => '版本';

  @override
  String get aboutBuild => '构建';

  @override
  String get aboutBuildDate => '构建日期';

  @override
  String get aboutLicense => '开源许可';

  @override
  String get aboutLicenseValue => 'AGPL-3.0';

  @override
  String get aboutProjectHome => '项目地址';

  @override
  String get aboutProjectHomeValue => 'dogearpage.app';

  @override
  String get aboutAuthor => '作者';

  @override
  String get aboutAuthorValue => '阿柿 / 犬犬';

  @override
  String get aboutDataPath => '数据目录';

  @override
  String get aboutThirdParty => '第三方许可';

  @override
  String get aboutSectionResources => '资源与许可';

  @override
  String get aboutThirdPartySubtitle => '内置词典、字体、翻译模型与 OCR 模型的许可信息。';

  @override
  String get aboutThirdPartyUnavailable => '第三方资源将在相应组件接入后列出。';

  @override
  String get aboutTagline => '折页而读。纯本地运行的外语精读工具。';

  @override
  String get commonNotAvailableYet => '该功能尚未开放。';

  @override
  String get commonBack => '返回';

  @override
  String get commonRetry => '重试';

  @override
  String get errorStorageInit => '无法打开本地数据库。数据目录可能不可写或磁盘空间不足。请检查后重启应用。';

  @override
  String get errorStorageInitAction => '重试';

  @override
  String get errorUnknownTitle => '应用启动失败';

  @override
  String get errorUnknownBody => '发生了未预期的错误。可重试一次；反复出现时请附上日志反馈。';

  @override
  String get bootLoading => '正在准备本地数据';

  @override
  String get readerTitle => '阅读';

  @override
  String get readerBookMissing => '这本书已不在书库中。';

  @override
  String get readerLoadFailed => '无法打开这本书。文件可能已被移除或损坏，请重新导入。';

  @override
  String get readerChapters => '目录';

  @override
  String get readerPreviousChapter => '上一章';

  @override
  String get readerNextChapter => '下一章';

  @override
  String get readerChapterProgress => '本章';

  @override
  String get readerBookProgress => '全书';

  @override
  String get libraryImportTitle => '导入书籍';

  @override
  String get libraryImportHint => '支持 txt、md、html、epub、docx。';

  @override
  String get libraryImportEmpty => '没有解析到可读文本。文件可能为空，或编码无法识别。';

  @override
  String get libraryImportParsing => '正在解析';

  @override
  String get importDraftTitle => '确认导入';

  @override
  String get importBookTitle => '书名';

  @override
  String get importAuthor => '作者';

  @override
  String get importChapterCount => '章节';

  @override
  String get importWordCount => '字数';

  @override
  String get importEncoding => '识别编码';

  @override
  String get importChapterPreview => '章节预览';

  @override
  String get importConfirm => '导入';

  @override
  String get libraryBookProgress => '已读';

  @override
  String libraryNoteCount(int count) {
    return '$count 条笔记';
  }

  @override
  String get libraryChapterUnit => '章';

  @override
  String get libraryDeleteBook => '删除';

  @override
  String get libraryDeleteConfirmTitle => '删除这本书';

  @override
  String get libraryDeleteConfirmBody => '书与标注将从书架移除，30 天内可恢复。';

  @override
  String get commonCancel => '取消';

  @override
  String get commonConfirm => '确定';

  @override
  String get commonDelete => '删除';

  @override
  String get readerCopied => '已复制。';

  @override
  String get readerHighlightAdded => '已划线，并加入同名笔记本。';

  @override
  String get readerNoteAdded => '已添加备注。';

  @override
  String get readerAnnotationFailed => '标注未能保存。数据库可能被占用，请重试。';

  @override
  String get readerCopy => '复制';

  @override
  String get readerHighlight => '划线';

  @override
  String get readerAddNote => '备注';

  @override
  String get readerNoteTitle => '备注';

  @override
  String get readerNoteHint => '写一句备注';

  @override
  String get readerSaveNote => '保存';

  @override
  String notebookEntryCount(int count) {
    return '$count 条';
  }

  @override
  String get notebookOpenBook => '打开原书';

  @override
  String get notebookDeleteEntry => '删除条目';

  @override
  String get notebookJumpHint => '点击条目回到原文位置。';

  @override
  String get notebookAllBooks => '全部笔记本';

  @override
  String get notebookEntryDeleted => '条目已删除。';

  @override
  String get notebookFilterAll => '全部';

  @override
  String get notebookFilterHighlight => '划线';

  @override
  String get notebookFilterNote => '备注';

  @override
  String get notebookFilterEntryNote => '有整理';

  @override
  String get notebookExport => '导出 Markdown';

  @override
  String get notebookExportDone => '已导出。';

  @override
  String get notebookExportFailed => '导出失败，请重试。';

  @override
  String get notebookExportEmpty => '没有可导出的条目。';

  @override
  String get notebookNoChapter => '未分章';

  @override
  String get notebookExportTitle => '导出笔记';

  @override
  String get notebookExportPickHint => '勾选要导出的条目';

  @override
  String get notebookExportAll => '全选';

  @override
  String get notebookExportNone => '全不选';

  @override
  String notebookExportCount(int count) {
    return '导出所选 $count 条';
  }

  @override
  String get notebookExportConfirmTitle => '确认导出';

  @override
  String notebookExportConfirmBody(int count) {
    return '将把 $count 条笔记导出到系统「下载」。';
  }

  @override
  String get notebookSelect => '选择';

  @override
  String get notebookSelectCancel => '退出选择';

  @override
  String get notebookDeleteSelected => '删除所选';

  @override
  String get notebookDeletedSelected => '已删除所选条目，可撤销。';

  @override
  String get notebookDeleteSelectedHint => '所选条目会连同原文里的划线/备注一起删除，删除后可在提示里撤销。';

  @override
  String get notebookRestoredSelected => '已恢复所选条目。';

  @override
  String get notebookUndo => '撤销';

  @override
  String get notebookRename => '重命名';

  @override
  String get notebookRenameTitle => '重命名笔记本';

  @override
  String get notebookRenameHint => '笔记本名';

  @override
  String get notebookRenamed => '笔记本已重命名。';

  @override
  String get notebookEditEntry => '编辑';

  @override
  String get notebookActions => '更多操作';

  @override
  String get notebookCreate => '新建笔记本';

  @override
  String get notebookPick => '选择笔记本';

  @override
  String get notebookPickNone => '不加入笔记本';

  @override
  String get notebookDelete => '删除笔记本';

  @override
  String get notebookDeleteConfirm => '删除这个笔记本？';

  @override
  String get notebookDeleted => '笔记本已删除';

  @override
  String get readerAddVocab => '生词本';

  @override
  String get vocabAddTitle => '加入生词库';

  @override
  String get vocabMeaningHint => '释义（可留空，稍后补充）';

  @override
  String get vocabSaved => '已加入生词库。';

  @override
  String get vocabTerm => '生词';

  @override
  String get vocabListTitle => '生词库';

  @override
  String get vocabEmpty => '还没有生词。阅读时选中一个词，点「生词本」。';

  @override
  String get vocabStateNew => '新词';

  @override
  String get vocabStateLearning => '学习中';

  @override
  String get vocabStateMastered => '已掌握';

  @override
  String get vocabDelete => '删除生词';

  @override
  String get reviewStart => '开始复习';

  @override
  String get reviewEmptyHint => '今日没有到期的词。可以先去阅读里收集生词。';

  @override
  String get reviewSessionTitle => '复习';

  @override
  String get reviewShowAnswer => '显示答案';

  @override
  String get reviewAgain => '忘记';

  @override
  String get reviewHard => '模糊';

  @override
  String get reviewGood => '记得';

  @override
  String get reviewEasy => '简单';

  @override
  String reviewProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get reviewDone => '今日复习完成。';

  @override
  String get reviewSourceLine => '出处';

  @override
  String get reviewNoMeaning => '未填写释义，可在生词库里补充。';

  @override
  String get readerTranslate => '翻译';

  @override
  String get readerDictLoading => '查词中…';

  @override
  String get readerDictMiss => '词典里没有这个词。';

  @override
  String get readerDictMissHint => '可以换个写法再试，或长按选中整句。';

  @override
  String readerDictFormOf(String word) {
    return '原形：$word';
  }

  @override
  String readerDictMore(int count) {
    return '另有 $count 条释义';
  }

  @override
  String get readerDictExpand => '展开全部';

  @override
  String get readerDictCollapse => '收起';

  @override
  String get readerDictCached => '查过';

  @override
  String get readerDictClose => '关闭';

  @override
  String get readerTranslateNoModel => '离线翻译模型未安装。';

  @override
  String get readerTranslateNoModelHint => '句子翻译需要先安装该语言的翻译模型；单词可以直接双击查词。';

  @override
  String get reviewUndo => '撤销上一张';

  @override
  String get reviewUndone => '已撤销上一张，这张重新出。';

  @override
  String get reviewUndoEmpty => '没有可撤销的复习记录。';

  @override
  String get reviewSuspend => '不再复习这张';

  @override
  String get bookDetailContinue => '继续阅读';

  @override
  String get bookDetailStart => '开始阅读';

  @override
  String get bookDetailInfo => '书籍信息';

  @override
  String get bookDetailAuthor => '作者';

  @override
  String get bookDetailFormat => '格式';

  @override
  String get bookDetailImported => '导入时间';

  @override
  String get bookDetailLastRead => '上次读到';

  @override
  String get settingsSectionTranslate => '翻译';

  @override
  String get settingsOnlineTranslate => '在线翻译';

  @override
  String get settingsOnlineTranslateSubtitle => '只在点「翻译」时联网，句子会发给所选来源；默认关闭。';

  @override
  String get readerTranslateLoading => '翻译中…';

  @override
  String readerTranslateSource(String source) {
    return '来自 $source';
  }

  @override
  String get readerTranslateDisabled => '在线翻译还没打开。';

  @override
  String get readerTranslateDisabledHint => '到「设置 → 翻译」打开；离线模型包之后再补。';

  @override
  String get readerTranslateQuota => '今天的免费额度可能用完了。';

  @override
  String get readerTranslateFailed => '这次没翻出来，稍后再试。';

  @override
  String get translateTitle => '翻译';

  @override
  String get translateSettingsSubtitle => '来源、Key 与目标语言。';

  @override
  String get translateSource => '来源';

  @override
  String get translateProviderMyMemory => 'MyMemory';

  @override
  String get translateProviderMyMemorySubtitle => '免费公共接口，无需 Key，约每天一千词。';

  @override
  String get translateProviderDeepL => 'DeepL';

  @override
  String get translateProviderDeepLSubtitle => '需要自填 Key，质量最好；免费版每月五十万字符。';

  @override
  String get translateProviderAzure => 'Azure Translator';

  @override
  String get translateProviderAzureSubtitle => '需要自填 Key，免费额度最大；每月两百万字符。';

  @override
  String get translateApiKeySection => '接口 Key';

  @override
  String get translateApiKey => 'Key';

  @override
  String get translateApiKeyHint => '只存在本机数据库，不写日志';

  @override
  String get translateRegion => '区域';

  @override
  String get translateRegionHint => 'Azure 用，例如 eastasia；可留空';

  @override
  String get translateSave => '保存';

  @override
  String get translateSaved => '已保存。';

  @override
  String get translateTarget => '目标语言';

  @override
  String get translateTargetZh => '简体中文';

  @override
  String get translateTargetEn => 'English';

  @override
  String get readerTranslateNotConfigured => '这个来源还没填 Key。';

  @override
  String get readerBookmark => '书签';

  @override
  String get readerBookmarkAdded => '已加书签。';

  @override
  String get readerBookmarkRemoved => '已移除这处书签。';

  @override
  String get bookDetailBookmarks => '书签';

  @override
  String get bookDetailBookmarksEmpty => '还没有书签。';

  @override
  String get bookDetailBookmarkDelete => '删除书签';

  @override
  String get bookDetailBookmarkDeleted => '已删除书签。';

  @override
  String get settingsSectionReview => '复习';

  @override
  String get reviewSettingsTitle => '复习设置';

  @override
  String get reviewSettingsSubtitle => '每日上限与简单模式。';

  @override
  String get reviewDailyNew => '每日新词上限';

  @override
  String get reviewDailyReview => '每日复习上限';

  @override
  String get reviewUnlimited => '不限';

  @override
  String get reviewSimpleMode => '简单模式';

  @override
  String get reviewSimpleModeSubtitle => '只判断认识 / 不认识，评分只留两档。';

  @override
  String get reviewAnswerHint => '输入答案，回车提交';

  @override
  String get reviewHint => '提示';

  @override
  String get reviewAddSentence => '加入句子复习';

  @override
  String get reviewSentenceAdded => '已加入句子复习。';

  @override
  String get reviewSentenceExists => '这条已经在句子里复习过了。';

  @override
  String get reviewSentenceShort => '这句太短，挖不出空。';

  @override
  String get reviewSubmit => '提交';

  @override
  String get reviewExportAnki => '导出到 Anki';

  @override
  String get reviewExportDone => '已导出到系统「下载」。';

  @override
  String get reviewExportEmpty => '生词库是空的，没有可导出的词。';

  @override
  String get reviewExportFailed => '导出失败，请重试。';

  @override
  String get reviewAnswerRight => '对';

  @override
  String get reviewAnswerNear => '接近';

  @override
  String get reviewAnswerWrong => '不对';

  @override
  String get reviewCorrectAnswer => '正确答案';

  @override
  String get reviewExerciseRecognize => '认词';

  @override
  String get reviewExerciseProduce => '回忆';

  @override
  String get reviewExerciseCloze => '填空';

  @override
  String get reviewAddProduce => '加一张「回忆」卡';

  @override
  String get reviewAddCloze => '加一张「填空」卡';

  @override
  String get reviewExerciseAdded => '已加上这种问法。';

  @override
  String get reviewExerciseExists => '这种问法已经有了。';

  @override
  String get reviewNeedMeaning => '先补一条释义，才能加回忆卡。';

  @override
  String get reviewNeedSource => '先给这个词加一条出处句，才能加填空卡。';

  @override
  String get vocabActions => '词条操作';

  @override
  String get reviewShowSource => '显示出处句';

  @override
  String get reviewShowSourceSubtitle => '卡片背面显示这句话来自哪本书。';

  @override
  String reviewPlannedCount(int count) {
    return '今天计划 $count 张';
  }

  @override
  String reviewSessionSummary(int count, int minutes) {
    return '本次 $count 张，用时 $minutes 分钟';
  }

  @override
  String get readerSettingsFontSize => '字号';

  @override
  String get readerSettingsLineHeight => '行距';

  @override
  String get readerSettingsFlow => '阅读方式';

  @override
  String get readerSettingsFlowScroll => '上下滑动';

  @override
  String get readerSettingsFlowScrollSubtitle => '连续滚动，适合长段落。';

  @override
  String get readerSettingsFlowPage => '翻页';

  @override
  String get readerSettingsFlowPageSubtitle => '一屏一页，左右滑动或点两侧翻页。';

  @override
  String get readerSettingsHint => '改动立刻生效，下次打开阅读器也沿用。';

  @override
  String get readerSettingsMargin => '页边距';

  @override
  String get readerAnnotationColor => '颜色';

  @override
  String get readerAnnotationDelete => '删除标注';

  @override
  String get readerAnnotationUpdated => '已更新标注。';

  @override
  String get packsSection => '资源包';

  @override
  String get packsTitle => '可选资源包';

  @override
  String get packsSubtitle => '字体、词典、翻译与 OCR 模型按需下载。';

  @override
  String get packsHint => '包体量大，不随应用分发。下载后存在数据目录，换设备需要重新下载。';

  @override
  String get packsDownload => '下载';

  @override
  String get packsRemove => '删除';

  @override
  String get packsInstalledState => '已安装';

  @override
  String get packsMissingState => '未安装';

  @override
  String get packsInstalled => '资源包已安装。';

  @override
  String get packsFailed => '下载失败，请检查网络后重试。';

  @override
  String get packsRemoved => '资源包已删除。';

  @override
  String get backupTitle => '数据备份';

  @override
  String get backupHint => '备份包含数据库、正文、封面与已下载的资源包；备份文件是标准 zip，可自行归档。';

  @override
  String get backupExportTitle => '导出备份';

  @override
  String get backupExportSubtitle => '打包成一个 zip，可存到任意位置。';

  @override
  String get backupImportTitle => '从备份恢复';

  @override
  String get backupImportSubtitle => '用备份覆盖当前数据，恢复后需要重启应用。';

  @override
  String get backupImportBody => '恢复会覆盖当前数据库与正文文件，已有的标注和生词会被备份里的内容替换。确定继续？';

  @override
  String get backupExported => '备份已导出。';

  @override
  String backupExportedLocal(String size) {
    return '已导出到数据目录的 backups/（$size）。';
  }

  @override
  String get backupRestored => '已恢复。请重启应用让数据生效。';

  @override
  String get backupFailed => '备份操作失败，请检查文件与权限。';

  @override
  String get clearCacheSubtitle => '清除翻译缓存与封面，不影响标注与生词。';

  @override
  String cacheCleared(String size) {
    return '已清除缓存（$size）。';
  }

  @override
  String get usageTitle => '使用说明';

  @override
  String get usageGestures => '阅读手势';

  @override
  String get usageGestureTap => '点屏幕左侧、右侧翻页；点中间显示或收起上下工具栏。';

  @override
  String get usageGestureDoubleTap => '双击单词直接查词，弹出释义气泡；双击标点或空白不触发。';

  @override
  String get usageGestureLongPress =>
      '长按选中词或句，拖动扩选，两端圆点微调；工具条可翻译、复制、划线、备注、收生词。';

  @override
  String get usageGestureSwipe => '翻页模式左右滑动翻页；上下滑动模式自由滚动。可在设置 → 阅读里切换。';

  @override
  String get usageImport => '导入';

  @override
  String get usageImportFormats => '支持 txt、md、html、epub、docx；epub 按书内目录切章。';

  @override
  String get usageImportEncoding => '自动识别 UTF-8、UTF-16、GBK、Big5；乱码请先转 UTF-8。';

  @override
  String get usageFaq => '常见问题';

  @override
  String get usageFaqTranslate => '翻译需要先联网：到设置 → 翻译打开在线翻译，或之后安装离线模型包。';

  @override
  String get usageFaqBackup => '换设备前到设置 → 数据备份导出，恢复时选同一个 zip；恢复后请重启应用。';

  @override
  String get usageFaqProgress => '进度按字符偏移计算，而不是按章节数平均，所以长短章节混排时也准。';

  @override
  String get licensesFont => 'Inter 字体';

  @override
  String get licensesFontBody => '随包分发，SIL OFL 1.1。用于界面与西文正文。';

  @override
  String get licensesDict => 'ECDICT 词典';

  @override
  String get licensesDictBody => '内置英汉词典由其裁剪而来，CC BY-SA 4.0，保留了原释义文字。';

  @override
  String get licensesTranslate => 'MyMemory 翻译';

  @override
  String get licensesTranslateBody => '在线翻译默认关闭；开启后选中的句子会发送到该服务，免费额度按天计算。';

  @override
  String get licensesFullList => '完整清单见仓库根目录 THIRD_PARTY_NOTICES.md。';

  @override
  String get vocabEditMeaningTitle => '编辑释义';

  @override
  String get vocabUpdateFailed => '释义没保存成功，请重试。';

  @override
  String get bookmarkNoteTitle => '书签备注';

  @override
  String get bookmarkNoteHint => '为什么记这里';

  @override
  String get bookmarkNoteSaved => '备注已保存。';

  @override
  String get readerLastChapter => '已经是最后一章了。';

  @override
  String get readerFirstChapter => '已经是第一章了。';

  @override
  String get packsDictLocalTitle => '本地词典包';

  @override
  String get packsDictLocalBody => '自己下载的 SQLite 词典（表结构同内置），选文件即可装。';

  @override
  String get packsDictLocalAction => '选择文件';

  @override
  String get searchTitle => '书内搜索';

  @override
  String get searchHint => '输入关键词，回车搜索';

  @override
  String get searchEmptyHint => '输入词或句子，搜到的每一条都能跳回原文位置。';

  @override
  String searchNoResult(Object query) {
    return '没有找到「$query」。';
  }

  @override
  String libraryTodayRead(int chars) {
    return '今日已读 $chars 字';
  }

  @override
  String get statsTitle => '阅读统计';

  @override
  String get statsSubtitle => '今日字数与最近七天。';

  @override
  String get statsTodayLabel => '今日已读';

  @override
  String get statsLastSevenDays => '最近七天';

  @override
  String get statsTotalLabel => '累计已读';

  @override
  String statsChars(int chars) {
    return '$chars 字';
  }

  @override
  String get statsHint => '只统计进度真正前进的字数：回退、换章与停留时间都不计入。';

  @override
  String get vocabSearchHint => '搜生词或释义';

  @override
  String get vocabFilterAll => '全部';

  @override
  String get vocabFilterEmpty => '这个筛选下还没有词。';

  @override
  String get ocrTitle => '从图片识别';

  @override
  String get ocrSubtitle => '拍照或截图，识别成文字再导入。';

  @override
  String get ocrHint => '选一张正文图片，识别结果可以逐字修改后再导入。只支持安卓端的离线识别。';

  @override
  String get ocrPickImage => '选择图片';

  @override
  String get ocrBookTitle => '书名';

  @override
  String get ocrTextLabel => '识别结果';

  @override
  String get ocrTextHint => '这里可以手工补正识别结果';

  @override
  String get ocrImportAction => '导入为书';

  @override
  String get ocrDefaultTitle => '图片导入';

  @override
  String get ocrUnsupported => '当前平台不支持图片识别，请在安卓端使用。';

  @override
  String get ocrEmpty => '这张图里没有识别到文字。';

  @override
  String get ocrFailed => '识别失败，请换一张更清晰的图片。';

  @override
  String get libraryImportFormatsHint => 'txt / md / html / epub / docx';

  @override
  String get ocrTakePhoto => '拍照';

  @override
  String get ocrCropEdges => '识别前裁掉上下边缘（状态栏与工具栏）';

  @override
  String get ocrAppend => '追加图片OCR';

  @override
  String get ocrAppendHint => '继续拍/选图会把新结果接在后面';

  @override
  String ocrAppendTo(String title) {
    return '追加到《$title》';
  }

  @override
  String get ocrAppendAction => '追加到本书';

  @override
  String ocrAppendDone(int count) {
    return '已追加 $count 章。';
  }

  @override
  String get ocrAppendFailed => '追加失败，请重试。';

  @override
  String get ocrAppendEmpty => '识别结果为空，未追加。';

  @override
  String get ocrEditTitle => '编辑图片';

  @override
  String get ocrEditHint => '旋转、裁剪或放大后再识别。';

  @override
  String get ocrEditRotateLeft => '左转';

  @override
  String get ocrEditRotateRight => '右转';

  @override
  String get ocrEditCropSection => '裁剪';

  @override
  String get ocrEditCropTop => '上边';

  @override
  String get ocrEditCropBottom => '下边';

  @override
  String get ocrEditCropLeft => '左边';

  @override
  String get ocrEditCropRight => '右边';

  @override
  String get ocrEditZoom => '缩放';

  @override
  String get ocrEditReset => '重置';

  @override
  String get ocrEditApply => '应用';

  @override
  String get ocrEditLoadFailed => '图片读取失败，请换一张。';

  @override
  String get ocrEditSaveFailed => '图片处理失败，请重试。';

  @override
  String get textDraftTitle => '新建文本';

  @override
  String get textDraftSubtitle => '自己写或粘贴一段文字，存成一本书。';

  @override
  String get textDraftSave => '保存';

  @override
  String get textDraftTitleHint => '给这段文字起个名字';

  @override
  String get textDraftContent => '正文';

  @override
  String get textDraftContentHint => '在这里写或粘贴，保存后按章节标记自动切章';

  @override
  String get textDraftEmpty => '正文还是空的。';

  @override
  String get textDraftDefaultTitle => '未命名文本';

  @override
  String get textDraftFailed => '保存失败，请重试。';

  @override
  String get textDraftHint => '保存后会按「第 N 章」「Chapter N」等标记切章，没有标记时按长度切。';

  @override
  String get packsFontsSection => '字体';

  @override
  String get packsDictSection => '词典与其他';

  @override
  String get packsSource => '来源';

  @override
  String get packsLocalSource => '来源：本地文件';

  @override
  String get packsImportFont => '导入本地字体（ttf / otf）';

  @override
  String get packsImportDict => '导入本地词典（SQLite）';

  @override
  String get notebookEditNote => '编辑备注';

  @override
  String get notebookSearchHint => '搜笔记内容';

  @override
  String get notebookSearchEmpty => '没有匹配的笔记条目。';

  @override
  String get ocrChineseModel => '中文模型（识别中文用，英文也能读）';

  @override
  String get bookEditTitle => '编辑书籍信息';

  @override
  String get bookEditName => '书名';

  @override
  String get bookEditAuthor => '作者';

  @override
  String get bookEditSaved => '书籍信息已更新。';

  @override
  String get readerSettingsFont => '正文字体';

  @override
  String get readerFontInter => 'Inter（西文优先）';

  @override
  String get readerFontInterSubtitle => '默认；西文用 Inter，中文回退系统字体。';

  @override
  String get readerFontSerif => '宋体（内置精简）';

  @override
  String get readerFontSerifSubtitle => '内置 2.9 MB 宋体，覆盖常用汉字与拉丁字母。';

  @override
  String get settingsSectionTranslatePacks => '翻译与资源';

  @override
  String get aboutSectionInfo => '信息';

  @override
  String get aboutCopied => '已复制。';

  @override
  String get licenseApp => '本应用';

  @override
  String get licenseAppBody => '折阅 / DogearPage，AGPL-3.0。';

  @override
  String get licenseDict => '内置词典';

  @override
  String get licenseDictBody => 'ECDICT，CC BY-SA 4.0；内置库为裁剪后的子集，释义文字未改动。';

  @override
  String get licenseModels => '模型';

  @override
  String get licenseModelsBody => '当前无内置翻译模型；本地导入的模型包由用户自行确认许可。';

  @override
  String get licenseOcr => 'OCR';

  @override
  String get licenseOcrBody => 'Google ML Kit 文本识别（拉丁与中文模型，随应用离线运行）。';

  @override
  String get licenseFonts => '字体';

  @override
  String get licenseFontsBody => 'Inter 与思源宋体子集均为 SIL OFL 1.1，图标为 ISC。';

  @override
  String get licenseOnline => '在线服务';

  @override
  String get licenseOnlineBody => 'MyMemory、DeepL、Azure：仅在用户开启并点击翻译时调用。';

  @override
  String get ocrHintAuto => '选一张正文图片，自动判断中英文；识别结果可修改后再导入。';

  @override
  String get chapterEditTitle => '编辑本章';

  @override
  String get chapterEditSave => '保存';

  @override
  String get chapterEditHint => '保存后本章字符偏移会变化，已有标注与书签可能错位，请自行核对。';

  @override
  String get chapterEditFailed => '保存失败，请重试。';

  @override
  String get entryNoteSection => '条目备注';

  @override
  String get entryTagsSection => '标签';

  @override
  String get entryLinksSection => '关联';

  @override
  String get entryMarkersSection => '本条中的角标备注';

  @override
  String get tagAdd => '添加标签';

  @override
  String get tagHint => '标签名，例如「伏笔」';

  @override
  String get linkAddEntry => '关联笔记';

  @override
  String get linkAddUrl => '添加链接';

  @override
  String get linkPickEntry => '选择要关联的笔记';

  @override
  String get linkKindTitle => '关联方向';

  @override
  String get linkBidirectionalHint => '单向只在本条显示，双向两边都显示。';

  @override
  String get linkOneWay => '单向';

  @override
  String get linkTwoWay => '双向';

  @override
  String get linkLabelHint => '关联名（可选）';

  @override
  String get readerSplitTitle => '分窗';

  @override
  String get readerSplitOpen => '开启分窗';

  @override
  String get readerSplitDirection => '方向';

  @override
  String get readerSplitSide => '左右';

  @override
  String get readerSplitStack => '上下';

  @override
  String get readerSplitContent => '内容';

  @override
  String get readerSplitNotes => '笔记';

  @override
  String get readerSplitChapter => '原文章';

  @override
  String get readerSplitOther => '其他文章';

  @override
  String get readerSplitBrowser => '浏览器';

  @override
  String get browserUrlHint => '输入网址';

  @override
  String get browserGo => '打开';

  @override
  String get browserLoadFailed => '无法读取这个页面';

  @override
  String get browserTranslate => '翻译';

  @override
  String get browserAddNote => '加入笔记本';

  @override
  String get browserEmpty => '没有找到正文';

  @override
  String get browserTitle => '浏览器';

  @override
  String get readerSplitDisplay => '显示';

  @override
  String get readerSplitOriginal => '原文';

  @override
  String get readerSplitPaired => '对照';

  @override
  String get readerSplitTranslated => '译文';

  @override
  String get readerSplitScroll => '滚动';

  @override
  String get readerSplitIndependent => '独立';

  @override
  String get readerSplitParagraph => '按段落';

  @override
  String get readerSplitRatio => '按比例';

  @override
  String get readerSplitSize => '占比';

  @override
  String get readerSplitSwap => '交换';

  @override
  String get readerSplitCollapse => '收起';

  @override
  String get readerSplitExpand => '展开';

  @override
  String get readerSplitClose => '关闭';

  @override
  String get readerSplitPick => '选择文章';

  @override
  String get readerSplitPickBook => '选择书籍';

  @override
  String get readerSplitEmpty => '没有可显示的内容。';

  @override
  String get readerSplitNotesEmpty => '本章没有笔记。';

  @override
  String get readerSplitTranslateFailed => '译文获取失败。';

  @override
  String get readerSplitTranslateOff => '先开启在线翻译。';

  @override
  String get bookmarkSheetTitle => '书签';

  @override
  String get bookmarkAdd => '添加书签';

  @override
  String get bookmarkEmpty => '还没有书签。';

  @override
  String get bookmarkDeleted => '已删除书签。';

  @override
  String get shelfAll => '全部';

  @override
  String get shelfManage => '分类管理';

  @override
  String get shelfNewCategory => '新建分类';

  @override
  String get shelfCategoryName => '分类名';

  @override
  String get shelfCategoryEmpty => '还没有分类。';

  @override
  String get shelfCategoryDelete => '删除分类';

  @override
  String get shelfCategoryDeleteBody => '书仍在书架，归入未分类。';

  @override
  String get shelfMoveTo => '移动到分类';

  @override
  String get shelfUncategorized => '未分类';

  @override
  String get shelfCategorySaved => '分类已保存。';

  @override
  String get shelfCategoryRemoved => '分类已删除。';

  @override
  String get shelfCategoryFailed => '分类保存失败。';

  @override
  String shelfCategoryBooks(int count) {
    return '$count 本';
  }

  @override
  String get shelfCategoryEmptyBooks => '这个分类下还没有书。';

  @override
  String get shelfCategoryRename => '重命名';

  @override
  String get licensesView => '查看许可原文';

  @override
  String get licensesOpenSource => '打开原文链接';

  @override
  String get linkOpenFailed => '无法打开链接。';

  @override
  String get licensesSourceMissing => '许可原文未随包分发。';

  @override
  String get importFailedFormat => '解析失败，文件可能已损坏。';

  @override
  String get importEpubNoText => 'ePub 里没有可读的章节。';

  @override
  String get importUnsupportedFormat => '不支持的格式。';

  @override
  String get shelfManageShort => '管理';

  @override
  String get settingsSectionReaderBackground => '阅读背景';

  @override
  String get readerBackground => '背景';

  @override
  String get readerBackgroundTheme => '跟随主题';

  @override
  String get readerBackgroundPaper => '纸白';

  @override
  String get readerBackgroundSepia => '米黄';

  @override
  String get readerBackgroundGray => '浅灰';

  @override
  String get readerBackgroundDark => '深灰';

  @override
  String get readerBackgroundBlack => '纯黑';

  @override
  String get readerBackgroundCustom => '自定义颜色';

  @override
  String get readerBackgroundImage => '背景图片';

  @override
  String get readerBackgroundPick => '选择图片';

  @override
  String get readerBackgroundClear => '清除图片';

  @override
  String get readerBackgroundSet => '背景图片已设置。';

  @override
  String get readerBackgroundFailed => '图片读取失败。';

  @override
  String get readerTexture => '材质';

  @override
  String get readerTextureNone => '无';

  @override
  String get readerTexturePaper => '纸纹';

  @override
  String get readerSettings => '阅读设置';

  @override
  String get bookSettingsTitle => '本书设置';

  @override
  String get bookSettingsResetAll => '恢复默认';

  @override
  String get bookSettingsResetHint => '已恢复为全局默认。';

  @override
  String get bookSettingsOverridden => '已单独设置';

  @override
  String get readerPreviewSample => '彼亦一是非，此亦一是非。';

  @override
  String get readerPreviewSampleEn =>
      'That has its own right and wrong; this has its own right and wrong.';

  @override
  String get splitGranularity => '对照粒度';

  @override
  String get splitGranularityParagraph => '逐段';

  @override
  String get splitGranularitySentence => '逐句';

  @override
  String get translateTargetJa => '日本語';

  @override
  String get translateTargetKo => '한국어';

  @override
  String get translateTargetFr => 'Français';

  @override
  String get translateTargetDe => 'Deutsch';

  @override
  String get translateTargetEs => 'Español';

  @override
  String get translateTargetRu => 'Русский';

  @override
  String get bookSettingsFollowGlobal => '跟随全局';

  @override
  String get bookSettingsUseGlobal => '跟随全局';

  @override
  String get vocabStateSuspended => '已暂停';

  @override
  String get reviewResume => '恢复复习';

  @override
  String get readerSplitPrimaryPane => '主窗';

  @override
  String get readerSplitSecondaryPane => '副窗';

  @override
  String get splitPairLayout => '排列';

  @override
  String get splitPairStacked => '原文+译文';

  @override
  String get splitPairReplace => '译文替换';

  @override
  String get bookCategory => '分类';

  @override
  String get importDuplicate => '这本文件已经导入过。';

  @override
  String importSkippedChapters(int count) {
    return '$count 章为空，已跳过。';
  }

  @override
  String get importLossyHint => '编码识别可能有误，请核对正文。';

  @override
  String get importEpubEncrypted => '这个 ePub 受 DRM 保护，无法导入。';

  @override
  String get importTooLarge => '文件过大，暂不支持导入。';

  @override
  String get backupRestoreAction => '恢复';

  @override
  String get settingsWriteFailed => '设置未能保存，请重试。';

  @override
  String get libraryRecentlyDeleted => '最近删除';

  @override
  String get libraryRecentlyDeletedEmpty => '没有可恢复的书。';

  @override
  String get libraryRestoreAction => '恢复';

  @override
  String get libraryRestored => '已恢复。';

  @override
  String get statsRange7 => '7 天';

  @override
  String get statsRange30 => '30 天';

  @override
  String get statsRange90 => '90 天';

  @override
  String get libraryDeleteForever => '彻底删除';

  @override
  String get libraryDeleteForeverBody => '文件与标注将永久删除。';

  @override
  String get libraryDeleteForeverDone => '已彻底删除。';

  @override
  String libraryDeleteDaysLeft(int days) {
    return '还剩 $days 天';
  }

  @override
  String statsDayChars(String date, int chars) {
    return '$date：$chars 字';
  }

  @override
  String get backupRestartNow => '立即重启';

  @override
  String get backupRestartLater => '稍后';

  @override
  String get backupVersionTooNew => '备份来自更新版本，无法恢复。';

  @override
  String get readerContrastLow => '对比度偏低，正文可能看不清。';

  @override
  String get vocabDeleted => '生词已删除。';

  @override
  String get chapterAdd => '新增章节';

  @override
  String get chapterNewHint => '新章节会追加到目录末尾，正文可留空后补。';

  @override
  String get chapterTitleLabel => '章节标题';

  @override
  String get chapterContentLabel => '章节正文';

  @override
  String get chapterDeleteTitle => '删除章节';

  @override
  String get chapterDeleteBody => '删除后本章正文不再显示，相关标注与笔记可能失效。';

  @override
  String get chapterListEmpty => '还没有章节。';

  @override
  String get composeTitle => '创作台';

  @override
  String get composeSwitch => '切换章节';

  @override
  String get chapterCreated => '创建';

  @override
  String get chapterUpdated => '最后编辑';

  @override
  String get chapterMoveUp => '上移';

  @override
  String get chapterMoveDown => '下移';

  @override
  String chapterWords(int count) {
    return '$count 字';
  }

  @override
  String get chapterSave => '保存';

  @override
  String get chapterSaved => '已保存';

  @override
  String get chapterRead => '阅读本章';

  @override
  String get readerNoteInlineSize => '行内备注字号';

  @override
  String get browserClipAdded => '已加入笔记本';

  @override
  String get browserClipEmpty => '没有选中文字';

  @override
  String get browserOpenMode => '分窗浏览器打开方式';

  @override
  String get browserOpenEmbedded => '应用内浏览器';

  @override
  String get browserOpenExternal => '系统浏览器';

  @override
  String get browserOpenedExternal => '已在系统浏览器打开';

  @override
  String get browserHomePage => '浏览器主页';

  @override
  String get browserHomePageUnset => '未设置，打开时输入网址';

  @override
  String get browserHomePageReset => '恢复默认';

  @override
  String get browserHome => '主页';

  @override
  String get browserRefresh => '刷新';

  @override
  String get browserExpand => '展开地址栏';

  @override
  String get browserCollapse => '收起地址栏';

  @override
  String get browserClose => '关闭';

  @override
  String get browserSave => '保存';

  @override
  String get browserBookmarks => '收藏夹';

  @override
  String get browserBookmarkCurrent => '收藏当前页';

  @override
  String get browserBookmarkSave => '收藏';

  @override
  String get browserBookmarkFolderNone => '未分类';

  @override
  String get browserBookmarkFolderNew => '新建文件夹';

  @override
  String get browserBookmarkFolderName => '文件夹名称';

  @override
  String get browserBookmarkEmpty => '还没有收藏';

  @override
  String get browserBookmarkRemove => '移除收藏';

  @override
  String get browserBookmarkRemoveConfirm => '移除这条收藏？';

  @override
  String get browserBookmarkFolderRename => '重命名文件夹';

  @override
  String get browserBookmarkFolderDelete => '删除文件夹';

  @override
  String get browserBookmarkFolderDeleteBody => '其中的收藏也会一并移除。';
}
