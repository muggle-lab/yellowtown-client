import 'package:flutter/material.dart';

import '../app_sheet.dart';
import '../catalog.dart';
import '../highlight_message.dart';
import 'community_data.dart';
import 'community_picker.dart';
import 'community_widgets.dart';
import 'neighborhood_settings_sheet.dart';
import 'neighborhood_verification.dart';
import 'post_detail.dart';
import 'post_editor.dart';
import 'stories_entry_card.dart';

/// 동네이야기: the city community feed.
///
/// Reading is open. Before the user verifies, the feed opens on the
/// community around their current location; writing, commenting and
/// reacting ask for verification first (시안 B).
class NeighborhoodStoriesScreen extends StatefulWidget {
  const NeighborhoodStoriesScreen({
    super.key,
    required this.services,
    this.question,
  });
  final CommunityServices services;

  /// A question picked on the home card. When the user can write in the
  /// community that opens (verified there, or standing in it), a post with
  /// this question starts right away.
  final SuggestedQuestion? question;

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
      _locateHere();
      await _open(_mine.first.community);
      return _askQuestion();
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
        await _open(area.community);
        await _askQuestion();
      case UnmappedArea():
        await showUnmappedAreaSheet(context, widget.services, area);
      case null:
    }
  }

  /// Starts the home card's question once, if the user can write here.
  Future<void> _askQuestion() async {
    final question = widget.question;
    if (question == null || _asked || !mounted) return;
    _asked = true;
    final here = _here?.community == _community;
    if (_verifiedHere != null || here) await _write(question);
  }

  bool _asked = false;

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
    if (picked == null || !mounted) return;
    _locateHere();
    await _open(picked);
  }

  /// Opens [community] from anywhere above the feed, e.g. a post's
  /// comment box, closing those screens first.
  Future<void> _goTo(Community community) async {
    final feed = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == feed);
    await _open(community);
  }

  bool _locatingHere = false;

  /// Finds the community the user stands in, without asking anything, so
  /// the banner can say why another community cannot be verified here.
  Future<void> _locateHere() async {
    if (_here != null || _locatingHere) return;
    _locatingHere = true;
    try {
      final fix = await widget.services.locate();
      if (fix case GotLocation(:final position)) {
        final area = await _api.lookup(position);
        if (area is LocatedArea && mounted) setState(() => _here = area);
      }
    } catch (_) {
      // The banner falls back to "이 동네에 있다면…".
    } finally {
      _locatingHere = false;
    }
  }

  /// Verifies the current location.
  ///
  /// With [forScreen], only the community on screen can be verified: when
  /// the user stands elsewhere a sheet says so and may open their own
  /// community, without verifying. Without it (동네 추가) the current
  /// location is verified wherever it is and the feed moves there.
  Future<Neighborhood?> _verify(
    VerifyReason reason, {
    bool forScreen = true,
  }) async {
    final shown = _community;
    final verified = await verifyCurrentLocation(
      context,
      widget.services,
      reason: reason,
      wanted: forScreen ? shown : null,
      onBrowse: _browse,
      onGoTo: _goTo,
      onLocated: (area) {
        if (mounted) setState(() => _here = area);
      },
    );
    if (verified == null || !mounted) return null;
    await _reloadMine();
    if (!mounted) return null;
    if (verified.community != shown) {
      await _open(verified.community);
      return null;
    }
    return verified;
  }

  /// The user's neighborhood in this community, verifying first if needed.
  Future<Neighborhood?> _ensureWriter() async =>
      _verifiedHere ?? await _verify(VerifyReason.write);

  Future<void> _write([SuggestedQuestion? question]) async {
    final author = await _ensureWriter();
    if (author == null || !mounted) return;
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PostEditor(
          api: _api,
          author: author,
          initialTitle: question?.text,
          initialTopic: question?.topic,
        ),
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

  Future<void> _showSettings() async {
    final nearby = _here != null && _here!.community == _community;
    final choice = await showAppSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => NeighborhoodSettingsSheet(
        api: _api,
        mine: _mine,
        current: _community,
        nearbyDong: _verifiedHere == null && nearby ? _here!.dong : null,
      ),
    );
    if (!mounted) return;
    await _reloadMine();
    if (!mounted) return;
    switch (choice) {
      case Community():
        if (choice != _community) await _open(choice);
      case NeighborhoodSettingsAction.add:
        await _verify(VerifyReason.add, forScreen: false);
      case NeighborhoodSettingsAction.browse:
        await _browse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = _community;
    if (_starting) {
      return Scaffold(
        // 어느 커뮤니티를 열지 정해지기 전에는 제목을 비워 둔다.
        appBar: AppBar(),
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
    final elsewhere = _here != null && !nearby;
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
          onTap: _showSettings,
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
      // 지금 위치가 다른 시라 여기서는 인증할 수 없으면 글쓰기 버튼을 숨긴다.
      floatingActionButton: verified == null && elsewhere
          ? null
          : FloatingActionButton.extended(
              key: const Key('write-post'),
              heroTag: 'write-post',
              backgroundColor: brandYellow,
              foregroundColor: onBrandYellow,
              shape: const StadiumBorder(),
              onPressed: _write,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                '글쓰기',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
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
                      icon: nearby ? Icons.location_on_rounded : null,
                      title: nearby
                          ? '${_here!.dong} 근처예요'
                          : '${josa(community.name, '을', '를')} 둘러보는 중이에요',
                      message: nearby
                          ? '인증하면 글과 댓글을 쓸 수 있어요.'
                          : elsewhere
                          ? '지금 위치는 ${josa(_here!.dong, '이라', '라')} '
                                '${community.name}에는 글을 쓸 수 없어요.'
                          : '이 동네에 있다면 인증하고 글을 쓸 수 있어요.',
                      // 지금 위치가 다른 시면 여기서는 인증할 수 없으므로 버튼을 두지 않는다.
                      action: elsewhere ? null : '인증',
                      onTap: elsewhere ? null : () => _verify(VerifyReason.add),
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
