import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yellow_town/shared_reviews.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/main.dart';
import 'package:yellow_town/public_map.dart';

class MissingCoordinatesBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final text = await rootBundle.loadString(key);
    if (!key.endsWith('anyang_institutions.json')) return text;
    final rows = jsonDecode(text) as List;
    rows.first['latitude'] = null;
    return jsonEncode(rows);
  }
}

class MemoryReviewStore implements ReviewStore {
  final Map<String, List<Review>> entries = {};
  bool failNextWrite = false;

  @override
  Future<List<Review>> read(String institutionId) async =>
      entries[institutionId] ?? [];

  @override
  Future<Review> add(
    String institutionId,
    String body, {
    String nickname = '익명 보호자',
    int? rating,
  }) async {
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
  final mapRequests = <Uri>[];
  final mapRows = <Map<String, dynamic>>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/rest/v1/kindergartens') {
          mapRequests.add(request.url);
          return http.Response.bytes(
            utf8.encode(jsonEncode(mapRows)),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/auth/v1/token') {
          return http.Response(
            jsonEncode({
              'access_token': 'test-session',
              'token_type': 'bearer',
              'refresh_token': 'test-refresh',
              'user': {
                'id': 'user-a',
                'aud': 'authenticated',
                'created_at': '2026-01-01T00:00:00Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          'false',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const search = Key('institution-search');
  const body = Key('review-body');
  const cameraKey = Key('example-map');

  testWidgets('공공 지도 재검색은 이동한 영역을 서버에 보내고 새 기관을 표시한다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    final record = {
      ...data.institutions.first.disclosure,
      'kindercode': 'new-code',
    };
    mapRows.add({'disclosure': record});
    await tester.pumpWidget(
      YellowTown(store: MemoryReviewStore(), publicMap: data),
    );
    await tester.pumpAndSettle();
    final camera = tester
        .widget<InteractiveViewer>(find.byKey(cameraKey))
        .transformationController!;
    final button = find.text('현 지도에서 검색');
    camera.value = Matrix4.translationValues(-10, 0, 0);
    await tester.pumpAndSettle();
    expect(mapRequests, isEmpty);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final first = mapRequests.single.queryParametersAll;
    expect(first['latitude'], hasLength(2));
    expect(first['longitude'], hasLength(2));
    final marker = find.byKey(const ValueKey('marker-kindergarten:new-code'));
    expect(marker, findsOneWidget);
    mapRows.clear();
    camera.value = Matrix4.translationValues(-40, 0, 0);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(mapRequests, hasLength(2));
    expect(
      mapRequests.last.queryParametersAll['longitude'],
      isNot(first['longitude']),
    );
    expect(marker, findsNothing);
  });

  testWidgets('현 지도에서 검색하면 현재 영역의 마커만 표시한다', (tester) async {
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    final button = find.text('현 지도에서 검색');
    final marker = find.byKey(const ValueKey('marker-sun'));
    expect(button, findsNothing);
    expect(marker, findsOneWidget);
    final viewer = tester.widget<InteractiveViewer>(find.byKey(cameraKey));
    final camera = viewer.transformationController!;
    camera.value = Matrix4.translationValues(-2000, 0, 0);
    await tester.pumpAndSettle();
    expect(marker, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(button, findsNothing);
    expect(marker, findsNothing);
    camera.value = Matrix4.identity();
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(marker, findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('지도에서 로그인 화면을 열고 제공자를 선택한 뒤 돌아온다', (tester) async {
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('로그인'));
    await tester.pumpAndSettle();
    expect(find.text('노란동네'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsOneWidget);
    for (final label in ['애플 로그인']) {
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
    await tester.binding.handlePopRoute();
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
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('marker-star')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 후기를 남겨주세요'), findsOneWidget);
    await tester.tap(find.text('후기 작성하기'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, '작성 완료');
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
    expect(find.text('학부모 후기 1'), findsNothing);
    expect(find.text('후기 등록 완료'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marker-sun')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text(otherReview), findsOneWidget);
    expect(await store.read('sun'), isEmpty);
    expect((await store.read('star')).single.body, '아이가 산책을 좋아했어요.');
  });
  testWidgets('실제 유치원을 검색하고 등록한 후기를 같은 기관의 지도 마커에서 읽는다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    expect(data.institutions.map((row) => row.type).toSet(), {
      InstitutionType.kindergarten,
    });
    final school = data.institutions.singleWhere(
      (row) => row.name == '덕천초등학교병설유치원',
    );
    final store = MemoryReviewStore();
    await tester.pumpWidget(YellowTown(store: store, publicMap: data));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), '전파로 27');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, school.name));
    await tester.pumpAndSettle();
    expect(find.text('원아 현황'), findsOneWidget);
    await tester.tap(find.text('교육·운영'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('연령별 학급 편성'));
    await tester.pumpAndSettle();
    expect(find.text('학급 수'), findsOneWidget);
    await tester.tap(find.text('한눈에 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('교육·운영'));
    await tester.pumpAndSettle();
    expect(find.text('학급 수'), findsOneWidget);
    await tester.tap(find.text('한눈에 보기'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListView).hitTestable().last,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('후기 작성하기'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(body), '공개 기관 후기 테스트');
    await tester.pumpAndSettle();
    await tester.tap(find.text('작성 완료'));
    await tester.pumpAndSettle();
    expect(store.entries.keys, [school.id]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('marker-${school.id}')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ListView).hitTestable().last,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text('공개 기관 후기 테스트'), findsOneWidget);
  });
  testWidgets('좌표가 없는 유치원도 이름 검색으로 상세를 열 수 있다', (tester) async {
    final data = (await tester.runAsync(
      () => PublicMapData.load(MissingCoordinatesBundle()),
    ))!;
    final school = data.institutions.first;
    expect(school.position, isNull);
    await tester.pumpWidget(
      YellowTown(store: MemoryReviewStore(), publicMap: data),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('marker-${school.id}')), findsNothing);
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), school.name);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('result-${school.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('기본정보'));
    await tester.pumpAndSettle();
    expect(find.text(school.fullAddress), findsOneWidget);
  });
  testWidgets('후기 등록은 로그인 성공 후 작성 화면을 열고 기존 세션에서는 바로 연다', (tester) async {
    final school = Institution.publicRecord(
      name: '테스트 유치원',
      code: 'school-a',
      timing: '20262',
      hours: '',
      address: '',
      position: null,
      operator: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SharedReviews(institution: school)),
      ),
    );
    final register = find.text('후기 등록하기');
    expect(find.byType(TextField), findsNothing);
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('카카오 로그인'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(register, findsOneWidget);
    expect(find.text('후기 작성'), findsNothing);
    await tester.tap(register);
    await tester.pumpAndSettle();
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    await tester.pumpAndSettle();
    expect(find.text('후기 작성'), findsOneWidget);
    expect(find.text(school.name), findsOneWidget);
    await tester.tap(find.byTooltip('후기 작성 닫기'));
    await tester.pumpAndSettle();
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('후기 작성'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsNothing);
  });
}
