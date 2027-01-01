import 'feedback_screen.dart';
import 'profile_chevron.dart';
import 'community/community_push.dart';
import 'community/community_data.dart';
import 'community/community_widgets.dart';
import 'community/neighborhood_verification.dart';
import 'community/post_detail.dart';
import 'community/supabase_community_api.dart';
import 'profile_app_bar.dart';
import 'app_sheet.dart';
import 'profile_avatar.dart';
import 'profile_name.dart';
import 'profile_sheet.dart';
import 'favorites.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_screen.dart';
import 'catalog.dart';
import 'institution_sheet.dart';
import 'login_screen.dart';
import 'public_map.dart';

TextStyle _favoritesHeading(BuildContext context, double size) => TextStyle(
  color: Theme.of(context).colorScheme.onSurface,
  fontSize: size,
  fontWeight: FontWeight.w800,
);

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.store, required this.map});
  final ReviewStore store;
  final PublicMapData? map;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final user = auth.currentUser;
        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
          appBar: profileAppBar(
            context,
            '내 정보',
            actions: [
              if (user != null)
                ProfileSettingsButton(
                  tooltip: '계정 관리',
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const AccountScreen()),
                  ),
                ),
            ],
          ),
          body: user == null
              ? Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LoginScreen(),
                      ),
                    ),
                    child: const Text('로그인'),
                  ),
                )
              : _MyReviews(
                  key: ValueKey(user.id),
                  user: user,
                  store: store,
                  map: map,
                ),
        );
      },
    );
  }
}

typedef _Entry = ({Institution school, Review review});

class _MyReviews extends StatefulWidget {
  const _MyReviews({
    super.key,
    this.showAll = false,
    required this.user,
    required this.store,
    required this.map,
  });
  final bool showAll;
  final User user;
  final ReviewStore store;
  final PublicMapData? map;
  @override
  State<_MyReviews> createState() => _MyReviewsState();
}

class _MyReviewsState extends State<_MyReviews> {
  @override
  void initState() {
    super.initState();
    SchoolFavorites.instance.refresh();
  }

  late Future<List<_Entry>> pending = load();
  Future<List<_Entry>> load() async {
    final items = <_Entry>[];
    final map = widget.map;
    if (map == null || widget.store is! DeviceReviewStore) {
      for (final school in map?.institutions ?? institutions) {
        for (final review in await widget.store.read(school.id)) {
          items.add((school: school, review: review));
        }
      }
      items.sort((a, b) => b.review.date.compareTo(a.review.date));
    } else {
      const limit = 100;
      for (var offset = 0; ; offset += limit) {
        final rows = await Supabase.instance.client
            .from('reviews')
            .select(
              'body,rating,created_at,kindergartens(${PublicMapData.recordColumns})',
            )
            .eq('author_id', widget.user.id)
            .order('created_at', ascending: false)
            .order('id')
            .range(offset, offset + limit - 1);
        for (final row in rows) {
          final school = map
              .withRecords([
                PublicMapData.disclosureFromRow(
                  row['kindergartens'] as Map<String, dynamic>,
                ),
              ])
              .institutions
              .single;
          items.add((
            school: school,
            review: Review(
              row['body'],
              DateTime.parse(row['created_at']).toLocal(),
              rating: row['rating'],
            ),
          ));
        }
        if (rows.length < limit) break;
      }
    }
    return items;
  }

  void reload() {
    final next = load();
    setState(() {
      pending = next;
    });
  }

