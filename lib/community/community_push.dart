import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../app_env.dart';
import 'push_banner.dart';
import 'push_firebase_options.dart';

final communityPush = CommunityPush();
typedef PushSettings = ({bool comments, bool replies, bool debates});

typedef PushDestination = ({String? post, String? comment});

PushDestination? pushDestination(RemoteMessage message, String? generation) {
  final data = message.data;
  if (data.isEmpty &&
      !isProd &&
      message.notification?.title == '동네 이야기 · 테스트') {
    return (post: null, comment: null);
  }
  if (data['environment'] != appEnv) return null;
  if (data['kind'] == 'community_feed') return (post: null, comment: null);
  if ((data['kind'] == 'parenting_debate' ||
          (data['kind'] == 'debate_reply' &&
              data['comment_id'] is String &&
              (data['comment_id'] as String).isNotEmpty)) &&
      generation != null &&
      data['generation'] == generation &&
      data['event_id'] is String &&
      data['day'] is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(data['day'])) {
    return (post: null, comment: null);
  }
  if (generation == null ||
      data['generation'] != generation ||
      !const {'post_comment', 'comment_reply'}.contains(data['kind'])) {
    return null;
  }
  final post = data['post_id'], comment = data['comment_id'];
  if (post is! String ||
      post.isEmpty ||
      comment is! String ||
      comment.isEmpty ||
      data['event_id'] is! String) {
    return null;
  }
  return (post: post, comment: comment);
}

Future<RemoteMessage?> initialPush(
  Future<RemoteMessage?> Function() firebase,
  Future<Map<String, String>?> Function()? nativeData,
) async {
  RemoteMessage? message;
  try {
    message = await firebase().timeout(const Duration(seconds: 3));
  } catch (_) {
    debugPrint('시작 알림 복원 실패');
  }
  if (nativeData == null) return message;
  try {
    final data = await nativeData();
    if (data != null && (message == null || message.data.isEmpty)) {
      return RemoteMessage(data: data);
    }
  } on PlatformException {
    debugPrint('기기 시작 알림 읽기 실패');
  } on MissingPluginException {
    debugPrint('기기 시작 알림 채널 없음');
  }
  return message;
}

// Only the most recent tap matters while the session is being restored.
class PendingPushTap {
  RemoteMessage? _message;
  bool contains(RemoteMessage message) => identical(_message, message);
  String? _user;
  void remember(RemoteMessage message, String? user) {
    _message = message;
    _user = user;
  }

  void clear() {
    _message = null;
    _user = null;
  }

  RemoteMessage? take(String? user, String? generation) {
    final message = _message;
    if (message == null || user == null || generation == null) return null;
    final matches =
        (_user == null || _user == user) &&
        pushDestination(message, generation) != null;
    clear();
    return matches ? message : null;
  }
}

PushSettings pushPreferences(Map<String, dynamic> data) => (
  comments: data['comments'] != false,
  replies: data['replies'] != false,
  debates: data['debates'] != false,
);

bool shouldAskForPush({
  required bool authorized,
  required bool afterWrite,
  required bool asked,
  required bool enabling,
}) => !authorized && (enabling || (afterWrite && !asked));

abstract interface class PushOnboarding {
  Future<bool> shouldShowIntro();
  Future<void> requestNotifications();
  Future<void> finishIntro();
}

bool needsNotificationIntro(
  AuthorizationStatus status, {
  required bool androidRuntimePermission,
  required bool shown,
  required bool asked,
}) =>
    !shown &&
    !asked &&
    (status == AuthorizationStatus.notDetermined ||
        (androidRuntimePermission && status == AuthorizationStatus.denied));

class CommunityPush with WidgetsBindingObserver implements PushOnboarding {
  static const _introKey = 'push.introDone.$appEnv';
  static const _askedKey = 'push.osAsked.$appEnv';
  final _initialized = Completer<void>();

  @override
  Future<bool> shouldShowIntro() async {
    if (!Platform.isIOS && !Platform.isAndroid) return false;
    await _initialized.future;
    if (!ready) return false;
    final status = (await _fcm.getNotificationSettings()).authorizationStatus;
    // Android 13+ reports denied even before the first permission dialog.
    final androidRuntime =
        Platform.isAndroid &&
        status == AuthorizationStatus.denied &&
        await const MethodChannel(
              'yellowtown/settings',
            ).invokeMethod<bool>('canRequestNotifications') ==
            true;
    return needsNotificationIntro(
      status,
      androidRuntimePermission: androidRuntime,
      shown: _local.getBool(_introKey) == true,
      asked: _local.getBool(_askedKey) == true,
    );
  }

  @override
  Future<void> requestNotifications() async {
    await _fcm.requestPermission();
    await _local.setBool(_askedKey, true);
    // Signed-out users register via the existing sign-in listener later.
    unawaited(sync());
  }

  @override
  Future<void> finishIntro() async {
    await _local.setBool(_introKey, true);
  }

