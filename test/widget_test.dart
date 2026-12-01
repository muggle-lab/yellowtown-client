import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/main.dart';
import 'package:yellow_town/public_map.dart';

class MemoryReviewStore implements ReviewStore {
  final Map<String, List<Review>> entries = {};
  bool failNextWrite = false;

  @override
  Future<List<Review>> read(String institutionId) async =>
      entries[institutionId] ?? [];

  @override
  Future<Review> add(String institutionId, String body) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('test write failure');
    }
    final review = Review(body.trim(), DateTime(2026, 11, 29));
    entries[institutionId] = [review, ...?entries[institutionId]];
    return review;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const search = Key('institution-search');
  const body = Key('review-body');
  const cameraKey = Key('example-map');

  testWidgets('지도에서 로그인 화면을 열고 제공자를 선택한 뒤 돌아온다', (tester) async {
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('로그인'));
    await tester.pumpAndSettle();
    expect(find.text('노란동네'), findsOneWidget);
    for (final label in ['네이버 로그인', '애플 로그인']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('$label 연동을 준비하고 있어요.'), findsOneWidget);
    }
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.byKey(cameraKey), findsOneWidget);
  });

  testWidgets('유형 필터와 검색 결과로 기관을 열고 지도 상태를 유지한다', (tester) async {
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '유치원'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('marker-sun')), findsOneWidget);
    expect(find.byKey(const ValueKey('marker-star')), findsNothing);

    final viewer = tester.widget<InteractiveViewer>(find.byKey(cameraKey));
    final camera = viewer.transformationController!;
    camera.value = Matrix4.diagonal3Values(1.25, 1.25, 1);
    final previous = camera.value.clone();
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), '안양천서로 177');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('result-sun')), findsOneWidget);
    expect(find.byKey(const ValueKey('result-star')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('result-sun')));
    await tester.pumpAndSettle();
    expect(find.text('운영 시간'), findsOneWidget);
    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();
    expect(camera.value, previous);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '유치원'))
          .selected,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    expect(find.text('최근 검색'), findsOneWidget);
    expect(find.text('안양천서로 177'), findsOneWidget);
    await tester.enterText(find.byKey(search), '없는 기관');
    await tester.pumpAndSettle();
    expect(find.text('검색 결과가 없어요.'), findsOneWidget);
  });

  testWidgets('빈 후기 차단, 저장 실패 후 재시도, 같은 기관 후기 탭으로 복귀', (tester) async {
    final store = MemoryReviewStore()..failNextWrite = true;
    await tester.pumpWidget(YellowTown(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marker-sun')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 후기를 남겨주세요'), findsOneWidget);
    final otherReview = sampleReviews['sun']!.first.body;
    expect(find.text(otherReview), findsNothing);
    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('marker-star')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 후기를 남겨주세요'), findsOneWidget);
    await tester.tap(find.text('후기 작성하기'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, '후기 등록');
    await tester.enterText(find.byKey(body), '   ');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.enterText(find.byKey(body), '  아이가 산책을 좋아했어요.  ');
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('후기를 저장하지 못했어요. 다시 등록해 주세요.'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(body)).controller!.text,
      '  아이가 산책을 좋아했어요.  ',
    );

    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('아이가 산책을 좋아했어요.'), findsOneWidget);
    expect(find.text('학부모 후기 1'), findsOneWidget);
    expect(find.text('후기 등록 완료'), findsOneWidget);
    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marker-sun')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text(otherReview), findsOneWidget);
    expect(await store.read('sun'), isEmpty);
    expect((await store.read('star')).single.body, '아이가 산책을 좋아했어요.');
  });
  testWidgets('공공데이터 주소 검색과 상세를 열고 예시 후기 화면으로 전환한다', (tester) async {
    final data = await tester.runAsync(() => PublicMapData.load(rootBundle));
    expect(
      data!.institutions.map((row) => row.type).toSet(),
      InstitutionType.values.toSet(),
    );
    expect(data.layers['main'], isNotEmpty);
    await tester.pumpWidget(
      YellowTown(store: MemoryReviewStore(), publicMap: data),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('공공데이터 미리보기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), '안양천서로 177');
    await tester.pumpAndSettle();
    final result = find.widgetWithText(ListTile, '꼬망꼬망어린이집');
    expect(result, findsOneWidget);
    expect(find.widgetWithText(ListTile, '덕천초등학교병설유치원'), findsNothing);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(find.text('운영 상태'), findsOneWidget);
    expect(find.text('정상'), findsOneWidget);
    expect(find.text('학부모 후기'), findsNothing);
    await tester.tap(find.byTooltip('기관 상세 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('예시 지도 보기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('marker-sun')), findsOneWidget);
  });
}
