import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'catalog.dart';
import 'profile_app_bar.dart';
import 'review_skeleton.dart';
import 'town_loading_indicator.dart' show withoutLoadingOverlay;

Future<Map> _request(Institution school, String source) async {
  final response = await Supabase.instance.client.functions
      .invoke(
        'naver-reviews',
        body: {
          'code': school.id.substring('kindergarten:'.length),
          'source': source,
        },
      )
      .timeout(const Duration(seconds: 15));
  return response.data as Map;
}

Map<String, Uri> reviewSearchLinks(Institution school) {
  final place = '${school.region} ${school.name}'.trim();
  Uri naver(String section) => Uri.https('search.naver.com', '/search.naver', {
    'where': section,
    'query': '"${school.name}"',
  });
  return {
    '네이버 카페': naver('article'),
    '네이버 블로그': naver('blog'),
    '카카오맵': Uri.https('map.kakao.com', '/', {'q': place}),
    '네이버 지도': Uri.https('map.naver.com', '/p/search/$place'),
  };
}

class ExternalReviews extends StatefulWidget {
  const ExternalReviews(this.school, {super.key});
  final Institution school;

  static Future<void> openSearch(
    BuildContext context,
    Institution school,
    Uri uri, [
    String? query,
  ]) async {
    if (uri.host == 'search.naver.com') {
      try {
        query ??= (await _request(school, 'query'))['query'] as String;
        uri = uri.replace(
          queryParameters: {...uri.queryParameters, 'query': query},
        );
      } on Exception {
        // Keep the name-only link available when the catalog is offline.
      }
    }
    if (context.mounted) await open(context, uri);
  }

  static Future<void> openPost(
    BuildContext context,
    Uri uri, {
    Future<bool> Function(Uri, {required LaunchMode mode}) launch = launchUrl,
  }) async {
    try {
      if (await launch(uri, mode: LaunchMode.inAppBrowserView)) return;
    } on Exception {
      // Fall back when the platform cannot present a browser view.
    }
    if (context.mounted) await open(context, uri, launch: launch);
  }

  static Future<void> open(
    BuildContext context,
    Uri uri, {
    Future<bool> Function(Uri, {required LaunchMode mode}) launch = launchUrl,
  }) async {
    try {
      if (await launch(uri, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // The device may have no handler for external links.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('페이지를 열 수 없어요.')));
    }
  }

  @override
  State<ExternalReviews> createState() => _ExternalReviewsState();
}

typedef _Post = ({String title, String source, Uri uri, bool blog});
typedef _Feed = ({List<_Post> posts, String? query, bool failed});

Future<_Feed> _fetch(Institution school, bool blog) async {
  try {
    final data = await _request(school, blog ? 'blog' : 'cafearticle');
    final posts = <_Post>[];
    for (final item in data['items'] as List) {
      final uri = Uri.tryParse(_plain(item['link']));
      final title = _plain(item['title']).trim();
      if (title.isEmpty ||
          uri == null ||
          !['https', 'http'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        continue;
      }
      posts.add((
        title: title,
        source: _plain(item[blog ? 'bloggername' : 'cafename']),
        uri: uri,
        blog: blog,
      ));
    }
    return (posts: posts, query: data['query'] as String?, failed: false);
  } on Exception {
    return (posts: <_Post>[], query: null, failed: true);
  }
}

List<_Post> _mix(List<_Feed> feeds) {
  final posts = <_Post>[];
  final seen = <Uri>{};
  for (int i = 0; feeds.any((f) => i < f.posts.length); i++) {
    for (final f in feeds) {
      if (i < f.posts.length && seen.add(f.posts[i].uri)) posts.add(f.posts[i]);
    }
  }
  return posts;
}

class _ExternalReviewsState extends State<ExternalReviews>
    with AutomaticKeepAliveClientMixin {
  // 목록을 스크롤했다 돌아와도 다시 불러오지 않는다.
  @override
  bool get wantKeepAlive => true;

  Future<List<_Feed>> load() => withoutLoadingOverlay(
    () => Future.wait([
      _fetch(widget.school, false),
      _fetch(widget.school, true),
    ]),
  );
  late Future<List<_Feed>> results = load();
  @override
  void didUpdateWidget(ExternalReviews oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.school.id != widget.school.id) results = load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _content();
  }

  Widget _content() => FutureBuilder<List<_Feed>>(
    future: results,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final feeds = loading ? null : snapshot.data;
      final posts = _mix(feeds == null ? [] : [feeds.first]).take(5).toList();
      final failed =
          !loading && (snapshot.hasError || (feeds?.first.failed ?? false));
      final theme = Theme.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Divider(
            height: 8,
            thickness: 8,
            color: theme.colorScheme.surfaceContainerLow,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '연관 후기',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              // '전체 보기' 버튼이 나타날 때 제목이 밀리지 않게 높이를 맞춘다.
              if (loading) const SizedBox(height: kMinInteractiveDimension),
              if (feeds != null && feeds.any((feed) => feed.posts.isNotEmpty))
                TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => _NaverResults(widget.school, feeds),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('전체 보기'),
                      Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
            ],
          ),
          if (loading)
            const RelatedPostsSkeleton()
          else if (posts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        failed
                            ? '연관 후기를 불러오지 못했어요.'
                            : '네이버 카페에서 관련 글을 찾지 못했어요.',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const _NaverIcon(),
                        label: const Text('네이버에서 직접 검색 ↗'),
                        onPressed: () => ExternalReviews.openSearch(
                          context,
                          widget.school,
                          Uri.https('search.naver.com', '/search.naver', {
                            'query': '"${widget.school.name}"',
                          }),
                          feeds?.first.query ?? feeds?.last.query,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            for (final (index, post) in posts.indexed) ...[
              if (index > 0) const Divider(height: 1),
              _PostTile(post),
            ],
          ],
          if (failed)
            TextButton(
              onPressed: () => setState(() {
                results = load();
              }),
              child: Text(posts.isEmpty ? '다시 시도' : '불러오지 못한 연관 후기 다시 시도'),
            ),
        ],
      );
    },
  );
}

