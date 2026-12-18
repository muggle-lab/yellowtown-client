import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/push_banner.dart';

void main() {
  testWidgets('상단 알림 교체, 탭, 위로 밀기, 5초 자동 닫기', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: key, home: const Scaffold()),
    );
    final banner = PushBanner();
    final opened = <String>[];
    Future<void> show(String title) async {
      banner.show(key.currentState!.overlay!, title, () => opened.add(title));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await show('댓글');
    await show('답글');
    expect(find.text('댓글'), findsNothing);
    await tester.tap(find.text('노란동네'));
    await tester.pump();
    expect(opened, ['답글']);
    expect(find.text('답글'), findsNothing);

    await show('댓글');
    await tester.drag(find.text('댓글'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(find.text('댓글'), findsNothing);

    await show('댓글');
    await tester.pump(const Duration(milliseconds: 4600));
    expect(find.text('댓글'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('댓글'), findsNothing);
    expect(opened, ['답글']);
  });
}
