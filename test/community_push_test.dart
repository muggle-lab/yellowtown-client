import 'package:flutter/material.dart';
import 'package:yellow_town/notification_settings_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/community_push.dart';

void main() {
  testWidgets('알림 화면에서 댓글과 답글 설정을 독립적으로 변경한다', (tester) async {
    var saved = (comments: true, replies: false);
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
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    await tester.tap(find.text('내 글에 달린 댓글'));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: false));
    await tester.tap(find.text('내 댓글에 달린 답글'));
    await tester.pumpAndSettle();
    expect(saved, (comments: false, replies: true));
  });
  test('설정이 없을 때만 두 알림을 기본으로 켠다', () {
    expect(pushPreferences({'comments': null, 'replies': null}), (
      comments: true,
      replies: true,
    ));
    for (final comments in [true, false]) {
      for (final replies in [true, false]) {
        expect(pushPreferences({'comments': comments, 'replies': replies}), (
          comments: comments,
          replies: replies,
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
    'environment': 'dev',
    'event_id': 'event',
    'generation': 'install',
    'post_id': 'post',
    'comment_id': 'comment',
  };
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
          RemoteMessage(data: {...data, 'kind': kind, 'environment': 'prod'}),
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
    expect(pushDestination(testMessage, null), (post: null, comment: null));
    expect(pushDestination(const RemoteMessage(), null), isNull);
    expect(
      pushDestination(
        const RemoteMessage(
          data: {'environment': 'dev', 'kind': 'community_feed'},
        ),
        null,
      ),
      (post: null, comment: null),
    );
  });
}
