import 'dart:io';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/ocr/image_preprocess.dart';
import 'package:dogearpage/core/ocr/ocr_engine.dart';
import 'package:dogearpage/core/text/chapter_splitter.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/features/library/import/image_edit_view.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 给追加的 OCR 章节取标题：优先用首行非空文字，过长截断；没有文字时用日期时间。
String ocrChapterTitleFor(String text, {DateTime? now}) {
  for (final String line in text.split('\n')) {
    final String trimmed = line.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    return trimmed.length <= 24 ? trimmed : '${trimmed.substring(0, 24)}…';
  }
  final DateTime time = now ?? DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

/// 把识别文本按切章规则拆开后追加到已有书，返回实际追加的章数。
///
/// - 空文本（或只有空白）不写库，返回 0；
/// - 目标书不存在时抛 [StateError]，由页面提示失败；
/// - 切章器对无标题文本会造「第 N 部分」的占位标题，这里改用 [chapterTitle]
///   （页面上传首行或日期），避免每页都叫「第 1 部分」；
/// - 有真实标题（如「第一章 …」）时保留切章器的章节标题。
Future<int> appendOcrChapters(
  BookRepository repository, {
  required String bookId,
  required String text,
  String? chapterTitle,
}) async {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) {
    return 0;
  }
  final Book? book = await repository.findBook(bookId);
  if (book == null) {
    throw StateError('书籍不存在：$bookId');
  }
  final List<DraftChapter> parts = const ChapterSplitter().split(trimmed);
  final String fallbackTitle = (chapterTitle ?? '').trim();
  final List<DraftChapter> chapters = parts.isEmpty
      ? <DraftChapter>[DraftChapter(title: fallbackTitle, content: trimmed)]
      : parts;
  final RegExp placeholderTitle = RegExp(r'^第 \d+ 部分$');
  int added = 0;
  for (final DraftChapter chapter in chapters) {
    if (chapter.content.trim().isEmpty) {
      continue;
    }
    String title = (chapter.title ?? '').trim();
    if (fallbackTitle.isNotEmpty &&
        (title.isEmpty || placeholderTitle.hasMatch(title))) {
      title = fallbackTitle;
    }
    await repository.addChapter(bookId, title: title, content: chapter.content);
    added++;
  }
  return added;
}

/// 图片转文字：选一张图 → 识别 → 校对 → 导入成书。
///
/// 识别引擎按平台挑：安卓用 ML Kit 的离线识别器；桌面端目前没有可用引擎，
/// 页面会直接说明而不是让按钮空转。
///
/// 传 [appendToBookId] 时进入追加模式：识别结果按章节追加到已有书，不新建书。
class OcrImportPage extends StatefulWidget {
  const OcrImportPage({
    super.key,
    this.appendToBookId,
    this.appendToBookTitle,
    this.ocrEngine,
    this.pickImage,
    this.editImage,
  });

  /// 非空时进入追加模式：追加到这本书，而不是新建一本书。
  final String? appendToBookId;

  /// 追加目标书名，仅用于页面提示与测试；为空时页面不显示目标提示。
  final String? appendToBookTitle;

  /// 测试可注入：正常走平台 OCR、系统相册/相机与图片编辑页。
  final OcrEngine? ocrEngine;
  final Future<XFile?> Function(ImageSource source)? pickImage;
  final Future<File?> Function(BuildContext context, File source)? editImage;

  @override
  State<OcrImportPage> createState() => _OcrImportPageState();
}

