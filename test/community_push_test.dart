import 'package:yellow_town/app_env.dart';
import 'package:yellow_town/catalog.dart';
import 'package:flutter/material.dart';
import 'package:yellow_town/notification_settings_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/community_push.dart';

void main() {
  test('토론 답글 푸시는 날짜와 답글 ID, 등록 세대를 확인한다', () {
    RemoteMessage message(String day, String id) => RemoteMessage(
      data: {
        'kind': 'debate_reply',
        'environment': appEnv,
        'generation': 'g',
        'event_id': 'evt',
        'day': day,
        'comment_id': id,
      },
    );
    final msg = message('2027-01-02', 'reply');
    expect(pushDestination(msg, 'g'), isNotNull);
    expect(pushDestination(msg, 'old'), isNull);
    expect(pushDestination(message('', 'reply'), 'g'), isNull);
    expect(pushDestination(message('2027-01-02', ''), 'g'), isNull);
  });
  testWidgets('알림 화면에서 댓글과 답글 설정을 독립적으로 변경한다', (tester) async {
    var saved = (comments: true, replies: false, debates: false);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationSettingsScreen(
          load: () async => saved,
          save: (next, {required enabling}) async {
            saved = next;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('알림'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    for (final tile in tester.widgetList<SwitchListTile>(
      find.byType(SwitchListTile),
    )) {
      for (final states in <Set<WidgetState>>[
        {},
        {WidgetState.selected},
        {WidgetState.disabled},
        {WidgetState.disabled, WidgetState.selected},
      ]) {
        expect(tile.trackColor?.resolve(states), const Color(0xfff2f4f6));
        expect(tile.trackOutlineColor?.resolve(states), Colors.transparent);
      }
      expect(tile.activeThumbColor, brandYellow);
    }
    await tester.tap(find.text('내 글에 달린 댓글'));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: false, debates: false));
    await tester.tap(find.text('내 댓글에 달린 답글'));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: true, debates: false));
    await tester.tap(find.text('오늘의 육아 토론'));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: true, debates: true));
    await tester.tap(find.text("오늘의 육아 토론"));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: true, debates: false));
  });
  test('토론 알림은 현재 기기 등록 세대에만 전달한다', () {
    const msg = RemoteMessage(
      data: {
        'kind': 'parenting_debate',
        'environment': appEnv,
        'event_id': 'e',
        'generation': 'g',
        'day': '2027-01-01',
      },
    );
    expect(pushDestination(msg, 'g'), isNotNull);
    expect(pushDestination(msg, 'old'), isNull);
  });
  test('설정이 없을 때만 세 알림을 기본으로 켠다', () {
    expect(pushPreferences({'comments': null, 'replies': null}), (
      comments: true,
      replies: true,
      debates: true,
    ));
    expect(pushPreferences({'debates': false}).debates, isFalse);
    expect(pushPreferences({'debates': true}).debates, isTrue);
    for (final comments in [true, false]) {
      for (final replies in [true, false]) {
        expect(pushPreferences({'comments': comments, 'replies': replies}), (
          comments: comments,
          replies: replies,
          debates: true,
        ));
      }
    }
  });
  test('OS 권한은 첫 작성 또는 직접 설정을 켤 때만 요청한다', () {
    bool ask({
      bool authorized = false,
      bool write = false,
      bool asked = false,
      bool enabling = false,
    }) => shouldAskForPush(
      authorized: authorized,
      afterWrite: write,
      asked: asked,
      enabling: enabling,
    );
    expect(ask(), isFalse);
    expect(ask(write: true), isTrue);
    expect(ask(write: true, authorized: true), isFalse);
    expect(ask(write: true, asked: true), isFalse);
    expect(ask(enabling: true, asked: true), isTrue);
    expect(ask(enabling: true, authorized: true), isFalse);
  });
  const data = {
    'environment': appEnv,
    'event_id': 'event',
    'generation': 'install',
    'post_id': 'post',
    'comment_id': 'comment',
  };
  test('종료 후 Firebase 캐시가 비어도 Android 및 iOS 실행 데이터로 복원한다', () async {
    final payload = {...data, 'kind': 'comment_reply'};
    for (final fail in [true, false]) {
      final message = await initialPush(() async {
        if (fail) throw StateError('missing');
        return null;
      }, () async => payload);
      expect(pushDestination(message!, 'install'), (
        post: 'post',
        comment: 'comment',
      ));
    }
  });

  test('iOS에서 Firebase 데이터가 비어 있으면 scene 알림을 사용하고 정상 응답은 유지한다', () async {
    final payload = {...data, 'kind': 'post_comment'};
    final restored = await initialPush(
      () async => const RemoteMessage(),
      () async => payload,
    );
    expect(pushDestination(restored!, 'install'), (
      post: 'post',
      comment: 'comment',
    ));
    final original = RemoteMessage(data: payload);
    expect(
      await initialPush(
        () async => original,
        () async => {...payload, 'post_id': 'other'},
      ),
      same(original),
    );
  });

  test('로그인과 기기 등록 완료까지 탭을 보관하고 한 번만 처리한다', () {
    const message = RemoteMessage(data: {...data, 'kind': 'post_comment'});
    final taps = PendingPushTap()..remember(message, null);
    expect(taps.take(null, null), isNull);
    expect(taps.take('me', null), isNull);
    expect(taps.take('me', 'install'), same(message));
    expect(taps.take('me', 'install'), isNull);
    taps.remember(message, 'me');
    expect(taps.take('other', 'install'), isNull);
    taps.remember(message, 'me');
    expect(taps.take('me', 'old'), isNull);
    taps.remember(message, 'me');
    taps.clear();
    expect(taps.take('me', 'install'), isNull);
  });
  for (final kind in ['post_comment', 'comment_reply']) {
    test('$kind 알림은 글과 댓글을 함께 지정하고 다른 기기와 환경은 거부한다', () {
      final message = RemoteMessage(data: {...data, 'kind': kind});
      expect(pushDestination(message, 'install'), (
        post: 'post',
        comment: 'comment',
      ));
      expect(pushDestination(message, 'other'), isNull);
      expect(pushDestination(message, null), isNull);
      expect(
        pushDestination(
          RemoteMessage(
            data: {
              ...data,
              'kind': kind,
              'environment': isProd ? 'dev' : 'prod',
            },
          ),
          'install',
        ),
        isNull,
      );
    });
  }
  test('대상이 없는 개발용 테스트 알림만 목록으로 연결한다', () {
    const testMessage = RemoteMessage(
      notification: RemoteNotification(title: '동네 이야기 · 테스트'),
    );
    expect(
      pushDestination(testMessage, null),
      isProd ? null : (post: null, comment: null),
    );
    expect(pushDestination(const RemoteMessage(), null), isNull);
    expect(
      pushDestination(
        const RemoteMessage(
          data: {'environment': appEnv, 'kind': 'community_feed'},
        ),
        null,
      ),
      (post: null, comment: null),
    );
  });
}
