import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../catalog.dart';
import '../profile_name.dart';
import '../profile_avatar.dart';
import 'community_widgets.dart';
import 'stories_skeleton.dart';
import 'community_push.dart';

String debateActivity(int count, DateTime? last, DateTime now) {
  if (last == null) return '댓글 0개';
  return '댓글 $count개 · 최근 댓글 ${timeAgo(last.toLocal(), now: now)}';
}

typedef _Row = Map<String, dynamic>;
const _label = '오늘의 육아 토론';

Duration untilNextDebate(DateTime serverTime) {
  final utc = serverTime.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day + 1).difference(utc);
}

class ParentingDebate extends StatefulWidget {
  const ParentingDebate({super.key, required this.signIn, this.onReady});
  final Future<bool> Function(BuildContext) signIn;

  /// 불러오기가 성공하든 실패하든 보여줄 내용이 정해지면 부른다.
  final VoidCallback? onReady;
  @override
  State<ParentingDebate> createState() => _ParentingDebateState();
}

class _ParentingDebateState extends State<ParentingDebate> {
  Timer? timer;
  late final AppLifecycleListener listener;
  List<_Row> topics = [];
  String? today;
  int request = 0;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    listener = AppLifecycleListener(onResume: load);
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    listener.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final token = ++request;
    timer?.cancel();
    try {
      final data = await Supabase.instance.client
          .from('parenting_schedule')
          .select()
          .single();
      if (!mounted || token != request) return;
      final delay = untilNextDebate(DateTime.parse(data['server_time']));
      timer = Timer(delay, load);
      setState(() {
        failed = false;
        topics = List<_Row>.from(data['topics'] ?? []);
        today = data['today'];
      });
      widget.onReady?.call();
    } catch (_) {
      if (!mounted || token != request) return;
      setState(() => failed = true);
      widget.onReady?.call();
      timer = Timer(const Duration(minutes: 1), load);
    }
  }

  Future<void> open(_Row topic) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Thread(topic: topic, signIn: widget.signIn),
      ),
    );
    if (mounted) load();
  }

  Future<void> history() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _DebateHistory(signIn: widget.signIn),
      ),
    );
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return TextButton(onPressed: load, child: const Text('육아 토론 다시 불러오기'));
    }
    if (today == null || topics.isEmpty) return const SizedBox.shrink();
    final current = topics.first['day'] == today;
    final colors = Theme.of(context).colorScheme;
    void participate() => open(topics.first);
    return Card(
      elevation: 3,
      shadowColor: const Color(0x28233044),
      surfaceTintColor: Colors.transparent,
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(21),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: current ? participate : history,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: brandYellow, width: 4),
                      ),
                    ),
                    child: Text(
                      _label,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (!current || topics.length > 1)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onSurfaceVariant,
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: history,
                      child: const Text(
                        '지난 토론  ›',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 48),
                ],
              ),
              if (current) ...[
                const SizedBox(height: 10),
                Text(
                  topics.first['title'],
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.38,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  "${(topics.first['intro'] as String).split('\n').last}\n전국의 보호자와 경험을 나눠보세요.",
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: participate,
                  style: FilledButton.styleFrom(
                    backgroundColor: brandYellow,
                    foregroundColor: onBrandYellow,
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: const Text(
                    '댓글 보고 의견 남기기  ›',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Thread extends StatefulWidget {
  const _Thread({required this.topic, required this.signIn, this.focusId});
  final String? focusId;
  final _Row topic;
  final Future<bool> Function(BuildContext) signIn;
  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  final db = Supabase.instance.client;
  final input = TextEditingController();
  final focus = FocusNode();
  int count = 0;
  late final AppLifecycleListener listener;

  String get day => widget.topic['day'];
  List<_Row> rows = [];
  bool busy = false, failed = false, loaded = false;
  int generation = 0;
  int limit = 50;
  _Row? reply;
  late final StreamSubscription<String> updates;
  ModalRoute<dynamic>? route;
  final target = GlobalKey();
  bool located = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    ActivePost.routes.remove(route);
    route = ModalRoute.of(context);
    if (route != null) ActivePost.routes[route!] = 'debate:$day';
  }

  @override
  void initState() {
    super.initState();
    updates = communityPush.updates.stream.listen((id) {
      if (mounted && route?.isCurrent == true && id == 'debate:$day') refresh();
    });
    listener = AppLifecycleListener(onResume: refresh);
    refresh();
  }

  @override
  void dispose() {
    listener.dispose();

    updates.cancel();
    ActivePost.routes.remove(route);
    focus.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    final token = ++generation;
    try {
      final fetched = <_Row>[];
      final address = located ? null : widget.focusId;
      int total;
      do {
        final result = await db
            .from('debate_threads')
            .select()
            .eq('day', day)
            .order('root_time')
            .order('root_id')
            .order('is_reply', ascending: true)
            .order('created_at', ascending: true)
            .order('id', ascending: true)
            .range(fetched.length, fetched.length + 199)
            .count(CountOption.exact);
        if (!mounted || token != generation) return;
        total = result.count;
        fetched.addAll(result.data);
        if (result.data.isEmpty) break;
      } while (fetched.length < total &&
          (fetched.length < limit ||
              (address != null && !fetched.any((r) => r['id'] == address))));
      setState(() {
        rows = fetched;
        count = total;
        loaded = true;
        failed = false;
        if (address != null) {
          limit = fetched.length > limit ? fetched.length : limit;
        }
      });
      if (address != null) {
        located = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final ctx = target.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(ctx, alignment: 0.4);
          } else {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('더 이상 볼 수 없는 답글이에요.')));
          }
        });
      }
    } catch (_) {
      if (mounted && token == generation) setState(() => failed = true);
    }
  }

  Widget _comments({required List<Widget> children}) {
    if (widget.focusId != null) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: children,
    );
  }

  Future<void> change({_Row? comment}) async {
    if (busy) return;
    final body = input.text.trim();
    if (comment == null && body.isEmpty) return;
    setState(() => busy = true);
    try {
      if (db.auth.currentUser == null && !await widget.signIn(context)) return;
      if (!mounted) return;
      final user = db.auth.currentUser;
      if (user == null) return;
      if (comment == null) {
        await db.from('parenting_comments').insert({
          'day': day,
          'body': body,
          if (reply != null) 'reply_to_comment_id': reply!['id'],
          'nickname': reviewAuthorName(profileName(user.userMetadata)),
        });
        if (mounted) {
          unawaited(communityPush.sync(afterWrite: true));
          reply = null;
          input.clear();
          focus.unfocus();
        }
      } else if (comment['author_id'] == user.id) {
        await db.from('parenting_comments').delete().eq('id', comment['id']);
      } else {
        await db.from('user_blocks').insert({
          'blocked_id': comment['author_id'],
          'nickname': comment['nickname'],
        });
      }
      if (mounted &&
          comment != null &&
          reply != null &&
          (comment['id'] == reply!['id'] ||
              comment['id'] == reply!['parent_id'] ||
              comment['author_id'] == reply!['author_id'])) {
        reply = null;
        input.clear();
      }
      if (mounted) await refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('처리하지 못했어요. 새로고침 후 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = DateTime.parse(day);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: refresh,
                child: _comments(
                  children: [
                    CommunityAuthorHeader(
                      avatar: const CircleAvatar(
                        radius: 20,
                        backgroundColor: Color(0xFFFFF4CC),
                        child: Text(
                          '🐥',
                          style: TextStyle(fontSize: 26, height: 1),
                        ),
                      ),
                      author: '노랑이',
                      team: true,
                      area: '전국',
                      date: '${date.month}월 ${date.day}일',
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.topic['title'],
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SelectableText(
                            widget.topic['intro'],
                            style: const TextStyle(fontSize: 16, height: 1.6),
                          ),
                        ],
                      ),
                    ),
                    Container(height: 8, color: colors.surfaceContainerLow),
                    if (failed)
                      TextButton(
                        onPressed: refresh,
                        child: const Text('댓글 다시 불러오기'),
                      )
                    else if (!loaded)
                      const CommentsSkeleton()
                    else if (rows.isEmpty)
                      const EmptyCommunityComments()
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          '댓글 $count',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    for (final row in rows.take(limit))
                      ListTile(
                        key: row['id'] == widget.focusId ? target : null,
                        contentPadding: EdgeInsets.only(
                          left: row['parent_id'] == null ? 16 : 56,
                          right: 4,
                        ),
                        leading: AvatarImage(
                          image: null,
                          size: row["parent_id"] == null ? 34 : 28,
                        ),
                        title: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              row['nickname'],
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (row['region_name'] case final String region)
                              DongBadge(region),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row['body'],
                              style: TextStyle(
                                fontSize: 15,
                                color: colors.onSurface,
                              ),
                            ),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              children: [
                                Text(
                                  timeAgo(
                                    DateTime.parse(row['created_at']).toLocal(),
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () {
                                          setState(() => reply = row);
                                          focus.requestFocus();
                                        },
                                  style: TextButton.styleFrom(
                                    foregroundColor: colors.onSurfaceVariant,
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(56, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    '답글 달기',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        trailing: PopupMenuButton<String>(
                          enabled: !busy,
                          onSelected: (_) => change(comment: row),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'action',
                              child: Text(
                                row['author_id'] == db.auth.currentUser?.id
                                    ? '내 댓글 삭제'
                                    : '작성자 차단',
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (count > limit)
                      TextButton(
                        onPressed: () {
                          limit += 50;
                          refresh();
                        },
                        child: const Text('댓글 더 보기'),
                      ),
                  ],
                ),
              ),
            ),
            if (reply != null)
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        "${reply!['nickname']}님에게 답글",
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '답글 취소',
                      onPressed: busy
                          ? null
                          : () => setState(() => reply = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        focusNode: focus,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        enabled: !busy,
                        decoration: commentDecoration(colors),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: input,
                      builder: (_, value, _) => IconButton(
                        tooltip: '댓글 보내기',
                        color: slateBlue,
                        onPressed: busy || value.text.trim().isEmpty
                            ? null
                            : () => change(),
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebateHistory extends StatefulWidget {
  const _DebateHistory({required this.signIn});
  final Future<bool> Function(BuildContext) signIn;

  @override
  State<_DebateHistory> createState() => _DebateHistoryState();
}

class _DebateHistoryState extends State<_DebateHistory> {
  List<_Row>? topics;
  bool failed = false;
  int request = 0;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final token = ++request;
    try {
      final data = await Supabase.instance.client
          .from('parenting_history')
          .select()
          .order('day');
      if (!mounted || token != request) return;
      setState(() {
        topics = data;
        failed = false;
      });
    } catch (_) {
      if (!mounted || token != request) return;
      setState(() => failed = true);
    }
  }

  Future<void> open(_Row topic) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Thread(topic: topic, signIn: widget.signIn),
      ),
    );
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = topics;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          '지난 육아 토론',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (failed)
                SliverToBoxAdapter(
                  child: TextButton(
                    onPressed: refresh,
                    child: const Text('지난 토론 다시 불러오기'),
                  ),
                ),
              if (items == null && !failed)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (items != null && items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text('아직 지난 토론이 없어요.')),
                )
              else if (items != null)
                SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 18,
                    endIndent: 18,
                    color: colors.outlineVariant,
                  ),
                  itemBuilder: (_, index) {
                    final t = items[index];
                    final date = DateTime.parse(t['day']);
                    final activity = debateActivity(
                      t['comment_count'],
                      DateTime.tryParse(t['last_comment_at'] ?? ''),
                      DateTime.parse(t['server_time']),
                    );
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      title: Text(
                        t['title'],
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 7),
                        child: Text(
                          '${date.year}년 ${date.month}월 ${date.day}일 · $activity',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: () => open(t),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openDebateNotification(
  GlobalKey<NavigatorState> navigator,
  String day,
  Future<bool> Function(BuildContext) signIn,
  String? comment,
) async {
  try {
    final topic = await Supabase.instance.client
        .from('parenting_topics')
        .select()
        .eq('day', day)
        .single();
    await navigator.currentState?.push<void>(
      MaterialPageRoute(
        builder: (_) => _Thread(topic: topic, signIn: signIn, focusId: comment),
      ),
    );
  } catch (_) {
    final context = navigator.currentContext;
    if (context != null && context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('토론을 불러오지 못했어요.')));
    }
  }
}