  Future<void> open(Institution school, {bool reviews = true}) async {
    await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InstitutionSheet(
        institution: school,
        store: widget.store,
        catalog: widget.map?.institutions ?? institutions,
        openReviews: reviews,
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final email = widget.user.email?.trim() ?? '';
    final nickname = profileName(widget.user.userMetadata) ?? '보호자';
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: FutureBuilder<List<_Entry>>(
        future: pending,
        builder: (context, snapshot) {
          final entries = snapshot.data ?? [];
          final status = snapshot.hasError
              ? Column(
                  children: [
                    const Text('후기를 불러오지 못했어요.'),
                    TextButton(onPressed: reload, child: const Text('다시 불러오기')),
                  ],
                )
              : snapshot.connectionState != ConnectionState.done &&
                    entries.isEmpty
              ? const _ProfileSkeleton('나의 후기', review: true)
              : const Text('아직 작성한 후기가 없어요.');
          if (widget.showAll) {
            if (entries.isEmpty) return Center(child: status);
            return ListView.separated(
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) => reviewRow(entries[index]),
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
            children: [
              Material(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(17),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  leading: ProfileAvatar(user: widget.user, size: 44),
                  title: Text(
                    nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: email.isEmpty
                      ? null
                      : Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  trailing: profileChevron(context, semanticLabel: '프로필 수정'),
                  onTap: () => showProfileSheet(context, widget.user),
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<SharedPreferences>(
                future: SchoolFavorites.instance.ready,
                builder: (context, prefsSnapshot) => ListenableBuilder(
                  listenable: SchoolFavorites.instance,
                  builder: (_, _) {
                    final prefs = prefsSnapshot.data;
                    final schools = prefs == null
                        ? <Institution>[]
                        : SchoolFavorites.instance.schools(
                            prefs,
                            widget.user.id,
                            widget.map,
                          );
                    final profile = widget;
                    final openList = prefs == null
                        ? null
                        : () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => _FavoritesScreen(
                                userId: profile.user.id,
                                prefs: prefs,
                                map: profile.map,
                                store: profile.store,
                              ),
                            ),
                          );
                    return _ProfileSection(
                      title: '찜한 유치원',
                      titleStyle: _favoritesHeading(context, 24),
                      onMore: schools.length > 3 ? openList : null,
                      rows: [
                        if (schools.isEmpty)
                          prefsSnapshot.hasError
                              ? const Text('찜 목록을 불러오지 못했어요.')
                              : prefs == null
                              ? const _ProfileSkeleton('찜한 유치원')
                              : const Text('아직 찜한 유치원이 없어요.'),
                        for (final school in schools.take(3))
                          _FavoriteSchoolRow(
                            school: school,
                            onTap: () => open(school, reviews: false),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _ProfileSection(
                title: '나의 후기',
                titleStyle: _favoritesHeading(context, 24),
                onMore: entries.length > 3 ? openAllReviews : null,
                rows: [
                  if (entries.isEmpty) status,
                  for (final entry in entries.take(3)) reviewRow(entry),
                ],
              ),
              const SizedBox(height: 12),
              const _MyPosts(),
              const SizedBox(height: 12),
              Material(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(17),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  leading: const Icon(Icons.chat_outlined),
                  title: const Text(
                    '의견 보내기',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('운영자에게만 전달돼요.'),
                  trailing: profileChevron(context),
                  onTap: () => openFeedback(context, widget.user.id),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> openAllReviews() async {
    final auth = Supabase.instance.client.auth;
    final profile = widget;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
          appBar: profileAppBar(context, '나의 후기'),
          body: StreamBuilder<AuthState>(
            stream: auth.onAuthStateChange,
            builder: (_, _) => auth.currentUser?.id == profile.user.id
                ? _MyReviews(
                    user: profile.user,
                    store: profile.store,
                    map: profile.map,
                    showAll: true,
                  )
                : const Center(child: Text('로그인이 필요해요.')),
          ),
        ),
      ),
    );
    if (mounted) reload();
  }

  Widget reviewRow(_Entry entry) {
    final review = entry.review;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final date = review.date;
    return InkWell(
      onTap: () => open(entry.school),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.school.name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${date.month.toString().padLeft(2, "0")}. ${date.day.toString().padLeft(2, "0")}.',
                  style: TextStyle(color: muted),
                ),
                profileChevron(context),
              ],
            ),
            if (review.rating != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.star_rounded, color: brandYellow, size: 19),
                  const SizedBox(width: 4),
                  Text(
                    review.rating!.toStringAsFixed(1),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              review.body,
              maxLines: widget.showAll ? null : 2,
              overflow: widget.showAll ? null : TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 15, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyPosts extends StatefulWidget {
  const _MyPosts({this.showAll = false});
  final bool showAll;

  @override
  State<_MyPosts> createState() => _MyPostsState();
}

class _MyPostsState extends State<_MyPosts> {
  final api = SupabaseCommunityApi();
  late Future<List<CommunityPost>> pending = api.myPosts(
    preview: !widget.showAll,
  );

  void reload() {
    final request = api.myPosts(preview: !widget.showAll);
    setState(() {
      pending = request;
    });
  }

  static const heading = '내가 작성한 게시글';

  Future<void> open([CommunityPost? post]) async {
    final auth = Supabase.instance.client.auth;
    final owner = api.currentUserId;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (detail) => StreamBuilder<AuthState>(
          stream: auth.onAuthStateChange,
          builder: (_, _) {
            if (owner == null || auth.currentUser?.id != owner) {
              return const Scaffold(body: Center(child: Text('로그인이 필요해요.')));
            }
            if (post != null) {
              return PostDetailScreen(
                api: api,
                post: post,
                ensureWriter: () => ensurePostWriter(api, detail, post),
                signIn: signInWithSupabase,
              );
            }
            return Scaffold(
              backgroundColor: Theme.of(detail).colorScheme.surfaceContainerLow,
              appBar: profileAppBar(
                detail,
                heading,
                titleStyle: _favoritesHeading(detail, 28),
              ),
              body: const SafeArea(child: _MyPosts(showAll: true)),
            );
          },
        ),
      ),
    );
    if (mounted) reload();
  }

  Widget row(CommunityPost post) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      post.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
    ),
    subtitle: Text(
      '${post.dong} · ${timeAgo(post.createdAt)} · 댓글 ${post.comments}',
    ),
    trailing: profileChevron(context),
    onTap: () => open(post),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CommunityPost>>(
    future: pending,
    builder: (_, snapshot) {
      final posts = snapshot.data ?? const <CommunityPost>[];
      final status = snapshot.hasError
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('게시글을 불러오지 못했어요.'),
                TextButton(onPressed: reload, child: const Text('다시 불러오기')),
              ],
            )
          : snapshot.connectionState != ConnectionState.done
          ? const _ProfileSkeleton(heading)
          : const Text('아직 작성한 게시글이 없어요.');
      if (widget.showAll) {
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            _ProfileSection(
              rows: [if (posts.isEmpty) status, ...posts.map(row)],
            ),
          ],
        );
      }
      return _ProfileSection(
        title: heading,
        titleStyle: _favoritesHeading(context, 24),
        onMore: posts.length > 3 ? open : null,
        rows: [if (posts.isEmpty) status, ...posts.take(3).map(row)],
      );
    },
  );
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton(this.title, {this.review = false});

  final String title;
  final bool review;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double fraction, double height) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );

    return Semantics(
      label: '$title 불러오는 중',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 17),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: bar(i == 0 ? .58 : .44, 16)),
                      if (review) SizedBox(width: 48, child: bar(1, 12)),
                      const SizedBox(width: 8),
                      SizedBox(width: 14, child: bar(1, 14)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (review) ...[
                    bar(.15, 14),
                    const SizedBox(height: 12),
                    bar(.96, 12),
                    const SizedBox(height: 8),
                  ],
                  bar(i == 0 ? .78 : .64, 12),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    this.title,
    required this.rows,
    this.onMore,
    this.titleStyle,
  });
  final String? title;
  final List<Widget> rows;
  final TextStyle? titleStyle;
  final VoidCallback? onMore;
  @override
  Widget build(BuildContext context) {
    final heading = title == null
        ? null
        : Text(
            title!,
            style:
                titleStyle ??
                const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(17),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(19, 20, 19, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heading != null) ...[heading, const SizedBox(height: 12)],
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              rows[i],
            ],
            if (onMore != null) ...[
              const Divider(height: 1),
              TextButton(
                onPressed: onMore,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('더보기'),
                    SizedBox(width: 4),
                    Icon(Icons.expand_more, size: 18),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FavoriteSchoolRow extends StatelessWidget {
  const _FavoriteSchoolRow({required this.school, required this.onTap});
  final Institution school;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      school.name,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
    ),
    subtitle: Text('${school.operator} · ${school.fullAddress}'),
    trailing: profileChevron(context),
    onTap: onTap,
  );
}

class _FavoritesScreen extends StatelessWidget {
  const _FavoritesScreen({
    required this.userId,
    required this.prefs,
    required this.map,
    required this.store,
  });
  final String userId;
  final SharedPreferences prefs;
  final PublicMapData? map;
  final ReviewStore store;
  @override
  Widget build(BuildContext context) {
    final favorites = SchoolFavorites.instance;
    final auth = Supabase.instance.client.auth;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      appBar: profileAppBar(
        context,
        '찜한 유치원',
        titleStyle: _favoritesHeading(context, 28),
      ),
      body: SafeArea(
        child: StreamBuilder<AuthState>(
          stream: auth.onAuthStateChange,
          builder: (context, _) {
            if (auth.currentUser?.id != userId) {
              return const Center(child: Text('로그인이 필요해요.'));
            }
            return ListenableBuilder(
              listenable: favorites,
              builder: (context, _) {
                final items = favorites.schools(prefs, userId, map);
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _ProfileSection(
                      rows: [
                        if (items.isEmpty) const Text('아직 찜한 유치원이 없어요.'),
                        for (final school in items)
                          _FavoriteSchoolRow(
                            school: school,
                            onTap: () => showAppSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => InstitutionSheet(
                                institution: school,
                                store: store,
                                catalog: map?.institutions ?? institutions,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

Future<void> openPushPost(String owner, String postId, String commentId) async {
  final api = SupabaseCommunityApi();
  final auth = Supabase.instance.client.auth;
  try {
    final post = await api.postById(postId);
    if (api.currentUserId != owner) return;
    if (post == null) {
      communityPush.messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('더 이상 볼 수 없는 글이에요.')),
      );
      return;
    }
    await communityPush.navigator.currentState?.push<void>(
      MaterialPageRoute(
        builder: (detail) => StreamBuilder<AuthState>(
          stream: auth.onAuthStateChange,
          builder: (_, _) => api.currentUserId != owner
              ? Scaffold(
                  appBar: AppBar(),
                  body: const Center(child: Text('로그인이 필요해요.')),
                )
              : PostDetailScreen(
                  api: api,
                  post: post,
                  focusCommentId: commentId,
                  ensureWriter: () => ensurePostWriter(api, detail, post),
                  signIn: signInWithSupabase,
                ),
        ),
      ),
    );
  } catch (_) {
    communityPush.messenger.currentState?.showSnackBar(
      const SnackBar(content: Text('글을 불러오지 못했어요.')),
    );
  }
}

Future<Neighborhood?> ensurePostWriter(
  SupabaseCommunityApi api,
  BuildContext detail,
  CommunityPost post,
) async {
  try {
    final mine = await api.myNeighborhoods();
    for (final area in mine) {
      if (area.community.id == post.communityId) return area;
    }
    final community = await api.communityById(post.communityId);
    if (!detail.mounted || community == null) return null;
    return await verifyCurrentLocation(
      detail,
      CommunityServices(api: api),
      reason: VerifyReason.write,
      wanted: community,
    );
  } catch (_) {
    if (detail.mounted) {
      ScaffoldMessenger.of(detail).showSnackBar(
        const SnackBar(content: Text('동네를 확인하지 못했어요. 다시 시도해 주세요.')),
      );
    }
    return null;
  }
}