  final navigator = GlobalKey<NavigatorState>();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final inboxChanges = StreamController<void>.broadcast();
  final updates = StreamController<String>.broadcast(sync: true);
  final _banner = PushBanner();
  final _waiting = PendingPushTap();
  final _seen = <String>{};
  late final String _install;
  late final SharedPreferences _local;
  late final Future<void> Function(String, String, String) _open;
  late final Future<void> Function() _openFeed;
  late final Future<void> Function(String, String?) _openDebate;
  SupabaseClient get _db => Supabase.instance.client;
  String? get _user => _db.auth.currentUser?.id;
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  bool ready = false;
  String? _generation;
  String? _owner;
  String? _leaving;
  Future<void> _pending = Future.value();

  Future<void> start(
    Future<void> Function(String, String, String) open,
    Future<void> Function() openFeed,
    Future<void> Function(String, String?) openDebate,
  ) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await Firebase.initializeApp(options: pushFirebaseOptions);
      _open = open;
      _openFeed = openFeed;
      _openDebate = openDebate;
      _local = await SharedPreferences.getInstance();
      // OS-displayed notifications can arrive before Dart runs. Invalidate
      // the previous backend's token before allowing a new registration.
      const lastEnv = 'push.environment';
      final previous = _local.getString(lastEnv);
      if (previous != null && previous != appEnv) {
        await _fcm.deleteToken();
      }
      if (!await _local.setString(lastEnv, appEnv)) return;
      const prodPush = bool.fromEnvironment(
        'ENABLE_PROD_PUSH',
        defaultValue: true,
      );
      if (isProd && !prodPush) return;
      const key = 'push.install.$appEnv';
      _install = _local.getString(key) ?? const Uuid().v4();
      await _local.setString(key, _install);
      ready = true;
      _initialized.complete();
      WidgetsBinding.instance.addObserver(this);
      _db.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedOut) {
          _waiting.clear();
          _owner = _generation = _leaving = null;
          _banner.clear();
          messenger.currentState?.clearSnackBars();
        } else if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.initialSession ||
            state.event == AuthChangeEvent.tokenRefreshed) {
          _leaving = null;
          sync();
        }
      });
      _fcm.onTokenRefresh.listen((_) => sync(), onError: (_) {});
      FirebaseMessaging.onMessage.listen((m) => _receive(m, false));
      FirebaseMessaging.onMessageOpenedApp.listen(_tap);
      final initial = await initialPush(
        _fcm.getInitialMessage,
        () => const MethodChannel(
          'yellowtown/push',
        ).invokeMapMethod<String, String>('initialData'),
      );
      final registration = sync();
      if (initial != null) await _tap(initial);
      await registration;
    } catch (_) {
      debugPrint('동네 이야기 알림 초기화 실패');
    } finally {
      if (!_initialized.isCompleted) _initialized.complete();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sync();
  }

  Future<Map<String, dynamic>> _settings([
    Map<String, dynamic> params = const {},
  ]) async => await _db.rpc(
    'community_push_settings_v2',
    params: {'p_install': _install, ...params},
  );

  // Serialize token refreshes, user changes and settings writes.
  Future<void> sync({bool afterWrite = false}) {
    if (!ready) return Future.value();
    final caller = _user;
    _pending = _pending
        .then((_) async {
          final user = _user;
          if (user == null || user != caller || user == _leaving) return;
          final prefs = await _settings();
          if (_user != user || _leaving == user) return;
          final effective = pushPreferences(prefs);
          if (!effective.comments && !effective.replies && !effective.debates) {
            _waiting.clear();
            _owner = _generation = null;
            return;
          }
          await _register(
            user,
            afterWrite: afterWrite,
            change: prefs['comments'] == null ? effective : null,
          );
        })
        .catchError((Object _) {
          debugPrint('동네 이야기 알림 동기화 실패');
        });
    return _pending;
  }

  Future<void> _register(
    String user, {
    PushSettings? change,
    bool afterWrite = false,
    bool manual = false,
    bool enabling = false,
  }) async {
    final enable =
        change == null || change.comments || change.replies || change.debates;
    String? token;
    if (enable) {
      const key = _askedKey;
      bool allowed(NotificationSettings settings) =>
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      var permission = await _fcm.getNotificationSettings();
      if (user != _user || user == _leaving) return;
      if (shouldAskForPush(
        authorized: allowed(permission),
        afterWrite: afterWrite,
        asked: _local.getBool(key) == true,
        enabling: enabling,
      )) {
        await _local.setBool(key, true);
        permission = await _fcm.requestPermission();
      }
      if (!allowed(permission)) {
        if (_user != user || user == _leaving) return;
        _generation = null;
        await _settings({
          'p_remove': true,
          if (manual && !enabling && change != null) ...{
            'p_comments': change.comments,
            'p_replies': change.replies,
            'p_debates': change.debates,
          },
        });
        if (enabling) throw StateError('permission');
        return;
      }
      if (Platform.isIOS) {
        for (var i = 0; i < 10 && await _fcm.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      token = await _fcm.getToken();
      if (token == null) throw StateError('token');
    }
    if (user != _user || _leaving == user) return;
    final result = await _settings({
      if (token != null) 'p_token': token,
      if (change != null) ...{
        'p_comments': change.comments,
        'p_replies': change.replies,
        'p_debates': change.debates,
      },
    });
    if (user != _user || _leaving == user) return;
    _generation = result['generation'] as String?;
    _owner = user;
    await _openWaiting();
  }

  Future<void> detach() async {
    if (!ready || _user == null) return;
    _waiting.clear();
    _banner.clear();
    _leaving = _user;
    _generation = _owner = null;
    try {
      await _pending.timeout(const Duration(seconds: 4));
      await _settings({'p_remove': true}).timeout(const Duration(seconds: 4));
    } catch (_) {
      try {
        await _fcm.deleteToken().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  Future<void> _tap(RemoteMessage message) async {
    if (message.data['generation'] != null) {
      if (message.data['environment'] != appEnv || _leaving != null) return;
      _waiting.remember(message, _user);
      await _pending;
      await _openWaiting();
      if (_waiting.contains(message) && _user != null) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (_waiting.contains(message) && _user != null) {
          await sync();
        }
      }
      return;
    }
    if (navigator.currentState == null) {
      await WidgetsBinding.instance.endOfFrame;
    }
    _receive(message, true);
  }

  Future<void> _openWaiting() async {
    if (_owner == null || _owner != _user) return;
    if (navigator.currentState == null) {
      await WidgetsBinding.instance.endOfFrame;
    }
    if (navigator.currentState == null || _owner != _user) return;
    final message = _waiting.take(_owner, _generation);
    if (message != null) _receive(message, true);
  }

  Future<void> markPushRead(String owner, String comment) async {
    try {
      await _db.rpc(
        'community_inbox',
        params: {
          'p_owner': owner,
          'p_read': [comment],
        },
      );
      inboxChanges.add(null);
    } catch (_) {
      debugPrint('푸시 알림 읽음 처리 실패');
    }
  }

  void _receive(RemoteMessage message, bool tapped) {
    final data = message.data;
    final destination = pushDestination(message, _generation);
    if (destination == null) return;
    final post = destination.post, comment = destination.comment;
    final owner = _owner;
    if (post != null && (owner == null || owner != _user)) return;
    final event = data['event_id'] ?? message.messageId;
    if (event is String && !_seen.add(event)) return;
    if (_seen.length > 128) _seen.remove(_seen.first);
    inboxChanges.add(null);
    void open() {
      if (data['kind'] == 'parenting_debate' ||
          data['kind'] == 'debate_reply') {
        if (owner != null &&
            owner == _user &&
            _generation == data['generation']) {
          unawaited(
            _openDebate(
              data['day'],
              data['kind'] == 'debate_reply' ? data['comment_id'] : null,
            ),
          );
        }
      } else if (post == null || comment == null) {
        unawaited(_openFeed());
      } else if (owner != null &&
          _user == owner &&
          _generation == data['generation']) {
        unawaited(markPushRead(owner, comment));
        unawaited(_open(owner, post, comment));
      }
    }

    if (tapped) {
      open();
      return;
    }
    if (data['kind'] == 'debate_reply' &&
        ActivePost.of('debate:${data['day']}')) {
      updates.add('debate:${data['day']}');
      return;
    }
    if (post != null && ActivePost.of(post)) {
      updates.add(post);
      return;
    }
    final overlay = navigator.currentState?.overlay;
    if (overlay == null) return;
    _banner.show(
      overlay,
      data['kind'] == 'debate_reply'
          ? '육아 토론에서 내 댓글에 답글이 달렸어요.'
          : data['kind'] == 'parenting_debate'
          ? '🐥 오늘의 육아 토론이 열렸어요.'
          : post == null
          ? '동네 이야기 보기'
          : data['kind'] == 'comment_reply'
          ? '내 댓글에 답글이 달렸어요.'
          : '내 글에 새 댓글이 달렸어요.',
      open,
    );
  }

  Future<PushSettings> loadPreferences() async =>
      pushPreferences(await _settings());

  Future<bool> save(PushSettings value, {required bool enabling}) async {
    final user = _user;
    if (user == null) return false;
    final result = _pending.then(
      (_) => _register(user, change: value, manual: true, enabling: enabling),
    );
    _pending = result.catchError((Object _) {});
    try {
      await result;
      return user == _user;
    } catch (_) {
      messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('알림을 설정하지 못했어요. 기기 알림 권한과 연결을 확인해 주세요.')),
      );
      return false;
    }
  }
}

class ActivePost {
  static final routes = <ModalRoute<dynamic>, String>{};
  static bool of(String post) =>
      routes.entries.any((e) => e.key.isCurrent && e.value == post);
}
