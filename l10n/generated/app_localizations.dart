import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// 应用显示名，中文环境
  ///
  /// In zh, this message translates to:
  /// **'折阅'**
  String get appName;

  /// No description provided for @navLibrary.
  ///
  /// In zh, this message translates to:
  /// **'书架'**
  String get navLibrary;

  /// No description provided for @navNotebook.
  ///
  /// In zh, this message translates to:
  /// **'笔记'**
  String get navNotebook;

  /// No description provided for @navReview.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get navReview;

  /// No description provided for @navSettings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get navSettings;

  /// No description provided for @navExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开导航'**
  String get navExpand;

  /// No description provided for @navCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起导航'**
  String get navCollapse;

  /// No description provided for @libraryTitle.
  ///
  /// In zh, this message translates to:
  /// **'书架'**
  String get libraryTitle;

  /// No description provided for @libraryEmptyDescription.
  ///
  /// In zh, this message translates to:
  /// **'尚未导入任何书籍。'**
  String get libraryEmptyDescription;

  /// No description provided for @libraryEmptyAction.
  ///
  /// In zh, this message translates to:
  /// **'导入书籍'**
  String get libraryEmptyAction;

  /// No description provided for @libraryImportUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'导入功能尚未开放。'**
  String get libraryImportUnavailable;

  /// No description provided for @librarySortLabel.
  ///
  /// In zh, this message translates to:
  /// **'排序'**
  String get librarySortLabel;

  /// No description provided for @notebookTitle.
  ///
  /// In zh, this message translates to:
  /// **'笔记'**
  String get notebookTitle;

  /// No description provided for @notebookEmptyDescription.
  ///
  /// In zh, this message translates to:
  /// **'阅读时划线或添加备注后，条目将出现在此处。'**
  String get notebookEmptyDescription;

  /// No description provided for @notebookEmptyAction.
  ///
  /// In zh, this message translates to:
  /// **'返回阅读'**
  String get notebookEmptyAction;

  /// No description provided for @notebookLaterHint.
  ///
  /// In zh, this message translates to:
  /// **'划线记录将在阅读功能完成后接入。'**
  String get notebookLaterHint;

  /// No description provided for @reviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get reviewTitle;

  /// No description provided for @reviewEmptyDescription.
  ///
  /// In zh, this message translates to:
  /// **'今日复习已全部完成。'**
  String get reviewEmptyDescription;

  /// No description provided for @reviewEmptyAction.
  ///
  /// In zh, this message translates to:
  /// **'调整计划'**
  String get reviewEmptyAction;

  /// No description provided for @reviewDueToday.
  ///
  /// In zh, this message translates to:
  /// **'今日到期'**
  String get reviewDueToday;

  /// No description provided for @reviewDoneToday.
  ///
  /// In zh, this message translates to:
  /// **'今日已复习'**
  String get reviewDoneToday;

  /// No description provided for @reviewNewToday.
  ///
  /// In zh, this message translates to:
  /// **'今日新增'**
  String get reviewNewToday;

  /// No description provided for @reviewLaterHint.
  ///
  /// In zh, this message translates to:
  /// **'复习调度将在生词库完成后接入。'**
  String get reviewLaterHint;

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settingsTitle;

  /// No description provided for @settingsSectionAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get settingsSectionAppearance;

  /// No description provided for @settingsSectionReading.
  ///
  /// In zh, this message translates to:
  /// **'阅读'**
  String get settingsSectionReading;

  /// No description provided for @settingsSectionData.
  ///
  /// In zh, this message translates to:
  /// **'数据'**
  String get settingsSectionData;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsSectionAbout;

  /// No description provided for @settingsThemeMode.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get settingsThemeMode;

  /// No description provided for @settingsThemeModeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get settingsThemeModeSystem;

  /// No description provided for @settingsThemeModeLight.
  ///
  /// In zh, this message translates to:
  /// **'昼'**
  String get settingsThemeModeLight;

  /// No description provided for @settingsThemeModeDark.
  ///
  /// In zh, this message translates to:
  /// **'夜'**
  String get settingsThemeModeDark;

  /// No description provided for @settingsHighContrast.
  ///
  /// In zh, this message translates to:
  /// **'高对比度'**
  String get settingsHighContrast;

  /// No description provided for @settingsHighContrastSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'取消阴影与半透明，仅保留描边。'**
  String get settingsHighContrastSubtitle;

  /// No description provided for @settingsUiLanguage.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get settingsUiLanguage;

  /// No description provided for @settingsSectionLanguage.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get settingsSectionLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get settingsLanguageZh;

  /// No description provided for @settingsLanguageEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get settingsLanguageEn;

  /// No description provided for @settingsReaderDefaults.
  ///
  /// In zh, this message translates to:
  /// **'阅读默认值'**
  String get settingsReaderDefaults;

  /// No description provided for @settingsReaderDefaultsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'字号、行距、页边距与阅读方式。'**
  String get settingsReaderDefaultsSubtitle;

  /// No description provided for @settingsReaderDefaultsOpening.
  ///
  /// In zh, this message translates to:
  /// **'阅读默认值将在阅读器完成后开放。'**
  String get settingsReaderDefaultsOpening;

  /// No description provided for @settingsImportExport.
  ///
  /// In zh, this message translates to:
  /// **'数据备份'**
  String get settingsImportExport;

  /// No description provided for @settingsImportExportSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'导出或导入本地备份包。'**
  String get settingsImportExportSubtitle;

  /// No description provided for @settingsBackupUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'备份功能尚未开放。'**
  String get settingsBackupUnavailable;

  /// No description provided for @settingsClearCache.
  ///
  /// In zh, this message translates to:
  /// **'清除缓存'**
  String get settingsClearCache;

  /// No description provided for @settingsClearCacheSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'清除翻译缓存与封面缓存，不影响标注数据。'**
  String get settingsClearCacheSubtitle;

  /// No description provided for @settingsClearCacheUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'清除缓存功能尚未开放。'**
  String get settingsClearCacheUnavailable;

  /// No description provided for @settingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于折阅'**
  String get settingsAbout;

  /// No description provided for @settingsAboutSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'版本、许可、项目地址与数据目录。'**
  String get settingsAboutSubtitle;

  /// No description provided for @settingsUsage.
  ///
  /// In zh, this message translates to:
  /// **'使用说明'**
  String get settingsUsage;

  /// No description provided for @settingsUsageSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'阅读操作、手势与快捷键、导入格式与常见问题。'**
  String get settingsUsageSubtitle;

  /// No description provided for @settingsUsageUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'使用说明尚未编写。'**
  String get settingsUsageUnavailable;

  /// No description provided for @appearanceTitle.
  ///
  /// In zh, this message translates to:
  /// **'主题'**
  String get appearanceTitle;

  /// No description provided for @appearanceModeSection.
  ///
  /// In zh, this message translates to:
  /// **'模式'**
  String get appearanceModeSection;

  /// No description provided for @appearanceModeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'三选一，改动立即生效。'**
  String get appearanceModeSubtitle;

  /// No description provided for @appearanceHighContrastSection.
  ///
  /// In zh, this message translates to:
  /// **'对比度'**
  String get appearanceHighContrastSection;

  /// No description provided for @appearanceHighContrastEnabled.
  ///
  /// In zh, this message translates to:
  /// **'已开启高对比度'**
  String get appearanceHighContrastEnabled;

  /// No description provided for @appearanceHighContrastDisabled.
  ///
  /// In zh, this message translates to:
  /// **'使用常规对比度'**
  String get appearanceHighContrastDisabled;

  /// No description provided for @languageTitle.
  ///
  /// In zh, this message translates to:
  /// **'界面语言'**
  String get languageTitle;

  /// No description provided for @languageSystemSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'首次启动跟随系统语言，可在此强制切换。'**
  String get languageSystemSubtitle;

  /// No description provided for @aboutTitle.
  ///
  /// In zh, this message translates to:
  /// **'关于折阅'**
  String get aboutTitle;

  /// No description provided for @aboutVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get aboutVersion;

  /// No description provided for @aboutBuild.
  ///
  /// In zh, this message translates to:
  /// **'构建'**
  String get aboutBuild;

  /// No description provided for @aboutBuildDate.
  ///
  /// In zh, this message translates to:
  /// **'构建日期'**
  String get aboutBuildDate;

  /// No description provided for @aboutLicense.
  ///
  /// In zh, this message translates to:
  /// **'开源许可'**
  String get aboutLicense;

  /// No description provided for @aboutLicenseValue.
  ///
  /// In zh, this message translates to:
  /// **'AGPL-3.0'**
  String get aboutLicenseValue;

  /// No description provided for @aboutProjectHome.
  ///
  /// In zh, this message translates to:
  /// **'项目地址'**
  String get aboutProjectHome;

  /// No description provided for @aboutProjectHomeValue.
  ///
  /// In zh, this message translates to:
  /// **'dogearpage.app'**
  String get aboutProjectHomeValue;

  /// No description provided for @aboutAuthor.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get aboutAuthor;

  /// No description provided for @aboutAuthorValue.
  ///
  /// In zh, this message translates to:
  /// **'阿柿 / 犬犬'**
  String get aboutAuthorValue;

  /// No description provided for @aboutDataPath.
  ///
  /// In zh, this message translates to:
  /// **'数据目录'**
  String get aboutDataPath;

  /// No description provided for @aboutThirdParty.
  ///
  /// In zh, this message translates to:
  /// **'第三方许可'**
  String get aboutThirdParty;

  /// No description provided for @aboutSectionResources.
  ///
  /// In zh, this message translates to:
  /// **'资源与许可'**
  String get aboutSectionResources;

  /// No description provided for @aboutThirdPartySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'内置词典、字体、翻译模型与 OCR 模型的许可信息。'**
  String get aboutThirdPartySubtitle;

  /// No description provided for @aboutThirdPartyUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'第三方资源将在相应组件接入后列出。'**
  String get aboutThirdPartyUnavailable;

  /// No description provided for @aboutTagline.
  ///
  /// In zh, this message translates to:
  /// **'折页而读。纯本地运行的外语精读工具。'**
  String get aboutTagline;

  /// No description provided for @commonNotAvailableYet.
  ///
  /// In zh, this message translates to:
  /// **'该功能尚未开放。'**
  String get commonNotAvailableYet;

  /// No description provided for @commonBack.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get commonBack;

  /// No description provided for @commonRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get commonRetry;

  /// No description provided for @errorStorageInit.
  ///
  /// In zh, this message translates to:
  /// **'无法打开本地数据库。数据目录可能不可写或磁盘空间不足。请检查后重启应用。'**
  String get errorStorageInit;

  /// No description provided for @errorStorageInitAction.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get errorStorageInitAction;

  /// No description provided for @errorUnknownTitle.
  ///
  /// In zh, this message translates to:
  /// **'应用启动失败'**
  String get errorUnknownTitle;

  /// No description provided for @errorUnknownBody.
  ///
  /// In zh, this message translates to:
  /// **'发生了未预期的错误。可重试一次；反复出现时请附上日志反馈。'**
  String get errorUnknownBody;

  /// No description provided for @bootLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在准备本地数据'**
  String get bootLoading;

  /// No description provided for @readerTitle.
  ///
  /// In zh, this message translates to:
  /// **'阅读'**
  String get readerTitle;

  /// No description provided for @readerBookMissing.
  ///
  /// In zh, this message translates to:
  /// **'这本书已不在书库中。'**
  String get readerBookMissing;

  /// No description provided for @readerLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开这本书。文件可能已被移除或损坏，请重新导入。'**
  String get readerLoadFailed;

  /// No description provided for @readerChapters.
  ///
  /// In zh, this message translates to:
  /// **'目录'**
  String get readerChapters;

  /// No description provided for @readerPreviousChapter.
  ///
  /// In zh, this message translates to:
  /// **'上一章'**
  String get readerPreviousChapter;

  /// No description provided for @readerNextChapter.
  ///
  /// In zh, this message translates to:
  /// **'下一章'**
  String get readerNextChapter;

  /// No description provided for @readerChapterProgress.
  ///
  /// In zh, this message translates to:
  /// **'本章'**
  String get readerChapterProgress;

  /// No description provided for @readerBookProgress.
  ///
  /// In zh, this message translates to:
  /// **'全书'**
  String get readerBookProgress;

  /// No description provided for @libraryImportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入书籍'**
  String get libraryImportTitle;

  /// No description provided for @libraryImportHint.
  ///
  /// In zh, this message translates to:
  /// **'支持 txt、md、html、epub、docx。'**
  String get libraryImportHint;

  /// No description provided for @libraryImportEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有解析到可读文本。文件可能为空，或编码无法识别。'**
  String get libraryImportEmpty;

  /// No description provided for @libraryImportParsing.
  ///
  /// In zh, this message translates to:
  /// **'正在解析'**
  String get libraryImportParsing;

  /// No description provided for @importDraftTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认导入'**
  String get importDraftTitle;

  /// No description provided for @importBookTitle.
  ///
  /// In zh, this message translates to:
  /// **'书名'**
  String get importBookTitle;

  /// No description provided for @importAuthor.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get importAuthor;

  /// No description provided for @importChapterCount.
  ///
  /// In zh, this message translates to:
  /// **'章节'**
  String get importChapterCount;

  /// No description provided for @importWordCount.
  ///
  /// In zh, this message translates to:
  /// **'字数'**
  String get importWordCount;

  /// No description provided for @importEncoding.
  ///
  /// In zh, this message translates to:
  /// **'识别编码'**
  String get importEncoding;

  /// No description provided for @importChapterPreview.
  ///
  /// In zh, this message translates to:
  /// **'章节预览'**
  String get importChapterPreview;

  /// No description provided for @importConfirm.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get importConfirm;

  /// No description provided for @libraryBookProgress.
  ///
  /// In zh, this message translates to:
  /// **'已读'**
  String get libraryBookProgress;

  /// No description provided for @libraryNoteCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条笔记'**
  String libraryNoteCount(int count);

  /// No description provided for @libraryChapterUnit.
  ///
  /// In zh, this message translates to:
  /// **'章'**
  String get libraryChapterUnit;

  /// No description provided for @libraryDeleteBook.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get libraryDeleteBook;

  /// No description provided for @libraryDeleteConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除这本书'**
  String get libraryDeleteConfirmTitle;

  /// No description provided for @libraryDeleteConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'书与标注将从书架移除，30 天内可恢复。'**
  String get libraryDeleteConfirmBody;

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get commonConfirm;

  /// No description provided for @commonDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get commonDelete;

  /// No description provided for @readerCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制。'**
  String get readerCopied;

  /// No description provided for @readerHighlightAdded.
  ///
  /// In zh, this message translates to:
  /// **'已划线，并加入同名笔记本。'**
  String get readerHighlightAdded;

  /// No description provided for @readerNoteAdded.
  ///
  /// In zh, this message translates to:
  /// **'已添加备注。'**
  String get readerNoteAdded;

  /// No description provided for @readerAnnotationFailed.
  ///
  /// In zh, this message translates to:
  /// **'标注未能保存。数据库可能被占用，请重试。'**
  String get readerAnnotationFailed;

  /// No description provided for @readerCopy.
  ///
  /// In zh, this message translates to:
  /// **'复制'**
  String get readerCopy;

  /// No description provided for @readerHighlight.
  ///
  /// In zh, this message translates to:
  /// **'划线'**
  String get readerHighlight;

  /// No description provided for @readerAddNote.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get readerAddNote;

  /// No description provided for @readerNoteTitle.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get readerNoteTitle;

  /// No description provided for @readerNoteHint.
  ///
  /// In zh, this message translates to:
  /// **'写一句备注'**
  String get readerNoteHint;

  /// No description provided for @readerSaveNote.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get readerSaveNote;

  /// No description provided for @notebookEntryCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 条'**
  String notebookEntryCount(int count);

  /// No description provided for @notebookOpenBook.
  ///
  /// In zh, this message translates to:
  /// **'打开原书'**
  String get notebookOpenBook;

  /// No description provided for @notebookDeleteEntry.
  ///
  /// In zh, this message translates to:
  /// **'删除条目'**
  String get notebookDeleteEntry;

  /// No description provided for @notebookJumpHint.
  ///
  /// In zh, this message translates to:
  /// **'点击条目回到原文位置。'**
  String get notebookJumpHint;

  /// No description provided for @notebookAllBooks.
  ///
  /// In zh, this message translates to:
  /// **'全部笔记本'**
  String get notebookAllBooks;

  /// No description provided for @notebookEntryDeleted.
  ///
  /// In zh, this message translates to:
  /// **'条目已删除。'**
  String get notebookEntryDeleted;

  /// No description provided for @notebookFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get notebookFilterAll;

  /// No description provided for @notebookFilterHighlight.
  ///
  /// In zh, this message translates to:
  /// **'划线'**
  String get notebookFilterHighlight;

  /// No description provided for @notebookFilterNote.
  ///
  /// In zh, this message translates to:
  /// **'备注'**
  String get notebookFilterNote;

  /// No description provided for @notebookFilterEntryNote.
  ///
  /// In zh, this message translates to:
  /// **'有整理'**
  String get notebookFilterEntryNote;

  /// No description provided for @notebookExport.
  ///
  /// In zh, this message translates to:
  /// **'导出 Markdown'**
  String get notebookExport;

  /// No description provided for @notebookExportDone.
  ///
  /// In zh, this message translates to:
  /// **'已导出。'**
  String get notebookExportDone;

  /// No description provided for @notebookExportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出失败，请重试。'**
  String get notebookExportFailed;

  /// No description provided for @notebookExportEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有可导出的条目。'**
  String get notebookExportEmpty;

  /// No description provided for @notebookNoChapter.
  ///
  /// In zh, this message translates to:
  /// **'未分章'**
  String get notebookNoChapter;

  /// No description provided for @notebookExportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出笔记'**
  String get notebookExportTitle;

  /// No description provided for @notebookExportPickHint.
  ///
  /// In zh, this message translates to:
  /// **'勾选要导出的条目'**
  String get notebookExportPickHint;

  /// No description provided for @notebookExportAll.
  ///
  /// In zh, this message translates to:
  /// **'全选'**
  String get notebookExportAll;

  /// No description provided for @notebookExportNone.
  ///
  /// In zh, this message translates to:
  /// **'全不选'**
  String get notebookExportNone;

  /// No description provided for @notebookExportCount.
  ///
  /// In zh, this message translates to:
  /// **'导出所选 {count} 条'**
  String notebookExportCount(int count);

  /// No description provided for @notebookExportConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'确认导出'**
  String get notebookExportConfirmTitle;

  /// No description provided for @notebookExportConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'将把 {count} 条笔记导出到系统「下载」。'**
  String notebookExportConfirmBody(int count);

  /// No description provided for @notebookSelect.
  ///
  /// In zh, this message translates to:
  /// **'选择'**
  String get notebookSelect;

  /// No description provided for @notebookSelectCancel.
  ///
  /// In zh, this message translates to:
  /// **'退出选择'**
  String get notebookSelectCancel;

  /// No description provided for @notebookDeleteSelected.
  ///
  /// In zh, this message translates to:
  /// **'删除所选'**
  String get notebookDeleteSelected;

  /// No description provided for @notebookDeletedSelected.
  ///
  /// In zh, this message translates to:
  /// **'已删除所选条目，可撤销。'**
  String get notebookDeletedSelected;

  /// No description provided for @notebookDeleteSelectedHint.
  ///
  /// In zh, this message translates to:
  /// **'所选条目会连同原文里的划线/备注一起删除，删除后可在提示里撤销。'**
  String get notebookDeleteSelectedHint;

  /// No description provided for @notebookRestoredSelected.
  ///
  /// In zh, this message translates to:
  /// **'已恢复所选条目。'**
  String get notebookRestoredSelected;

  /// No description provided for @notebookUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get notebookUndo;

  /// No description provided for @notebookRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get notebookRename;

  /// No description provided for @notebookRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'重命名笔记本'**
  String get notebookRenameTitle;

  /// No description provided for @notebookRenameHint.
  ///
  /// In zh, this message translates to:
  /// **'笔记本名'**
  String get notebookRenameHint;

  /// No description provided for @notebookRenamed.
  ///
  /// In zh, this message translates to:
  /// **'笔记本已重命名。'**
  String get notebookRenamed;

  /// No description provided for @notebookEditEntry.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get notebookEditEntry;

  /// No description provided for @notebookActions.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get notebookActions;

  /// No description provided for @notebookCreate.
  ///
  /// In zh, this message translates to:
  /// **'新建笔记本'**
  String get notebookCreate;

  /// No description provided for @notebookPick.
  ///
  /// In zh, this message translates to:
  /// **'选择笔记本'**
  String get notebookPick;

  /// No description provided for @notebookPickNone.
  ///
  /// In zh, this message translates to:
  /// **'不加入笔记本'**
  String get notebookPickNone;

  /// No description provided for @notebookDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除笔记本'**
  String get notebookDelete;

  /// No description provided for @notebookDeleteConfirm.
  ///
  /// In zh, this message translates to:
  /// **'删除这个笔记本？'**
  String get notebookDeleteConfirm;

  /// No description provided for @notebookDeleted.
  ///
  /// In zh, this message translates to:
  /// **'笔记本已删除'**
  String get notebookDeleted;

  /// No description provided for @readerAddVocab.
  ///
  /// In zh, this message translates to:
  /// **'生词本'**
  String get readerAddVocab;

  /// No description provided for @vocabAddTitle.
  ///
  /// In zh, this message translates to:
  /// **'加入生词库'**
  String get vocabAddTitle;

  /// No description provided for @vocabMeaningHint.
  ///
  /// In zh, this message translates to:
  /// **'释义（可留空，稍后补充）'**
  String get vocabMeaningHint;

  /// No description provided for @vocabSaved.
  ///
  /// In zh, this message translates to:
  /// **'已加入生词库。'**
  String get vocabSaved;

  /// No description provided for @vocabTerm.
  ///
  /// In zh, this message translates to:
  /// **'生词'**
  String get vocabTerm;

  /// No description provided for @vocabListTitle.
  ///
  /// In zh, this message translates to:
  /// **'生词库'**
  String get vocabListTitle;

  /// No description provided for @vocabEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有生词。阅读时选中一个词，点「生词本」。'**
  String get vocabEmpty;

  /// No description provided for @vocabStateNew.
  ///
  /// In zh, this message translates to:
  /// **'新词'**
  String get vocabStateNew;

  /// No description provided for @vocabStateLearning.
  ///
  /// In zh, this message translates to:
  /// **'学习中'**
  String get vocabStateLearning;

  /// No description provided for @vocabStateMastered.
  ///
  /// In zh, this message translates to:
  /// **'已掌握'**
  String get vocabStateMastered;

  /// No description provided for @vocabDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除生词'**
  String get vocabDelete;

  /// No description provided for @reviewStart.
  ///
  /// In zh, this message translates to:
  /// **'开始复习'**
  String get reviewStart;

  /// No description provided for @reviewEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'今日没有到期的词。可以先去阅读里收集生词。'**
  String get reviewEmptyHint;

  /// No description provided for @reviewSessionTitle.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get reviewSessionTitle;

  /// No description provided for @reviewShowAnswer.
  ///
  /// In zh, this message translates to:
  /// **'显示答案'**
  String get reviewShowAnswer;

  /// No description provided for @reviewAgain.
  ///
  /// In zh, this message translates to:
  /// **'忘记'**
  String get reviewAgain;

  /// No description provided for @reviewHard.
  ///
  /// In zh, this message translates to:
  /// **'模糊'**
  String get reviewHard;

  /// No description provided for @reviewGood.
  ///
  /// In zh, this message translates to:
  /// **'记得'**
  String get reviewGood;

  /// No description provided for @reviewEasy.
  ///
  /// In zh, this message translates to:
  /// **'简单'**
  String get reviewEasy;

  /// No description provided for @reviewProgress.
  ///
  /// In zh, this message translates to:
  /// **'{current} / {total}'**
  String reviewProgress(int current, int total);

  /// No description provided for @reviewDone.
  ///
  /// In zh, this message translates to:
  /// **'今日复习完成。'**
  String get reviewDone;

  /// No description provided for @reviewSourceLine.
  ///
  /// In zh, this message translates to:
  /// **'出处'**
  String get reviewSourceLine;

  /// No description provided for @reviewNoMeaning.
  ///
  /// In zh, this message translates to:
  /// **'未填写释义，可在生词库里补充。'**
  String get reviewNoMeaning;

  /// No description provided for @readerTranslate.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get readerTranslate;

  /// No description provided for @readerDictLoading.
  ///
  /// In zh, this message translates to:
  /// **'查词中…'**
  String get readerDictLoading;

  /// No description provided for @readerDictMiss.
  ///
  /// In zh, this message translates to:
  /// **'词典里没有这个词。'**
  String get readerDictMiss;

  /// No description provided for @readerDictMissHint.
  ///
  /// In zh, this message translates to:
  /// **'可以换个写法再试，或长按选中整句。'**
  String get readerDictMissHint;

  /// No description provided for @readerDictFormOf.
  ///
  /// In zh, this message translates to:
  /// **'原形：{word}'**
  String readerDictFormOf(String word);

  /// No description provided for @readerDictMore.
  ///
  /// In zh, this message translates to:
  /// **'另有 {count} 条释义'**
  String readerDictMore(int count);

  /// No description provided for @readerDictExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开全部'**
  String get readerDictExpand;

  /// No description provided for @readerDictCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get readerDictCollapse;

  /// No description provided for @readerDictCached.
  ///
  /// In zh, this message translates to:
  /// **'查过'**
  String get readerDictCached;

  /// No description provided for @readerDictClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get readerDictClose;

  /// No description provided for @readerTranslateNoModel.
  ///
  /// In zh, this message translates to:
  /// **'离线翻译模型未安装。'**
  String get readerTranslateNoModel;

  /// No description provided for @readerTranslateNoModelHint.
  ///
  /// In zh, this message translates to:
  /// **'句子翻译需要先安装该语言的翻译模型；单词可以直接双击查词。'**
  String get readerTranslateNoModelHint;

  /// No description provided for @reviewUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销上一张'**
  String get reviewUndo;

  /// No description provided for @reviewUndone.
  ///
  /// In zh, this message translates to:
  /// **'已撤销上一张，这张重新出。'**
  String get reviewUndone;

  /// No description provided for @reviewUndoEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有可撤销的复习记录。'**
  String get reviewUndoEmpty;

  /// No description provided for @reviewSuspend.
  ///
  /// In zh, this message translates to:
  /// **'不再复习这张'**
  String get reviewSuspend;

  /// No description provided for @bookDetailContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续阅读'**
  String get bookDetailContinue;

  /// No description provided for @bookDetailStart.
  ///
  /// In zh, this message translates to:
  /// **'开始阅读'**
  String get bookDetailStart;

  /// No description provided for @bookDetailInfo.
  ///
  /// In zh, this message translates to:
  /// **'书籍信息'**
  String get bookDetailInfo;

  /// No description provided for @bookDetailAuthor.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get bookDetailAuthor;

  /// No description provided for @bookDetailFormat.
  ///
  /// In zh, this message translates to:
  /// **'格式'**
  String get bookDetailFormat;

  /// No description provided for @bookDetailImported.
  ///
  /// In zh, this message translates to:
  /// **'导入时间'**
  String get bookDetailImported;

  /// No description provided for @bookDetailLastRead.
  ///
  /// In zh, this message translates to:
  /// **'上次读到'**
  String get bookDetailLastRead;

  /// No description provided for @settingsSectionTranslate.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get settingsSectionTranslate;

  /// No description provided for @settingsOnlineTranslate.
  ///
  /// In zh, this message translates to:
  /// **'在线翻译'**
  String get settingsOnlineTranslate;

  /// No description provided for @settingsOnlineTranslateSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'只在点「翻译」时联网，句子会发给所选来源；默认关闭。'**
  String get settingsOnlineTranslateSubtitle;

  /// No description provided for @readerTranslateLoading.
  ///
  /// In zh, this message translates to:
  /// **'翻译中…'**
  String get readerTranslateLoading;

  /// No description provided for @readerTranslateSource.
  ///
  /// In zh, this message translates to:
  /// **'来自 {source}'**
  String readerTranslateSource(String source);

  /// No description provided for @readerTranslateDisabled.
  ///
  /// In zh, this message translates to:
  /// **'在线翻译还没打开。'**
  String get readerTranslateDisabled;

  /// No description provided for @readerTranslateDisabledHint.
  ///
  /// In zh, this message translates to:
  /// **'到「设置 → 翻译」打开；离线模型包之后再补。'**
  String get readerTranslateDisabledHint;

  /// No description provided for @readerTranslateQuota.
  ///
  /// In zh, this message translates to:
  /// **'今天的免费额度可能用完了。'**
  String get readerTranslateQuota;

  /// No description provided for @readerTranslateFailed.
  ///
  /// In zh, this message translates to:
  /// **'这次没翻出来，稍后再试。'**
  String get readerTranslateFailed;

  /// No description provided for @translateTitle.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get translateTitle;

  /// No description provided for @translateSettingsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'来源、Key 与目标语言。'**
  String get translateSettingsSubtitle;

  /// No description provided for @translateSource.
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get translateSource;

  /// No description provided for @translateProviderMyMemory.
  ///
  /// In zh, this message translates to:
  /// **'MyMemory'**
  String get translateProviderMyMemory;

  /// No description provided for @translateProviderMyMemorySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'免费公共接口，无需 Key，约每天一千词。'**
  String get translateProviderMyMemorySubtitle;

  /// No description provided for @translateProviderDeepL.
  ///
  /// In zh, this message translates to:
  /// **'DeepL'**
  String get translateProviderDeepL;

  /// No description provided for @translateProviderDeepLSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'需要自填 Key，质量最好；免费版每月五十万字符。'**
  String get translateProviderDeepLSubtitle;

  /// No description provided for @translateProviderAzure.
  ///
  /// In zh, this message translates to:
  /// **'Azure Translator'**
  String get translateProviderAzure;

  /// No description provided for @translateProviderAzureSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'需要自填 Key，免费额度最大；每月两百万字符。'**
  String get translateProviderAzureSubtitle;

  /// No description provided for @translateApiKeySection.
  ///
  /// In zh, this message translates to:
  /// **'接口 Key'**
  String get translateApiKeySection;

  /// No description provided for @translateApiKey.
  ///
  /// In zh, this message translates to:
  /// **'Key'**
  String get translateApiKey;

  /// No description provided for @translateApiKeyHint.
  ///
  /// In zh, this message translates to:
  /// **'只存在本机数据库，不写日志'**
  String get translateApiKeyHint;

  /// No description provided for @translateRegion.
  ///
  /// In zh, this message translates to:
  /// **'区域'**
  String get translateRegion;

  /// No description provided for @translateRegionHint.
  ///
  /// In zh, this message translates to:
  /// **'Azure 用，例如 eastasia；可留空'**
  String get translateRegionHint;

  /// No description provided for @translateSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get translateSave;

  /// No description provided for @translateSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存。'**
  String get translateSaved;

  /// No description provided for @translateTarget.
  ///
  /// In zh, this message translates to:
  /// **'目标语言'**
  String get translateTarget;

  /// No description provided for @translateTargetZh.
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get translateTargetZh;

  /// No description provided for @translateTargetEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get translateTargetEn;

  /// No description provided for @readerTranslateNotConfigured.
  ///
  /// In zh, this message translates to:
  /// **'这个来源还没填 Key。'**
  String get readerTranslateNotConfigured;

  /// No description provided for @readerBookmark.
  ///
  /// In zh, this message translates to:
  /// **'书签'**
  String get readerBookmark;

  /// No description provided for @readerBookmarkAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加书签。'**
  String get readerBookmarkAdded;

  /// No description provided for @readerBookmarkRemoved.
  ///
  /// In zh, this message translates to:
  /// **'已移除这处书签。'**
  String get readerBookmarkRemoved;

  /// No description provided for @bookDetailBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'书签'**
  String get bookDetailBookmarks;

  /// No description provided for @bookDetailBookmarksEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有书签。'**
  String get bookDetailBookmarksEmpty;

  /// No description provided for @bookDetailBookmarkDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除书签'**
  String get bookDetailBookmarkDelete;

  /// No description provided for @bookDetailBookmarkDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已删除书签。'**
  String get bookDetailBookmarkDeleted;

  /// No description provided for @settingsSectionReview.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get settingsSectionReview;

  /// No description provided for @reviewSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'复习设置'**
  String get reviewSettingsTitle;

  /// No description provided for @reviewSettingsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'每日上限与简单模式。'**
  String get reviewSettingsSubtitle;

  /// No description provided for @reviewDailyNew.
  ///
  /// In zh, this message translates to:
  /// **'每日新词上限'**
  String get reviewDailyNew;

  /// No description provided for @reviewDailyReview.
  ///
  /// In zh, this message translates to:
  /// **'每日复习上限'**
  String get reviewDailyReview;

  /// No description provided for @reviewUnlimited.
  ///
  /// In zh, this message translates to:
  /// **'不限'**
  String get reviewUnlimited;

  /// No description provided for @reviewSimpleMode.
  ///
  /// In zh, this message translates to:
  /// **'简单模式'**
  String get reviewSimpleMode;

  /// No description provided for @reviewSimpleModeSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'只判断认识 / 不认识，评分只留两档。'**
  String get reviewSimpleModeSubtitle;

  /// No description provided for @reviewAnswerHint.
  ///
  /// In zh, this message translates to:
  /// **'输入答案，回车提交'**
  String get reviewAnswerHint;

  /// No description provided for @reviewHint.
  ///
  /// In zh, this message translates to:
  /// **'提示'**
  String get reviewHint;

  /// No description provided for @reviewAddSentence.
  ///
  /// In zh, this message translates to:
  /// **'加入句子复习'**
  String get reviewAddSentence;

  /// No description provided for @reviewSentenceAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加入句子复习。'**
  String get reviewSentenceAdded;

  /// No description provided for @reviewSentenceExists.
  ///
  /// In zh, this message translates to:
  /// **'这条已经在句子里复习过了。'**
  String get reviewSentenceExists;

  /// No description provided for @reviewSentenceShort.
  ///
  /// In zh, this message translates to:
  /// **'这句太短，挖不出空。'**
  String get reviewSentenceShort;

  /// No description provided for @reviewSubmit.
  ///
  /// In zh, this message translates to:
  /// **'提交'**
  String get reviewSubmit;

  /// No description provided for @reviewExportAnki.
  ///
  /// In zh, this message translates to:
  /// **'导出到 Anki'**
  String get reviewExportAnki;

  /// No description provided for @reviewExportDone.
  ///
  /// In zh, this message translates to:
  /// **'已导出到系统「下载」。'**
  String get reviewExportDone;

  /// No description provided for @reviewExportEmpty.
  ///
  /// In zh, this message translates to:
  /// **'生词库是空的，没有可导出的词。'**
  String get reviewExportEmpty;

  /// No description provided for @reviewExportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导出失败，请重试。'**
  String get reviewExportFailed;

  /// No description provided for @reviewAnswerRight.
  ///
  /// In zh, this message translates to:
  /// **'对'**
  String get reviewAnswerRight;

  /// No description provided for @reviewAnswerNear.
  ///
  /// In zh, this message translates to:
  /// **'接近'**
  String get reviewAnswerNear;

  /// No description provided for @reviewAnswerWrong.
  ///
  /// In zh, this message translates to:
  /// **'不对'**
  String get reviewAnswerWrong;

  /// No description provided for @reviewCorrectAnswer.
  ///
  /// In zh, this message translates to:
  /// **'正确答案'**
  String get reviewCorrectAnswer;

  /// No description provided for @reviewExerciseRecognize.
  ///
  /// In zh, this message translates to:
  /// **'认词'**
  String get reviewExerciseRecognize;

  /// No description provided for @reviewExerciseProduce.
  ///
  /// In zh, this message translates to:
  /// **'回忆'**
  String get reviewExerciseProduce;

  /// No description provided for @reviewExerciseCloze.
  ///
  /// In zh, this message translates to:
  /// **'填空'**
  String get reviewExerciseCloze;

  /// No description provided for @reviewAddProduce.
  ///
  /// In zh, this message translates to:
  /// **'加一张「回忆」卡'**
  String get reviewAddProduce;

  /// No description provided for @reviewAddCloze.
  ///
  /// In zh, this message translates to:
  /// **'加一张「填空」卡'**
  String get reviewAddCloze;

  /// No description provided for @reviewExerciseAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加上这种问法。'**
  String get reviewExerciseAdded;

  /// No description provided for @reviewExerciseExists.
  ///
  /// In zh, this message translates to:
  /// **'这种问法已经有了。'**
  String get reviewExerciseExists;

  /// No description provided for @reviewNeedMeaning.
  ///
  /// In zh, this message translates to:
  /// **'先补一条释义，才能加回忆卡。'**
  String get reviewNeedMeaning;

  /// No description provided for @reviewNeedSource.
  ///
  /// In zh, this message translates to:
  /// **'先给这个词加一条出处句，才能加填空卡。'**
  String get reviewNeedSource;

  /// No description provided for @vocabActions.
  ///
  /// In zh, this message translates to:
  /// **'词条操作'**
  String get vocabActions;

  /// No description provided for @reviewShowSource.
  ///
  /// In zh, this message translates to:
  /// **'显示出处句'**
  String get reviewShowSource;

  /// No description provided for @reviewShowSourceSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'卡片背面显示这句话来自哪本书。'**
  String get reviewShowSourceSubtitle;

  /// No description provided for @reviewPlannedCount.
  ///
  /// In zh, this message translates to:
  /// **'今天计划 {count} 张'**
  String reviewPlannedCount(int count);

  /// No description provided for @reviewSessionSummary.
  ///
  /// In zh, this message translates to:
  /// **'本次 {count} 张，用时 {minutes} 分钟'**
  String reviewSessionSummary(int count, int minutes);

  /// No description provided for @readerSettingsFontSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get readerSettingsFontSize;

  /// No description provided for @readerSettingsLineHeight.
  ///
  /// In zh, this message translates to:
  /// **'行距'**
  String get readerSettingsLineHeight;

  /// No description provided for @readerSettingsFlow.
  ///
  /// In zh, this message translates to:
  /// **'阅读方式'**
  String get readerSettingsFlow;

  /// No description provided for @readerSettingsFlowScroll.
  ///
  /// In zh, this message translates to:
  /// **'上下滑动'**
  String get readerSettingsFlowScroll;

  /// No description provided for @readerSettingsFlowScrollSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'连续滚动，适合长段落。'**
  String get readerSettingsFlowScrollSubtitle;

  /// No description provided for @readerSettingsFlowPage.
  ///
  /// In zh, this message translates to:
  /// **'翻页'**
  String get readerSettingsFlowPage;

  /// No description provided for @readerSettingsFlowPageSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'一屏一页，左右滑动或点两侧翻页。'**
  String get readerSettingsFlowPageSubtitle;

  /// No description provided for @readerSettingsHint.
  ///
  /// In zh, this message translates to:
  /// **'改动立刻生效，下次打开阅读器也沿用。'**
  String get readerSettingsHint;

  /// No description provided for @readerSettingsMargin.
  ///
  /// In zh, this message translates to:
  /// **'页边距'**
  String get readerSettingsMargin;

  /// No description provided for @readerAnnotationColor.
  ///
  /// In zh, this message translates to:
  /// **'颜色'**
  String get readerAnnotationColor;

  /// No description provided for @readerAnnotationDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除标注'**
  String get readerAnnotationDelete;

  /// No description provided for @readerAnnotationUpdated.
  ///
  /// In zh, this message translates to:
  /// **'已更新标注。'**
  String get readerAnnotationUpdated;

  /// No description provided for @packsSection.
  ///
  /// In zh, this message translates to:
  /// **'资源包'**
  String get packsSection;

  /// No description provided for @packsTitle.
  ///
  /// In zh, this message translates to:
  /// **'可选资源包'**
  String get packsTitle;

  /// No description provided for @packsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'字体、词典、翻译与 OCR 模型按需下载。'**
  String get packsSubtitle;

  /// No description provided for @packsHint.
  ///
  /// In zh, this message translates to:
  /// **'包体量大，不随应用分发。下载后存在数据目录，换设备需要重新下载。'**
  String get packsHint;

  /// No description provided for @packsDownload.
  ///
  /// In zh, this message translates to:
  /// **'下载'**
  String get packsDownload;

  /// No description provided for @packsRemove.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get packsRemove;

  /// No description provided for @packsInstalledState.
  ///
  /// In zh, this message translates to:
  /// **'已安装'**
  String get packsInstalledState;

  /// No description provided for @packsMissingState.
  ///
  /// In zh, this message translates to:
  /// **'未安装'**
  String get packsMissingState;

  /// No description provided for @packsInstalled.
  ///
  /// In zh, this message translates to:
  /// **'资源包已安装。'**
  String get packsInstalled;

  /// No description provided for @packsFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载失败，请检查网络后重试。'**
  String get packsFailed;

  /// No description provided for @packsRemoved.
  ///
  /// In zh, this message translates to:
  /// **'资源包已删除。'**
  String get packsRemoved;

  /// No description provided for @backupTitle.
  ///
  /// In zh, this message translates to:
  /// **'数据备份'**
  String get backupTitle;

  /// No description provided for @backupHint.
  ///
  /// In zh, this message translates to:
  /// **'备份包含数据库、正文、封面与已下载的资源包；备份文件是标准 zip，可自行归档。'**
  String get backupHint;

  /// No description provided for @backupExportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导出备份'**
  String get backupExportTitle;

  /// No description provided for @backupExportSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'打包成一个 zip，可存到任意位置。'**
  String get backupExportSubtitle;

  /// No description provided for @backupImportTitle.
  ///
  /// In zh, this message translates to:
  /// **'从备份恢复'**
  String get backupImportTitle;

  /// No description provided for @backupImportSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'用备份覆盖当前数据，恢复后需要重启应用。'**
  String get backupImportSubtitle;

  /// No description provided for @backupImportBody.
  ///
  /// In zh, this message translates to:
  /// **'恢复会覆盖当前数据库与正文文件，已有的标注和生词会被备份里的内容替换。确定继续？'**
  String get backupImportBody;

  /// No description provided for @backupExported.
  ///
  /// In zh, this message translates to:
  /// **'备份已导出。'**
  String get backupExported;

  /// No description provided for @backupExportedLocal.
  ///
  /// In zh, this message translates to:
  /// **'已导出到数据目录的 backups/（{size}）。'**
  String backupExportedLocal(String size);

  /// No description provided for @backupRestored.
  ///
  /// In zh, this message translates to:
  /// **'已恢复。请重启应用让数据生效。'**
  String get backupRestored;

  /// No description provided for @backupFailed.
  ///
  /// In zh, this message translates to:
  /// **'备份操作失败，请检查文件与权限。'**
  String get backupFailed;

  /// No description provided for @clearCacheSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'清除翻译缓存与封面，不影响标注与生词。'**
  String get clearCacheSubtitle;

  /// No description provided for @cacheCleared.
  ///
  /// In zh, this message translates to:
  /// **'已清除缓存（{size}）。'**
  String cacheCleared(String size);

  /// No description provided for @usageTitle.
  ///
  /// In zh, this message translates to:
  /// **'使用说明'**
  String get usageTitle;

  /// No description provided for @usageGestures.
  ///
  /// In zh, this message translates to:
  /// **'阅读手势'**
  String get usageGestures;

  /// No description provided for @usageGestureTap.
  ///
  /// In zh, this message translates to:
  /// **'点屏幕左侧、右侧翻页；点中间显示或收起上下工具栏。'**
  String get usageGestureTap;

  /// No description provided for @usageGestureDoubleTap.
  ///
  /// In zh, this message translates to:
  /// **'双击单词直接查词，弹出释义气泡；双击标点或空白不触发。'**
  String get usageGestureDoubleTap;

  /// No description provided for @usageGestureLongPress.
  ///
  /// In zh, this message translates to:
  /// **'长按选中词或句，拖动扩选，两端圆点微调；工具条可翻译、复制、划线、备注、收生词。'**
  String get usageGestureLongPress;

  /// No description provided for @usageGestureSwipe.
  ///
  /// In zh, this message translates to:
  /// **'翻页模式左右滑动翻页；上下滑动模式自由滚动。可在设置 → 阅读里切换。'**
  String get usageGestureSwipe;

  /// No description provided for @usageImport.
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get usageImport;

  /// No description provided for @usageImportFormats.
  ///
  /// In zh, this message translates to:
  /// **'支持 txt、md、html、epub、docx；epub 按书内目录切章。'**
  String get usageImportFormats;

  /// No description provided for @usageImportEncoding.
  ///
  /// In zh, this message translates to:
  /// **'自动识别 UTF-8、UTF-16、GBK、Big5；乱码请先转 UTF-8。'**
  String get usageImportEncoding;

  /// No description provided for @usageFaq.
  ///
  /// In zh, this message translates to:
  /// **'常见问题'**
  String get usageFaq;

  /// No description provided for @usageFaqTranslate.
  ///
  /// In zh, this message translates to:
  /// **'翻译需要先联网：到设置 → 翻译打开在线翻译，或之后安装离线模型包。'**
  String get usageFaqTranslate;

  /// No description provided for @usageFaqBackup.
  ///
  /// In zh, this message translates to:
  /// **'换设备前到设置 → 数据备份导出，恢复时选同一个 zip；恢复后请重启应用。'**
  String get usageFaqBackup;

  /// No description provided for @usageFaqProgress.
  ///
  /// In zh, this message translates to:
  /// **'进度按字符偏移计算，而不是按章节数平均，所以长短章节混排时也准。'**
  String get usageFaqProgress;

  /// No description provided for @licensesFont.
  ///
  /// In zh, this message translates to:
  /// **'Inter 字体'**
  String get licensesFont;

  /// No description provided for @licensesFontBody.
  ///
  /// In zh, this message translates to:
  /// **'随包分发，SIL OFL 1.1。用于界面与西文正文。'**
  String get licensesFontBody;

  /// No description provided for @licensesDict.
  ///
  /// In zh, this message translates to:
  /// **'ECDICT 词典'**
  String get licensesDict;

  /// No description provided for @licensesDictBody.
  ///
  /// In zh, this message translates to:
  /// **'内置英汉词典由其裁剪而来，CC BY-SA 4.0，保留了原释义文字。'**
  String get licensesDictBody;

  /// No description provided for @licensesTranslate.
  ///
  /// In zh, this message translates to:
  /// **'MyMemory 翻译'**
  String get licensesTranslate;

  /// No description provided for @licensesTranslateBody.
  ///
  /// In zh, this message translates to:
  /// **'在线翻译默认关闭；开启后选中的句子会发送到该服务，免费额度按天计算。'**
  String get licensesTranslateBody;

  /// No description provided for @licensesFullList.
  ///
  /// In zh, this message translates to:
  /// **'完整清单见仓库根目录 THIRD_PARTY_NOTICES.md。'**
  String get licensesFullList;

  /// No description provided for @vocabEditMeaningTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑释义'**
  String get vocabEditMeaningTitle;

  /// No description provided for @vocabUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'释义没保存成功，请重试。'**
  String get vocabUpdateFailed;

  /// No description provided for @bookmarkNoteTitle.
  ///
  /// In zh, this message translates to:
  /// **'书签备注'**
  String get bookmarkNoteTitle;

  /// No description provided for @bookmarkNoteHint.
  ///
  /// In zh, this message translates to:
  /// **'为什么记这里'**
  String get bookmarkNoteHint;

  /// No description provided for @bookmarkNoteSaved.
  ///
  /// In zh, this message translates to:
  /// **'备注已保存。'**
  String get bookmarkNoteSaved;

  /// No description provided for @readerLastChapter.
  ///
  /// In zh, this message translates to:
  /// **'已经是最后一章了。'**
  String get readerLastChapter;

  /// No description provided for @readerFirstChapter.
  ///
  /// In zh, this message translates to:
  /// **'已经是第一章了。'**
  String get readerFirstChapter;

  /// No description provided for @packsDictLocalTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地词典包'**
  String get packsDictLocalTitle;

  /// No description provided for @packsDictLocalBody.
  ///
  /// In zh, this message translates to:
  /// **'自己下载的 SQLite 词典（表结构同内置），选文件即可装。'**
  String get packsDictLocalBody;

  /// No description provided for @packsDictLocalAction.
  ///
  /// In zh, this message translates to:
  /// **'选择文件'**
  String get packsDictLocalAction;

  /// No description provided for @searchTitle.
  ///
  /// In zh, this message translates to:
  /// **'书内搜索'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'输入关键词，回车搜索'**
  String get searchHint;

  /// No description provided for @searchEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'输入词或句子，搜到的每一条都能跳回原文位置。'**
  String get searchEmptyHint;

  /// No description provided for @searchNoResult.
  ///
  /// In zh, this message translates to:
  /// **'没有找到「{query}」。'**
  String searchNoResult(Object query);

  /// No description provided for @libraryTodayRead.
  ///
  /// In zh, this message translates to:
  /// **'今日已读 {chars} 字'**
  String libraryTodayRead(int chars);

  /// No description provided for @statsTitle.
  ///
  /// In zh, this message translates to:
  /// **'阅读统计'**
  String get statsTitle;

  /// No description provided for @statsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'今日字数与最近七天。'**
  String get statsSubtitle;

  /// No description provided for @statsTodayLabel.
  ///
  /// In zh, this message translates to:
  /// **'今日已读'**
  String get statsTodayLabel;

  /// No description provided for @statsLastSevenDays.
  ///
  /// In zh, this message translates to:
  /// **'最近七天'**
  String get statsLastSevenDays;

  /// No description provided for @statsTotalLabel.
  ///
  /// In zh, this message translates to:
  /// **'累计已读'**
  String get statsTotalLabel;

  /// No description provided for @statsChars.
  ///
  /// In zh, this message translates to:
  /// **'{chars} 字'**
  String statsChars(int chars);

  /// No description provided for @statsHint.
  ///
  /// In zh, this message translates to:
  /// **'只统计进度真正前进的字数：回退、换章与停留时间都不计入。'**
  String get statsHint;

  /// No description provided for @vocabSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜生词或释义'**
  String get vocabSearchHint;

  /// No description provided for @vocabFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get vocabFilterAll;

  /// No description provided for @vocabFilterEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这个筛选下还没有词。'**
  String get vocabFilterEmpty;

  /// No description provided for @ocrTitle.
  ///
  /// In zh, this message translates to:
  /// **'从图片识别'**
  String get ocrTitle;

  /// No description provided for @ocrSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'拍照或截图，识别成文字再导入。'**
  String get ocrSubtitle;

  /// No description provided for @ocrHint.
  ///
  /// In zh, this message translates to:
  /// **'选一张正文图片，识别结果可以逐字修改后再导入。只支持安卓端的离线识别。'**
  String get ocrHint;

  /// No description provided for @ocrPickImage.
  ///
  /// In zh, this message translates to:
  /// **'选择图片'**
  String get ocrPickImage;

  /// No description provided for @ocrBookTitle.
  ///
  /// In zh, this message translates to:
  /// **'书名'**
  String get ocrBookTitle;

  /// No description provided for @ocrTextLabel.
  ///
  /// In zh, this message translates to:
  /// **'识别结果'**
  String get ocrTextLabel;

  /// No description provided for @ocrTextHint.
  ///
  /// In zh, this message translates to:
  /// **'这里可以手工补正识别结果'**
  String get ocrTextHint;

  /// No description provided for @ocrImportAction.
  ///
  /// In zh, this message translates to:
  /// **'导入为书'**
  String get ocrImportAction;

  /// No description provided for @ocrDefaultTitle.
  ///
  /// In zh, this message translates to:
  /// **'图片导入'**
  String get ocrDefaultTitle;

  /// No description provided for @ocrUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'当前平台不支持图片识别，请在安卓端使用。'**
  String get ocrUnsupported;

  /// No description provided for @ocrEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这张图里没有识别到文字。'**
  String get ocrEmpty;

  /// No description provided for @ocrFailed.
  ///
  /// In zh, this message translates to:
  /// **'识别失败，请换一张更清晰的图片。'**
  String get ocrFailed;

  /// No description provided for @libraryImportFormatsHint.
  ///
  /// In zh, this message translates to:
  /// **'txt / md / html / epub / docx'**
  String get libraryImportFormatsHint;

  /// No description provided for @ocrTakePhoto.
  ///
  /// In zh, this message translates to:
  /// **'拍照'**
  String get ocrTakePhoto;

  /// No description provided for @ocrCropEdges.
  ///
  /// In zh, this message translates to:
  /// **'识别前裁掉上下边缘（状态栏与工具栏）'**
  String get ocrCropEdges;

  /// No description provided for @ocrAppend.
  ///
  /// In zh, this message translates to:
  /// **'追加图片OCR'**
  String get ocrAppend;

  /// No description provided for @ocrAppendHint.
  ///
  /// In zh, this message translates to:
  /// **'继续拍/选图会把新结果接在后面'**
  String get ocrAppendHint;

  /// No description provided for @ocrAppendTo.
  ///
  /// In zh, this message translates to:
  /// **'追加到《{title}》'**
  String ocrAppendTo(String title);

  /// No description provided for @ocrAppendAction.
  ///
  /// In zh, this message translates to:
  /// **'追加到本书'**
  String get ocrAppendAction;

  /// No description provided for @ocrAppendDone.
  ///
  /// In zh, this message translates to:
  /// **'已追加 {count} 章。'**
  String ocrAppendDone(int count);

  /// No description provided for @ocrAppendFailed.
  ///
  /// In zh, this message translates to:
  /// **'追加失败，请重试。'**
  String get ocrAppendFailed;

  /// No description provided for @ocrAppendEmpty.
  ///
  /// In zh, this message translates to:
  /// **'识别结果为空，未追加。'**
  String get ocrAppendEmpty;

  /// No description provided for @ocrEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑图片'**
  String get ocrEditTitle;

  /// No description provided for @ocrEditHint.
  ///
  /// In zh, this message translates to:
  /// **'旋转、裁剪或放大后再识别。'**
  String get ocrEditHint;

  /// No description provided for @ocrEditRotateLeft.
  ///
  /// In zh, this message translates to:
  /// **'左转'**
  String get ocrEditRotateLeft;

  /// No description provided for @ocrEditRotateRight.
  ///
  /// In zh, this message translates to:
  /// **'右转'**
  String get ocrEditRotateRight;

  /// No description provided for @ocrEditCropSection.
  ///
  /// In zh, this message translates to:
  /// **'裁剪'**
  String get ocrEditCropSection;

  /// No description provided for @ocrEditCropTop.
  ///
  /// In zh, this message translates to:
  /// **'上边'**
  String get ocrEditCropTop;

  /// No description provided for @ocrEditCropBottom.
  ///
  /// In zh, this message translates to:
  /// **'下边'**
  String get ocrEditCropBottom;

  /// No description provided for @ocrEditCropLeft.
  ///
  /// In zh, this message translates to:
  /// **'左边'**
  String get ocrEditCropLeft;

  /// No description provided for @ocrEditCropRight.
  ///
  /// In zh, this message translates to:
  /// **'右边'**
  String get ocrEditCropRight;

  /// No description provided for @ocrEditZoom.
  ///
  /// In zh, this message translates to:
  /// **'缩放'**
  String get ocrEditZoom;

  /// No description provided for @ocrEditReset.
  ///
  /// In zh, this message translates to:
  /// **'重置'**
  String get ocrEditReset;

  /// No description provided for @ocrEditApply.
  ///
  /// In zh, this message translates to:
  /// **'应用'**
  String get ocrEditApply;

  /// No description provided for @ocrEditLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片读取失败，请换一张。'**
  String get ocrEditLoadFailed;

  /// No description provided for @ocrEditSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片处理失败，请重试。'**
  String get ocrEditSaveFailed;

  /// No description provided for @textDraftTitle.
  ///
  /// In zh, this message translates to:
  /// **'新建文本'**
  String get textDraftTitle;

  /// No description provided for @textDraftSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'自己写或粘贴一段文字，存成一本书。'**
  String get textDraftSubtitle;

  /// No description provided for @textDraftSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get textDraftSave;

  /// No description provided for @textDraftTitleHint.
  ///
  /// In zh, this message translates to:
  /// **'给这段文字起个名字'**
  String get textDraftTitleHint;

  /// No description provided for @textDraftContent.
  ///
  /// In zh, this message translates to:
  /// **'正文'**
  String get textDraftContent;

  /// No description provided for @textDraftContentHint.
  ///
  /// In zh, this message translates to:
  /// **'在这里写或粘贴，保存后按章节标记自动切章'**
  String get textDraftContentHint;

  /// No description provided for @textDraftEmpty.
  ///
  /// In zh, this message translates to:
  /// **'正文还是空的。'**
  String get textDraftEmpty;

  /// No description provided for @textDraftDefaultTitle.
  ///
  /// In zh, this message translates to:
  /// **'未命名文本'**
  String get textDraftDefaultTitle;

  /// No description provided for @textDraftFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败，请重试。'**
  String get textDraftFailed;

  /// No description provided for @textDraftHint.
  ///
  /// In zh, this message translates to:
  /// **'保存后会按「第 N 章」「Chapter N」等标记切章，没有标记时按长度切。'**
  String get textDraftHint;

  /// No description provided for @packsFontsSection.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get packsFontsSection;

  /// No description provided for @packsDictSection.
  ///
  /// In zh, this message translates to:
  /// **'词典与其他'**
  String get packsDictSection;

  /// No description provided for @packsSource.
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get packsSource;

  /// No description provided for @packsLocalSource.
  ///
  /// In zh, this message translates to:
  /// **'来源：本地文件'**
  String get packsLocalSource;

  /// No description provided for @packsImportFont.
  ///
  /// In zh, this message translates to:
  /// **'导入本地字体（ttf / otf）'**
  String get packsImportFont;

  /// No description provided for @packsImportDict.
  ///
  /// In zh, this message translates to:
  /// **'导入本地词典（SQLite）'**
  String get packsImportDict;

  /// No description provided for @notebookEditNote.
  ///
  /// In zh, this message translates to:
  /// **'编辑备注'**
  String get notebookEditNote;

  /// No description provided for @notebookSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜笔记内容'**
  String get notebookSearchHint;

  /// No description provided for @notebookSearchEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的笔记条目。'**
  String get notebookSearchEmpty;

  /// No description provided for @ocrChineseModel.
  ///
  /// In zh, this message translates to:
  /// **'中文模型（识别中文用，英文也能读）'**
  String get ocrChineseModel;

  /// No description provided for @bookEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑书籍信息'**
  String get bookEditTitle;

  /// No description provided for @bookEditName.
  ///
  /// In zh, this message translates to:
  /// **'书名'**
  String get bookEditName;

  /// No description provided for @bookEditAuthor.
  ///
  /// In zh, this message translates to:
  /// **'作者'**
  String get bookEditAuthor;

  /// No description provided for @bookEditSaved.
  ///
  /// In zh, this message translates to:
  /// **'书籍信息已更新。'**
  String get bookEditSaved;

  /// No description provided for @readerSettingsFont.
  ///
  /// In zh, this message translates to:
  /// **'正文字体'**
  String get readerSettingsFont;

  /// No description provided for @readerFontInter.
  ///
  /// In zh, this message translates to:
  /// **'Inter（西文优先）'**
  String get readerFontInter;

  /// No description provided for @readerFontInterSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'默认；西文用 Inter，中文回退系统字体。'**
  String get readerFontInterSubtitle;

  /// No description provided for @readerFontSerif.
  ///
  /// In zh, this message translates to:
  /// **'宋体（内置精简）'**
  String get readerFontSerif;

  /// No description provided for @readerFontSerifSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'内置 2.9 MB 宋体，覆盖常用汉字与拉丁字母。'**
  String get readerFontSerifSubtitle;

  /// No description provided for @settingsSectionTranslatePacks.
  ///
  /// In zh, this message translates to:
  /// **'翻译与资源'**
  String get settingsSectionTranslatePacks;

  /// No description provided for @aboutSectionInfo.
  ///
  /// In zh, this message translates to:
  /// **'信息'**
  String get aboutSectionInfo;

  /// No description provided for @aboutCopied.
  ///
  /// In zh, this message translates to:
  /// **'已复制。'**
  String get aboutCopied;

  /// No description provided for @licenseApp.
  ///
  /// In zh, this message translates to:
  /// **'本应用'**
  String get licenseApp;

  /// No description provided for @licenseAppBody.
  ///
  /// In zh, this message translates to:
  /// **'折阅 / DogearPage，AGPL-3.0。'**
  String get licenseAppBody;

  /// No description provided for @licenseDict.
  ///
  /// In zh, this message translates to:
  /// **'内置词典'**
  String get licenseDict;

  /// No description provided for @licenseDictBody.
  ///
  /// In zh, this message translates to:
  /// **'ECDICT，CC BY-SA 4.0；内置库为裁剪后的子集，释义文字未改动。'**
  String get licenseDictBody;

  /// No description provided for @licenseModels.
  ///
  /// In zh, this message translates to:
  /// **'模型'**
  String get licenseModels;

  /// No description provided for @licenseModelsBody.
  ///
  /// In zh, this message translates to:
  /// **'当前无内置翻译模型；本地导入的模型包由用户自行确认许可。'**
  String get licenseModelsBody;

  /// No description provided for @licenseOcr.
  ///
  /// In zh, this message translates to:
  /// **'OCR'**
  String get licenseOcr;

  /// No description provided for @licenseOcrBody.
  ///
  /// In zh, this message translates to:
  /// **'Google ML Kit 文本识别（拉丁与中文模型，随应用离线运行）。'**
  String get licenseOcrBody;

  /// No description provided for @licenseFonts.
  ///
  /// In zh, this message translates to:
  /// **'字体'**
  String get licenseFonts;

  /// No description provided for @licenseFontsBody.
  ///
  /// In zh, this message translates to:
  /// **'Inter 与思源宋体子集均为 SIL OFL 1.1，图标为 ISC。'**
  String get licenseFontsBody;

  /// No description provided for @licenseOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线服务'**
  String get licenseOnline;

  /// No description provided for @licenseOnlineBody.
  ///
  /// In zh, this message translates to:
  /// **'MyMemory、DeepL、Azure：仅在用户开启并点击翻译时调用。'**
  String get licenseOnlineBody;

  /// No description provided for @ocrHintAuto.
  ///
  /// In zh, this message translates to:
  /// **'选一张正文图片，自动判断中英文；识别结果可修改后再导入。'**
  String get ocrHintAuto;

  /// No description provided for @chapterEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑本章'**
  String get chapterEditTitle;

  /// No description provided for @chapterEditSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get chapterEditSave;

  /// No description provided for @chapterEditHint.
  ///
  /// In zh, this message translates to:
  /// **'保存后本章字符偏移会变化，已有标注与书签可能错位，请自行核对。'**
  String get chapterEditHint;

  /// No description provided for @chapterEditFailed.
  ///
  /// In zh, this message translates to:
  /// **'保存失败，请重试。'**
  String get chapterEditFailed;

  /// No description provided for @entryNoteSection.
  ///
  /// In zh, this message translates to:
  /// **'条目备注'**
  String get entryNoteSection;

  /// No description provided for @entryTagsSection.
  ///
  /// In zh, this message translates to:
  /// **'标签'**
  String get entryTagsSection;

  /// No description provided for @entryLinksSection.
  ///
  /// In zh, this message translates to:
  /// **'关联'**
  String get entryLinksSection;

  /// No description provided for @entryMarkersSection.
  ///
  /// In zh, this message translates to:
  /// **'本条中的角标备注'**
  String get entryMarkersSection;

  /// No description provided for @tagAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加标签'**
  String get tagAdd;

  /// No description provided for @tagHint.
  ///
  /// In zh, this message translates to:
  /// **'标签名，例如「伏笔」'**
  String get tagHint;

  /// No description provided for @linkAddEntry.
  ///
  /// In zh, this message translates to:
  /// **'关联笔记'**
  String get linkAddEntry;

  /// No description provided for @linkAddUrl.
  ///
  /// In zh, this message translates to:
  /// **'添加链接'**
  String get linkAddUrl;

  /// No description provided for @linkPickEntry.
  ///
  /// In zh, this message translates to:
  /// **'选择要关联的笔记'**
  String get linkPickEntry;

  /// No description provided for @linkKindTitle.
  ///
  /// In zh, this message translates to:
  /// **'关联方向'**
  String get linkKindTitle;

  /// No description provided for @linkBidirectionalHint.
  ///
  /// In zh, this message translates to:
  /// **'单向只在本条显示，双向两边都显示。'**
  String get linkBidirectionalHint;

  /// No description provided for @linkOneWay.
  ///
  /// In zh, this message translates to:
  /// **'单向'**
  String get linkOneWay;

  /// No description provided for @linkTwoWay.
  ///
  /// In zh, this message translates to:
  /// **'双向'**
  String get linkTwoWay;

  /// No description provided for @linkLabelHint.
  ///
  /// In zh, this message translates to:
  /// **'关联名（可选）'**
  String get linkLabelHint;

  /// No description provided for @readerSplitTitle.
  ///
  /// In zh, this message translates to:
  /// **'分窗'**
  String get readerSplitTitle;

  /// No description provided for @readerSplitOpen.
  ///
  /// In zh, this message translates to:
  /// **'开启分窗'**
  String get readerSplitOpen;

  /// No description provided for @readerSplitDirection.
  ///
  /// In zh, this message translates to:
  /// **'方向'**
  String get readerSplitDirection;

  /// No description provided for @readerSplitSide.
  ///
  /// In zh, this message translates to:
  /// **'左右'**
  String get readerSplitSide;

  /// No description provided for @readerSplitStack.
  ///
  /// In zh, this message translates to:
  /// **'上下'**
  String get readerSplitStack;

  /// No description provided for @readerSplitContent.
  ///
  /// In zh, this message translates to:
  /// **'内容'**
  String get readerSplitContent;

  /// No description provided for @readerSplitNotes.
  ///
  /// In zh, this message translates to:
  /// **'笔记'**
  String get readerSplitNotes;

  /// No description provided for @readerSplitChapter.
  ///
  /// In zh, this message translates to:
  /// **'原文章'**
  String get readerSplitChapter;

  /// No description provided for @readerSplitOther.
  ///
  /// In zh, this message translates to:
  /// **'其他文章'**
  String get readerSplitOther;

  /// No description provided for @readerSplitBrowser.
  ///
  /// In zh, this message translates to:
  /// **'浏览器'**
  String get readerSplitBrowser;

  /// No description provided for @browserUrlHint.
  ///
  /// In zh, this message translates to:
  /// **'输入网址'**
  String get browserUrlHint;

  /// No description provided for @browserGo.
  ///
  /// In zh, this message translates to:
  /// **'打开'**
  String get browserGo;

  /// No description provided for @browserLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法读取这个页面'**
  String get browserLoadFailed;

  /// No description provided for @browserTranslate.
  ///
  /// In zh, this message translates to:
  /// **'翻译'**
  String get browserTranslate;

  /// No description provided for @browserAddNote.
  ///
  /// In zh, this message translates to:
  /// **'加入笔记本'**
  String get browserAddNote;

  /// No description provided for @browserEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有找到正文'**
  String get browserEmpty;

  /// No description provided for @browserTitle.
  ///
  /// In zh, this message translates to:
  /// **'浏览器'**
  String get browserTitle;

  /// No description provided for @readerSplitDisplay.
  ///
  /// In zh, this message translates to:
  /// **'显示'**
  String get readerSplitDisplay;

  /// No description provided for @readerSplitOriginal.
  ///
  /// In zh, this message translates to:
  /// **'原文'**
  String get readerSplitOriginal;

  /// No description provided for @readerSplitPaired.
  ///
  /// In zh, this message translates to:
  /// **'对照'**
  String get readerSplitPaired;

  /// No description provided for @readerSplitTranslated.
  ///
  /// In zh, this message translates to:
  /// **'译文'**
  String get readerSplitTranslated;

  /// No description provided for @readerSplitScroll.
  ///
  /// In zh, this message translates to:
  /// **'滚动'**
  String get readerSplitScroll;

  /// No description provided for @readerSplitIndependent.
  ///
  /// In zh, this message translates to:
  /// **'独立'**
  String get readerSplitIndependent;

  /// No description provided for @readerSplitParagraph.
  ///
  /// In zh, this message translates to:
  /// **'按段落'**
  String get readerSplitParagraph;

  /// No description provided for @readerSplitRatio.
  ///
  /// In zh, this message translates to:
  /// **'按比例'**
  String get readerSplitRatio;

  /// No description provided for @readerSplitSize.
  ///
  /// In zh, this message translates to:
  /// **'占比'**
  String get readerSplitSize;

  /// No description provided for @readerSplitSwap.
  ///
  /// In zh, this message translates to:
  /// **'交换'**
  String get readerSplitSwap;

  /// No description provided for @readerSplitCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get readerSplitCollapse;

  /// No description provided for @readerSplitExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get readerSplitExpand;

  /// No description provided for @readerSplitClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get readerSplitClose;

  /// No description provided for @readerSplitPick.
  ///
  /// In zh, this message translates to:
  /// **'选择文章'**
  String get readerSplitPick;

  /// No description provided for @readerSplitPickBook.
  ///
  /// In zh, this message translates to:
  /// **'选择书籍'**
  String get readerSplitPickBook;

  /// No description provided for @readerSplitEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有可显示的内容。'**
  String get readerSplitEmpty;

  /// No description provided for @readerSplitNotesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'本章没有笔记。'**
  String get readerSplitNotesEmpty;

  /// No description provided for @readerSplitTranslateFailed.
  ///
  /// In zh, this message translates to:
  /// **'译文获取失败。'**
  String get readerSplitTranslateFailed;

  /// No description provided for @readerSplitTranslateOff.
  ///
  /// In zh, this message translates to:
  /// **'先开启在线翻译。'**
  String get readerSplitTranslateOff;

  /// No description provided for @bookmarkSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'书签'**
  String get bookmarkSheetTitle;

  /// No description provided for @bookmarkAdd.
  ///
  /// In zh, this message translates to:
  /// **'添加书签'**
  String get bookmarkAdd;

  /// No description provided for @bookmarkEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有书签。'**
  String get bookmarkEmpty;

  /// No description provided for @bookmarkDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已删除书签。'**
  String get bookmarkDeleted;

  /// No description provided for @shelfAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get shelfAll;

  /// No description provided for @shelfManage.
  ///
  /// In zh, this message translates to:
  /// **'分类管理'**
  String get shelfManage;

  /// No description provided for @shelfNewCategory.
  ///
  /// In zh, this message translates to:
  /// **'新建分类'**
  String get shelfNewCategory;

  /// No description provided for @shelfCategoryName.
  ///
  /// In zh, this message translates to:
  /// **'分类名'**
  String get shelfCategoryName;

  /// No description provided for @shelfCategoryEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有分类。'**
  String get shelfCategoryEmpty;

  /// No description provided for @shelfCategoryDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除分类'**
  String get shelfCategoryDelete;

  /// No description provided for @shelfCategoryDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'书仍在书架，归入未分类。'**
  String get shelfCategoryDeleteBody;

  /// No description provided for @shelfMoveTo.
  ///
  /// In zh, this message translates to:
  /// **'移动到分类'**
  String get shelfMoveTo;

  /// No description provided for @shelfUncategorized.
  ///
  /// In zh, this message translates to:
  /// **'未分类'**
  String get shelfUncategorized;

  /// No description provided for @shelfCategorySaved.
  ///
  /// In zh, this message translates to:
  /// **'分类已保存。'**
  String get shelfCategorySaved;

  /// No description provided for @shelfCategoryRemoved.
  ///
  /// In zh, this message translates to:
  /// **'分类已删除。'**
  String get shelfCategoryRemoved;

  /// No description provided for @shelfCategoryFailed.
  ///
  /// In zh, this message translates to:
  /// **'分类保存失败。'**
  String get shelfCategoryFailed;

  /// No description provided for @shelfCategoryBooks.
  ///
  /// In zh, this message translates to:
  /// **'{count} 本'**
  String shelfCategoryBooks(int count);

  /// No description provided for @shelfCategoryEmptyBooks.
  ///
  /// In zh, this message translates to:
  /// **'这个分类下还没有书。'**
  String get shelfCategoryEmptyBooks;

  /// No description provided for @shelfCategoryRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get shelfCategoryRename;

  /// No description provided for @licensesView.
  ///
  /// In zh, this message translates to:
  /// **'查看许可原文'**
  String get licensesView;

  /// No description provided for @licensesOpenSource.
  ///
  /// In zh, this message translates to:
  /// **'打开原文链接'**
  String get licensesOpenSource;

  /// No description provided for @linkOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法打开链接。'**
  String get linkOpenFailed;

  /// No description provided for @licensesSourceMissing.
  ///
  /// In zh, this message translates to:
  /// **'许可原文未随包分发。'**
  String get licensesSourceMissing;

  /// No description provided for @importFailedFormat.
  ///
  /// In zh, this message translates to:
  /// **'解析失败，文件可能已损坏。'**
  String get importFailedFormat;

  /// No description provided for @importEpubNoText.
  ///
  /// In zh, this message translates to:
  /// **'ePub 里没有可读的章节。'**
  String get importEpubNoText;

  /// No description provided for @importUnsupportedFormat.
  ///
  /// In zh, this message translates to:
  /// **'不支持的格式。'**
  String get importUnsupportedFormat;

  /// No description provided for @shelfManageShort.
  ///
  /// In zh, this message translates to:
  /// **'管理'**
  String get shelfManageShort;

  /// No description provided for @settingsSectionReaderBackground.
  ///
  /// In zh, this message translates to:
  /// **'阅读背景'**
  String get settingsSectionReaderBackground;

  /// No description provided for @readerBackground.
  ///
  /// In zh, this message translates to:
  /// **'背景'**
  String get readerBackground;

  /// No description provided for @readerBackgroundTheme.
  ///
  /// In zh, this message translates to:
  /// **'跟随主题'**
  String get readerBackgroundTheme;

  /// No description provided for @readerBackgroundPaper.
  ///
  /// In zh, this message translates to:
  /// **'纸白'**
  String get readerBackgroundPaper;

  /// No description provided for @readerBackgroundSepia.
  ///
  /// In zh, this message translates to:
  /// **'米黄'**
  String get readerBackgroundSepia;

  /// No description provided for @readerBackgroundGray.
  ///
  /// In zh, this message translates to:
  /// **'浅灰'**
  String get readerBackgroundGray;

  /// No description provided for @readerBackgroundDark.
  ///
  /// In zh, this message translates to:
  /// **'深灰'**
  String get readerBackgroundDark;

  /// No description provided for @readerBackgroundBlack.
  ///
  /// In zh, this message translates to:
  /// **'纯黑'**
  String get readerBackgroundBlack;

  /// No description provided for @readerBackgroundCustom.
  ///
  /// In zh, this message translates to:
  /// **'自定义颜色'**
  String get readerBackgroundCustom;

  /// No description provided for @readerBackgroundImage.
  ///
  /// In zh, this message translates to:
  /// **'背景图片'**
  String get readerBackgroundImage;

  /// No description provided for @readerBackgroundPick.
  ///
  /// In zh, this message translates to:
  /// **'选择图片'**
  String get readerBackgroundPick;

  /// No description provided for @readerBackgroundClear.
  ///
  /// In zh, this message translates to:
  /// **'清除图片'**
  String get readerBackgroundClear;

  /// No description provided for @readerBackgroundSet.
  ///
  /// In zh, this message translates to:
  /// **'背景图片已设置。'**
  String get readerBackgroundSet;

  /// No description provided for @readerBackgroundFailed.
  ///
  /// In zh, this message translates to:
  /// **'图片读取失败。'**
  String get readerBackgroundFailed;

  /// No description provided for @readerTexture.
  ///
  /// In zh, this message translates to:
  /// **'材质'**
  String get readerTexture;

  /// No description provided for @readerTextureNone.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get readerTextureNone;

  /// No description provided for @readerTexturePaper.
  ///
  /// In zh, this message translates to:
  /// **'纸纹'**
  String get readerTexturePaper;

  /// No description provided for @readerSettings.
  ///
  /// In zh, this message translates to:
  /// **'阅读设置'**
  String get readerSettings;

  /// No description provided for @bookSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'本书设置'**
  String get bookSettingsTitle;

  /// No description provided for @bookSettingsResetAll.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get bookSettingsResetAll;

  /// No description provided for @bookSettingsResetHint.
  ///
  /// In zh, this message translates to:
  /// **'已恢复为全局默认。'**
  String get bookSettingsResetHint;

  /// No description provided for @bookSettingsOverridden.
  ///
  /// In zh, this message translates to:
  /// **'已单独设置'**
  String get bookSettingsOverridden;

  /// No description provided for @readerPreviewSample.
  ///
  /// In zh, this message translates to:
  /// **'彼亦一是非，此亦一是非。'**
  String get readerPreviewSample;

  /// No description provided for @readerPreviewSampleEn.
  ///
  /// In zh, this message translates to:
  /// **'That has its own right and wrong; this has its own right and wrong.'**
  String get readerPreviewSampleEn;

  /// No description provided for @splitGranularity.
  ///
  /// In zh, this message translates to:
  /// **'对照粒度'**
  String get splitGranularity;

  /// No description provided for @splitGranularityParagraph.
  ///
  /// In zh, this message translates to:
  /// **'逐段'**
  String get splitGranularityParagraph;

  /// No description provided for @splitGranularitySentence.
  ///
  /// In zh, this message translates to:
  /// **'逐句'**
  String get splitGranularitySentence;

  /// No description provided for @translateTargetJa.
  ///
  /// In zh, this message translates to:
  /// **'日本語'**
  String get translateTargetJa;

  /// No description provided for @translateTargetKo.
  ///
  /// In zh, this message translates to:
  /// **'한국어'**
  String get translateTargetKo;

  /// No description provided for @translateTargetFr.
  ///
  /// In zh, this message translates to:
  /// **'Français'**
  String get translateTargetFr;

  /// No description provided for @translateTargetDe.
  ///
  /// In zh, this message translates to:
  /// **'Deutsch'**
  String get translateTargetDe;

  /// No description provided for @translateTargetEs.
  ///
  /// In zh, this message translates to:
  /// **'Español'**
  String get translateTargetEs;

  /// No description provided for @translateTargetRu.
  ///
  /// In zh, this message translates to:
  /// **'Русский'**
  String get translateTargetRu;

  /// No description provided for @bookSettingsFollowGlobal.
  ///
  /// In zh, this message translates to:
  /// **'跟随全局'**
  String get bookSettingsFollowGlobal;

  /// No description provided for @bookSettingsUseGlobal.
  ///
  /// In zh, this message translates to:
  /// **'跟随全局'**
  String get bookSettingsUseGlobal;

  /// No description provided for @vocabStateSuspended.
  ///
  /// In zh, this message translates to:
  /// **'已暂停'**
  String get vocabStateSuspended;

  /// No description provided for @reviewResume.
  ///
  /// In zh, this message translates to:
  /// **'恢复复习'**
  String get reviewResume;

  /// No description provided for @readerSplitPrimaryPane.
  ///
  /// In zh, this message translates to:
  /// **'主窗'**
  String get readerSplitPrimaryPane;

  /// No description provided for @readerSplitSecondaryPane.
  ///
  /// In zh, this message translates to:
  /// **'副窗'**
  String get readerSplitSecondaryPane;

  /// No description provided for @splitPairLayout.
  ///
  /// In zh, this message translates to:
  /// **'排列'**
  String get splitPairLayout;

  /// No description provided for @splitPairStacked.
  ///
  /// In zh, this message translates to:
  /// **'原文+译文'**
  String get splitPairStacked;

  /// No description provided for @splitPairReplace.
  ///
  /// In zh, this message translates to:
  /// **'译文替换'**
  String get splitPairReplace;

  /// No description provided for @bookCategory.
  ///
  /// In zh, this message translates to:
  /// **'分类'**
  String get bookCategory;

  /// No description provided for @importDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'这本文件已经导入过。'**
  String get importDuplicate;

  /// No description provided for @importSkippedChapters.
  ///
  /// In zh, this message translates to:
  /// **'{count} 章为空，已跳过。'**
  String importSkippedChapters(int count);

  /// No description provided for @importLossyHint.
  ///
  /// In zh, this message translates to:
  /// **'编码识别可能有误，请核对正文。'**
  String get importLossyHint;

  /// No description provided for @importEpubEncrypted.
  ///
  /// In zh, this message translates to:
  /// **'这个 ePub 受 DRM 保护，无法导入。'**
  String get importEpubEncrypted;

  /// No description provided for @importTooLarge.
  ///
  /// In zh, this message translates to:
  /// **'文件过大，暂不支持导入。'**
  String get importTooLarge;

  /// No description provided for @backupRestoreAction.
  ///
  /// In zh, this message translates to:
  /// **'恢复'**
  String get backupRestoreAction;

  /// No description provided for @settingsWriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'设置未能保存，请重试。'**
  String get settingsWriteFailed;

  /// No description provided for @libraryRecentlyDeleted.
  ///
  /// In zh, this message translates to:
  /// **'最近删除'**
  String get libraryRecentlyDeleted;

  /// No description provided for @libraryRecentlyDeletedEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有可恢复的书。'**
  String get libraryRecentlyDeletedEmpty;

  /// No description provided for @libraryRestoreAction.
  ///
  /// In zh, this message translates to:
  /// **'恢复'**
  String get libraryRestoreAction;

  /// No description provided for @libraryRestored.
  ///
  /// In zh, this message translates to:
  /// **'已恢复。'**
  String get libraryRestored;

  /// No description provided for @statsRange7.
  ///
  /// In zh, this message translates to:
  /// **'7 天'**
  String get statsRange7;

  /// No description provided for @statsRange30.
  ///
  /// In zh, this message translates to:
  /// **'30 天'**
  String get statsRange30;

  /// No description provided for @statsRange90.
  ///
  /// In zh, this message translates to:
  /// **'90 天'**
  String get statsRange90;

  /// No description provided for @libraryDeleteForever.
  ///
  /// In zh, this message translates to:
  /// **'彻底删除'**
  String get libraryDeleteForever;

  /// No description provided for @libraryDeleteForeverBody.
  ///
  /// In zh, this message translates to:
  /// **'文件与标注将永久删除。'**
  String get libraryDeleteForeverBody;

  /// No description provided for @libraryDeleteForeverDone.
  ///
  /// In zh, this message translates to:
  /// **'已彻底删除。'**
  String get libraryDeleteForeverDone;

  /// No description provided for @libraryDeleteDaysLeft.
  ///
  /// In zh, this message translates to:
  /// **'还剩 {days} 天'**
  String libraryDeleteDaysLeft(int days);

  /// No description provided for @statsDayChars.
  ///
  /// In zh, this message translates to:
  /// **'{date}：{chars} 字'**
  String statsDayChars(String date, int chars);

  /// No description provided for @backupRestartNow.
  ///
  /// In zh, this message translates to:
  /// **'立即重启'**
  String get backupRestartNow;

  /// No description provided for @backupRestartLater.
  ///
  /// In zh, this message translates to:
  /// **'稍后'**
  String get backupRestartLater;

  /// No description provided for @backupVersionTooNew.
  ///
  /// In zh, this message translates to:
  /// **'备份来自更新版本，无法恢复。'**
  String get backupVersionTooNew;

  /// No description provided for @readerContrastLow.
  ///
  /// In zh, this message translates to:
  /// **'对比度偏低，正文可能看不清。'**
  String get readerContrastLow;

  /// No description provided for @vocabDeleted.
  ///
  /// In zh, this message translates to:
  /// **'生词已删除。'**
  String get vocabDeleted;

  /// No description provided for @chapterAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增章节'**
  String get chapterAdd;

  /// No description provided for @chapterNewHint.
  ///
  /// In zh, this message translates to:
  /// **'新章节会追加到目录末尾，正文可留空后补。'**
  String get chapterNewHint;

  /// No description provided for @chapterTitleLabel.
  ///
  /// In zh, this message translates to:
  /// **'章节标题'**
  String get chapterTitleLabel;

  /// No description provided for @chapterContentLabel.
  ///
  /// In zh, this message translates to:
  /// **'章节正文'**
  String get chapterContentLabel;

  /// No description provided for @chapterDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除章节'**
  String get chapterDeleteTitle;

  /// No description provided for @chapterDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'删除后本章正文不再显示，相关标注与笔记可能失效。'**
  String get chapterDeleteBody;

  /// No description provided for @chapterListEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有章节。'**
  String get chapterListEmpty;

  /// No description provided for @composeTitle.
  ///
  /// In zh, this message translates to:
  /// **'创作台'**
  String get composeTitle;

  /// No description provided for @composeSwitch.
  ///
  /// In zh, this message translates to:
  /// **'切换章节'**
  String get composeSwitch;

  /// No description provided for @chapterCreated.
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get chapterCreated;

  /// No description provided for @chapterUpdated.
  ///
  /// In zh, this message translates to:
  /// **'最后编辑'**
  String get chapterUpdated;

  /// No description provided for @chapterMoveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get chapterMoveUp;

  /// No description provided for @chapterMoveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get chapterMoveDown;

  /// No description provided for @chapterWords.
  ///
  /// In zh, this message translates to:
  /// **'{count} 字'**
  String chapterWords(int count);

  /// No description provided for @chapterSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get chapterSave;

  /// No description provided for @chapterSaved.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get chapterSaved;

  /// No description provided for @chapterRead.
  ///
  /// In zh, this message translates to:
  /// **'阅读本章'**
  String get chapterRead;

  /// No description provided for @readerNoteInlineSize.
  ///
  /// In zh, this message translates to:
  /// **'行内备注字号'**
  String get readerNoteInlineSize;

  /// No description provided for @browserClipAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加入笔记本'**
  String get browserClipAdded;

  /// No description provided for @browserClipEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有选中文字'**
  String get browserClipEmpty;

  /// No description provided for @browserOpenMode.
  ///
  /// In zh, this message translates to:
  /// **'分窗浏览器打开方式'**
  String get browserOpenMode;

  /// No description provided for @browserOpenEmbedded.
  ///
  /// In zh, this message translates to:
  /// **'应用内浏览器'**
  String get browserOpenEmbedded;

  /// No description provided for @browserOpenExternal.
  ///
  /// In zh, this message translates to:
  /// **'系统浏览器'**
  String get browserOpenExternal;

  /// No description provided for @browserOpenedExternal.
  ///
  /// In zh, this message translates to:
  /// **'已在系统浏览器打开'**
  String get browserOpenedExternal;

  /// No description provided for @browserHomePage.
  ///
  /// In zh, this message translates to:
  /// **'浏览器主页'**
  String get browserHomePage;

  /// No description provided for @browserHomePageUnset.
  ///
  /// In zh, this message translates to:
  /// **'未设置，打开时输入网址'**
  String get browserHomePageUnset;

  /// No description provided for @browserHomePageReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get browserHomePageReset;

  /// No description provided for @browserHome.
  ///
  /// In zh, this message translates to:
  /// **'主页'**
  String get browserHome;

  /// No description provided for @browserRefresh.
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get browserRefresh;

  /// No description provided for @browserExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开地址栏'**
  String get browserExpand;

  /// No description provided for @browserCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起地址栏'**
  String get browserCollapse;

  /// No description provided for @browserClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get browserClose;

  /// No description provided for @browserSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get browserSave;

  /// No description provided for @browserBookmarks.
  ///
  /// In zh, this message translates to:
  /// **'收藏夹'**
  String get browserBookmarks;

  /// No description provided for @browserBookmarkCurrent.
  ///
  /// In zh, this message translates to:
  /// **'收藏当前页'**
  String get browserBookmarkCurrent;

  /// No description provided for @browserBookmarkSave.
  ///
  /// In zh, this message translates to:
  /// **'收藏'**
  String get browserBookmarkSave;

  /// No description provided for @browserBookmarkFolderNone.
  ///
  /// In zh, this message translates to:
  /// **'未分类'**
  String get browserBookmarkFolderNone;

  /// No description provided for @browserBookmarkFolderNew.
  ///
  /// In zh, this message translates to:
  /// **'新建文件夹'**
  String get browserBookmarkFolderNew;

  /// No description provided for @browserBookmarkFolderName.
  ///
  /// In zh, this message translates to:
  /// **'文件夹名称'**
  String get browserBookmarkFolderName;

  /// No description provided for @browserBookmarkEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有收藏'**
  String get browserBookmarkEmpty;

  /// No description provided for @browserBookmarkRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除收藏'**
  String get browserBookmarkRemove;

  /// No description provided for @browserBookmarkRemoveConfirm.
  ///
  /// In zh, this message translates to:
  /// **'移除这条收藏？'**
  String get browserBookmarkRemoveConfirm;

  /// No description provided for @browserBookmarkFolderRename.
  ///
  /// In zh, this message translates to:
  /// **'重命名文件夹'**
  String get browserBookmarkFolderRename;

  /// No description provided for @browserBookmarkFolderDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除文件夹'**
  String get browserBookmarkFolderDelete;

  /// No description provided for @browserBookmarkFolderDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'其中的收藏也会一并移除。'**
  String get browserBookmarkFolderDeleteBody;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
