import 'package:yellow_town/home_tab_bar.dart';
import 'package:yellow_town/profile_screen.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yellow_town/admission_notice.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/profile_app_bar.dart';
import 'package:yellow_town/community/inbox.dart';

class _EmptyReviews extends Fake implements ReviewStore {
  @override
  Future<List<Review>> read(String institutionId) async => [];
}

void main() {
  Map<String, dynamic>? submitted;
  final unread = {'a', 'b', 'c'};
  var ids = ['a', 'b', 'c'];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        Object result;
        if (request.url.path == '/auth/v1/token') {
          result = {
            'access_token': 'test-session',
            'token_type': 'bearer',
            'refresh_token': 'test-refresh',
            'user': {
              'id': 'owner',
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
            },
          };
        } else if (request.url.path == '/rest/v1/community_feed' ||
            request.url.path == '/rest/v1/rpc/sync_school_favorites') {
          result = [];
        } else if (request.url.path == '/rest/v1/app_feedback') {
          submitted = jsonDecode(request.body);
          return http.Response('', 201, request: request);
        } else if (request.url.path == '/rest/v1/home_notice') {
          result = {'title': '2027학년도 추가모집 유치원 명단 확인하기'};
        } else {
          expect(request.url.path, '/rest/v1/rpc/community_inbox');
          final params = jsonDecode(request.body);
          expect(params['p_owner'], 'owner');
          expect(params['p_read'] ?? [], isNot(contains('welcome')));
          unread.removeAll(params['p_read'] ?? []);
          result = params['p_list'] == true
              ? [
                  for (final id in ids)
                    {
                      'id': id,
                      'post_id': 'post',
                      'nickname': '이웃',
                      'body': id,
                      'unread': unread.contains(id),
                      'reply': id == 'a',
                      'created_at': DateTime.now().toUtc().toIso8601String(),
                    },
                ]
              : unread.length;
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(result)),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'test',
    );
  });

  testWidgets('빈 알림함에 우체통과 댓글 안내 표시', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InboxList(items: const [], onOpen: (_) {}, onReadAll: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.image(const AssetImage('assets/inbox-mailbox.png')),
      findsOneWidget,
    );
    expect(find.text('아직 도착한 알림이 없어요'), findsOneWidget);
    expect(find.textContaining('내 댓글에 답글이 달리면'), findsOneWidget);
    expect(find.text('모두 읽음'), findsNothing);
  });

  testWidgets('공지와 알림의 유리 배경, 노란 배지, 개별·전체 읽음 처리', (tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              const Expanded(child: AdmissionNotice()),
              const SizedBox(width: 8),
              InboxButton(
                openPost: (owner, post, id) async {
                  opened = '$owner/$post/$id';
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final badge = tester.widget<Badge>(find.byType(Badge));
    expect(badge.backgroundColor, brandYellow);
    expect(badge.textColor, onBrandYellow);
    expect(find.text('4'), findsOneWidget);
    expect(tester.getSize(find.byType(InboxIcon)), const Size.square(52));
    for (final type in [AdmissionNotice, InboxIcon]) {
      expect(
        find.descendant(
          of: find.byType(type),
          matching: find.byType(GlassSurface),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.byType(InboxIcon));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('알림함')).style?.fontSize, 26);
    expect(find.byType(ProfileSettingsButton), findsOneWidget);
    expect(find.byTooltip('알림 설정'), findsOneWidget);
    await tester.tap(find.textContaining('노란동네에 오신'));
    await tester.pumpAndSettle();
    expect(opened, isNull);
    expect(find.textContaining('추가됐으면 하는 기능'), findsOneWidget);
    await tester.tap(find.text('의견 보내기'));
    await tester.pumpAndSettle();
    expect(find.text('부모님의 이야기를 들려주세요'), findsOneWidget);
    expect(find.text('노란동네 운영자에게'), findsOneWidget);
    expect(find.text('기능 제안'), findsNothing);
    expect(find.textContaining('사진 첨부'), findsNothing);
    expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
    await tester.enterText(find.byType(TextField), '  지도 필터  ');
    final submit = find.widgetWithText(FilledButton, '의견 보내기');
    final initialBottom = tester.getBottomLeft(submit).dy;
    addTearDown(tester.view.resetViewInsets);
    tester.view.viewInsets = FakeViewPadding(
      bottom: 280 * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(submit).dy, closeTo(initialBottom - 280, 1));
    await tester.tap(submit);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(submitted, {'user_id': 'owner', 'category': '기타', 'body': '지도 필터'});
    expect(find.text('소중한 의견 고맙습니다!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('노란동네에 오신'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 댓글에 답글이 달렸어요'));
    await tester.pumpAndSettle();
    expect(opened, 'owner/post/a');
    expect(unread, {'b', 'c'});
    expect(
      find.byWidgetPredicate((w) => w is Opacity && w.opacity == .35),
      findsNWidgets(2),
    );
    await tester.tap(find.text('모두 읽음'));
    await tester.pumpAndSettle();
    expect(unread, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
  });
  testWidgets('댓글이 없으면 환영 알림 한 건만 표시하고 모두 읽음 상태를 유지한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    ids = [];
    unread.clear();
    addTearDown(() {
      ids = ['a', 'b', 'c'];
      unread.addAll(ids);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: InboxButton(openPost: (_, _, _) async {})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byType(InboxIcon));
    await tester.pumpAndSettle();
    expect(find.textContaining('노란동네에 오신'), findsOneWidget);
    await tester.tap(find.text('모두 읽음'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
    await tester.tap(find.byType(InboxIcon));
    await tester.pumpAndSettle();
    expect(find.textContaining('노란동네에 오신'), findsOneWidget);
    expect(find.text('모두 읽음'), findsNothing);
  });
  testWidgets('내 정보에서 의견 보내기 화면으로 이동하고 뒤로 돌아온다', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: ProfileScreen(store: _EmptyReviews(), map: null)),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('의견 보내기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('의견 보내기'));
    await tester.pumpAndSettle();
    expect(find.text('노란동네 운영자에게'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/inbox-mailbox.png')),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('내 정보'), findsOneWidget);
  });
  testWidgets('세 자리 수는 99+로 표시한다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: InboxIcon(count: 100, onPressed: () {})),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
  });
}