class _OcrImportPageState extends State<OcrImportPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _textController = TextEditingController();
  late final OcrService _ocr;
  File? _image;
  bool _busy = false;
  bool _cropEdges = true;
  String? _notice;

  bool get _isAppendMode => (widget.appendToBookId ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _ocr = OcrService(engine: widget.ocrEngine);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _textController.dispose();
    super.dispose();
  }

  /// 拍照或从相册选图；先进入图片编辑页，确认应用后再识别。
  Future<void> _pickImage(ImageSource source) async {
    final XFile? picked = widget.pickImage != null
        ? await widget.pickImage!(source)
        : await ImagePicker().pickImage(source: source, imageQuality: 100);
    if (!mounted) {
      return;
    }
    final String? path = picked?.path;
    if (path == null) {
      return;
    }
    // 相册文件名常常是一串数字（content id），这种不用作书名。
    final String rawName = (picked!.name.split('.').first).trim();
    final bool usableName =
        rawName.isNotEmpty &&
        RegExp(r'[A-Za-z\u4e00-\u9fa5]').hasMatch(rawName);
    final Future<File?> Function(BuildContext, File) edit =
        widget.editImage ?? _openImageEditor;
    final File? edited = await edit(context, File(path));
    if (!mounted || edited == null) {
      return;
    }
    setState(() {
      _image = edited;
      _notice = null;
      if (usableName && !_isAppendMode) {
        _titleController.text = rawName;
      }
    });
    if (mounted) {
      await _recognize();
    }
  }

  Future<File?> _openImageEditor(BuildContext context, File source) {
    return Navigator.of(context).push<File>(
      MaterialPageRoute<File>(builder: (_) => ImageEditPage(source: source)),
    );
  }

  Future<void> _recognize() async {
    final File? image = _image;
    if (image == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final OcrService service = _ocr;
    if (!service.isSupported) {
      setState(() => _notice = l10n.ocrUnsupported);
      return;
    }
    setState(() => _busy = true);
    try {
      // 先裁掉上下边缘（状态栏、工具栏），少喂点垃圾给识别器。
      File target = image;
      if (_cropEdges) {
        final File? cropped = await const ImagePreprocessor().cropEdges(image);
        if (cropped != null) {
          target = cropped;
        }
      }
      final OcrResult result = await service.recognize(target);
      if (!mounted) {
        return;
      }
      setState(() {
        final String existing = _textController.text.trimRight();
        // 多图连拍：新识别结果接在后面，方便一次导入多页。
        _textController.text = existing.isEmpty
            ? result.text
            : '$existing\n\n${result.text}';
        _notice = result.isEmpty ? l10n.ocrEmpty : null;
      });
    } on OcrUnavailable {
      if (mounted) {
        setState(() => _notice = l10n.ocrUnsupported);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _notice = l10n.ocrFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _import() async {
    final BookRepository? repository = AppScope.of(context).books;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String text = _textController.text.trim();
    if (repository == null) {
      showMessage(context, l10n.libraryImportUnavailable);
      return;
    }
    if (text.isEmpty) {
      setState(
        () => _notice = _isAppendMode ? l10n.ocrAppendEmpty : l10n.ocrEmpty,
      );
      return;
    }
    final String? appendBookId = _isAppendMode
        ? widget.appendToBookId!.trim()
        : null;
    setState(() => _busy = true);
    try {
      if (appendBookId != null) {
        final int added = await appendOcrChapters(
          repository,
          bookId: appendBookId,
          text: text,
          chapterTitle: ocrChapterTitleFor(text),
        );
        if (!mounted) {
          return;
        }
        if (added == 0) {
          setState(() {
            _busy = false;
            _notice = l10n.ocrAppendEmpty;
          });
          return;
        }
        Navigator.of(context).pop(added);
        return;
      }
      final String title = _titleController.text.trim().isEmpty
          ? l10n.ocrDefaultTitle
          : _titleController.text.trim();
      final List<DraftChapter> chapters = const ChapterSplitter().split(text);
      final Book book = await repository.createBook(
        BookDraft(
          title: title,
          format: 'txt',
          chapters: chapters.isEmpty
              ? <DraftChapter>[DraftChapter(title: title, content: text)]
              : chapters,
        ),
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(book);
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = _isAppendMode ? l10n.ocrAppendFailed : l10n.ocrFailed,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool append = _isAppendMode;
    final String appendTitle = (widget.appendToBookTitle ?? '').trim();
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    return Scaffold(
      appBar: AppBar(title: Text(append ? l10n.ocrAppend : l10n.ocrTitle)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
          children: <Widget>[
            const SizedBox(height: AppSpacing.x4),
            Text(
              append ? l10n.ocrAppendHint : l10n.ocrHintAuto,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textTertiary,
                height: 1.5,
              ),
            ),
            if (append && appendTitle.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.x2),
              Text(
                l10n.ocrAppendTo(appendTitle),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.x4),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: AppSizes.buttonLarge,
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _pickImage(ImageSource.camera),
                      icon: const Icon(
                        LucideIcons.camera,
                        size: AppSizes.iconVisual,
                      ),
                      label: Text(l10n.ocrTakePhoto),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: SizedBox(
                    height: AppSizes.buttonLarge,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _pickImage(ImageSource.gallery),
                      icon: const Icon(
                        LucideIcons.image,
                        size: AppSizes.iconVisual,
                      ),
                      label: Text(l10n.ocrPickImage),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x2),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.ocrCropEdges,
                    style: tokens.typography.caption.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ),
                Switch(
                  value: _cropEdges,
                  onChanged: (bool value) => setState(() => _cropEdges = value),
                ),
              ],
            ),

            if (_image != null) ...<Widget>[
              const SizedBox(height: AppSpacing.x3),
              ClipRRect(
                borderRadius: AppRadius.borderPanel,
                child: Image.file(
                  _image!,
                  height: 180,
                  fit: BoxFit.contain,
                  alignment: Alignment.centerLeft,
                ),
              ),
            ],
            if (_busy) ...<Widget>[
              const SizedBox(height: AppSpacing.x3),
              LinearProgressIndicator(
                minHeight: AppStroke.progressBar,
                backgroundColor: tokens.colors.line,
                color: tokens.colors.accent,
              ),
            ],
            if (_notice != null) ...<Widget>[
              const SizedBox(height: AppSpacing.x3),
              Text(
                _notice!,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.danger,
                ),
              ),
            ],
            if (!append) ...<Widget>[
              const SizedBox(height: AppSpacing.x6),
              Text(
                l10n.ocrBookTitle,
                style: tokens.typography.caption.copyWith(
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              TextField(
                controller: _titleController,
                style: tokens.typography.body,
                decoration: const InputDecoration(isDense: true),
              ),
            ],
            const SizedBox(height: AppSpacing.x4),
            Text(
              l10n.ocrTextLabel,
              style: tokens.typography.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            TextField(
              controller: _textController,
              minLines: 8,
              maxLines: 20,
              style: tokens.typography.body,
              decoration: InputDecoration(
                hintText: l10n.ocrTextHint,
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            SizedBox(
              height: AppSizes.buttonLarge,
              child: FilledButton(
                key: append
                    ? const Key('ocrAppendSubmit')
                    : const Key('ocrImportSubmit'),
                onPressed: _busy ? null : _import,
                child: Text(
                  append ? l10n.ocrAppendAction : l10n.ocrImportAction,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
