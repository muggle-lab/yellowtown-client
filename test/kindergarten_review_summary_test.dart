import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yellow_town/kindergarten_review_summary.dart';
import 'package:yellow_town/review_ai_summary.dart';

void main() {
  final requests = <Uri>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        requests.add(request.url);
        final data =
            request.url.queryParameters['kindergarten_code'] == 'eq.with-data'
            ? [
                {
                  'one_line_summary': '숲 놀이를 했다는 후기가 있어요.',
                  'education': '아이들이 숲을 산책했다고 해요.',
                  'facility': null,
                  'communication': ' ',
                },
              ]
            : [];
        return http.Response(
          jsonEncode(data),
          200,
          request: request,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });

  Widget page(String code) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: KindergartenReviewSummary(code)),
    ),
  );

  testWidgets('서버 요약을 AI 요약으로 표시하고 없으면 숨긴다', (tester) async {
    showMockReviewAiSummary = false;
    await tester.pumpWidget(page('with-data'));
    await tester.pumpAndSettle();
    expect(find.text('AI 요약'), findsOneWidget);
    expect(find.text('숲 놀이를 했다는 후기가 있어요.'), findsOneWidget);
    expect(find.text('교육 및 체험활동'), findsOneWidget);
    expect(find.text('아이들이 숲을 산책했다고 해요.'), findsOneWidget);
    expect(find.text('시설 및 환경'), findsNothing);
    expect(find.text('선생님과의 소통'), findsNothing);
    expect(
      requests.single.path,
      '/rest/v1/public_kindergarten_review_summaries',
    );
    expect(
      requests.single.queryParameters['select'],
      'one_line_summary,facility,education,communication,commute_safety,care_vacation',
    );

    await tester.pumpWidget(page('without-data'));
    await tester.pumpAndSettle();
    expect(find.text('AI 요약'), findsNothing);
    expect(find.text('숲 놀이를 했다는 후기가 있어요.'), findsNothing);

    showMockReviewAiSummary = true;
    await tester.pumpWidget(page('mock-fallback'));
    await tester.pumpAndSettle();
    expect(find.text(mockReviewAiSummary.paragraphs.first), findsOneWidget);
  });
}
