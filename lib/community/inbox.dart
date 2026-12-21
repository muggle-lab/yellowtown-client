import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admission_notice.dart';
import '../catalog.dart';
import '../feedback_screen.dart';
import '../login_screen.dart';
import '../notification_settings_screen.dart';
import '../profile_app_bar.dart';
import '../town_loading_indicator.dart';
import 'community_push.dart';

const _welcomeId = 'welcome';
const _welcomeTitle = '노란동네에 오신 걸 환영해요 💛';

String _readKey(String owner) => 'inbox.welcome.read.$owner';

Future<Map<String, dynamic>> _welcome(
  String owner, {
  bool markRead = false,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'inbox.welcome.created.$owner';
  final created =
      prefs.getString(key) ?? DateTime.now().toUtc().toIso8601String();
  if (!prefs.containsKey(key)) await prefs.setString(key, created);
  if (markRead && !await prefs.setBool(_readKey(owner), true)) {
    throw StateError('안내 읽음 저장 실패');
  }
  return {
    'id': _welcomeId,
    'created_at': created,
    'unread': prefs.getBool(_readKey(owner)) != true,
    'nickname': '노란동네 운영자',
    'body': '지도와 동네 이야기 사용법을 알아보세요. 불편한 점도 편하게 알려주세요!',
  };
}

typedef OpenInboxPost =
    Future<void> Function(String owner, String post, String comment);

class InboxButton extends StatefulWidget {
  const InboxButton({super.key, required this.openPost});
  final OpenInboxPost openPost;

  @override
  State<InboxButton> createState() => _InboxButtonState();
}

class _InboxButtonState extends State<InboxButton> with WidgetsBindingObserver {
  final db = Supabase.instance.client;
  late final StreamSubscription<AuthState> auth;
  late final StreamSubscription<void> push;
  String? owner;
  int count = 0;
  int request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    auth = db.auth.onAuthStateChange.listen(
      (_) {
        refresh();
      },
      onError: (Object _) {
        refresh();
      },
    );
    push = communityPush.inboxChanges.stream.listen((_) {
      refresh();
    });
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth.cancel();
    push.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final user = db.auth.currentUser?.id;
    final ticket = ++request;
    if (user != owner) {
      setState(() {
        owner = user;
        count = 0;
      });
    }
    if (user == null) return;
    try {
      final result = await withoutLoadingOverlay(
        () async => await db.rpc('community_inbox', params: {'p_owner': user}),
      );
      final welcome = await _welcome(user);
      if (mounted && ticket == request && db.auth.currentUser?.id == user) {
        setState(
          () => count = (result as int) + (welcome['unread'] == true ? 1 : 0),
        );
      }
    } catch (_) {
      debugPrint('안 읽은 알림 수 조회 실패');
    }
  }

  Future<void> open() async {
    if (db.auth.currentUser == null) {
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
    final user = db.auth.currentUser?.id;
    if (!mounted || user == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _InboxScreen(owner: user, openPost: widget.openPost),
      ),
    );
    await refresh();
  }

  @override
  Widget build(BuildContext context) =>
      InboxIcon(count: count, onPressed: open);
}

class InboxIcon extends StatelessWidget {
  const InboxIcon({super.key, required this.count, required this.onPressed});
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: noticeSurface(context),
    elevation: 5,
    shadowColor: Colors.black38,
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: SizedBox.square(
      dimension: 52,
      child: IconButton(
        tooltip: count > 0 ? '알림함, 안 읽은 알림 $count개' : '알림함',
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        icon: Badge(
          isLabelVisible: count > 0,
          backgroundColor: brandYellow,
          textColor: onBrandYellow,
          offset: Offset(count > 9 ? 1 : 7, -5),
          label: Text(
            count > 99 ? '99+' : '$count',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          child: const Icon(Icons.notifications_rounded, size: 27),
        ),
      ),
    ),
  );
}

