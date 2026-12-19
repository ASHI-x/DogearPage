import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/notebook_meta_repository.dart';

/// Markdown 导出用到的全部文案。
///
/// 导出是纯函数（不读 l10n），界面从 `AppLocalizations` 取好文案后传进来；
/// 默认值只服务直接调用方（脚本、旧测试），应用内一律显式传入。
///
/// `position` 传空串时不输出位置标签，只保留「章节 · 起止偏移」，
/// 输出里不会再混进中文。`countText` 由调用方格式化（如「12 条」）。
/// `annotation` 是落在划线范围内的独立注释标签（ARB 暂无该词，界面按语言给）。
class MarkdownLabels {
  const MarkdownLabels({
    this.notesHeading = '读书笔记',
    this.author = '作者',
    this.note = '备注',
    this.entryNote = '条目备注',
    this.annotation = '注释',
    this.tags = '标签',
    this.links = '关联',
    this.position = '位置',
    this.unchaptered = '未分章',
    this.translation = '译文',
    this.exportedBy = '折阅 DogearPage 导出',
    this.countText,
  });

  final String notesHeading;
  final String author;
  final String note;
  final String entryNote;

  /// 落在划线范围内的独立注释：缩进在备注之后。
  final String annotation;
  final String tags;
  final String links;

  /// 位置标签；空串表示不输出标签。
  final String position;
  final String unchaptered;
  final String translation;
  final String exportedBy;

  /// 调用方格式化好的条目总数；为空时回落「共 N 条」。
  final String? countText;
}

/// 把一本笔记本导出成 Markdown。
///
/// 纯函数：不读库、不碰文件，方便快照测试。
/// 结构按「章节 → 条目 → 译文/备注/条目备注/注释/标签/关联/位置」组织，条目顺序
/// 沿用传入顺序（仓储已按书中位置排好）。正文、注释、备注、标签、关联文案都做
/// Markdown 转义，避免以 `#`/`>`/`-` 开头或含 `|`/`**`/`[` 的内容把结构撑乱。
class NotebookMarkdown {
  const NotebookMarkdown._();

  static String build({
    required String bookTitle,
    required String notebookName,
    required List<NotebookEntry> entries,
    required DateTime exportedAt,
    MarkdownLabels labels = const MarkdownLabels(),
    String? author,
    Map<String, List<String>> tags = const <String, List<String>>{},
    Map<String, List<NotebookLink>> links =
        const <String, List<NotebookLink>>{},
    Map<String, List<Annotation>> annotations =
        const <String, List<Annotation>>{},
  }) {
    final StringBuffer out = StringBuffer();
    final String heading = bookTitle.trim().isEmpty ? notebookName : bookTitle;
    out.writeln('# ${_oneLine(heading)} · ${labels.notesHeading}');
    out.writeln();
    if (author != null && author.trim().isNotEmpty) {
      out.writeln('> ${labels.author}：${_escape(author)}');
    }
    out.writeln(
      '> ${labels.exportedBy} · ${_date(exportedAt)} · '
      '${labels.countText ?? '共 ${entries.length} 条'}',
    );
    out.writeln();

    String? chapter;
    int index = 0;
    for (final NotebookEntry entry in entries) {
      index += 1;
      final String? chapterTitle = entry.chapterTitle?.trim();
      final String group = _oneLine(
        (chapterTitle == null || chapterTitle.isEmpty)
            ? labels.unchaptered
            : chapterTitle,
      );
      if (group != chapter) {
        chapter = group;
        out.writeln('## $group');
        out.writeln();
      }
      out.writeln('$index. ${_escape(entry.text)}');
      final String? translation = entry.translation?.trim();
      if (translation != null && translation.isNotEmpty) {
        out.writeln('   - ${labels.translation}：${_escape(translation)}');
      }
      final String? note = entry.note?.trim();
      if (note != null && note.isNotEmpty) {
        out.writeln('   - ${labels.note}：${_escape(note)}');
      }
      final String? entryNote = entry.entryNote?.trim();
      if (entryNote != null && entryNote.isNotEmpty) {
        out.writeln('   - ${labels.entryNote}：${_escape(entryNote)}');
      }
      // 落在本条划线范围内的独立注释（`notesInRange` 的结果），缩进同其他字段；
      // 空正文的注释不占一行。
      for (final Annotation note
          in annotations[entry.id] ?? const <Annotation>[]) {
        final String body = _escape(note.noteText ?? '');
        if (body.isEmpty) {
          continue;
        }
        out.writeln('   - ${labels.annotation}：$body');
      }
      final List<String> entryTags = tags[entry.id] ?? const <String>[];
      if (entryTags.isNotEmpty) {
        out.writeln(
          '   - ${labels.tags}：'
          '${entryTags.map(_escape).join('、')}',
        );
      }
      final List<String> linkLines =
          <String>[
                for (final NotebookLink link
                    in links[entry.id] ?? const <NotebookLink>[])
                  if (link.isUrl)
                    (link.label == null || link.label!.trim().isEmpty)
                        ? (link.url ?? '')
                        : '${_escape(link.label!.trim())}（${link.url ?? ''}）'
                  else
                    '→ ${_escape(link.targetText ?? '')}',
              ]
              .where((String line) => line.isNotEmpty && line != '→ ')
              .toList(growable: false);
      if (linkLines.isNotEmpty) {
        out.writeln('   - ${labels.links}：${linkLines.join('；')}');
      }
      final String positionPrefix = labels.position.isEmpty
          ? ''
          : '${labels.position}：';
      out.writeln(
        '   - $positionPrefix$group · ${entry.startOffset}–${entry.endOffset}',
      );
      out.writeln();
    }
    return out.toString().trimRight();
  }

  /// 导出文件名：去掉路径非法字符，保留书名可读。
  static String fileNameFor(String bookTitle, DateTime date) {
    String safe = bookTitle.trim().replaceAll(
      RegExp(r'[\\/:*?"<>|\r\n\t]'),
      '_',
    );
    if (safe.isEmpty) {
      safe = '笔记';
    }
    return '$safe-读书笔记-${_date(date).replaceAll('-', '')}.md';
  }

  static String _date(DateTime time) {
    final String m = time.month.toString().padLeft(2, '0');
    final String d = time.day.toString().padLeft(2, '0');
    return '${time.year}-$m-$d';
  }

  /// 正文里会被 Markdown 当语法的字符。
  static final RegExp _inlineChars = RegExp(r'([\\`*_\[\]()|])');

  /// 行首的块级标记：`#`、`>`、`-`、`+`、`*`。
  static final RegExp _lineMarkers = RegExp(r'^([#>+\-*])');

  /// 行首的有序列表标记：`1.`。
  static final RegExp _orderedMarker = RegExp(r'^(\d+)\.');

  /// 条目正文可能带换行（跨段选区），Markdown 列表里压成一行；
  /// 再转义会影响结构的字符，保证导出结构跟条目数一致。
  static String _escape(String text) {
    String out = _oneLine(text);
    out = out.replaceAllMapped(_inlineChars, (Match m) => '\\${m[0]}');
    out = out.replaceAllMapped(_lineMarkers, (Match m) => '\\${m[0]}');
    return out.replaceAllMapped(_orderedMarker, (Match m) => '${m[1]}\\.');
  }

  /// 只压空白：标题这类由导出器自己控制的文本不需要转义。
  static String _oneLine(String text) {
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
