import 'package:flutter/material.dart';

import '../app_sheet.dart';
import '../catalog.dart';
import '../highlight_message.dart';
import 'community_data.dart';
import 'community_picker.dart';
import 'community_widgets.dart';
import 'my_neighborhoods.dart';
import 'neighborhood_verification.dart';
import 'post_detail.dart';
import 'post_editor.dart';

/// 동네이야기: the city community feed.
///
/// Reading is open. Before the user verifies, the feed opens on the
/// community around their current location; writing, commenting and
/// reacting ask for verification first (시안 B).
class NeighborhoodStoriesScreen extends StatefulWidget {
  const NeighborhoodStoriesScreen({super.key, required this.services});
  final CommunityServices services;

  @override
  State<NeighborhoodStoriesScreen> createState() =>
      _NeighborhoodStoriesScreenState();
}

class _NeighborhoodStoriesScreenState extends State<NeighborhoodStoriesScreen> {
  CommunityApi get _api => widget.services.api;

  bool _starting = true;
  PickerReason _pickerReason = PickerReason.browse;
  Community? _community;
  LocatedArea? _here;
  List<Neighborhood> _mine = const [];

  List<CommunityPost>? _posts;
  bool _postsFailed = false;
  String? _district;
  String? _topic;

  Neighborhood? get _verifiedHere =>
      _mine.where((n) => n.community == _community).firstOrNull;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _reloadMine() async {
    try {
      final mine = await _api.myNeighborhoods();
      if (mounted) setState(() => _mine = mine);
    } catch (_) {}
  }

  Future<void> _start() async {
    await _reloadMine();
    if (!mounted) return;
    if (_mine.isNotEmpty) {
      _starting = false;
      return _open(_mine.first.community);
    }
    final fix = await widget.services.locate();
    if (!mounted) return;
    AreaLookup? area;
    if (fix case GotLocation(:final position)) {
      try {
        area = await _api.lookup(position);
      } catch (_) {}
      if (!mounted) return;
    }
    setState(() {
      _starting = false;
      _pickerReason = switch (fix) {
        LocationDenied() => PickerReason.denied,
        _ when area is UnmappedArea => PickerReason.unmapped,
        _ => PickerReason.failed,
      };
    });
    switch (area) {
      case LocatedArea():
        _here = area;
        _open(area.community);
      case UnmappedArea():
        await showUnmappedAreaSheet(context, widget.services, area);
      case null:
    }
  }

  Future<void> _open(Community community) async {
    setState(() {
      _community = community;
      _posts = null;
      _postsFailed = false;
      _district = null;
      _topic = null;
    });
    await _loadPosts();
  }

  Future<void> _loadPosts() async {
    final community = _community;
    if (community == null) return;
    try {
      final posts = await _api.posts(community);
      if (mounted && community == _community) {
        setState(() {
          _posts = posts;
          _postsFailed = false;
        });
      }
    } catch (_) {
      if (mounted && community == _community) {
        setState(() => _postsFailed = true);
      }
    }
  }

  Future<void> _browse() async {
    final picked = await Navigator.of(context).push<Community>(
      MaterialPageRoute(builder: (_) => CommunityPickerScreen(api: _api)),
    );
    if (picked != null && mounted) await _open(picked);
  }

  /// Verifies the current location. Moves to the verified community when
  /// it differs from the one on screen and then returns null.
  Future<Neighborhood?> _verify(VerifyReason reason) async {
    final wanted = _community;
    final verified = await verifyCurrentLocation(
      context,
      widget.services,
      reason: reason,
      wanted: wanted,
      onBrowse: _browse,
    );
    if (verified == null || !mounted) return null;
    await _reloadMine();
    if (!mounted) return null;
    if (verified.community != wanted) {
      await _open(verified.community);
      return null;
    }
    return verified;
  }

  /// The user's neighborhood in this community, verifying first if needed.
  Future<Neighborhood?> _ensureWriter() async =>
      _verifiedHere ?? await _verify(VerifyReason.write);

