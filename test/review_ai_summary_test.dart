import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/review_ai_summary.dart';

void main() {
  Widget page(Widget child) => MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('AI 요약을 D 시안 구성으로 보여준다', (tester) async {
    await tester.pumpWidget(
      page(const ReviewAiSummaryView(mockReviewAiSummary)),
    );
    expect(find.text('AI 요약'), findsOneWidget);
    for (final paragraph in mockReviewAiSummary.paragraphs) {
      expect(find.text(paragraph), findsOneWidget);
    }
    expect(find.text('노랑이가 온라인에 올라온 후기를 모아 정리했어요'), findsOneWidget);
  });
}
