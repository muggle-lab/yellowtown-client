import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/institution_info.dart';
import 'package:yellow_town/public_map.dart';

Future<void> pumpInfo(
  WidgetTester tester,
  Institution institution, {
  double textScale = 1,
  double height = 5000,
}) async {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(360, height),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: InstitutionInfo(
            key: ValueKey(institution.id),
            institution: institution,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> expandAll(WidgetTester tester) async {
  for (final title in ['설립일·교육청 등 더보기', '교직원', '방과후과정', '통학차량', '보험']) {
    if (find.text(title).evaluate().isEmpty) continue;
    await tester.ensureVisible(find.text(title));
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }
}

Institution school(Map<String, dynamic> disclosure) => Institution.publicRecord(
  name: '테스트 유치원',
  code: 'school-a',
  timing: '20262',
  hours: '',
  address: '',
  position: null,
  operator: '',
  disclosure: disclosure,
);

void main() {
  testWidgets('모든 유치원의 한눈에 보기가 큰 글자에서도 넘치지 않는다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final institution in data.institutions) {
        await pumpInfo(tester, institution, textScale: scale);
        await expandAll(tester);
        expect(
          tester.takeException(),
          isNull,
          reason: '${institution.name} ×$scale',
        );
      }
    }
  });

  testWidgets('공시 자료가 없으면 충족률 카드를 숨기고 섹션에 안내한다', (tester) async {
    await pumpInfo(tester, school(const {}));
    expect(find.text('원아·학급 현황'), findsNothing);
    expect(find.text('공시 자료가 없어요.'), findsNWidgets(3));
    expect(find.text('원아 현황'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text('자료 없음'), findsWidgets);
  });

  testWidgets('원아 수가 비면 충족률을 계산하지 않고 원아가 없는 연령은 숨긴다', (tester) async {
    await pumpInfo(
      tester,
      school(const {
        'enrollment': {
          'capacity': 40,
          'groups': [
            {'label': '만 3세', 'capacity': 20, 'classes': 1, 'children': null},
            {'label': '만 4세', 'capacity': 20, 'classes': 1, 'children': 18},
            {'label': '혼합', 'capacity': 0, 'classes': 0, 'children': 0},
          ],
        },
      }),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('충족률'), findsNothing);
    expect(find.text('만 3세'), findsOneWidget);
    expect(find.text('혼합'), findsNothing);
    // 직전 공시가 없으면 출처만 보여준다.
    expect(find.text('출처'), findsOneWidget);
    expect(find.text('공시차수별 원아 수'), findsNothing);
  });

  testWidgets('바로가기를 누르면 그 섹션으로 이동하고 스크롤하면 표시가 따라온다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    await pumpInfo(tester, data.institutions.first, height: 600);
    Finder shortcut(String name) => find.byKey(ValueKey('shortcut-$name'));
    Color? color(String name) => tester
        .widget<Material>(
          find
              .ancestor(of: shortcut(name), matching: find.byType(Material))
              .first,
        )
        .color;
    double headingTop(String name) => tester
        .getTopLeft(
          find.byWidgetPredicate(
            (widget) =>
                widget is Text && widget.data == name && widget.key == null,
          ),
        )
        .dy;

    expect(color('원아 현황'), brandYellow);
    for (final name in ['교육·운영', '기본정보', '시설·환경']) {
      await tester.tap(shortcut(name));
      await tester.pumpAndSettle();
      expect(headingTop(name), inInclusiveRange(60, 90), reason: name);
      expect(color(name), brandYellow);
      expect(color('원아 현황'), isNot(brandYellow));
    }
    await tester.drag(find.text('건물'), const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(color('원아 현황'), brandYellow);
  });

  testWidgets('기본정보 값은 복사 버튼이 있어도 같은 위치에서 시작한다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    final institution = data.institutions.first;
    await pumpInfo(tester, institution);
    final left = tester.getTopLeft(find.text(institution.fullAddress)).dx;
    for (final value in [
      institution.operator,
      institution.disclosure['phone'] as String,
    ]) {
      expect(tester.getTopLeft(find.text(value)).dx, left);
    }
  });
}
