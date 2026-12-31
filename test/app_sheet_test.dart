import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/app_sheet.dart';

void main() {
  const content = Key('content');

  Future<Rect> open(WidgetTester tester, {double keyboard = 0}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.viewPadding = const FakeViewPadding(top: 50, bottom: 34);
    tester.view.padding = FakeViewPadding(
      top: 50,
      bottom: keyboard > 0 ? 0 : 34,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => const SafeArea(
                top: false,
                child: SizedBox(key: content, height: 200),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return tester.getRect(
      find
          .ancestor(of: find.byKey(content), matching: find.byType(Material))
          .first,
    );
  }

  testWidgets('시트가 좌우와 아래를 띄우고 홈 인디케이터는 안쪽에서 피한다', (tester) async {
    final sheet = await open(tester);
    expect((sheet.left, sheet.right, sheet.bottom), (8, 392, 792));
    expect(tester.getRect(find.byKey(content)).bottom, 800 - 34);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android에서는 내비게이션 바 위에 띄운다', (tester) async {
    final sheet = await open(tester);
    expect(sheet.bottom, 800 - 34 - 8);
    expect(tester.getRect(find.byKey(content)).bottom, sheet.bottom);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('키보드가 열리면 키보드 위에 띄운다', (tester) async {
    final sheet = await open(tester, keyboard: 300);
    expect(sheet.bottom, 800 - 300 - 8);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
