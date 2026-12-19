import 'dart:async';

import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/core/library/book.dart';
import 'package:dogearpage/core/library/book_repository.dart';
import 'package:dogearpage/core/search/book_search.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_error_state.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/empty_state.dart';
import 'package:dogearpage/features/reader/reader_page.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 书内搜索：输入关键词，列出命中章节与片段，点一条跳到原文位置。
class BookSearchPage extends StatefulWidget {
  const BookSearchPage({
    super.key,
    required this.bookId,
    required this.recommendedTitle,
  });

  final String bookId;

  /// 进来时预填的书名，仅用于标题展示。
  final String recommendedTitle;

  @override
  State<BookSearchPage> createState() => _BookSearchPageState();
}

class _BookSearchPageState extends State<BookSearchPage> {
  final TextEditingController _controller = TextEditingController();
  List<Chapter> _chapters = const <Chapter>[];
  List<SearchHit> _hits = const <SearchHit>[];
  bool _loading = true;
  bool _failed = false;
  bool _started = false;
  bool _searching = false;
  String _query = '';

  /// 输入去抖：停止输入 300ms 再查，回车/清空立即查。
  Timer? _debounce;

  /// 自增请求号：慢的旧请求回来后丢弃，避免覆盖新关键词的结果。
  int _searchRequest = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // AppScope 是 InheritedWidget，只能在依赖解析阶段取；initState 里取会触发断言。
    if (_started) {
      return;
    }
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_search(value));
    });
  }

  Future<void> _load() async {
    final BookRepository? repository = AppScopeProbe.repository(context);
    if (repository == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final List<Chapter> chapters = await repository.chaptersOf(widget.bookId);
      if (!mounted) {
        return;
      }
      setState(() {
        _chapters = chapters;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // 章节读不出来要留下重试入口，否则搜索页永久停在加载态。
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _retry() {
    // 重试先从干净状态开始：上一次的关键词结果若留着，会盖住新的加载过程。
    _debounce?.cancel();
    _controller.clear();
    setState(() {
      _loading = true;
      _failed = false;
      _hits = const <SearchHit>[];
      _query = '';
      _searching = false;
    });
    _load();
  }

  Future<void> _search(String value) async {
    // 回车/清空会直接取消尚未触发的去抖；请求号保证旧结果不再落地。
    _debounce?.cancel();
    final int request = ++_searchRequest;
    final BookRepository? repository = AppScopeProbe.repository(context);
    if (repository == null) {
      if (mounted) {
        setState(() => _searching = false);
      }
      return;
    }
    final String query = value.trim();
    if (query.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _hits = const <SearchHit>[];
        _query = '';
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    final List<SearchHit> hits;
    try {
      hits = await searchBook(
        chapters: _chapters,
        readChapterText: repository.readChapterText,
        query: query,
      );
    } catch (_) {
      // 扫正文失败也要落到错误态：否则页面会一直停在「搜索中」。
      if (!mounted || request != _searchRequest) {
        return;
      }
      setState(() {
        _failed = true;
        _searching = false;
      });
      return;
    }
    // 后发的请求已经返回时，先发的慢请求直接丢掉。
    if (!mounted || request != _searchRequest) {
      return;
    }
    setState(() {
      _hits = hits;
      _query = query;
      _searching = false;
    });
  }

  void _open(SearchHit hit) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReaderPage(
          bookId: widget.bookId,
          initialChapterId: hit.chapterId,
          initialOffset: hit.startOffset,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.searchTitle)),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontal,
                AppSpacing.x3,
                horizontal,
                AppSpacing.x2,
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onQueryChanged,
                onSubmitted: _search,
                style: tokens.typography.body,
                decoration: InputDecoration(
                  hintText: l10n.searchHint,
                  isDense: true,
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    size: AppSizes.iconVisual,
                  ),
                  suffixIcon: IconButton(
                    onPressed: () {
                      _controller.clear();
                      _search('');
                    },
                    icon: const Icon(LucideIcons.x, size: AppSizes.iconVisual),
                  ),
                ),
              ),
            ),
            if (_searching)
              LinearProgressIndicator(
                minHeight: AppStroke.progressBar,
                backgroundColor: tokens.colors.line,
                color: tokens.colors.accent,
              ),
            Expanded(child: _buildBody(tokens, l10n, horizontal)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    AppTokens tokens,
    AppLocalizations l10n,
    double horizontal,
  ) {
    if (_loading) {
      // 章节列表还在读：用全站统一的行内细条，别用居中转圈。
      return const Center(child: AppLoading.inline());
    }
    if (_failed) {
      return AppErrorState(reason: l10n.errorUnknownBody, onRetry: _retry);
    }
    if (_query.isEmpty) {
      return EmptyState.compact(
        icon: LucideIcons.search,
        title: l10n.searchEmptyHint,
      );
    }
    if (_hits.isEmpty) {
      return EmptyState.compact(
        icon: LucideIcons.searchX,
        title: l10n.searchNoResult(_query),
      );
    }
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 48),
      itemCount: _hits.length,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: AppStroke.regular,
        thickness: AppStroke.regular,
        color: tokens.colors.line,
      ),
      itemBuilder: (BuildContext context, int index) {
        final SearchHit hit = _hits[index];
        return InkWell(
          onTap: () => _open(hit),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.x3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${hit.chapterTitle} · ${hit.startOffset + 1}',
                  style: tokens.typography.caption2.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
                const SizedBox(height: AppSpacing.x1),
                _snippet(tokens, hit),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 片段里把命中词高亮出来。
  Widget _snippet(AppTokens tokens, SearchHit hit) {
    final String snippet = hit.snippet;
    final String needle = _query.toLowerCase();
    final int at = snippet.toLowerCase().indexOf(needle);
    final TextStyle base = tokens.typography.body.copyWith(height: 1.5);
    if (at < 0) {
      return Text(snippet, style: base);
    }
    return RichText(
      text: TextSpan(
        style: base,
        children: <TextSpan>[
          TextSpan(text: snippet.substring(0, at)),
          TextSpan(
            text: snippet.substring(at, at + _query.length),
            style: base.copyWith(
              color: tokens.colors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(text: snippet.substring(at + _query.length)),
        ],
      ),
    );
  }
}

/// 从 AppScope 取书库的小工具：搜索页只需要一个仓库。
class AppScopeProbe {
  const AppScopeProbe._();

  static BookRepository? repository(BuildContext context) =>
      AppScope.of(context).books;
}
