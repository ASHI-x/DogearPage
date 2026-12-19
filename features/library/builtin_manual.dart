import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_draft.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/library/bookmark_repository.dart';
import 'package:dogearpage/core/utils/clock.dart';
import 'package:dogearpage/features/library/import/book_importer.dart';
import 'package:flutter/services.dart';

/// 内置使用说明的来源标记。
///
/// 用固定 source 查重：重复点「使用说明」永远打开同一本书，用户改过的书名、
/// 章节与笔记都保留；只有用户主动删除后才会重新生成。
const String manualBookSource = 'builtin:manual';

/// 内置使用说明的书名与作者。
const String manualBookTitle = '使用说明';
const String manualBookAuthor = '折阅';

/// 判断一本内置说明是否仍是「刚生成、用户没动过」的状态。
///
/// 两个条件同时满足才算没动过：
/// - `updated_at` 与 `created_at` 相同（或差不到 1 秒）：改书名、改正文、
///   调整章序都会刷新 `updated_at`；纯阅读只写 `last_read_at`，不会动它；
/// - 书名与作者仍是默认值：用户可能只把书名改回默认，但改名的过程本身会
///   刷新 `updated_at`，所以这条是兜底而不是唯一依据。
bool isPristineManual(Book book) {
  final Duration drift = book.updatedAt.difference(book.createdAt).abs();
  if (drift >= const Duration(seconds: 1)) {
    return false;
  }
  if (book.title.trim() != manualBookTitle) {
    return false;
  }
  return (book.author ?? '').trim() == manualBookAuthor;
}

/// 内置说明里的一条演示标注：在哪一章、选哪句话、是什么类型。
///
/// 用原句在章节正文里 `indexOf` 求区间，说明文本改了就跳过该条，
/// 不靠写死偏移。
class _ManualDemoAnnotation {
  const _ManualDemoAnnotation({
    required this.chapterTitle,
    required this.sentence,
    required this.type,
    required this.color,
    this.noteText,
  });

  final String chapterTitle;
  final String sentence;
  final AnnotationType type;
  final HighlightColor color;
  final String? noteText;
}

const List<_ManualDemoAnnotation> _manualDemoAnnotations =
    <_ManualDemoAnnotation>[
      _ManualDemoAnnotation(
        chapterTitle: '划线',
        sentence: '彼亦一是非，此亦一是非。',
        type: AnnotationType.highlight,
        color: HighlightColor.emphasis,
      ),
      _ManualDemoAnnotation(
        chapterTitle: '备注',
        sentence: '未经省察的人生不值得过。',
        type: AnnotationType.note,
        color: HighlightColor.defaultColor,
        noteText: '先写一句自己的理解。',
      ),
      _ManualDemoAnnotation(
        chapterTitle: '翻译',
        sentence:
            'There is nothing either good or bad, but thinking makes it so.',
        type: AnnotationType.highlight,
        color: HighlightColor.defaultColor,
        noteText: '这是这条划线的笔记。',
      ),
      // 落在上面那条划线范围内的独立注释：演示「注释在笔记本侧展示」。
      // 只有 note 类型会生成角标，划线本身不占角标序号。
      _ManualDemoAnnotation(
        chapterTitle: '翻译',
        sentence: 'thinking makes it so.',
        type: AnnotationType.note,
        color: HighlightColor.defaultColor,
        noteText: '这是划线里的注释，会出现在笔记本里。',
      ),
    ];

/// 给刚建好或刚升级的说明播种三条演示 + 一条划线范围内的注释。
///
/// 只在说明内容真正重建后调用：用户没动过、内容也没变的说明不会走到这里，
/// 因此不会重复播种。原句找不到就跳过该条，不影响开书。
Future<void> _seedManualDemoAnnotations(
  AnnotationRepository annotations,
  BookRepository books,
  Book book,
) async {
  final List<Chapter> chapters = await books.chaptersOf(book.id);
  for (final _ManualDemoAnnotation demo in _manualDemoAnnotations) {
    Chapter? chapter;
    for (final Chapter candidate in chapters) {
      if ((candidate.title ?? '').trim() == demo.chapterTitle) {
        chapter = candidate;
        break;
      }
    }
    if (chapter == null) {
      continue;
    }
    final String text = await books.readChapterText(chapter);
    final int start = text.indexOf(demo.sentence);
    if (start < 0) {
      continue;
    }
    // 划线带 noteText 时由仓库自己同步到笔记本条目；不再调用 updateNote，
    // 否则旧实现会给划线补一个角标序号，和「划线没有角标」冲突。
    await annotations.createAnnotation(
      book: book,
      chapterId: chapter.id,
      chapterText: text,
      startOffset: start,
      endOffset: start + demo.sentence.length,
      color: demo.color,
      type: demo.type,
      noteText: demo.noteText,
    );
  }
}

/// 确保内置使用说明已入库，并返回这本书。
///
/// 内容来自 `assets/manual/guide.txt`（Markdown，每章一个一级标题）。首次打开
/// 时按 `source = builtin:manual` 查重，不存在才解析、入库。
///
/// 已存在时：
/// - 用户改过的书原样返回，绝不覆盖；
/// - 用户没动过的书读取当前 asset 解析后比对章节数与总字数，和库里不一致就用
///   [BookRepository.replaceChapters] 整体升级，让旧版本的说明能跟上新内容。
Future<Book> ensureManualBook(
  BookRepository repository,
  Clock clock, {
  AnnotationRepository? annotations,
  BookmarkRepository? bookmarks,
}) async {
  final Book? existing = await repository.findBySource(
    sourcePath: manualBookSource,
  );

  final String raw = await rootBundle.loadString('assets/manual/guide.txt');
  final ImportParseResult parsed = const BookImporter().parseText(
    raw,
    title: manualBookTitle,
    format: 'md',
  );
  final BookDraft? draft = parsed.draft;
  if (draft == null || draft.chapters.isEmpty) {
    throw StateError('内置使用说明解析失败：${parsed.errorMessage ?? '没有章节'}');
  }

  if (existing != null) {
    if (!isPristineManual(existing)) {
      return existing;
    }
    // 用户可能只划过线/加过书签，正文没改；升级会换章节 id，先确认没有任何标记。
    if (annotations != null && await annotations.countOfBook(existing.id) > 0) {
      return existing;
    }
    if (bookmarks != null && (await bookmarks.listOf(existing.id)).isNotEmpty) {
      return existing;
    }
    if (annotations != null) {
      final notebooks = await annotations.listNotebooks();
      if (notebooks.any((n) => n.bookId == existing.id && n.entryCount > 0)) {
        return existing;
      }
    }
    // 章节数或总字数任一变化就认为说明内容已升级；两者都没变时不动库，
    // 避免每次打开都重写文件。
    if (existing.chapterCount == draft.chapterCount &&
        existing.wordCount == draft.wordCount) {
      return existing;
    }
    final Book replaced = await repository.replaceChapters(
      existing.id,
      draft.chapters
          .map(
            (DraftChapter chapter) =>
                ChapterDraft(title: chapter.title, content: chapter.content),
          )
          .toList(growable: false),
    );
    if (annotations != null) {
      await _seedManualDemoAnnotations(annotations, repository, replaced);
    }
    return replaced;
  }

  final Book created = await repository.createBook(
    BookDraft(
      title: manualBookTitle,
      author: manualBookAuthor,
      format: 'md',
      sourcePath: manualBookSource,
      chapters: draft.chapters,
    ),
  );
  if (annotations != null) {
    await _seedManualDemoAnnotations(annotations, repository, created);
  }
  return created;
}
