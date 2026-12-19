// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'DogearPage';

  @override
  String get navLibrary => 'Library';

  @override
  String get navNotebook => 'Notes';

  @override
  String get navReview => 'Review';

  @override
  String get navSettings => 'Settings';

  @override
  String get navExpand => 'Expand navigation';

  @override
  String get navCollapse => 'Collapse navigation';

  @override
  String get libraryTitle => 'Library';

  @override
  String get libraryEmptyDescription => 'No books imported yet.';

  @override
  String get libraryEmptyAction => 'Import a book';

  @override
  String get libraryImportUnavailable => 'Import is not available yet.';

  @override
  String get librarySortLabel => 'Sort';

  @override
  String get notebookTitle => 'Notes';

  @override
  String get notebookEmptyDescription =>
      'Highlights and notes made while reading appear here.';

  @override
  String get notebookEmptyAction => 'Back to reading';

  @override
  String get notebookLaterHint =>
      'Highlights will be connected once reading is implemented.';

  @override
  String get reviewTitle => 'Review';

  @override
  String get reviewEmptyDescription => 'Today\'s review is complete.';

  @override
  String get reviewEmptyAction => 'Adjust the plan';

  @override
  String get reviewDueToday => 'Due today';

  @override
  String get reviewDoneToday => 'Reviewed today';

  @override
  String get reviewNewToday => 'New today';

  @override
  String get reviewLaterHint =>
      'Scheduling will be connected once the vocabulary list is implemented.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSectionAppearance => 'Appearance';

  @override
  String get settingsSectionReading => 'Reading';

  @override
  String get settingsSectionData => 'Data';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsThemeMode => 'Theme';

  @override
  String get settingsThemeModeSystem => 'Follow system';

  @override
  String get settingsThemeModeLight => 'Day';

  @override
  String get settingsThemeModeDark => 'Night';

  @override
  String get settingsHighContrast => 'High contrast';

  @override
  String get settingsHighContrastSubtitle =>
      'Drops shadows and translucency; keeps outlines only.';

  @override
  String get settingsUiLanguage => 'Interface language';

  @override
  String get settingsSectionLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'Follow system';

  @override
  String get settingsLanguageZh => '简体中文';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsReaderDefaults => 'Reading defaults';

  @override
  String get settingsReaderDefaultsSubtitle =>
      'Type size, line height, margins and reading mode.';

  @override
  String get settingsReaderDefaultsOpening =>
      'Reading defaults open once the reader is implemented.';

  @override
  String get settingsImportExport => 'Backup';

  @override
  String get settingsImportExportSubtitle =>
      'Export or import a local backup archive.';

  @override
  String get settingsBackupUnavailable => 'Backup is not available yet.';

  @override
  String get settingsClearCache => 'Clear cache';

  @override
  String get settingsClearCacheSubtitle =>
      'Clears translation and cover caches; annotations are kept.';

  @override
  String get settingsClearCacheUnavailable =>
      'Clearing the cache is not available yet.';

  @override
  String get settingsAbout => 'About DogearPage';

  @override
  String get settingsAboutSubtitle =>
      'Version, license, project address and data folder.';

  @override
  String get settingsUsage => 'Usage guide';

  @override
  String get settingsUsageSubtitle =>
      'Reading gestures, keyboard shortcuts, supported formats and common questions.';

  @override
  String get settingsUsageUnavailable => 'The usage guide is not written yet.';

  @override
  String get appearanceTitle => 'Theme';

  @override
  String get appearanceModeSection => 'Mode';

  @override
  String get appearanceModeSubtitle =>
      'One of three; changes apply immediately.';

  @override
  String get appearanceHighContrastSection => 'Contrast';

  @override
  String get appearanceHighContrastEnabled => 'High contrast is on';

  @override
  String get appearanceHighContrastDisabled => 'Regular contrast';

  @override
  String get languageTitle => 'Interface language';

  @override
  String get languageSystemSubtitle =>
      'Follows the system language on first launch; can be forced here.';

  @override
  String get aboutTitle => 'About DogearPage';

  @override
  String get aboutVersion => 'Version';

  @override
  String get aboutBuild => 'Build';

  @override
  String get aboutBuildDate => 'Build date';

  @override
  String get aboutLicense => 'License';

  @override
  String get aboutLicenseValue => 'AGPL-3.0';

  @override
  String get aboutProjectHome => 'Project';

  @override
  String get aboutProjectHomeValue => 'dogearpage.app';

  @override
  String get aboutAuthor => 'Author';

  @override
  String get aboutAuthorValue => '阿柿 / 犬犬';

  @override
  String get aboutDataPath => 'Data folder';

  @override
  String get aboutThirdParty => 'Third-party licenses';

  @override
  String get aboutSectionResources => 'Resources and licenses';

  @override
  String get aboutThirdPartySubtitle =>
      'Licenses for bundled dictionaries, fonts, translation and OCR models.';

  @override
  String get aboutThirdPartyUnavailable =>
      'Third-party resources are listed once those components are added.';

  @override
  String get aboutTagline =>
      'Dog-ear a page and read. A local-first intensive reading tool.';

  @override
  String get commonNotAvailableYet => 'This feature is not available yet.';

  @override
  String get commonBack => 'Back';

  @override
  String get commonRetry => 'Retry';

  @override
  String get errorStorageInit =>
      'The local database could not be opened. The data folder may be unwritable or the disk may be full. Check it and restart the app.';

  @override
  String get errorStorageInitAction => 'Retry';

  @override
  String get errorUnknownTitle => 'Startup failed';

  @override
  String get errorUnknownBody =>
      'An unexpected error occurred. Try again once; if it repeats, include the log when reporting.';

  @override
  String get bootLoading => 'Preparing local data';

  @override
  String get readerTitle => 'Reading';

  @override
  String get readerBookMissing => 'This book is no longer in the library.';

  @override
  String get readerLoadFailed =>
      'This book could not be opened. The file may have been removed or damaged; import it again.';

  @override
  String get readerChapters => 'Chapters';

  @override
  String get readerPreviousChapter => 'Previous';

  @override
  String get readerNextChapter => 'Next';

  @override
  String get readerChapterProgress => 'Chapter';

  @override
  String get readerBookProgress => 'Book';

  @override
  String get libraryImportTitle => 'Import a book';

  @override
  String get libraryImportHint => 'Supports txt, md, html, epub and docx.';

  @override
  String get libraryImportEmpty =>
      'No readable text found. The file may be empty, or its encoding is unsupported.';

  @override
  String get libraryImportParsing => 'Parsing';

  @override
  String get importDraftTitle => 'Confirm import';

  @override
  String get importBookTitle => 'Title';

  @override
  String get importAuthor => 'Author';

  @override
  String get importChapterCount => 'Chapters';

  @override
  String get importWordCount => 'Characters';

  @override
  String get importEncoding => 'Encoding';

  @override
  String get importChapterPreview => 'Chapter preview';

  @override
  String get importConfirm => 'Import';

  @override
  String get libraryBookProgress => 'Read';

  @override
  String libraryNoteCount(int count) {
    return '$count notes';
  }

  @override
  String get libraryChapterUnit => 'chapters';

  @override
  String get libraryDeleteBook => 'Delete';

  @override
  String get libraryDeleteConfirmTitle => 'Delete this book';

  @override
  String get libraryDeleteConfirmBody =>
      'The book and its notes leave the shelf; recoverable within 30 days.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonConfirm => 'OK';

  @override
  String get commonDelete => 'Delete';

  @override
  String get readerCopied => 'Copied.';

  @override
  String get readerHighlightAdded =>
      'Highlighted and added to the linked notebook.';

  @override
  String get readerNoteAdded => 'Note added.';

  @override
  String get readerAnnotationFailed =>
      'The annotation could not be saved. The database may be busy; try again.';

  @override
  String get readerCopy => 'Copy';

  @override
  String get readerHighlight => 'Highlight';

  @override
  String get readerAddNote => 'Note';

  @override
  String get readerNoteTitle => 'Note';

  @override
  String get readerNoteHint => 'Write a short note';

  @override
  String get readerSaveNote => 'Save';

  @override
  String notebookEntryCount(int count) {
    return '$count entries';
  }

  @override
  String get notebookOpenBook => 'Open book';

  @override
  String get notebookDeleteEntry => 'Delete entry';

  @override
  String get notebookJumpHint => 'Tap an entry to jump back to the book.';

  @override
  String get notebookAllBooks => 'All notebooks';

  @override
  String get notebookEntryDeleted => 'Entry deleted.';

  @override
  String get notebookFilterAll => 'All';

  @override
  String get notebookFilterHighlight => 'Highlights';

  @override
  String get notebookFilterNote => 'Notes';

  @override
  String get notebookFilterEntryNote => 'With entry note';

  @override
  String get notebookExport => 'Export Markdown';

  @override
  String get notebookExportDone => 'Exported.';

  @override
  String get notebookExportFailed => 'Export failed. Try again.';

  @override
  String get notebookExportEmpty => 'Nothing to export.';

  @override
  String get notebookNoChapter => 'Unchaptered';

  @override
  String get notebookExportTitle => 'Export notes';

  @override
  String get notebookExportPickHint => 'Choose entries to export';

  @override
  String get notebookExportAll => 'Select all';

  @override
  String get notebookExportNone => 'Select none';

  @override
  String notebookExportCount(int count) {
    return 'Export $count';
  }

  @override
  String get notebookExportConfirmTitle => 'Confirm export';

  @override
  String notebookExportConfirmBody(int count) {
    return 'Export $count notes to Downloads.';
  }

  @override
  String get notebookSelect => 'Select';

  @override
  String get notebookSelectCancel => 'Exit selection';

  @override
  String get notebookDeleteSelected => 'Delete selected';

  @override
  String get notebookDeletedSelected =>
      'Selected entries deleted. Undo available.';

  @override
  String get notebookDeleteSelectedHint =>
      'Selected entries are removed together with their highlights in the text. You can undo right after.';

  @override
  String get notebookRestoredSelected => 'Selected entries restored.';

  @override
  String get notebookUndo => 'Undo';

  @override
  String get notebookRename => 'Rename';

  @override
  String get notebookRenameTitle => 'Rename notebook';

  @override
  String get notebookRenameHint => 'Notebook name';

  @override
  String get notebookRenamed => 'Notebook renamed.';

  @override
  String get notebookEditEntry => 'Edit';

  @override
  String get notebookActions => 'More actions';

  @override
  String get notebookCreate => 'New notebook';

  @override
  String get notebookPick => 'Choose notebook';

  @override
  String get notebookPickNone => 'No notebook';

  @override
  String get notebookDelete => 'Delete notebook';

  @override
  String get notebookDeleteConfirm => 'Delete this notebook?';

  @override
  String get notebookDeleted => 'Notebook deleted';

  @override
  String get readerAddVocab => 'Vocabulary';

  @override
  String get vocabAddTitle => 'Add to vocabulary';

  @override
  String get vocabMeaningHint => 'Meaning (optional)';

  @override
  String get vocabSaved => 'Added to vocabulary.';

  @override
  String get vocabTerm => 'Word';

  @override
  String get vocabListTitle => 'Vocabulary';

  @override
  String get vocabEmpty =>
      'No words yet. Select a word while reading and tap Vocabulary.';

  @override
  String get vocabStateNew => 'New';

  @override
  String get vocabStateLearning => 'Learning';

  @override
  String get vocabStateMastered => 'Mastered';

  @override
  String get vocabDelete => 'Delete word';

  @override
  String get reviewStart => 'Start review';

  @override
  String get reviewEmptyHint =>
      'Nothing is due today. Collect some words while reading.';

  @override
  String get reviewSessionTitle => 'Review';

  @override
  String get reviewShowAnswer => 'Show answer';

  @override
  String get reviewAgain => 'Again';

  @override
  String get reviewHard => 'Hard';

  @override
  String get reviewGood => 'Good';

  @override
  String get reviewEasy => 'Easy';

  @override
  String reviewProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get reviewDone => 'Today\'s review is complete.';

  @override
  String get reviewSourceLine => 'Source';

  @override
  String get reviewNoMeaning =>
      'No meaning yet; you can add one in the vocabulary list.';

  @override
  String get readerTranslate => 'Translate';

  @override
  String get readerDictLoading => 'Looking it up…';

  @override
  String get readerDictMiss => 'This word is not in the dictionary.';

  @override
  String get readerDictMissHint =>
      'Try another spelling, or long-press to select the whole sentence.';

  @override
  String readerDictFormOf(String word) {
    return 'Base form: $word';
  }

  @override
  String readerDictMore(int count) {
    return '$count more senses';
  }

  @override
  String get readerDictExpand => 'Show all';

  @override
  String get readerDictCollapse => 'Show less';

  @override
  String get readerDictCached => 'Seen';

  @override
  String get readerDictClose => 'Close';

  @override
  String get readerTranslateNoModel =>
      'The offline translation model is not installed.';

  @override
  String get readerTranslateNoModelHint =>
      'Sentence translation needs that language model first; double-tap a word to look it up now.';

  @override
  String get reviewUndo => 'Undo last card';

  @override
  String get reviewUndone => 'Undone. This card is back.';

  @override
  String get reviewUndoEmpty => 'No review to undo.';

  @override
  String get reviewSuspend => 'Don\'t review this word';

  @override
  String get bookDetailContinue => 'Continue reading';

  @override
  String get bookDetailStart => 'Start reading';

  @override
  String get bookDetailInfo => 'Book details';

  @override
  String get bookDetailAuthor => 'Author';

  @override
  String get bookDetailFormat => 'Format';

  @override
  String get bookDetailImported => 'Imported';

  @override
  String get bookDetailLastRead => 'Last read';

  @override
  String get settingsSectionTranslate => 'Translation';

  @override
  String get settingsOnlineTranslate => 'Online translation';

  @override
  String get settingsOnlineTranslateSubtitle =>
      'Only goes online when you tap Translate; the sentence is sent to the selected provider. Off by default.';

  @override
  String get readerTranslateLoading => 'Translating…';

  @override
  String readerTranslateSource(String source) {
    return 'From $source';
  }

  @override
  String get readerTranslateDisabled => 'Online translation is off.';

  @override
  String get readerTranslateDisabledHint =>
      'Turn it on in Settings → Translation; an offline model pack comes later.';

  @override
  String get readerTranslateQuota => 'The free quota for today may be used up.';

  @override
  String get readerTranslateFailed =>
      'Could not translate this time. Try again later.';

  @override
  String get translateTitle => 'Translation';

  @override
  String get translateSettingsSubtitle => 'Provider, key and target language.';

  @override
  String get translateSource => 'Provider';

  @override
  String get translateProviderMyMemory => 'MyMemory';

  @override
  String get translateProviderMyMemorySubtitle =>
      'Free public endpoint, no key needed, about 1000 words a day.';

  @override
  String get translateProviderDeepL => 'DeepL';

  @override
  String get translateProviderDeepLSubtitle =>
      'Needs your own key, best quality; free tier 500k characters a month.';

  @override
  String get translateProviderAzure => 'Azure Translator';

  @override
  String get translateProviderAzureSubtitle =>
      'Needs your own key, largest free quota; 2M characters a month.';

  @override
  String get translateApiKeySection => 'API key';

  @override
  String get translateApiKey => 'Key';

  @override
  String get translateApiKeyHint =>
      'Stored only in the local database, never logged';

  @override
  String get translateRegion => 'Region';

  @override
  String get translateRegionHint => 'Azure only, e.g. eastasia; may be empty';

  @override
  String get translateSave => 'Save';

  @override
  String get translateSaved => 'Saved.';

  @override
  String get translateTarget => 'Target language';

  @override
  String get translateTargetZh => '简体中文';

  @override
  String get translateTargetEn => 'English';

  @override
  String get readerTranslateNotConfigured => 'This provider has no key yet.';

  @override
  String get readerBookmark => 'Bookmark';

  @override
  String get readerBookmarkAdded => 'Bookmark added.';

  @override
  String get readerBookmarkRemoved => 'Bookmark removed.';

  @override
  String get bookDetailBookmarks => 'Bookmarks';

  @override
  String get bookDetailBookmarksEmpty => 'No bookmarks yet.';

  @override
  String get bookDetailBookmarkDelete => 'Delete bookmark';

  @override
  String get bookDetailBookmarkDeleted => 'Bookmark deleted.';

  @override
  String get settingsSectionReview => 'Review';

  @override
  String get reviewSettingsTitle => 'Review settings';

  @override
  String get reviewSettingsSubtitle => 'Daily limits and simple mode.';

  @override
  String get reviewDailyNew => 'New words per day';

  @override
  String get reviewDailyReview => 'Reviews per day';

  @override
  String get reviewUnlimited => 'No limit';

  @override
  String get reviewSimpleMode => 'Simple mode';

  @override
  String get reviewSimpleModeSubtitle =>
      'Only know / do not know, two rating buttons.';

  @override
  String get reviewAnswerHint => 'Type your answer, Enter to submit';

  @override
  String get reviewHint => 'Hint';

  @override
  String get reviewAddSentence => 'Add to sentence review';

  @override
  String get reviewSentenceAdded => 'Added to sentence review.';

  @override
  String get reviewSentenceExists =>
      'This entry is already in sentence review.';

  @override
  String get reviewSentenceShort => 'This sentence is too short to blank.';

  @override
  String get reviewSubmit => 'Submit';

  @override
  String get reviewExportAnki => 'Export to Anki';

  @override
  String get reviewExportDone => 'Exported to Downloads.';

  @override
  String get reviewExportEmpty => 'The word list is empty.';

  @override
  String get reviewExportFailed => 'Export failed. Try again.';

  @override
  String get reviewAnswerRight => 'Right';

  @override
  String get reviewAnswerNear => 'Close';

  @override
  String get reviewAnswerWrong => 'Wrong';

  @override
  String get reviewCorrectAnswer => 'Answer';

  @override
  String get reviewExerciseRecognize => 'Recognize';

  @override
  String get reviewExerciseProduce => 'Recall';

  @override
  String get reviewExerciseCloze => 'Cloze';

  @override
  String get reviewAddProduce => 'Add a recall card';

  @override
  String get reviewAddCloze => 'Add a cloze card';

  @override
  String get reviewExerciseAdded => 'Exercise added.';

  @override
  String get reviewExerciseExists => 'This exercise already exists.';

  @override
  String get reviewNeedMeaning => 'Add a meaning first to make a recall card.';

  @override
  String get reviewNeedSource =>
      'Add a source sentence first to make a cloze card.';

  @override
  String get vocabActions => 'Word actions';

  @override
  String get reviewShowSource => 'Show source sentence';

  @override
  String get reviewShowSourceSubtitle =>
      'Show which book the sentence comes from.';

  @override
  String reviewPlannedCount(int count) {
    return '$count cards planned today';
  }

  @override
  String reviewSessionSummary(int count, int minutes) {
    return '$count cards in $minutes min';
  }

  @override
  String get readerSettingsFontSize => 'Font size';

  @override
  String get readerSettingsLineHeight => 'Line height';

  @override
  String get readerSettingsFlow => 'Reading mode';

  @override
  String get readerSettingsFlowScroll => 'Scroll';

  @override
  String get readerSettingsFlowScrollSubtitle =>
      'Continuous scrolling, good for long paragraphs.';

  @override
  String get readerSettingsFlowPage => 'Page';

  @override
  String get readerSettingsFlowPageSubtitle =>
      'One screen per page; swipe sideways or tap an edge.';

  @override
  String get readerSettingsHint =>
      'Takes effect immediately and next time you open the reader.';

  @override
  String get readerSettingsMargin => 'Page margin';

  @override
  String get readerAnnotationColor => 'Colour';

  @override
  String get readerAnnotationDelete => 'Delete highlight';

  @override
  String get readerAnnotationUpdated => 'Highlight updated.';

  @override
  String get packsSection => 'Resource packs';

  @override
  String get packsTitle => 'Optional resource packs';

  @override
  String get packsSubtitle =>
      'Fonts, dictionaries, translation and OCR models on demand.';

  @override
  String get packsHint =>
      'Packs are large and not bundled. They live in the data directory; a new device needs them downloaded again.';

  @override
  String get packsDownload => 'Download';

  @override
  String get packsRemove => 'Remove';

  @override
  String get packsInstalledState => 'Installed';

  @override
  String get packsMissingState => 'Not installed';

  @override
  String get packsInstalled => 'Pack installed.';

  @override
  String get packsFailed => 'Download failed. Check the network and retry.';

  @override
  String get packsRemoved => 'Pack removed.';

  @override
  String get backupTitle => 'Backup';

  @override
  String get backupHint =>
      'A backup contains the database, chapter files, covers and downloaded packs; it is a plain zip you can archive yourself.';

  @override
  String get backupExportTitle => 'Export backup';

  @override
  String get backupExportSubtitle =>
      'Pack everything into one zip you can store anywhere.';

  @override
  String get backupImportTitle => 'Restore from backup';

  @override
  String get backupImportSubtitle =>
      'Overwrite current data; restart the app afterwards.';

  @override
  String get backupImportBody =>
      'Restoring overwrites the current database and chapter files. Existing highlights and words will be replaced by the backup. Continue?';

  @override
  String get backupExported => 'Backup exported.';

  @override
  String backupExportedLocal(String size) {
    return 'Exported into backups/ ($size).';
  }

  @override
  String get backupRestored =>
      'Restored. Restart the app for the data to take effect.';

  @override
  String get backupFailed => 'Backup failed. Check the file and permissions.';

  @override
  String get clearCacheSubtitle =>
      'Clear translation cache and covers; highlights and words stay.';

  @override
  String cacheCleared(String size) {
    return 'Cache cleared ($size).';
  }

  @override
  String get usageTitle => 'How to use';

  @override
  String get usageGestures => 'Reading gestures';

  @override
  String get usageGestureTap =>
      'Tap left or right to turn pages; tap the middle to show or hide the bars.';

  @override
  String get usageGestureDoubleTap =>
      'Double-tap a word to look it up; punctution and blanks do not trigger.';

  @override
  String get usageGestureLongPress =>
      'Long-press to select words or sentences, drag to extend, adjust with the two dots; the bar offers translate, copy, highlight, note and save-to-vocabulary.';

  @override
  String get usageGestureSwipe =>
      'In page mode swipe sideways; in scroll mode scroll freely. Switch in Settings → Reading.';

  @override
  String get usageImport => 'Import';

  @override
  String get usageImportFormats =>
      'txt, md, html, epub and docx are supported; epub splits by its own table of contents.';

  @override
  String get usageImportEncoding =>
      'UTF-8 / UTF-16 / GBK / Big5 are detected automatically. Garbled text means the encoding was not recognised; convert to UTF-8 first.';

  @override
  String get usageFaq => 'FAQ';

  @override
  String get usageFaqTranslate =>
      'Translation needs the network: turn on online translation in Settings → Translation, or install an offline model pack later.';

  @override
  String get usageFaqBackup =>
      'Before switching devices, export from Settings → Backup; restore the same zip and restart the app.';

  @override
  String get usageFaqProgress =>
      'Progress is computed from character offsets, not by averaging chapters, so uneven chapters still read correctly.';

  @override
  String get licensesFont => 'Inter font';

  @override
  String get licensesFontBody =>
      'Bundled, SIL OFL 1.1. Used for the UI and Latin body text.';

  @override
  String get licensesDict => 'ECDICT dictionary';

  @override
  String get licensesDictBody =>
      'The built-in English–Chinese dictionary is derived from it, CC BY-SA 4.0, definitions kept verbatim.';

  @override
  String get licensesTranslate => 'MyMemory translation';

  @override
  String get licensesTranslateBody =>
      'Online translation is off by default; when enabled the selected sentence is sent to that service and the free quota is daily.';

  @override
  String get licensesFullList =>
      'The full list, including dependencies and planned resources, lives in THIRD_PARTY_NOTICES.md at the repository root.';

  @override
  String get vocabEditMeaningTitle => 'Edit meaning';

  @override
  String get vocabUpdateFailed => 'Could not save the meaning. Try again.';

  @override
  String get bookmarkNoteTitle => 'Bookmark note';

  @override
  String get bookmarkNoteHint => 'Why this spot matters';

  @override
  String get bookmarkNoteSaved => 'Note saved.';

  @override
  String get readerLastChapter => 'This is the last chapter.';

  @override
  String get readerFirstChapter => 'This is the first chapter.';

  @override
  String get packsDictLocalTitle => 'Local dictionary pack';

  @override
  String get packsDictLocalBody =>
      'Pick a SQLite dictionary you downloaded yourself; same tables as the built-in one.';

  @override
  String get packsDictLocalAction => 'Choose file';

  @override
  String get searchTitle => 'Search in book';

  @override
  String get searchHint => 'Type a word and press Enter';

  @override
  String get searchEmptyHint =>
      'Search a word or sentence; every hit jumps back to its place.';

  @override
  String searchNoResult(Object query) {
    return 'No match for \"$query\".';
  }

  @override
  String libraryTodayRead(int chars) {
    return 'Read $chars characters today';
  }

  @override
  String get statsTitle => 'Reading stats';

  @override
  String get statsSubtitle => 'Today and the last seven days.';

  @override
  String get statsTodayLabel => 'Read today';

  @override
  String get statsLastSevenDays => 'Last seven days';

  @override
  String get statsTotalLabel => 'All time';

  @override
  String statsChars(int chars) {
    return '$chars chars';
  }

  @override
  String get statsHint =>
      'Only counts text you actually moved through; going back, switching chapters and idle time are excluded.';

  @override
  String get vocabSearchHint => 'Search words or meanings';

  @override
  String get vocabFilterAll => 'All';

  @override
  String get vocabFilterEmpty => 'Nothing matches this filter yet.';

  @override
  String get ocrTitle => 'Text from image';

  @override
  String get ocrSubtitle => 'Photograph or screenshot, then import the text.';

  @override
  String get ocrHint =>
      'Pick an image of body text; you can fix the result before importing. Android-only offline recognition.';

  @override
  String get ocrPickImage => 'Choose image';

  @override
  String get ocrBookTitle => 'Title';

  @override
  String get ocrTextLabel => 'Recognised text';

  @override
  String get ocrTextHint => 'You can correct the text here';

  @override
  String get ocrImportAction => 'Import as book';

  @override
  String get ocrDefaultTitle => 'Image import';

  @override
  String get ocrUnsupported =>
      'This platform has no image recognition; use the Android build.';

  @override
  String get ocrEmpty => 'No text was found in this image.';

  @override
  String get ocrFailed => 'Recognition failed. Try a sharper image.';

  @override
  String get libraryImportFormatsHint => 'txt / md / html / epub / docx';

  @override
  String get ocrTakePhoto => 'Camera';

  @override
  String get ocrCropEdges =>
      'Crop top and bottom edges before recognition (status and tool bars)';

  @override
  String get ocrAppend => 'Append image OCR';

  @override
  String get ocrAppendHint => 'More photos append to the existing text';

  @override
  String ocrAppendTo(String title) {
    return 'Appending to \"$title\"';
  }

  @override
  String get ocrAppendAction => 'Append to book';

  @override
  String ocrAppendDone(int count) {
    return 'Added $count chapter(s).';
  }

  @override
  String get ocrAppendFailed => 'Could not append. Try again.';

  @override
  String get ocrAppendEmpty => 'No text to append.';

  @override
  String get ocrEditTitle => 'Edit image';

  @override
  String get ocrEditHint => 'Rotate, crop or zoom before recognition.';

  @override
  String get ocrEditRotateLeft => 'Rotate left';

  @override
  String get ocrEditRotateRight => 'Rotate right';

  @override
  String get ocrEditCropSection => 'Crop';

  @override
  String get ocrEditCropTop => 'Top';

  @override
  String get ocrEditCropBottom => 'Bottom';

  @override
  String get ocrEditCropLeft => 'Left';

  @override
  String get ocrEditCropRight => 'Right';

  @override
  String get ocrEditZoom => 'Zoom';

  @override
  String get ocrEditReset => 'Reset';

  @override
  String get ocrEditApply => 'Apply';

  @override
  String get ocrEditLoadFailed => 'Could not read this image.';

  @override
  String get ocrEditSaveFailed => 'Could not process this image.';

  @override
  String get textDraftTitle => 'New text';

  @override
  String get textDraftSubtitle => 'Write or paste text and keep it as a book.';

  @override
  String get textDraftSave => 'Save';

  @override
  String get textDraftTitleHint => 'Name this text';

  @override
  String get textDraftContent => 'Content';

  @override
  String get textDraftContentHint =>
      'Write or paste here; chapters split on markers after saving';

  @override
  String get textDraftEmpty => 'The content is still empty.';

  @override
  String get textDraftDefaultTitle => 'Untitled text';

  @override
  String get textDraftFailed => 'Could not save. Try again.';

  @override
  String get textDraftHint =>
      'Chapters split on markers like \"Chapter N\"; without markers the text splits by length.';

  @override
  String get packsFontsSection => 'Fonts';

  @override
  String get packsDictSection => 'Dictionaries and others';

  @override
  String get packsSource => 'Source';

  @override
  String get packsLocalSource => 'Source: local file';

  @override
  String get packsImportFont => 'Import a local font (ttf / otf)';

  @override
  String get packsImportDict => 'Import a local dictionary (SQLite)';

  @override
  String get notebookEditNote => 'Edit note';

  @override
  String get notebookSearchHint => 'Search notes';

  @override
  String get notebookSearchEmpty => 'No matching entries.';

  @override
  String get ocrChineseModel => 'Chinese model (reads Chinese, English too)';

  @override
  String get bookEditTitle => 'Edit book info';

  @override
  String get bookEditName => 'Title';

  @override
  String get bookEditAuthor => 'Author';

  @override
  String get bookEditSaved => 'Book info updated.';

  @override
  String get readerSettingsFont => 'Body font';

  @override
  String get readerFontInter => 'Inter (Latin first)';

  @override
  String get readerFontInterSubtitle =>
      'Default; Latin in Inter, Chinese falls back to the system font.';

  @override
  String get readerFontSerif => 'Serif (bundled subset)';

  @override
  String get readerFontSerifSubtitle =>
      'A 2.9 MB bundled serif covering common Chinese and Latin.';

  @override
  String get settingsSectionTranslatePacks => 'Translation and resources';

  @override
  String get aboutSectionInfo => 'Info';

  @override
  String get aboutCopied => 'Copied.';

  @override
  String get licenseApp => 'This app';

  @override
  String get licenseAppBody => 'DogearPage, AGPL-3.0.';

  @override
  String get licenseDict => 'Built-in dictionary';

  @override
  String get licenseDictBody =>
      'ECDICT, CC BY-SA 4.0; the bundled database is a trimmed subset with definitions unchanged.';

  @override
  String get licenseModels => 'Models';

  @override
  String get licenseModelsBody =>
      'No translation model is bundled; locally imported packs are the user\'s responsibility.';

  @override
  String get licenseOcr => 'OCR';

  @override
  String get licenseOcrBody =>
      'Google ML Kit text recognition (Latin and Chinese models, offline).';

  @override
  String get licenseFonts => 'Fonts';

  @override
  String get licenseFontsBody =>
      'Inter (SIL OFL 1.1), Noto Serif SC subset (SIL OFL 1.1), Lucide icons (ISC).';

  @override
  String get licenseOnline => 'Online services';

  @override
  String get licenseOnlineBody =>
      'MyMemory, DeepL, Azure: called only after the user enables translation and taps translate.';

  @override
  String get ocrHintAuto =>
      'Pick an image of body text; Chinese or English is detected automatically and the result stays editable.';

  @override
  String get chapterEditTitle => 'Edit chapter';

  @override
  String get chapterEditSave => 'Save';

  @override
  String get chapterEditHint =>
      'Character offsets change after saving; existing highlights and bookmarks may shift.';

  @override
  String get chapterEditFailed => 'Could not save. Try again.';

  @override
  String get entryNoteSection => 'Entry note';

  @override
  String get entryTagsSection => 'Tags';

  @override
  String get entryLinksSection => 'Links';

  @override
  String get entryMarkersSection => 'Inline marker notes';

  @override
  String get tagAdd => 'Add tag';

  @override
  String get tagHint => 'Tag name, e.g. foreshadowing';

  @override
  String get linkAddEntry => 'Link a note';

  @override
  String get linkAddUrl => 'Add a link';

  @override
  String get linkPickEntry => 'Pick a note to link';

  @override
  String get linkKindTitle => 'Link direction';

  @override
  String get linkBidirectionalHint =>
      'One-way shows here only; two-way shows on both notes.';

  @override
  String get linkOneWay => 'One-way';

  @override
  String get linkTwoWay => 'Two-way';

  @override
  String get linkLabelHint => 'Link name (optional)';

  @override
  String get readerSplitTitle => 'Panels';

  @override
  String get readerSplitOpen => 'Enable panels';

  @override
  String get readerSplitDirection => 'Direction';

  @override
  String get readerSplitSide => 'Side by side';

  @override
  String get readerSplitStack => 'Stacked';

  @override
  String get readerSplitContent => 'Content';

  @override
  String get readerSplitNotes => 'Notes';

  @override
  String get readerSplitChapter => 'Original';

  @override
  String get readerSplitOther => 'Another text';

  @override
  String get readerSplitBrowser => 'Browser';

  @override
  String get browserUrlHint => 'Enter URL';

  @override
  String get browserGo => 'Open';

  @override
  String get browserLoadFailed => 'Could not read this page';

  @override
  String get browserTranslate => 'Translate';

  @override
  String get browserAddNote => 'Add to notebook';

  @override
  String get browserEmpty => 'No readable text';

  @override
  String get browserTitle => 'Browser';

  @override
  String get readerSplitDisplay => 'Display';

  @override
  String get readerSplitOriginal => 'Original';

  @override
  String get readerSplitPaired => 'Paired';

  @override
  String get readerSplitTranslated => 'Translation';

  @override
  String get readerSplitScroll => 'Scroll';

  @override
  String get readerSplitIndependent => 'Independent';

  @override
  String get readerSplitParagraph => 'By paragraph';

  @override
  String get readerSplitRatio => 'By ratio';

  @override
  String get readerSplitSize => 'Size';

  @override
  String get readerSplitSwap => 'Swap';

  @override
  String get readerSplitCollapse => 'Collapse';

  @override
  String get readerSplitExpand => 'Expand';

  @override
  String get readerSplitClose => 'Close';

  @override
  String get readerSplitPick => 'Choose text';

  @override
  String get readerSplitPickBook => 'Choose book';

  @override
  String get readerSplitEmpty => 'Nothing to show here.';

  @override
  String get readerSplitNotesEmpty => 'No notes in this chapter.';

  @override
  String get readerSplitTranslateFailed => 'Translation failed.';

  @override
  String get readerSplitTranslateOff => 'Turn on online translation first.';

  @override
  String get bookmarkSheetTitle => 'Bookmarks';

  @override
  String get bookmarkAdd => 'Add bookmark';

  @override
  String get bookmarkEmpty => 'No bookmarks yet.';

  @override
  String get bookmarkDeleted => 'Bookmark deleted.';

  @override
  String get shelfAll => 'All';

  @override
  String get shelfManage => 'Manage categories';

  @override
  String get shelfNewCategory => 'New category';

  @override
  String get shelfCategoryName => 'Category name';

  @override
  String get shelfCategoryEmpty => 'No categories yet.';

  @override
  String get shelfCategoryDelete => 'Delete category';

  @override
  String get shelfCategoryDeleteBody =>
      'Books stay on the shelf under Uncategorized.';

  @override
  String get shelfMoveTo => 'Move to category';

  @override
  String get shelfUncategorized => 'Uncategorized';

  @override
  String get shelfCategorySaved => 'Category saved.';

  @override
  String get shelfCategoryRemoved => 'Category deleted.';

  @override
  String get shelfCategoryFailed => 'Could not save the category.';

  @override
  String shelfCategoryBooks(int count) {
    return '$count books';
  }

  @override
  String get shelfCategoryEmptyBooks => 'No books in this category yet.';

  @override
  String get shelfCategoryRename => 'Rename';

  @override
  String get licensesView => 'View license text';

  @override
  String get licensesOpenSource => 'Open source link';

  @override
  String get linkOpenFailed => 'Could not open the link.';

  @override
  String get licensesSourceMissing => 'License text is not bundled.';

  @override
  String get importFailedFormat =>
      'Could not parse the file. It may be damaged.';

  @override
  String get importEpubNoText => 'No readable chapters in this epub.';

  @override
  String get importUnsupportedFormat => 'Unsupported file format.';

  @override
  String get shelfManageShort => 'Manage';

  @override
  String get settingsSectionReaderBackground => 'Reading background';

  @override
  String get readerBackground => 'Background';

  @override
  String get readerBackgroundTheme => 'Follow theme';

  @override
  String get readerBackgroundPaper => 'Paper';

  @override
  String get readerBackgroundSepia => 'Sepia';

  @override
  String get readerBackgroundGray => 'Light gray';

  @override
  String get readerBackgroundDark => 'Dark gray';

  @override
  String get readerBackgroundBlack => 'Black';

  @override
  String get readerBackgroundCustom => 'Custom color';

  @override
  String get readerBackgroundImage => 'Background image';

  @override
  String get readerBackgroundPick => 'Choose image';

  @override
  String get readerBackgroundClear => 'Clear image';

  @override
  String get readerBackgroundSet => 'Background image set.';

  @override
  String get readerBackgroundFailed => 'Could not read the image.';

  @override
  String get readerTexture => 'Texture';

  @override
  String get readerTextureNone => 'None';

  @override
  String get readerTexturePaper => 'Paper grain';

  @override
  String get readerSettings => 'Reading settings';

  @override
  String get bookSettingsTitle => 'This book';

  @override
  String get bookSettingsResetAll => 'Reset';

  @override
  String get bookSettingsResetHint => 'Back to global defaults.';

  @override
  String get bookSettingsOverridden => 'Overridden';

  @override
  String get readerPreviewSample => '彼亦一是非，此亦一是非。';

  @override
  String get readerPreviewSampleEn =>
      'That has its own right and wrong; this has its own right and wrong.';

  @override
  String get splitGranularity => 'Pairing';

  @override
  String get splitGranularityParagraph => 'Paragraph';

  @override
  String get splitGranularitySentence => 'Sentence';

  @override
  String get translateTargetJa => 'Japanese';

  @override
  String get translateTargetKo => 'Korean';

  @override
  String get translateTargetFr => 'French';

  @override
  String get translateTargetDe => 'German';

  @override
  String get translateTargetEs => 'Spanish';

  @override
  String get translateTargetRu => 'Russian';

  @override
  String get bookSettingsFollowGlobal => 'Follow global';

  @override
  String get bookSettingsUseGlobal => 'Use global';

  @override
  String get vocabStateSuspended => 'Paused';

  @override
  String get reviewResume => 'Resume';

  @override
  String get readerSplitPrimaryPane => 'Main';

  @override
  String get readerSplitSecondaryPane => 'Side';

  @override
  String get splitPairLayout => 'Layout';

  @override
  String get splitPairStacked => 'Original + translation';

  @override
  String get splitPairReplace => 'Replace';

  @override
  String get bookCategory => 'Category';

  @override
  String get importDuplicate => 'This file has already been imported.';

  @override
  String importSkippedChapters(int count) {
    return 'Skipped $count empty chapters.';
  }

  @override
  String get importLossyHint => 'Encoding may be wrong; check the text.';

  @override
  String get importEpubEncrypted =>
      'This ePub is DRM-protected and cannot be imported.';

  @override
  String get importTooLarge => 'This file is too large to import.';

  @override
  String get backupRestoreAction => 'Restore';

  @override
  String get settingsWriteFailed => 'Could not save the setting. Try again.';

  @override
  String get libraryRecentlyDeleted => 'Recently deleted';

  @override
  String get libraryRecentlyDeletedEmpty => 'Nothing to restore.';

  @override
  String get libraryRestoreAction => 'Restore';

  @override
  String get libraryRestored => 'Restored.';

  @override
  String get statsRange7 => '7 days';

  @override
  String get statsRange30 => '30 days';

  @override
  String get statsRange90 => '90 days';

  @override
  String get libraryDeleteForever => 'Delete forever';

  @override
  String get libraryDeleteForeverBody =>
      'Files and notes will be deleted permanently.';

  @override
  String get libraryDeleteForeverDone => 'Deleted permanently.';

  @override
  String libraryDeleteDaysLeft(int days) {
    return '$days days left';
  }

  @override
  String statsDayChars(String date, int chars) {
    return '$date: $chars chars';
  }

  @override
  String get backupRestartNow => 'Restart now';

  @override
  String get backupRestartLater => 'Later';

  @override
  String get backupVersionTooNew => 'Backup comes from a newer version.';

  @override
  String get readerContrastLow => 'Low contrast; text may be hard to read.';

  @override
  String get vocabDeleted => 'Word deleted.';

  @override
  String get chapterAdd => 'Add chapter';

  @override
  String get chapterNewHint =>
      'New chapters go to the end; the body can stay empty.';

  @override
  String get chapterTitleLabel => 'Chapter title';

  @override
  String get chapterContentLabel => 'Chapter body';

  @override
  String get chapterDeleteTitle => 'Delete chapter';

  @override
  String get chapterDeleteBody =>
      'The text will be hidden; matching notes may stop working.';

  @override
  String get chapterListEmpty => 'No chapters yet.';

  @override
  String get composeTitle => 'Writing';

  @override
  String get composeSwitch => 'Switch chapter';

  @override
  String get chapterCreated => 'Created';

  @override
  String get chapterUpdated => 'Edited';

  @override
  String get chapterMoveUp => 'Move up';

  @override
  String get chapterMoveDown => 'Move down';

  @override
  String chapterWords(int count) {
    return '$count chars';
  }

  @override
  String get chapterSave => 'Save';

  @override
  String get chapterSaved => 'Saved';

  @override
  String get chapterRead => 'Read chapter';

  @override
  String get readerNoteInlineSize => 'Inline note size';

  @override
  String get browserClipAdded => 'Added to notebook';

  @override
  String get browserClipEmpty => 'No text selected';

  @override
  String get browserOpenMode => 'Split browser opens with';

  @override
  String get browserOpenEmbedded => 'In-app browser';

  @override
  String get browserOpenExternal => 'System browser';

  @override
  String get browserOpenedExternal => 'Opened in system browser';

  @override
  String get browserHomePage => 'Browser home page';

  @override
  String get browserHomePageUnset => 'Not set; enter a URL';

  @override
  String get browserHomePageReset => 'Reset to default';

  @override
  String get browserHome => 'Home';

  @override
  String get browserRefresh => 'Refresh';

  @override
  String get browserExpand => 'Show address bar';

  @override
  String get browserCollapse => 'Hide address bar';

  @override
  String get browserClose => 'Close';

  @override
  String get browserSave => 'Save';

  @override
  String get browserBookmarks => 'Bookmarks';

  @override
  String get browserBookmarkCurrent => 'Bookmark this page';

  @override
  String get browserBookmarkSave => 'Bookmark';

  @override
  String get browserBookmarkFolderNone => 'Uncategorized';

  @override
  String get browserBookmarkFolderNew => 'New folder';

  @override
  String get browserBookmarkFolderName => 'Folder name';

  @override
  String get browserBookmarkEmpty => 'No bookmarks yet';

  @override
  String get browserBookmarkRemove => 'Remove bookmark';

  @override
  String get browserBookmarkRemoveConfirm => 'Remove this bookmark?';

  @override
  String get browserBookmarkFolderRename => 'Rename folder';

  @override
  String get browserBookmarkFolderDelete => 'Delete folder';

  @override
  String get browserBookmarkFolderDeleteBody =>
      'Its bookmarks will also be removed.';
}
