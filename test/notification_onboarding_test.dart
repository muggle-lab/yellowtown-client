import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yellow_town/community/stories_entry_card.dart';
import 'package:yellow_town/community/community_data.dart';
import 'package:yellow_town/community/community_push.dart';
import 'package:yellow_town/community/neighborhood_verification.dart';
import 'package:yellow_town/main.dart';
import 'package:yellow_town/notification_permission_screen.dart';
import 'widget_test.dart' show MemoryReviewStore;

class _TestPush implements PushOnboarding {
  int requests = 0;
  bool finished = false;
  @override
  Future<bool> shouldShowIntro() async => !finished;
  @override
  Future<void> requestNotifications() async {
    requests++;
  }

  @override
  Future<void> finishIntro() async {
    finished = true;
  }
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    StoriesEntryCard.animateBorder = false;
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient(
        (_) async => http.Response(
          'null',
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
  });
  test('미결정인 기기에서만 알림 안내를 한 번 표시한다', () {
    bool check(
      AuthorizationStatus s, {
      bool android = false,
      bool asked = false,
      bool shown = false,
    }) => needsNotificationIntro(
      s,
      androidRuntimePermission: android,
      shown: shown,
      asked: asked,
    );
    expect(check(AuthorizationStatus.notDetermined), isTrue);
    expect(check(AuthorizationStatus.notDetermined, shown: true), isFalse);
    expect(check(AuthorizationStatus.authorized), isFalse);
    expect(check(AuthorizationStatus.provisional), isFalse);
    expect(check(AuthorizationStatus.denied), isFalse);
    expect(check(AuthorizationStatus.denied, android: true), isTrue);
    expect(
      check(AuthorizationStatus.denied, android: true, asked: true),
      isFalse,
    );
  });

  Widget home(_TestPush push, {required bool location}) => MaterialApp(
    home: MapHome(
      store: MemoryReviewStore(),
      useNaverMap: true,
      pushOnboarding: push,
      community: CommunityServices(
        api: DemoCommunityApi(currentUserId: () => null),
        hasLocationPermission: () async => location,
      ),
    ),
  );
  for (final response in ['granted', 'denied', 'blocked']) {
    testWidgets('Android 위치 요청은 설정을 자동으로 열지 않는다 ($response)', (t) async {
      const channel = MethodChannel('yellowtown/settings');
      final calls = <String>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'requestMapLocation') return response;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await t.pumpWidget(home(_TestPush(), location: false));
      await t.pumpAndSettle();
      await t.tap(find.text('위치 권한 허용하기'));
      await t.pumpAndSettle();
      expect(calls, ['requestMapLocation']);
      if (response == 'blocked') {
        await t.tap(find.text('앱 설정 열기'));
        await t.pumpAndSettle();
        expect(calls, ['requestMapLocation', 'openAppSettings']);
      } else {
        expect(find.byType(NotificationPermissionScreen), findsOneWidget);
      }
    });
  }

  for (final location in [true, false]) {
    testWidgets('위치 허용 $location → 알림 안내 → 홈, 재시작 시 생략', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = location
          ? const Size(402, 874)
          : const Size(320, 568);
      addTearDown(t.view.reset);
      final push = _TestPush();
      await t.pumpWidget(home(push, location: location));
      await t.pumpAndSettle();
      if (!location) {
        expect(find.byType(NotificationPermissionScreen), findsNothing);
        final skip = find.text('위치 없이 둘러보기');
        await t.ensureVisible(skip);
        await t.pumpAndSettle();
        await t.tap(skip);
        await t.pumpAndSettle();
      }
      expect(find.byType(NotificationPermissionScreen), findsOneWidget);
      expect(find.text('내 글에 새 댓글이 달렸어요.'), findsOneWidget);
      expect(find.text('내 댓글에 답글이 달렸어요.'), findsOneWidget);
      expect(push.requests, 0);
      final action = find.text(location ? '알림 허용하기' : '나중에 하기');
      await t.ensureVisible(action);
      await t.pumpAndSettle();
      await t.tap(action);
      await t.pumpAndSettle();
      expect(push.requests, location ? 1 : 0);
      expect(push.finished, isTrue);
      expect(find.byType(NotificationPermissionScreen), findsNothing);
      expect(find.byKey(const Key('open-institution-search')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(home(push, location: true));
      await t.pumpAndSettle();
      expect(find.byType(NotificationPermissionScreen), findsNothing);
    });
  }
}
