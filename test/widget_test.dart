import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:yellow_town/review_skeleton.dart';
import 'package:yellow_town/school_markers.dart';
import 'dart:async' show Completer;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yellow_town/shared_reviews.dart';
import 'package:yellow_town/empty_reviews.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/community/community_data.dart';
import 'package:yellow_town/community/neighborhood_stories.dart';
import 'package:yellow_town/community/neighborhood_verification.dart';
import 'package:yellow_town/community/stories_entry_card.dart';
import 'package:yellow_town/favorites.dart';
import 'package:yellow_town/main.dart';
import 'package:yellow_town/town_loading_indicator.dart';
import 'package:yellow_town/institution_search.dart';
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

class TestDeviceStore extends Fake implements DeviceReviewStore {}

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
  final profilePosts = <Map<String, dynamic>>[];
  final profileRows = <Map<String, dynamic>>[];
  final profileRequests = <Uri>[];
  var deletionStatus = 502;
  final mapRequests = <Uri>[];
  final mapRows = <Map<String, dynamic>>[];
  String? profileSearchCode;
  var cafeCalls = 0;
  var eligible = false;
  setUpAll(() async {
    StoriesEntryCard.animateBorder = false;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/functions/v1/naver-reviews') {
          final body = jsonDecode(request.body);
          if (body['code'] == 'empty' ||
              body['code'] == profileSearchCode ||
              (body['code'] == 'blog-only' &&
                  body['source'] == 'cafearticle')) {
            return http.Response(
              '{"items":[]}',
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          expect(body['code'], anyOf('school-a', 'blog-only'));
          expect(body['source'], anyOf('blog', 'cafearticle'));
          final blog = body['source'] == 'blog';
          if (!blog) cafeCalls++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'query': '안양시 "테스트 유치원"',
                'items': [
                  {
                    'title': '<b>유치원</b> &amp; 후기',
                    'description': blog ? '블로그 내용' : '카페 내용',
                    'link': blog
                        ? 'https://example.org/blog'
                        : 'https://example.org/post',
                    if (blog) 'bloggername': '별맘' else 'cafename': '동네모임',
                  },
                  if (!blog)
                    for (var i = 2; i <= 30; i++)
                      {
                        'title': '글 $i',
                        'description': '내용 $i',
                        'link': 'https://example.org/$i',
                        'cafename': '카페 $i',
                      },
                ],
              }),
            ),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path ==
            '/rest/v1/public_kindergarten_review_summaries') {
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/rpc/can_read_reviews') {
          return http.Response(
            jsonEncode(eligible),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/community_comment_list') {
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/community_feed') {
          expect(request.url.queryParameters['author_id'], 'eq.user-a');
          expect(
            request.url.queryParameters['order'],
            startsWith('created_at.desc'),
          );
          return http.Response.bytes(
            utf8.encode(jsonEncode(profilePosts)),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/reviews' &&
            request.url.queryParameters.containsKey('author_id')) {
          profileRequests.add(request.url);
          return http.Response.bytes(
            utf8.encode(jsonEncode(profileRows)),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/reviews' ||
            request.url.path == '/rest/v1/visible_reviews') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                {
                  'body': '공개된 학부모 후기',
                  'created_at': '2026-12-01T00:00:00Z',
                  'rating': 4,
                },
              ]),
            ),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/rest/v1/kindergartens') {
          mapRequests.add(request.url);
          final params = request.url.queryParameters;
          final cursor = params['code'];
          final limit = int.tryParse(params['limit'] ?? '') ?? 1000;
          final page = mapRows
              .where((row) {
                if (cursor == null || !cursor.startsWith('gt.')) return true;
                return (row['code'] as String).compareTo(cursor.substring(3)) >
                    0;
              })
              .take(limit);
          return http.Response.bytes(
            utf8.encode(jsonEncode(page.toList())),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/functions/v1/delete-account') {
          expect(request.method, 'POST');
          expect(request.headers['Authorization'], 'Bearer test-session');
          return http.Response('', deletionStatus, request: request);
        }
        if (request.url.path == '/auth/v1/user' && request.method == 'PUT') {
          final data = jsonDecode(request.body)['data'];
          expect(data['nickname'], '햇살맘');
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'id': 'user-a',
                'aud': 'authenticated',
                'created_at': '2026-01-01T00:00:00Z',
                'user_metadata': data,
              }),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/auth/v1/logout') {
          return http.Response('', 204, request: request);
        }
        if (request.url.path == '/auth/v1/token') {
          return http.Response(
            jsonEncode({
              'access_token': 'test-session',
              'token_type': 'bearer',
              'refresh_token': 'test-refresh',
              'user': {
                'id': 'user-a',
                'email': 'qa@example.test',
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
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  const search = Key('institution-search');
  const body = Key('review-body');
  const cameraKey = Key('example-map');

  Future<void> waitForSearch(WidgetTester tester, String label) async {
    for (var i = 0; i < 100 && find.text(label).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(label), findsOneWidget);
    await tester.pumpAndSettle();
  }

  testWidgets('학부모 후기 0건 화면은 제목과 빈 안내를 표시한다', (tester) async {
    final school = Institution.publicRecord(
      name: '테스트 유치원',
      code: 'empty',
      timing: '20262',
      hours: '',
      address: '',
      position: null,
      operator: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmptyReviews(school: school, onWrite: () {}),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('학부모 후기')).dy,
      lessThan(tester.getTopLeft(find.text('아직 노랑동네 학부모 후기가 없어요')).dy),
    );
    await waitForSearch(tester, '네이버에서 직접 검색 ↗');
  });

  for (final code in ['empty', 'school-a', 'blog-only']) {
    testWidgets('학부모 후기 0건 연관 후기 표시 $code', (tester) async {
      final school = Institution.publicRecord(
        name: '테스트 유치원',
        code: code,
        timing: '20262',
        hours: '',
        address: '',
        position: null,
        operator: '',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyReviews(school: school, onWrite: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(RelatedPostsSkeleton), findsOneWidget);
      expect(find.byType(TownLoadingIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await waitForSearch(tester, code == 'empty' ? '네이버에서 직접 검색 ↗' : '전체 보기');
      expect(find.byType(TownLoadingIndicator), findsNothing);
      expect(find.text('첫 후기 작성하기'), findsOneWidget);
      expect(find.text('네이버 블로그 · 별맘'), findsNothing);
      expect(
        find.textContaining('네이버 카페 ·'),
        findsNWidgets(code == 'school-a' ? 5 : 0),
      );
      expect(find.text('아직 노랑동네 학부모 후기가 없어요'), findsOneWidget);
      expect(
        find.text('전체 보기'),
        code == 'empty' ? findsNothing : findsOneWidget,
      );
    });
  }
  testWidgets('검색 화면은 입력 전까지 기관 목록을 요청하지 않는다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    final before = mapRequests.length;
    await tester.pumpWidget(
      MaterialApp(
        home: InstitutionSearch(
          institutions: const [],
          region: '',
          databaseMap: data,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(mapRequests.length, before);
    expect(find.text('최근 검색어가 없어요'), findsOneWidget);
    await tester.enterText(find.byKey(search), '양산');
    await tester.pumpAndSettle();
    expect(mapRequests.length, before + 1);
    expect(find.text('검색 결과가 없어요'), findsOneWidget);
    expect(find.textContaining('‘양산’과 일치하는 곳'), findsOneWidget);
    await tester.tap(find.text('다시 검색하기'));
    await tester.pumpAndSettle();
    expect(find.text('최근 검색어가 없어요'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byKey(search)).focusNode!.hasFocus,
      isTrue,
    );
    expect(
      mapRequests.removeLast().queryParameters['order'],
      startsWith('code.asc'),
    );
  });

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
    expect(button, findsNothing);
    final first = mapRequests.single.queryParametersAll;
    expect(first['latitude'], hasLength(2));
    expect(first['longitude'], hasLength(2));
    final marker = find.byKey(const ValueKey('marker-kindergarten:new-code'));
    expect(marker, findsOneWidget);
    mapRows.clear();
    camera.value = Matrix4.translationValues(-40, 0, 0);
    await tester.pumpAndSettle();
    expect(mapRequests, hasLength(2));
    expect(
      mapRequests.last.queryParametersAll['longitude'],
      isNot(first['longitude']),
    );
    expect(marker, findsNothing);
  });

  test('700곳 클러스터는 확대하면 작은 그룹으로 나뉘고 원래 줌에서 다시 묶인다', () {
    final selection = SchoolClusterSelection();
    final schools = {
      for (var i = 0; i < 700; i++)
        NMarker(
          id: 'kindergarten:$i',
          position: NLatLng(36.1 + (i ~/ 35) * .015, 127.47 + (i % 35) * .014),
        ),
    };
    expect(selection.build(schools, 6, (_) {}).single.caption?.text, '700');
    final bounds = selection.select(schools.toList(), 6);
    expect(schools.every((m) => bounds.containsPoint(m.position)), isTrue);
    final expanded = selection.build(schools, 10, (_) {});
    expect(expanded.length, inInclusiveRange(2, 200));
    expect(
      expanded.fold<int>(
        0,
        (total, m) =>
            total + (m.caption == null ? 1 : int.parse(m.caption!.text)),
      ),
      700,
    );
    expect(selection.build(schools, 6, (_) {}).single.caption?.text, '700');
  });

  test('6곳을 모두 포함하는 범위로 확대하고 가까운 두 곳도 다시 묶지 않는다', () {
    final rows = List.generate(
      6,
      (i) => <String, dynamic>{
        'code': 's$i',
        'latitude': 37.4 + i * 0.00001,
        'longitude': 126.9 + (i == 5 ? 0.002 : i * 0.00001),
      },
    );
    final selection = SchoolClusterSelection();
    final original = summaryMarkers(rows, (_, _) {});
    expect(selection.build(original, 11, (_) {}).single.caption?.text, '6');
    final bounds = selection.select(original.toList(), 11);
    expect(original.every((m) => bounds.containsPoint(m.position)), isTrue);
    final detail = {
      for (final row in rows)
        NMarker(
          id: 'kindergarten:${row['code']}',
          position: NLatLng(row['latitude'], row['longitude']),
        ),
    };
    expect(
      selection.build(detail, 14, (_) {}).map((m) => m.info.id),
      unorderedEquals(original.map((m) => m.info.id)),
    );
    expect(selection.build(detail, 11, (_) {}).single.caption?.text, '6');
  });

  test('넓은 지도는 상세 공시 없이 다음 페이지까지 조회하고 확대 시 클러스터를 해제한다', () async {
    final before = mapRequests.length;
    addTearDown(mapRows.clear);
    mapRows.addAll(
      List.generate(
        1001,
        (i) => {
          'code': i.toString().padLeft(4, '0'),
          'latitude': 37.4,
          'longitude': 127.1,
          'school_name': '테스트유치원',
        },
      ),
    );
    final rows = await schoolRows(
      const NLatLngBounds(
        southWest: NLatLng(33, 125),
        northEast: NLatLng(39, 130),
      ),
      summary: true,
      current: () => true,
    );
    expect(rows, hasLength(1001));
    expect(mapRequests.length, before + 2);
    expect(mapRequests.last.queryParameters['code'], 'gt.0999');
    expect(
      mapRequests.last.queryParameters['select'],
      isNot(contains('recruitments')),
    );
    final marker = summaryMarkers([rows!.last], (_, _) {}).single;
    expect(marker.position.latitude, 37.4);
    final markers = summaryMarkers(rows, (_, _) {});
    expect(schoolClusters(markers, 14, (_, _) {}).single.caption?.text, '1001');
    expect(schoolClusters(markers, 16, (_, _) {}), hasLength(1001));
  });

  testWidgets('지도를 이동하면 자동으로 현재 영역의 마커만 표시한다', (tester) async {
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

    expect(button, findsNothing);
    expect(marker, findsNothing);
    camera.value = Matrix4.identity();
    await tester.pumpAndSettle();

    expect(marker, findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('위치 권한 조회가 응답하지 않아도 지도 로딩을 끝내고 안내한다', (tester) async {
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    final pending = Completer<bool>();
    await tester.pumpWidget(
      YellowTown(
        publicMap: data,
        useNaverMap: true,
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          hasLocationPermission: () => pending.future,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('내 위치에서 가까운 곳부터\n지도에서 찾아보세요'), findsOneWidget);
    expect(find.byType(TownLoadingIndicator), findsNothing);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('내 위치에서 가까운 곳부터\n지도에서 찾아보세요'), findsOneWidget);
  });

  for (final granted in [false, true]) {
    testWidgets('앱 시작 시 위치 권한 확인 및 설정 안내 (허용 $granted)', (tester) async {
      var checks = 0;
      await tester.pumpWidget(
        YellowTown(
          useNaverMap: true,
          store: MemoryReviewStore(),
          community: CommunityServices(
            api: DemoCommunityApi(currentUserId: () => null),
            hasLocationPermission: () async {
              checks++;
              return granted;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.text('내 위치에서 가까운 곳부터\n지도에서 찾아보세요');
      expect(title, granted ? findsNothing : findsOneWidget);
      if (!granted) {
        await tester.tap(find.text('위치 없이 둘러보기'));
        await tester.pumpAndSettle();
        expect(title, findsNothing);
      }
      expect(checks, 1);
    });
  }

  testWidgets('작은 화면에서도 마커 세 개와 위치 권한 선택지를 표시한다', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      YellowTown(
        useNaverMap: true,
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          hasLocationPermission: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.image(const AssetImage('assets/kindergarten-marker.png')),
      findsNWidgets(3),
    );
    expect(find.text('위치 권한 허용하기'), findsOneWidget);
    final skip = find.text('위치 없이 둘러보기');
    await tester.ensureVisible(skip);
    await tester.pumpAndSettle();
    await tester.tap(skip);
    await tester.pumpAndSettle();
    expect(skip, findsNothing);
  });

  testWidgets('백그라운드 복귀 시 미허용이면 한 번만 다시 안내한다', (tester) async {
    var granted = true;
    var checks = 0;
    await tester.pumpWidget(
      YellowTown(
        useNaverMap: true,
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          hasLocationPermission: () async {
            checks++;
            return granted;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    Future<void> resume() async {
      lifecycle(AppLifecycleState.inactive);
      lifecycle(AppLifecycleState.hidden);
      lifecycle(AppLifecycleState.paused);
      lifecycle(AppLifecycleState.hidden);
      lifecycle(AppLifecycleState.inactive);
      lifecycle(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    final title = find.text('내 위치에서 가까운 곳부터\n지도에서 찾아보세요');
    granted = false;
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(title, findsOneWidget);
    expect(find.text('위치 권한 허용하기'), findsOneWidget);
    await resume();
    expect(title, findsOneWidget);
    await tester.tap(find.text('위치 없이 둘러보기'));
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    await resume();
    expect(title, findsOneWidget);
    granted = true;
    await resume();
    expect(title, findsNothing);
    await resume();
    expect(checks, 6);
    expect(title, findsNothing);
  });

  testWidgets('현재 위치 버튼은 왼쪽 아래, 동네이야기 버튼은 오른쪽 아래에 있다', (tester) async {
    await tester.pumpWidget(
      YellowTown(
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          locate: () async => const LocationDenied(),
          hasLocationPermission: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(Scaffold).first);
    final location = tester.getCenter(
      find.widgetWithIcon(FloatingActionButton, Icons.my_location_rounded),
    );
    final stories = find.byKey(const Key('tab-stories'));
    expect(location.dx, lessThan(screen.width / 2));
    expect(location.dy, lessThan(tester.getTopLeft(stories).dy));
    // 위치 권한이 없으면 홈에서 권한 시트만 뜨고, 취소하면 홈에 그대로 있다.
    await tester.tap(stories);
    await tester.pumpAndSettle();
    expect(find.text('위치 정보 사용 설정'), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-permission-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('위치 정보 사용 설정'), findsNothing);
    expect(stories, findsOneWidget);
    expect(find.byKey(const Key('community-switcher')), findsNothing);
  });

  testWidgets('한쪽에만 safe area가 있어도 동네이야기 카드는 현위치 버튼과 같은 여백으로 붙는다', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2622, 1206);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      YellowTown(
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          locate: () async => const LocationDenied(),
          hasLocationPermission: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(Scaffold).first);
    final location = find.widgetWithIcon(
      FloatingActionButton,
      Icons.my_location_rounded,
    );
    final stories = find.byKey(const Key('open-neighborhood-stories'));
    for (final padding in const [
      FakeViewPadding(right: 180, bottom: 63),
      FakeViewPadding(left: 180, bottom: 63),
    ]) {
      tester.view.padding = padding;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(location).dx, 60);
      expect(screen.width - tester.getTopRight(stories).dx, 60);
    }
  });

  testWidgets('탭을 옮겨도 지도 상태를 유지하고 검색은 연 탭으로 돌아간다', (tester) async {
    await tester.pumpWidget(
      YellowTown(
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          locate: () async => const GotLocation(NLatLng(37.39, 126.92)),
          hasLocationPermission: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final camera = tester
        .widget<InteractiveViewer>(find.byKey(cameraKey))
        .transformationController!;
    camera.value = Matrix4.diagonal3Values(1.25, 1.25, 1);
    final moved = camera.value.clone();
    final stories = find.byKey(const Key('community-switcher')).hitTestable();
    final map = find.byKey(cameraKey).hitTestable();

    await tester.tap(find.byKey(const Key('tab-stories')));
    await tester.pumpAndSettle();
    expect(stories, findsOneWidget);
    expect(map, findsNothing);
    // 글쓰기 버튼은 탭 바 위에 놓인다.
    expect(
      tester.getBottomLeft(find.byKey(const Key('write-post'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('tab-map'))).dy),
    );

    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('동네 이야기로 돌아가기'));
    await tester.pumpAndSettle();
    expect(stories, findsOneWidget);

    // 검색 결과를 고르면 지도 탭에서 상세를 연다.
    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(search), '안양천서로 177');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('result-sun')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(map, findsOneWidget);
    expect(camera.value, moved);

    await tester.tap(find.byKey(const Key('open-institution-search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('홈으로 돌아가기'));
    await tester.pumpAndSettle();
    expect(map, findsOneWidget);

    // 지도가 아닌 탭에서 뒤로 가면 앱을 닫지 않고 지도로 돌아간다.
    await tester.tap(find.byKey(const Key('tab-stories')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(map, findsOneWidget);
  });

  testWidgets('홈 배너는 현위치 버튼 옆, 탭 바 위에 놓이고 동네 이야기를 연다', (tester) async {
    await tester.pumpWidget(
      YellowTown(
        store: MemoryReviewStore(),
        community: CommunityServices(
          api: DemoCommunityApi(currentUserId: () => null),
          locate: () async => const GotLocation(NLatLng(37.39, 126.92)),
          hasLocationPermission: () async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final banner = find.byKey(const Key('open-neighborhood-stories'));
    final card = tester.getRect(banner);
    final search = tester.getRect(
      find.byKey(const Key('open-institution-search')),
    );
    expect(card.bottom, lessThan(search.top));
    final location = tester.getRect(find.byType(FloatingActionButton));
    expect(location.right, lessThan(card.left));
    expect(location.center.dy, moreOrLessEquals(card.center.dy));
    await tester.tap(find.byKey(const Key('ask-suggested-question')));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    expect(find.byType(NeighborhoodStoriesScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-map')));
    await tester.pumpAndSettle();
    expect(banner, findsOneWidget);
  });

  testWidgets('Android 로그인 화면에는 애플 로그인이 없다', (tester) async {
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('카카오 로그인'), findsOneWidget);
    expect(find.text('애플 로그인'), findsNothing);
  });

  testWidgets(
    '지도에서 로그인 화면을 열고 제공자를 선택한 뒤 돌아온다',
    (tester) async {
      await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-profile')));
      await tester.pumpAndSettle();
      expect(find.text('노란동네'), findsOneWidget);
      expect(find.text('카카오 로그인'), findsOneWidget);
      await tester.tap(find.text('애플 로그인'));
      await tester.pump();
      for (final label in ['애플 로그인', '카카오 로그인']) {
        final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, label),
        );
        expect(button.onPressed, isNull);
      }
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byKey(cameraKey), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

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
    expect(find.text('검색 결과가 없어요'), findsOneWidget);
  });

  testWidgets('빈 후기 차단, 저장 실패 후 재시도, 같은 기관 후기 탭으로 복귀', (tester) async {
    final store = MemoryReviewStore()..failNextWrite = true;
    await tester.pumpWidget(YellowTown(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marker-sun')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    final otherReview = sampleReviews['sun']!.first.body;
    expect(find.text(otherReview), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('marker-star')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    expect(find.text('아직 노랑동네 학부모 후기가 없어요'), findsOneWidget);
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
    // 기본 800×600에서는 이 유치원 마커가 홈 배너 밑에 놓인다.
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
    expect(find.text('원아·학급 현황'), findsOneWidget);
    expect(find.text('충족률 95%'), findsOneWidget);
    expect(find.byType(Tab), findsNWidgets(2));
    Future<void> expand(String title) async {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }

    expect(find.text('교사 5명 · 기간제/강사 8명'), findsOneWidget);
    await expand('교직원');
    expect(find.text('일반교사수'), findsOneWidget);
    // 다른 탭에 다녀와도 펼친 항목이 그대로 남는다.
    expect(find.text('공시차수별 원아 수'), findsOneWidget);
    await tester.tap(find.text('학부모 후기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('한눈에 보기'));
    await tester.pumpAndSettle();
    expect(find.text('일반교사수'), findsOneWidget);
    await expand('통학차량');
    expect(find.text('차량운영여부'), findsOneWidget);
    await tester.drag(
      find.byKey(PageStorageKey('institution-info-${school.id}')),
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
      find.byKey(PageStorageKey('institution-info-${school.id}')),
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
    expect(find.text('기본정보'), findsNWidgets(2));
    expect(find.text(school.fullAddress), findsOneWidget);
  });
  testWidgets('비회원은 연관 후기만 볼 수 있으며 작성 시 로그인한다', (tester) async {
    final beforeSearch = cafeCalls;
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
    await waitForSearch(tester, '전체 보기');
    expect(find.byType(TownLoadingIndicator), findsNothing);
    expect(find.text('공개된 학부모 후기'), findsNothing);
    expect(find.byTooltip('후기 더보기'), findsNothing);
    expect(
      tester.getTopLeft(find.text('연관 후기')).dy,
      greaterThan(tester.getTopLeft(find.text('학부모 후기가 잠겨 있어요')).dy),
    );
    expect(find.text('네이버 카페 · 동네모임'), findsOneWidget);
    expect(find.text('네이버 블로그 · 별맘'), findsNothing);
    expect(find.textContaining('네이버 카페 ·'), findsNWidgets(5));
    expect(find.text('글 5'), findsOneWidget);
    expect(find.text('글 6'), findsNothing);
    await tester.tap(find.text('전체 보기'));
    await tester.pumpAndSettle();
    void expectWhiteBar() {
      final material = find
          .descendant(of: find.byType(AppBar), matching: find.byType(Material))
          .first;
      final bar = tester.widget<Material>(material);
      expect(bar.color, Colors.white);
      expect(bar.elevation, 0);
      expect(bar.surfaceTintColor, Colors.transparent);
    }

    expectWhiteBar();
    expect(find.text('유치원 & 후기'), findsNWidgets(2));
    await tester.tap(find.text('블로그'));
    await tester.pumpAndSettle();
    expect(find.text('네이버 블로그 · 별맘'), findsOneWidget);
    expect(find.text('네이버 카페 · 동네모임'), findsNothing);
    await tester.tap(find.text('카페'));
    await tester.pumpAndSettle();
    expect(find.text('네이버 블로그 · 별맘'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('글 30'),
      350,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expectWhiteBar();
    final barBottom = tester.getBottomLeft(find.byType(AppBar)).dy;
    for (final label in ['전체', '카페', '블로그']) {
      final chip = find.widgetWithText(ChoiceChip, label);
      expect(tester.getTopLeft(chip).dy, closeTo(barBottom, 1));
      expect(chip.hitTestable(), findsOneWidget);
    }
    await tester.tap(find.text('블로그'));
    await tester.pumpAndSettle();
    expect(find.text('네이버 블로그 · 별맘'), findsOneWidget);
    expect(cafeCalls - beforeSearch, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final register = find.text('후기 작성하기');
    await tester.tap(register);
    await tester.pumpAndSettle();
    expect(find.text('카카오 로그인'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('공개된 학부모 후기'), findsNothing);
    await tester.tap(register);
    await tester.pumpAndSettle();
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    await tester.pumpAndSettle();

    expect(find.text('후기 작성'), findsOneWidget);
    expect(find.text('카카오 로그인'), findsNothing);
  });
  for (final hasReview in [false, true]) {
    testWidgets('로그인 회원의 후기 작성 여부에 따른 열람 및 연관 후기 표시 $hasReview', (
      tester,
    ) async {
      eligible = hasReview;
      addTearDown(() {
        eligible = false;
      });
      await Supabase.instance.client.auth.signInWithPassword(
        email: 'qa@example.test',
        password: 'fixture',
      );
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
      await waitForSearch(tester, '전체 보기');
      expect(
        find.text('공개된 학부모 후기'),
        hasReview ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('학부모 후기가 잠겨 있어요'),
        hasReview ? findsNothing : findsOneWidget,
      );
      expect(find.text('네이버 카페 · 동네모임'), findsOneWidget);
    });
  }
  testWidgets('내 후기에서 지도 영역 밖 유치원의 학부모 후기 탭을 연다', (tester) async {
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    final data = (await tester.runAsync(() => PublicMapData.load(rootBundle)))!;
    final school = data.institutions.first;
    profileSearchCode = school.id.substring('kindergarten:'.length);
    for (final body in ['첫 번째 후기', '두 번째 후기']) {
      profileRows.add({
        'body': body,
        'rating': 4,
        'created_at': '2026-12-01T00:00:00Z',
        'kindergartens': {
          'disclosure': {
            for (final key in [
              'kindercode',
              'name',
              'hours',
              'timing',
              'address',
              'operator',
            ])
              key: school.disclosure[key],
          },
        },
      });
    }
    await tester.pumpWidget(
      YellowTown(store: TestDeviceStore(), publicMap: data.withRecords([])),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(profileRequests.single.queryParameters['author_id'], 'eq.user-a');
    expect(find.text('첫 번째 후기'), findsOneWidget);
    await tester.tap(find.text('두 번째 후기'));
    await waitForSearch(tester, '네이버에서 직접 검색 ↗');
    expect(find.text(school.name).hitTestable(), findsOneWidget);
    expect(
      DefaultTabController.of(
        tester.element(
          find.descendant(
            of: find.byType(TabBar),
            matching: find.text('학부모 후기'),
          ),
        ),
      ).index,
      1,
    );
    final sheet = tester.getRect(find.byType(BottomSheet));
    await tester.dragFrom(
      sheet.topCenter + const Offset(0, 16),
      Offset(0, sheet.height),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
    expect(profileRequests.length, 2);
  });
  testWidgets('계정 관리에서 메뉴 순서와 앱버전을 확인하고 탈퇴와 로그아웃을 취소한다', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: '노란동네',
      packageName: 'yellowtown',
      version: '1.2.3',
      buildNumber: '4',
      buildSignature: '',
    );
    final auth = Supabase.instance.client.auth;
    await auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('계정 관리'), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsWidgets);
    await tester.tap(find.byTooltip('계정 관리'));
    await tester.pumpAndSettle();
    final rows = tester.widgetList<ListTile>(find.byType(ListTile));
    final login = find.text('로그인 정보');
    final email = find.text('qa@example.test');
    final center = tester.getCenter(find.byWidget(rows.first)).dy;
    final textCenter =
        (tester.getTopLeft(login).dy + tester.getBottomLeft(email).dy) / 2;
    expect(textCenter, closeTo(center, 0.5));
    expect(
      tester.getCenter(find.byWidget(rows.first.leading!)).dy,
      closeTo(center, 0.5),
    );
    expect(rows.skip(1).map((row) => (row.title as Text).data), [
      '차단한 사용자',
      '앱 버전',
    ]);
    expect(find.text('qa@example.test'), findsOneWidget);
    expect(find.text('활동 설정'), findsOneWidget);
    expect(find.text('앱 정보'), findsOneWidget);
    final version = tester.widget<Text>(find.text('1.2.3'));
    expect(version.style?.fontSize, 15);
    expect(version.style?.fontWeight, FontWeight.w500);
    expect(version.style?.color, const Color(0xff657183));
    expect((rows.elementAt(1).trailing as Icon).color, const Color(0xff97a1ad));
    for (final action in ['회원탈퇴', '로그아웃']) {
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(BottomSheet, '$action할까요?'), findsOneWidget);
      final dismiss = find.widgetWithText(FilledButton, '괜찮아요');
      expect(
        tester.getSize(dismiss),
        tester.getSize(find.widgetWithText(FilledButton, action)),
      );
      await tester.tap(dismiss);
      await tester.pumpAndSettle();
      expect(auth.currentUser, isNotNull);
    }
    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(auth.currentUser, isNull);
    expect(find.byKey(const Key('tab-profile')).hitTestable(), findsOneWidget);
    expect(find.byKey(cameraKey).hitTestable(), findsOneWidget);
  });
  testWidgets('탈퇴 실패 후 재시도하면 현재 계정의 찜과 세션을 정리한다', (tester) async {
    final auth = Supabase.instance.client.auth;
    await auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    final favorites = SchoolFavorites.instance;
    final user = auth.currentUser!.id;
    await favorites.toggle(user, institutions.first);
    await favorites.toggle('other', institutions.first);
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('계정 관리'));
    await tester.pumpAndSettle();
    for (final status in [502, 204]) {
      deletionStatus = status;
      await tester.tap(find.text('회원탈퇴'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '회원탈퇴'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(auth.currentUser?.id, status == 502 ? user : null);
      expect(
        favorites.contains(await favorites.ready, user, institutions.first),
        status == 502,
      );
    }
    expect(
      favorites.contains(await favorites.ready, 'other', institutions.first),
      isTrue,
    );
    expect(find.byKey(const Key('tab-profile')).hitTestable(), findsOneWidget);
  });
  testWidgets('프로필 행을 눌러 닉네임을 바꾸고 새 후기 표시를 미리 본다', (tester) async {
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    await tester.tap(find.text('qa@example.test'));
    await tester.pumpAndSettle();
    expect(find.text('프로필 수정'), findsOneWidget);
    FilledButton save() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '저장하기'));
    expect(save().onPressed, isNull);

    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    await tester.pumpAndSettle();
    expect(find.text('앨범에서 선택'), findsOneWidget);
    expect(find.text('사진 찍기'), findsOneWidget);
    expect(find.text('카카오톡 프로필 사진 사용'), findsNothing);
    expect(find.text('기본 이미지로 변경'), findsNothing);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.text('변경됨'),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      0,
    );

    await tester.enterText(find.byType(TextField), '햇살맘!');
    await tester.pump();
    expect(save().onPressed, isNull);
    await tester.enterText(find.byType(TextField), ' 햇살맘 ');
    await tester.pump();
    expect(find.text('햇**'), findsOneWidget);
    expect(find.text('3/10'), findsOneWidget);
    await tester.tap(find.text('저장하기'));
    await tester.pumpAndSettle();
    expect(find.text('햇살맘'), findsOneWidget);
    expect(find.text('프로필을 저장했어요'), findsOneWidget);
    expect(find.text('프로필 수정'), findsNothing);
  });
  testWidgets('프로필은 각 목록의 네 번째 항목부터 더보기를 제공한다', (tester) async {
    final auth = Supabase.instance.client.auth;
    final session = await auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    final store = MemoryReviewStore();
    for (final school in institutions.take(4)) {
      await SchoolFavorites.instance.toggle(session.user!.id, school);
      await store.add(school.id, '${school.name} 방문 후기');
    }
    await tester.pumpWidget(YellowTown(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    final buttons = find.widgetWithText(TextButton, '더보기');
    expect(buttons, findsNWidgets(2));
    await tester.ensureVisible(buttons.first);
    await tester.tap(buttons.first);
    await tester.pumpAndSettle();
    final favorites = institutions.take(4).toList();
    for (final school in favorites) {
      expect(find.text(school.name), findsOneWidget);
    }
    await tester.tap(find.text(favorites.first.name));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('찜 해제'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(favorites.first.name), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(buttons, findsOneWidget);
    await tester.ensureVisible(buttons);
    await tester.tap(buttons);
    await tester.pumpAndSettle();
    for (final school in institutions.take(4)) {
      expect(find.text('${school.name} 방문 후기'), findsOneWidget);
    }
    expect(buttons, findsNothing);
  });
  testWidgets('내 게시글 미리보기와 더보기에서 상세를 열고 뒤로 가면 목록으로 돌아온다', (tester) async {
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    addTearDown(profilePosts.clear);
    for (var i = 1; i <= 4; i++) {
      profilePosts.add({
        'id': 'post-$i',
        'community_id': 'anyang',
        'topic': '일상',
        'title': '동네 글 $i',
        'body': '본문',
        'author_id': 'user-a',
        'nickname': '보호자',
        'dong_name': '안양6동',
        'created_at': '2026-12-0${5 - i}T00:00:00Z',
        'photo_paths': [],
        'like_count': 0,
        'comment_count': 0,
      });
    }
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    expect(find.text('내가 작성한 게시글'), findsOneWidget);
    expect(find.text('동네 글 3'), findsOneWidget);

    Future<void> checkBackNavigation(String title) async {
      await tester.ensureVisible(find.text(title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.text('본문'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    }

    await checkBackNavigation('동네 글 3');
    expect(find.text('동네 글 4'), findsNothing);
    final more = find.widgetWithText(TextButton, '더보기').last;
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('동네 글 4'), findsOneWidget);
    await checkBackNavigation('동네 글 4');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('동네 글 3'), findsOneWidget);
  });

  testWidgets('상세에서 찜한 유치원을 프로필에서 다시 열고 해제한다', (tester) async {
    await Supabase.instance.client.auth.signInWithPassword(
      email: 'qa@example.test',
      password: 'fixture',
    );
    await tester.pumpWidget(YellowTown(store: MemoryReviewStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('marker-sun')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('찜하기'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('찜 해제'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('찜한 유치원'));
    await tester.pumpAndSettle();
    expect(find.text('나의 후기'), findsOneWidget);
    expect(find.text('아직 작성한 게시글이 없어요.'), findsOneWidget);
    await tester.tap(find.text('햇살유치원').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('한눈에 보기'), findsOneWidget);
    await tester.tap(find.byTooltip('찜 해제'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('아직 찜한 유치원이 없어요.'), findsOneWidget);
  });
}
