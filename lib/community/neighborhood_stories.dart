import 'parenting_debate.dart';
import 'supabase_community_api.dart';
import 'community_push.dart';
import 'package:flutter/material.dart';

import '../app_sheet.dart';
import '../catalog.dart';
import '../highlight_message.dart';
import 'community_data.dart';
import 'community_map.dart';
import 'community_widgets.dart';
import 'neighborhood_settings_sheet.dart';
import 'neighborhood_verification.dart';
import 'post_detail.dart';
import 'post_editor.dart';

/// 동네이야기: the city community feed.
///
/// Shows the user's verified neighborhoods and, before verifying, the
/// community around their current location. Other communities cannot be
/// browsed. Without location permission only a permission screen shows.
class NeighborhoodStoriesScreen extends StatefulWidget {
  const NeighborhoodStoriesScreen({
    super.key,
    required this.services,
    this.active = true,
  });
  final CommunityServices services;

  /// 홈 탭으로 쓸 때 지금 보이는 탭인지 여부. 다시 보이면 새로 불러온다.
  final bool active;

  @override
  State<NeighborhoodStoriesScreen> createState() =>
      _NeighborhoodStoriesScreenState();
}

enum _Gate { denied, failed, unmapped }

class _NeighborhoodStoriesScreenState extends State<NeighborhoodStoriesScreen>
    with WidgetsBindingObserver {
  CommunityApi get _api => widget.services.api;

  bool _starting = true;

  /// Why no community can be shown, when none is open.
  _Gate? _gate;
  UnmappedArea? _unmapped;
  Community? _community;
  LocatedArea? _here;
  List<Neighborhood> _mine = const [];

  List<CommunityPost>? _posts;
  bool _postsFailed = false;
  String? _district;

  /// 토론 카드와 첫 글 목록이 모두 준비되기 전에는 빈 화면을 둔다.
  /// 한 번 보여준 뒤에는 동네를 바꿔도 토론 카드를 가리지 않는다.
  late bool _debateReady = _api is! SupabaseCommunityApi;
  bool _revealed = false;

  void _revealWhenReady() {
    if (_revealed || !_debateReady) return;
    if (_posts == null && !_postsFailed) return;
    setState(() => _revealed = true);
  }

  void _onDebateReady() {
    _debateReady = true;
    _revealWhenReady();
  }

  Neighborhood? get _verifiedHere =>
      _mine.where((n) => n.community == _community).firstOrNull;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(NeighborhoodStoriesScreen old) {
    super.didUpdateWidget(old);
    if (old.active || !widget.active || _starting) return;
    _community == null ? _start() : _loadPosts();
  }

  // 설정 앱에서 위치 권한을 켜고 돌아오면 다시 확인한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _gate == _Gate.denied) {
      _start();
    }
  }

  Future<void> _reloadMine() async {
    try {
      final mine = await _api.myNeighborhoods();
      if (mounted) setState(() => _mine = mine);
    } catch (_) {}
  }

  bool _locating = false;

  /// Checks the location first. Without permission only the permission
  /// screen shows, even for users with verified neighborhoods.
  Future<void> _start() async {
    if (_locating) return;
    _locating = true;
    final bool denied;
    try {
      denied = await _locateAndOpen();
    } finally {
      _locating = false;
    }
    if (!denied || !mounted) return;
    // 위치 권한이 없으면 시트로 알리고, 취소하면 이 화면을 닫는다.
    // 시트 뒤에는 로딩 대신 권한 안내 화면을 둔다.
    _showGate(_Gate.denied);
    if (await showLocationPermissionSheet(context)) {
      if (mounted) await _start();
      return;
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  /// Returns true when location permission is missing.
  Future<bool> _locateAndOpen() async {
    {
      if (!_starting) {
        setState(() {
          _starting = true;
          _gate = null;
        });
      }
      await _reloadMine();
      if (!mounted) return false;
      final fix = await widget.services.locate();
      if (!mounted) return false;
      AreaLookup? area;
      if (fix case GotLocation(:final position)) {
        try {
          area = await _api.lookup(position);
        } catch (_) {}
        if (!mounted) return false;
      }
      if (fix is LocationDenied) return true;
      if (area is LocatedArea) _here = area;
      final here = _here?.community;
      final open =
          _mine.where((n) => n.community == here).firstOrNull?.community ??
          _mine.firstOrNull?.community ??
          here;
      if (open == null) {
        if (area is UnmappedArea) _unmapped = area;
        _showGate(area is UnmappedArea ? _Gate.unmapped : _Gate.failed);
        return false;
      }
      setState(() => _starting = false);
      await _open(open);

      return false;
    }
  }

  void _showGate(_Gate gate) => setState(() {
    _starting = false;
    _gate = gate;
    _community = null;
    _debateReady = _api is! SupabaseCommunityApi;
    _revealed = false;
  });

  Future<void> _open(Community community) async {
    setState(() {
      _community = community;
      _posts = null;
      _postsFailed = false;
      _district = null;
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
        _revealWhenReady();
      }
    } catch (_) {
      if (mounted && community == _community) {
        setState(() => _postsFailed = true);
        _revealWhenReady();
      }
    }
  }

  /// Opens [community] from anywhere above the feed, e.g. a post's
  /// comment box, closing those screens first.
  Future<void> _goTo(Community community) async {
    final feed = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == feed);
    await _open(community);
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

  Future<void> _write() async {
    final author = await _ensureWriter();
    if (author == null || !mounted) return;
    final created = await Navigator.of(context).push<CommunityPost>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PostEditor(api: _api, author: author),
      ),
    );
    if (created != null && mounted) {
      await _loadPosts();
      if (mounted) await communityPush.sync(afterWrite: true);
    }
  }

  Future<void> _openPost(CommunityPost post) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PostDetailScreen(
          api: _api,
          post: post,
          verified: _verifiedHere,
          ensureWriter: _ensureWriter,
          signIn: widget.services.signIn,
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
    }
    if (!mounted) return;
    // 보고 있던 동네를 지웠으면 남은 내 동네나 지금 위치 동네로 옮긴다.
    final current = _community;
    if (current != null &&
        _verifiedHere == null &&
        _here?.community != current) {
      final next = _mine.firstOrNull?.community ?? _here?.community;
      if (next != null) {
        await _open(next);
      } else {
        _showGate(_Gate.failed);
      }
    }
  }

  Future<void> _requestAlert(UnmappedArea area) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await widget.services.signIn(context)) return;
    try {
      await _api.requestAreaAlert(area);
      messenger.showSnackBar(const SnackBar(content: Text('준비되면 알려드릴게요.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('알림을 신청하지 못했어요.')));
    }
  }

  Widget _gateView() {
    final unmapped = _unmapped;
    return switch (_gate) {
      _Gate.unmapped when unmapped != null => _GateView(
        icon: Icons.construction_rounded,
        title: '이 지역은 아직 준비 중이에요',
        message:
            '${josa(unmapped.areaName, '은', '는')} 최근 행정구역이 바뀐 곳이라 '
            '커뮤니티를 연결하고 있어요. 준비되면 알림으로 알려드릴게요.',
        action: '알림 받기',
        onAction: () => _requestAlert(unmapped),
      ),
      _Gate.denied => _GateView(
        icon: Icons.location_off_outlined,
        title: '위치 권한이 꺼져 있어요',
        message:
            '동네 이야기는 지금 위치로 동네를 확인해서 보여줘요.\n'
            '위치 권한을 켜면 바로 볼 수 있어요.',
        action: '설정에서 위치 권한 켜기',
        onAction: () async {
          await openLocationSettings(context);
          if (mounted) await _start();
        },
      ),
      _ => _GateView(
        icon: Icons.location_searching_rounded,
        title: '현재 위치를 확인하지 못했어요',
        message: '잠시 후 다시 시도해 주세요.',
        action: '다시 시도',
        onAction: _start,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final community = _community;
    if (_starting) {
      // 어느 커뮤니티를 열지 정해지기 전에는 제목을 비워 둔다.
      return Scaffold(appBar: AppBar());
    }
    if (community == null) {
      final showDebate = _api is SupabaseCommunityApi && _gate != _Gate.denied;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: showDebate ? _debateBackground(context) : null,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            '동네 이야기',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ),
        floatingActionButton: showCommunityMap
            ? const CommunityMapButton()
            : null,
        body: showDebate
            ? CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _DebateSection(
                      child: ParentingDebate(signIn: widget.services.signIn),
                    ),
                  ),
                  SliverFillRemaining(hasScrollBody: false, child: _gateView()),
                ],
              )
            : _gateView(),
      );
    }
    final verified = _verifiedHere;
    final nearby = _here?.community == community;
    final tag = verified == null && nearby ? '근처' : null;
    return Scaffold(
      appBar: AppBar(
        // 홈 탭에서는 뒤로 가기가 없어 제목을 왼쪽에 맞춘다.
        centerTitle: Navigator.of(context).canPop() ? null : false,
        titleSpacing: Navigator.of(context).canPop() ? 0 : 12,
        backgroundColor: _revealed && _api is SupabaseCommunityApi
            ? _debateBackground(context)
            : Theme.of(context).colorScheme.surface,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: !_revealed
            ? null
            : InkWell(
                key: const Key('community-switcher'),
                borderRadius: BorderRadius.circular(8),
                onTap: _showSettings,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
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
                              color: slateBlue,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
      // 인증하지 않았고 지금 위치 동네도 아니면(위치가 바뀐 경우) 글쓰기 버튼을 숨긴다.
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButton: !_revealed
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (showCommunityMap)
                  CommunityMapButton(communityId: community.id),
                if (verified != null || nearby) ...[
                  if (showCommunityMap) const SizedBox(height: 10),
                  ElevatedButton.icon(
                    key: const Key('write-post'),
                    onPressed: _write,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xff232e3d),
                      surfaceTintColor: Colors.transparent,
                      shadowColor: Colors.black38,
                      minimumSize: const Size(0, 56),
                      padding: const EdgeInsets.only(left: 8, right: 20),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      shape: const StadiumBorder(),
                      animationDuration: Duration.zero,
                      splashFactory: NoSplash.splashFactory,
                    ).copyWith(elevation: const WidgetStatePropertyAll(6)),
                    icon: const CircleAvatar(
                      radius: 20,
                      backgroundColor: brandYellow,
                      foregroundColor: onBrandYellow,
                      child: Icon(Icons.edit_rounded, size: 20),
                    ),
                    label: const Text(
                      '글쓰기',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
      // 숨긴 동안에도 토론 카드가 불러오기를 시작하도록 상태는 유지한다.
      body: Visibility(
        visible: _revealed,
        maintainState: true,
        child: RefreshIndicator(
          color: slateBlue,
          strokeWidth: 2.5,
          onRefresh: _loadPosts,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (_api is SupabaseCommunityApi)
                SliverToBoxAdapter(
                  child: _DebateSection(
                    child: ParentingDebate(
                      signIn: widget.services.signIn,
                      onReady: _onDebateReady,
                    ),
                  ),
                ),
              if (community.hasDistricts)
                SliverList.list(
                  children: [
                    if (_api is! SupabaseCommunityApi)
                      const SizedBox(height: 6),
                    PillRow(
                      children: [
                        Pill(
                          label: '전체',
                          selected: _district == null,
                          onTap: () => setState(() => _district = null),
                        ),
                        for (final d in community.districts)
                          Pill(
                            label: d,
                            selected: _district == d,
                            onTap: () => setState(
                              () => _district = _district == d ? null : d,
                            ),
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
      ),
    );
  }

  /// Fills the space under the filters and centers [child] in it, above
  /// the 글쓰기 button.
  Widget _centered(Widget child) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        96 + MediaQuery.paddingOf(context).bottom,
      ),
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
      return const [];
    }
    final shown = posts
        .where((p) => _district == null || p.district == _district)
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
        padding: EdgeInsets.only(
          bottom:
              (showCommunityMap ? 144 : 96) +
              MediaQuery.paddingOf(context).bottom,
        ),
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

Color _debateBackground(BuildContext context) =>
    Theme.of(context).colorScheme.surfaceContainerLow;

/// 토론 영역의 회색 배경. 아래쪽에 글 목록 시트의 둥근 윗부분을 함께 그린다.
class _DebateSection extends StatelessWidget {
  const _DebateSection({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final background = _debateBackground(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 당겨서 새로고침할 때 드러나는 윗부분도 회색으로 잇는다.
        Positioned(
          top: -1000,
          left: 0,
          right: 0,
          height: 1001,
          child: ColoredBox(color: background),
        ),
        ColoredBox(
          color: background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              child,
              Container(
                height: 24,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PostTile extends StatelessWidget {
  const _PostTile({required this.post, required this.onTap});
  final CommunityPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 96),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          post.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 5, bottom: 16),
                          child: Text(
                            post.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          post.dong,
                          style: const TextStyle(
                            fontSize: 13,
                            color: slateBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (post.photos.isNotEmpty) ...[
                  const SizedBox(width: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      children: [
                        Image(
                          image: post.photos.first,
                          width: 96,
                          height: 96,
                          fit: BoxFit.cover,
                        ),
                        if (post.photos.length > 1)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: const ShapeDecoration(
                                color: Colors.black54,
                                shape: StadiumBorder(),
                              ),
                              child: Text(
                                '+${post.photos.length - 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  post.liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19,
                  color: post.liked ? brandYellow : colors.onSurface,
                ),
                const SizedBox(width: 6),
                Text('${post.likes}', semanticsLabel: '좋아요 ${post.likes}개'),
                const SizedBox(width: 16),
                Icon(Icons.chat_outlined, size: 19, color: colors.onSurface),
                const SizedBox(width: 6),
                Text(
                  '${post.comments}',
                  semanticsLabel: '댓글 ${post.comments}개',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen notice shown when no community can be opened.
class _GateView extends StatelessWidget {
  const _GateView({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        icon,
                        size: 34,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FilledButton(
              key: const Key('gate-action'),
              onPressed: onAction,
              child: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}
