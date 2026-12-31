import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/review_skeleton.dart';
import 'package:yellow_town/shared_reviews.dart';

const _canRead = '/rest/v1/rpc/can_read_reviews';
const _reviews = '/rest/v1/visible_reviews';
const _summary = '/rest/v1/public_kindergarten_review_summaries';
const _related = '/functions/v1/naver-reviews';

void main() {
  final calls = <String>[];
  var gates = <String, Completer<Object?>>{};

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object? data;
        if (path == '/auth/v1/token') {
          data = {
            'access_token': 'test-session',
            'token_type': 'bearer',
            'refresh_token': 'test-refresh',
            'user': {
              'id': 'user-a',
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
            },
          };
        } else {
          calls.add(path);
          data = await gates[path]!.future;
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(data)),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
  });

  setUp(() {
    calls.clear();
    gates = {
      for (final path in [_canRead, _reviews, _summary, _related])
        path: Completer<Object?>(),
    };
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SharedReviews(
            institution: Institution.publicRecord(
              name: '테스트 유치원',
              code: 'school-a',
              timing: '20262',
              hours: '',
              address: '',
              position: null,
              operator: '',
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Finder all(Type type) => find.byType(type, skipOffstage: false);

  for (final empty in [true, false]) {
    testWidgets('세 영역을 함께 불러오고 각자 스켈레톤을 교체한다 (후기 없음: $empty)', (tester) async {
      tester.view.physicalSize = const Size(400, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester);
      expect(find.text('AI 요약'), findsNothing);
      expect(all(ParentReviewsSkeleton), findsOneWidget);
      expect(all(RelatedPostsSkeleton), findsOneWidget);
      expect(find.text('학부모 후기'), findsOneWidget);
      expect(find.text('연관 후기'), findsOneWidget);
      // 막대는 실제 글처럼 왼쪽에서 시작한다. 후기 카드의 이름줄만 프로필 옆에 놓인다.
      for (final (type, lefts) in [
        (ParentReviewsSkeleton, {16.0, 80.0}),
        (RelatedPostsSkeleton, {16.0}),
      ]) {
        final bars = find.descendant(
          of: all(type),
          matching: find.byWidgetPredicate(
            (widget) => widget is Container && widget.decoration != null,
          ),
        );
        expect({
          for (final bar in bars.evaluate())
            tester.getTopLeft(find.byWidget(bar.widget)).dx,
        }, lefts);
      }
      // 학부모 후기를 기다리지 않고 나머지도 바로 요청한다.
      expect(calls, containsAll([_canRead, _summary, _related]));

      final top = tester.getTopLeft(find.text('학부모 후기')).dy;
      gates[_summary]!.complete([
        {'one_line_summary': '숲 놀이가 많아요.'},
      ]);
      await settle(tester);
      expect(tester.getTopLeft(find.text('학부모 후기')).dy, greaterThan(top + 50));
      expect(find.text('숲 놀이가 많아요.'), findsOneWidget);
      expect(all(ParentReviewsSkeleton), findsOneWidget);

      gates[_canRead]!.complete(true);
      gates[_reviews]!.complete([
        if (!empty)
          {
            'id': 'review-a',
            'author_id': 'user-b',
            'body': '공개된 학부모 후기',
            'created_at': '2026-12-01T00:00:00Z',
            'rating': 4,
          },
      ]);
      await settle(tester);
      expect(all(ParentReviewsSkeleton), findsNothing);
      expect(
        find.text(empty ? '아직 노랑동네 학부모 후기가 없어요' : '공개된 학부모 후기'),
        findsOneWidget,
      );
      // 화면이 바뀌어도 이미 받은 요약은 유지하고, 연관 후기는 계속 기다린다.
      expect(find.text('숲 놀이가 많아요.'), findsOneWidget);
      expect(all(RelatedPostsSkeleton), findsOneWidget);

      gates[_related]!.complete({'items': []});
      await settle(tester);
      expect(all(RelatedPostsSkeleton), findsNothing);
      expect(find.text('네이버에서 직접 검색 ↗'), findsOneWidget);
      expect(calls.where((path) => path == _summary), hasLength(1));
      expect(calls.where((path) => path == _related), hasLength(2));
    });
  }

  testWidgets('AI 요약이 없으면 학부모 후기 위치가 움직이지 않는다', (tester) async {
    await open(tester);
    final top = tester.getTopLeft(find.text('학부모 후기'));
    gates[_summary]!.complete([]);
    await settle(tester);
    expect(tester.getTopLeft(find.text('학부모 후기')), top);
    expect(find.text('AI 요약'), findsNothing);
    // 남은 요청을 끝내 타이머를 정리한다.
    gates[_canRead]!.complete(false);
    gates[_related]!.complete({'items': []});
    await settle(tester);
    expect(find.text('학부모 후기가 잠겨 있어요'), findsOneWidget);
  });
}
