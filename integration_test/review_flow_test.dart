import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yellow_town/main.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('기관 후기 등록 및 네이티브 저장소에서 읽기', (tester) async {
    const fixture = String.fromEnvironment('REVIEW_RELAUNCH_FIXTURE');
    const readOnly = bool.fromEnvironment('REVIEW_RELAUNCH_READ');
    const captureScreens = bool.fromEnvironment('CAPTURE_SCREENS');
    final review = fixture.isEmpty
        ? '시뮬레이터 확인 ${DateTime.now().microsecondsSinceEpoch}'
        : fixture;
    final marker = find.byKey(const ValueKey('marker-star'));

    Future<void> capture(String screen) async {
      if (!captureScreens) return;
      if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      await binding.takeScreenshot(screen);
    }

    Future<void> openReviews() async {
      await tester.tap(marker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('학부모 후기'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(YellowTown());
    await tester.pumpAndSettle();
    await capture(readOnly ? 'dark-map' : 'light-map');
    await openReviews();

    if (readOnly) {
      expect(fixture, isNotEmpty);
      expect(find.text(review), findsOneWidget);
      await capture('dark-reviews');
      return;
    }

    await tester.tap(find.text('후기 작성하기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('review-body')), review);
    await tester.pumpAndSettle();
    await capture('light-editor');
    await tester.tap(find.text('작성 완료'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('review-body')), findsNothing);
    expect(find.text(review), findsOneWidget);
    await capture('light-reviews');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(YellowTown());
    await tester.pumpAndSettle();
    await openReviews();
    expect(find.text(review), findsOneWidget);
  });
}