class _InboxScreen extends StatefulWidget {
  const _InboxScreen({required this.owner, required this.openPost});
  final String owner;
  final OpenInboxPost openPost;
  @override
  State<_InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<_InboxScreen>
    with WidgetsBindingObserver {
  final db = Supabase.instance.client;
  List<Map<String, dynamic>>? items;
  bool failed = false;
  int request = 0;
  late final StreamSubscription<void> changes;
  late final StreamSubscription<AuthState> auth;
  bool get signedIn => widget.owner == db.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    changes = communityPush.inboxChanges.stream.listen((_) {
      load();
    });
    auth = db.auth.onAuthStateChange.listen(
      (_) {
        if (mounted && !signedIn) setState(() => items = null);
      },
      onError: (Object _) {
        if (mounted) setState(() => items = null);
      },
    );
    load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    changes.cancel();
    auth.cancel();
    super.dispose();
  }

  Future<void> load([List<String> read = const []]) async {
    if (!mounted || !signedIn) return;
    final ticket = ++request;
    try {
      final welcome = await _welcome(
        widget.owner,
        markRead: read.contains(_welcomeId),
      );
      final data = await withoutLoadingOverlay(
        () async => await db.rpc(
          'community_inbox',
          params: {
            'p_owner': widget.owner,
            'p_list': true,
            'p_read': read.where((id) => id != _welcomeId).toList(),
          },
        ),
      );
      if (!mounted || !signedIn) return;
      if (ticket != request) {
        if (read.isNotEmpty) await load();
        return;
      }
      setState(() {
        final rows = List<Map<String, dynamic>>.from(data as List);
        final created = DateTime.parse(welcome['created_at'] as String);
        final index = rows.indexWhere(
          (row) =>
              !DateTime.parse(row['created_at'] as String).isAfter(created),
        );
        rows.insert(index < 0 ? rows.length : index, welcome);
        items = rows;
        failed = false;
      });
    } catch (_) {
      if (!mounted || !signedIn || ticket != request) return;
      setState(() => failed = true);
      if (items != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(read.isEmpty ? '알림을 새로고침하지 못했어요.' : '읽음 처리에 실패했어요.'),
          ),
        );
      }
    }
  }

  Future<void> open(Map<String, dynamic> item) async {
    if (!signedIn) return;
    final id = item['id'] as String;
    if (item['unread'] == true) unawaited(load([id]));
    if (id == _welcomeId) {
      final send = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text(_welcomeTitle),
          content: const Text(
            '지도에서 우리 집 주변 어린이집과 유치원을 눌러 자세한 정보를 살펴보세요. 관심 있는 유치원은 찜해 두면 다시 찾기 쉬워요.\n\n'
            '동네 이야기에서는 아이와 함께 가기 좋은 곳이나 어린이집, 유치원 정보를 이웃과 자유롭게 나눠보세요.\n\n'
            '이용하면서 불편했던 점이나 추가됐으면 하는 기능이 있다면 편하게 알려주세요!\n\n'
            '부모님들의 소중한 의견을 담아 더 좋은 노란동네를 만들어갈게요. 💛',
            style: TextStyle(height: 1.5),
          ),
          actions: [
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('확인'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: feedbackButtonStyle,
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('의견 보내기'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      if (send == true && mounted && signedIn) {
        await openFeedback(context, widget.owner);
      }
      return;
    }
    await widget.openPost(widget.owner, item['post_id'] as String, id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = items;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      appBar: profileAppBar(
        context,
        '알림함',
        actions: [
          if (signedIn)
            ProfileSettingsButton(
              tooltip: '알림 설정',
              onPressed: () {
                if (!communityPush.ready) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('지금은 이 기기에서 푸시 설정을 사용할 수 없어요.'),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => NotificationSettingsScreen(
                      load: communityPush.loadPreferences,
                      save: communityPush.save,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: !signedIn
            ? const Center(child: Text('로그인이 필요해요.'))
            : rows == null
            ? Center(
                child: failed
                    ? TextButton(
                        onPressed: () => load(),
                        child: const Text('알림 다시 불러오기'),
                      )
                    : const CircularProgressIndicator(),
              )
            : RefreshIndicator(
                onRefresh: () => load(),
                child: InboxList(
                  items: rows,
                  onOpen: open,
                  onReadAll: () => load([
                    for (final row in rows)
                      if (row['unread'] == true) row['id'] as String,
                  ]),
                ),
              ),
      ),
    );
  }
}

class InboxList extends StatelessWidget {
  const InboxList({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onReadAll,
  });
  final List<Map<String, dynamic>> items;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final VoidCallback onReadAll;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    const sub = TextStyle(
      fontSize: 14,
      color: Color(0xff677384),
      fontWeight: FontWeight.w500,
      letterSpacing: -.45,
      height: 1.4,
    );
    final hasUnread = items.any((e) => e['unread'] == true);
    DateTime date(int i) =>
        DateTime.parse(items[i]['created_at'] as String).toLocal();
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(19, 0, 19, 24),
      itemCount: items.isEmpty ? 1 : items.length,
      itemBuilder: (context, i) {
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 122),
            child: Column(
              children: [
                Image.asset(
                  'assets/inbox-mailbox.png',
                  width: 226,
                  height: 164,
                  excludeFromSemantics: true,
                ),
                const SizedBox(height: 20),
                const Text(
                  '아직 도착한 알림이 없어요',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    color: Color(0xff222e3d),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '내 글에 댓글이 달리거나\n내 댓글에 답글이 달리면 알려드릴게요.',
                  textAlign: TextAlign.center,
                  style: sub.copyWith(fontSize: 15, height: 23 / 15),
                ),
              ],
            ),
          );
        }
        final row = items[i];
        final time = date(i);
        final day = DateUtils.dateOnly(time);
        final first = i == 0 || !DateUtils.isSameDay(date(i - 1), day);
        final last =
            i == items.length - 1 || !DateUtils.isSameDay(date(i + 1), day);
        final title = day == today
            ? '오늘'
            : day == yesterday
            ? '어제'
            : '${day.month}월 ${day.day}일';
        final minutes = now.difference(time).inMinutes;
        final when = day != today
            ? TimeOfDay.fromDateTime(time).format(context)
            : minutes < 1
            ? '방금'
            : minutes < 60
            ? '$minutes분 전'
            : '${minutes ~/ 60}시간 전';
        final fresh = row['unread'] == true;
        const corner = Radius.circular(20);
        return Column(
          children: [
            if (first)
              Padding(
                padding: EdgeInsets.fromLTRB(4, i == 0 ? 0 : 15, 4, 0),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Text(
                        title,
                        style: sub.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      if (i == 0 && hasUnread)
                        TextButton(
                          onPressed: onReadAll,
                          child: const Text('모두 읽음', style: sub),
                        ),
                    ],
                  ),
                ),
              ),
            Material(
              color: fresh
                  ? Color.alphaBlend(
                      brandYellow.withValues(alpha: .25),
                      Colors.white,
                    )
                  : Colors.white,
              borderRadius: BorderRadius.vertical(
                top: first ? corner : Radius.zero,
                bottom: last ? corner : Radius.zero,
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onOpen(row),
                child: Semantics(
                  label: fresh ? '안 읽음' : '읽음',
                  child: Opacity(
                    opacity: fresh ? 1 : .35,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 15,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row['id'] == _welcomeId
                                      ? _welcomeTitle
                                      : row['reply'] == true
                                      ? '내 댓글에 답글이 달렸어요'
                                      : '내 글에 댓글이 달렸어요',
                                  style: sub.copyWith(
                                    fontSize: 17,
                                    color: const Color(0xff232e3d),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(when, style: sub.copyWith(fontSize: 13)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "${row['nickname']}  ·  ${row['body']}",
                            style: sub,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!last) const Divider(height: 1, color: Color(0xffe8ebef)),
          ],
        );
      },
    );
  }
}