// Render Naver's search highlighting as plain text, never executable HTML.
String _plain(String? value) => (value ?? '')
    .replaceAll(RegExp(r'</?b>', caseSensitive: false), '')
    .replaceAllMapped(
      RegExp(r'&(amp|quot|apos|lt|gt|nbsp|#\d+|#x[\da-fA-F]+);'),
      (match) {
        const entities = {
          'amp': '&',
          'quot': '"',
          'apos': "'",
          'lt': '<',
          'gt': '>',
          'nbsp': ' ',
        };
        final token = match[1]!;
        if (entities.containsKey(token)) return entities[token]!;
        final n = token.startsWith('#x')
            ? int.tryParse(token.substring(2), radix: 16)
            : int.tryParse(token.substring(1));
        return n != null && n >= 0 && n <= 0x10ffff
            ? String.fromCharCode(n)
            : match[0]!;
      },
    );

class _NaverIcon extends StatelessWidget {
  const _NaverIcon();
  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xff03c75a),
      borderRadius: BorderRadius.circular(5),
    ),
    child: const Text(
      'N',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}

class _PostTile extends StatelessWidget {
  const _PostTile(this.post);
  final _Post post;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = post.blog ? '네이버 블로그' : '네이버 카페';
    return InkWell(
      onTap: () => ExternalReviews.openPost(context, post.uri),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _NaverIcon(),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          post.source.isEmpty
                              ? label
                              : '$label · ${post.source}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    post.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.north_east, size: 18, semanticLabel: '원문 보기'),
          ],
        ),
      ),
    );
  }
}

class _NaverResults extends StatefulWidget {
  const _NaverResults(this.school, this.feeds);
  final Institution school;
  final List<_Feed> feeds;
  @override
  State<_NaverResults> createState() => _NaverResultsState();
}

class _NaverResultsState extends State<_NaverResults> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final feeds = selected == 0 ? widget.feeds : [widget.feeds[selected - 1]];
    final posts = _mix(feeds);
    return Scaffold(
      appBar: profileAppBar(
        context,
        '연관 후기',
        backgroundColor: Colors.white,
        foregroundColor: onBrandYellow,
      ),
      body: SafeArea(
        child: CustomScrollView(
          key: ValueKey(selected),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.school.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text('글을 누르면 네이버에서 원문이 열려요.'),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            PinnedHeaderSliver(
              child: ColoredBox(
                color: theme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final (i, name) in ['전체', '카페', '블로그'].indexed)
                        ChoiceChip(
                          label: Text(name),
                          selected: selected == i,
                          showCheckmark: false,
                          selectedColor: brandYellow,
                          labelStyle: TextStyle(
                            color: selected == i ? onBrandYellow : null,
                          ),
                          shape: const StadiumBorder(),
                          onSelected: (_) => setState(() => selected = i),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              sliver: SliverList.list(
                children: [
                  if (feeds.any((f) => f.failed))
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('일부 연관 후기를 불러오지 못했어요.'),
                    )
                  else if (posts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('네이버 카페에서 관련 글을 찾지 못했어요.'),
                    ),
                  for (final post in posts) ...[
                    _PostTile(post),
                    const Divider(height: 1),
                  ],
                  Wrap(
                    children: [
                      for (final link in reviewSearchLinks(
                        widget.school,
                      ).entries)
                        TextButton(
                          onPressed: () => ExternalReviews.openSearch(
                            context,
                            widget.school,
                            link.value,
                            widget.feeds.first.query ?? widget.feeds.last.query,
                          ),
                          child: Text(link.key),
                        ),
                      TextButton(
                        onPressed: () => ExternalReviews.open(
                          context,
                          Uri.https('developers.naver.com', '/'),
                        ),
                        child: const Text('NAVER 오픈 API'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
