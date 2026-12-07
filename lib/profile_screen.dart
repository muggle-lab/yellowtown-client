import 'nickname_sheet.dart';
import 'profile_avatar.dart';
import 'profile_name.dart';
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

AppBar _profileAppBar(
  BuildContext context,
  String title, {
  TextStyle? titleStyle,
}) {
  return AppBar(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
    centerTitle: false,
    title: Text(
      title,
      style:
          titleStyle ??
          const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
    ),
  );
}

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
          appBar: _profileAppBar(context, '내 프로필'),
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
            .select('body,rating,created_at,kindergartens(disclosure)')
            .eq('author_id', widget.user.id)
            .order('created_at', ascending: false)
            .order('id')
            .range(offset, offset + limit - 1);
        for (final row in rows) {
          final school = map
              .withRecords([
                row['kindergartens']['disclosure'] as Map<String, dynamic>,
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
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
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
    return SafeArea(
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
              ? const Center(child: CircularProgressIndicator())
              : const Text('아직 작성한 후기가 없어요.');
          if (widget.showAll) {
            if (entries.isEmpty) return Center(child: status);
            return ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) => reviewRow(entries[index]),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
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
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          nickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '닉네임 편집',
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(48),
                          alignment: AlignmentDirectional.centerStart,
                          padding: const EdgeInsetsDirectional.only(start: 8),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        color: theme.colorScheme.onSurfaceVariant,
                        onPressed: () =>
                            showNicknameSheet(context, widget.user),
                      ),
                    ],
                  ),
                  subtitle: email.isEmpty
                      ? null
                      : Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    semanticLabel: '계정 관리',
                  ),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const AccountScreen()),
                  ),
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
                      onTitleTap: openList,
                      onMore: schools.length > 3 ? openList : null,
                      rows: [
                        if (schools.isEmpty)
                          prefsSnapshot.hasError
                              ? const Text('찜 목록을 불러오지 못했어요.')
                              : prefs == null
                              ? const Center(child: CircularProgressIndicator())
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
          appBar: _profileAppBar(context, '나의 후기'),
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
                Icon(Icons.chevron_right, size: 20, color: muted),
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

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    this.title,
    required this.rows,
    this.onMore,
    this.onTitleTap,
    this.titleStyle,
  });
  final String? title;
  final List<Widget> rows;
  final TextStyle? titleStyle;
  final VoidCallback? onMore, onTitleTap;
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
            if (heading != null) ...[
              onTitleTap == null
                  ? heading
                  : InkWell(onTap: onTitleTap, child: heading),
              const SizedBox(height: 12),
            ],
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
    trailing: const Icon(Icons.chevron_right),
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
      appBar: _profileAppBar(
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
                            onTap: () => showModalBottomSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              showDragHandle: true,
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