  Future<void> _write() async {
    final author = await _ensureWriter();
    if (author == null || !mounted) return;
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PostEditor(api: _api, author: author),
      ),
    );
    if (created != null && mounted) await _loadPosts();
  }

  Future<void> _openPost(CommunityPost post) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          api: _api,
          post: post,
          verified: _verifiedHere,
          ensureWriter: _ensureWriter,
        ),
      ),
    );
    if (mounted) await _loadPosts();
  }

  Future<void> _manage() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MyNeighborhoodsScreen(services: widget.services),
      ),
    );
    if (!mounted) return;
    await _reloadMine();
  }

  Future<void> _showSwitcher() async {
    final choice = await showAppSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _Switcher(mine: _mine, current: _community),
    );
    if (!mounted) return;
    switch (choice) {
      case Community():
        await _open(choice);
      case _SwitcherAction.browse:
        await _browse();
      case _SwitcherAction.manage:
        await _manage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = _community;
    if (_starting) {
      return Scaffold(
        appBar: AppBar(title: const Text('동네이야기')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (community == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            '동네이야기',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        body: CommunityPicker(api: _api, reason: _pickerReason, onPick: _open),
      );
    }
    final verified = _verifiedHere;
    final nearby = _here?.community == community;
    final tag = verified != null
        ? null
        : nearby
        ? '근처'
        : '둘러보기';
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        surfaceTintColor: Colors.transparent,
        title: InkWell(
          key: const Key('community-switcher'),
          borderRadius: BorderRadius.circular(8),
          onTap: _showSwitcher,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    '동네 이야기 - ${community.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded),
                if (tag != null) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: noticeBackground,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: noticeAccent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('write-post'),
        heroTag: 'write-post',
        backgroundColor: brandYellow,
        foregroundColor: onBrandYellow,
        shape: const StadiumBorder(),
        onPressed: _write,
        icon: const Icon(Icons.add_rounded),
        label: const Text('글쓰기', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: RefreshIndicator(
        onRefresh: _loadPosts,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverList.list(
              children: [
                if (verified == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: NoticeCard(
                      key: const Key('verify-banner'),
                      icon: Icons.location_on_rounded,
                      title: nearby
                          ? '${_here!.dong} 근처예요'
                          : '${josa(community.name, '을', '를')} 둘러보는 중이에요',
                      message: nearby
                          ? '인증하면 글과 댓글을 쓸 수 있어요.'
                          : '이 동네에 있다면 인증하고 글을 쓸 수 있어요.',
                      action: '인증',
                      onTap: () => _verify(VerifyReason.add),
                    ),
                  )
                else
                  const SizedBox(height: 6),
                PillRow(
                  children: [
                    Pill(
                      label: '전체',
                      selected: _district == null && _topic == null,
                      onTap: () => setState(() {
                        _district = null;
                        _topic = null;
                      }),
                    ),
                    if (community.hasDistricts)
                      for (final d in community.districts)
                        Pill(
                          label: d,
                          selected: _district == d,
                          onTap: () => setState(
                            () => _district = _district == d ? null : d,
                          ),
                        ),
                    for (final t in postTopics)
                      Pill(
                        label: t,
                        selected: _topic == t,
                        onTap: () =>
                            setState(() => _topic = _topic == t ? null : t),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
            ..._feed(),
          ],
        ),
      ),
    );
  }

  /// Fills the space under the filters and centers [child] in it, above
  /// the 글쓰기 button.
  Widget _centered(Widget child) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
      child: Center(child: child),
    ),
  );

  List<Widget> _feed() {
    final posts = _posts;
    if (_postsFailed) {
      return [
        _centered(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('글을 불러오지 못했어요.'),
              TextButton(onPressed: _loadPosts, child: const Text('다시 시도')),
            ],
          ),
        ),
      ];
    }
    if (posts == null) {
      return [_centered(const CircularProgressIndicator())];
    }
    final shown = posts
        .where(
          (p) =>
              (_district == null || p.district == _district) &&
              (_topic == null || p.topic == _topic),
        )
        .toList();
    if (shown.isEmpty) {
      return [
        _centered(
          const HighlightMessage(
            highlight: '아직 글이 없어요',
            message: '첫 이야기를 남겨 보세요',
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.only(bottom: 96),
        sliver: SliverList.list(
          children: [
            for (final post in shown)
              _PostTile(post: post, onTap: () => _openPost(post)),
          ],
        ),
      ),
    ];
  }
}

class _PostTile extends StatelessWidget {
  const _PostTile({required this.post, required this.onTap});
  final CommunityPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final meta = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TopicTag(post.topic),
                  const SizedBox(height: 6),
                  Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    post.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      DongBadge(post.dong),
                      Text(' · ${timeAgo(post.createdAt)}', style: meta),
                      const Spacer(),
                      if (post.likes > 0) ...[
                        Icon(
                          Icons.favorite_border_rounded,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                        Text(' ${post.likes}', style: meta),
                        const SizedBox(width: 8),
                      ],
                      if (post.comments > 0) ...[
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                        Text(' ${post.comments}', style: meta),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (post.photos.isNotEmpty) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image(
                  image: post.photos.first,
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _SwitcherAction { browse, manage }

class _Switcher extends StatelessWidget {
  const _Switcher({required this.mine, required this.current});
  final List<Neighborhood> mine;
  final Community? current;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget row({
      required IconData icon,
      required String title,
      String? subtitle,
      Widget? trailing,
      required Object result,
      Key? key,
    }) => ListTile(
      key: key,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: trailing,
      onTap: () => Navigator.pop(context, result),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                '내 동네 (${mine.length}/$maxNeighborhoods)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
              ),
            ),
            if (mine.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text('아직 인증한 동네가 없어요.'),
              ),
            for (final n in mine)
              row(
                icon: Icons.location_on_rounded,
                title: n.community.name,
                subtitle: n.dong,
                trailing: n.community == current
                    ? const Icon(Icons.check_rounded, color: yellowText)
                    : null,
                result: n.community,
              ),
            const Divider(height: 16),
            row(
              key: const Key('browse-communities'),
              icon: Icons.visibility_outlined,
              title: '다른 동네 둘러보기',
              subtitle: '이사 갈 동네를 미리 볼 수 있어요',
              result: _SwitcherAction.browse,
            ),
            row(
              key: const Key('manage-neighborhoods'),
              icon: Icons.settings_outlined,
              title: '내 동네 관리',
              result: _SwitcherAction.manage,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
