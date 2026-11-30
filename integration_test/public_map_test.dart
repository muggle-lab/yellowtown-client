import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yellow_town/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('실제 앱 시작 후 공공지도에서 주소를 검색하고 운영 상태를 확인한다', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    expect(find.textContaining('공공데이터 미리보기'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '어린이집'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('institution-search')),
      '안양천서로 177',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '꼬망꼬망어린이집'));
    await tester.pumpAndSettle();
    expect(find.text('운영 상태'), findsOneWidget);
    expect(find.text('정상'), findsOneWidget);

    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '어린이집'))
          .selected,
      isTrue,
    );
    await tester.tap(find.byTooltip('꼬망꼬망어린이집'));
    await tester.pumpAndSettle();
    expect(find.text('운영 상태'), findsOneWidget);
    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('예시 지도 보기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('marker-sun')), findsOneWidget);
  });
}
