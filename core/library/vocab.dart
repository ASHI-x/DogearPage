import 'package:dogearpage/core/review/fsrs.dart';
import 'package:flutter/foundation.dart';

/// 生词状态。
enum VocabState {
  /// 新加入，还没复习过。
  newWord('new'),

  /// 复习中。
  learning('learning'),

  /// 已掌握（稳定度足够长）。
  mastered('mastered'),

  /// 不再复习。
  suspended('suspended');

  const VocabState(this.id);

  final String id;

  static VocabState fromId(String? id) {
    return VocabState.values.firstWhere(
      (VocabState s) => s.id == id,
      orElse: () => VocabState.newWord,
    );
  }
}

/// 一条生词。
@immutable
class Vocab {
  const Vocab({
    required this.id,
    required this.term,
    required this.lang,
    required this.pos,
    required this.state,
    required this.lookupCount,
    required this.createdAt,
    this.meaning,
    this.lemma,
    this.reading,
    this.sourceBookId,
    this.card = const FsrsCard.newCard(),
    this.sourceCount = 0,
  });

  final String id;
  final String term;

  /// 语言代码，默认英语。
  final String lang;

  /// 词性，未填为空串（去重键包含它）。
  final String pos;

  final VocabState state;

  /// 简明释义，用户可编辑。
  final String? meaning;

  /// 词形还原后的词，未填时为 term。
  final String? lemma;
  final String? reading;
  final String? sourceBookId;

  /// 查词次数（含未加入生词库时的查询）。
  final int lookupCount;

  final DateTime createdAt;

  /// 复习状态；新词为默认值。
  final FsrsCard card;

  /// 出处句子数量。
  final int sourceCount;

  String get displayLemma => (lemma == null || lemma!.isEmpty) ? term : lemma!;

  factory Vocab.fromRow(Map<String, Object?> row) {
    final DateTime? lastReviewAt = _parse(row['last_review_at']);
    return Vocab(
      id: row['id']! as String,
      term: row['term']! as String,
      lang: (row['lang'] as String?) ?? 'en',
      pos: (row['pos'] as String?) ?? '',
      state: VocabState.fromId(row['state'] as String?),
      meaning: row['meanings'] as String?,
      lemma: row['lemma'] as String?,
      reading: row['reading'] as String?,
      sourceBookId: row['source_book_id'] as String?,
      lookupCount: (row['lookup_count'] as int?) ?? 0,
      createdAt: DateTime.parse(row['created_at']! as String),
      sourceCount: (row['source_count'] as int?) ?? 0,
      card: FsrsCard(
        stability: ((row['stability'] as num?) ?? 0).toDouble(),
        difficulty: ((row['difficulty'] as num?) ?? 0).toDouble(),
        reps: (row['reps'] as int?) ?? 0,
        lapses: (row['lapses'] as int?) ?? 0,
        lastReviewAt: lastReviewAt,
        dueAt: _parse(row['due_at']),
      ),
    );
  }

  static DateTime? _parse(Object? value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }
}

/// 生词出处：一句话 + 位置。
@immutable
class VocabSource {
  const VocabSource({
    required this.id,
    required this.vocabId,
    required this.sentenceText,
    required this.bookId,
    required this.chapterId,
    required this.startOffset,
    required this.endOffset,
    this.translation,
    this.bookTitle,
    this.chapterTitle,
  });

  final String id;
  final String vocabId;
  final String sentenceText;
  final String bookId;
  final String chapterId;
  final int startOffset;
  final int endOffset;
  final String? translation;
  final String? bookTitle;
  final String? chapterTitle;

  factory VocabSource.fromRow(Map<String, Object?> row) {
    return VocabSource(
      id: row['id']! as String,
      vocabId: row['vocab_id']! as String,
      sentenceText: (row['sentence_text'] as String?) ?? '',
      bookId: row['book_id']! as String,
      chapterId: row['chapter_id']! as String,
      startOffset: (row['start_offset'] as int?) ?? 0,
      endOffset: (row['end_offset'] as int?) ?? 0,
      translation: row['translation'] as String?,
      bookTitle: row['book_title'] as String?,
      chapterTitle: row['chapter_title'] as String?,
    );
  }
}
