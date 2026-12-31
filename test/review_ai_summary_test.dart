import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/review_ai_summary.dart';

const sample = ReviewAiSummaryData(
  paragraphs: ['숲 놀이를 했다는 후기가 있어요.'],
  topics: [('교육 및 체험활동', '아이들이 숲을 산책했다고 해요.')],
);

void main() {
  Widget page(Widget child) => MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('AI 요약을 D 시안 구성으로 보여준다', (tester) async {
    await tester.pumpWidget(page(const ReviewAiSummaryView(sample)));
    expect(find.text('AI 요약'), findsOneWidget);
    expect(find.text('숲 놀이를 했다는 후기가 있어요.'), findsOneWidget);
    expect(find.text('교육 및 체험활동'), findsOneWidget);
    expect(find.text('아이들이 숲을 산책했다고 해요.'), findsOneWidget);
    expect(find.text('노랑이가 온라인에 올라온 후기를 모아 정리했어요'), findsOneWidget);
  });
}
