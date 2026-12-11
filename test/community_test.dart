import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/community_data.dart';
import 'package:yellow_town/community/community_widgets.dart';

import 'package:yellow_town/community/neighborhood_settings_sheet.dart';
import 'package:yellow_town/community/neighborhood_stories.dart';
import 'package:yellow_town/community/neighborhood_verification.dart';
import 'package:yellow_town/community/stories_entry_card.dart';

const _gunpo = Community(id: '41410', province: '경기도', name: '군포시');
const _uiwang = Community(id: '41430', province: '경기도', name: '의왕시');

class _UnmappedApi extends DemoCommunityApi {
  _UnmappedApi() : super(currentUserId: () => 'me');

  @override
  Future<AreaLookup> lookup(NLatLng position) async =>
      const UnmappedArea('화성시 동탄구');
}

DemoCommunityApi _api({LocatedArea? area}) => DemoCommunityApi(
  currentUserId: () => 'me',
  currentUserName: () => '테스트맘',
  area: area,
);

Future<void> _open(
  WidgetTester tester,
  CommunityApi api, {
  SuggestedQuestion? question,
  LocationFix fix = const GotLocation(NLatLng(37.39, 126.92)),
  List<LocationFix>? fixes,
}) async {
  final queue = [...?fixes];
  await tester.pumpWidget(
    MaterialApp(
      home: NeighborhoodStoriesScreen(
        question: question,
        services: CommunityServices(
          api: api,
          locate: () async => queue.isEmpty ? fix : queue.removeAt(0),
          signIn: (_) async => true,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => StoriesEntryCard.animateBorder = false);
  test('받침에 맞는 조사를 붙인다', () {
    expect(josa('안양7동', '을', '를'), '안양7동을');
    expect(josa('종로1가', '을', '를'), '종로1가를');
    expect(josa('안양7동', '으로', '로'), '안양7동으로');
    expect(josa('가남읍', '으로', '로'), '가남읍으로');
    expect(josa('성산리', '으로', '로'), '성산리로');
    expect(josa('구일', '으로', '로'), '구일로');
  });

  testWidgets('인증 전에는 근처 커뮤니티를 읽고, 글쓰기에서 인증한 뒤 글을 올린다', (tester) async {
    final api = _api();
    await _open(tester, api);

    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.text('근처'), findsOneWidget);
    expect(find.text('안양7동 근처예요'), findsOneWidget);
    expect(find.text('병설유치원 2027 추첨 결과 나왔나요?'), findsOneWidget);

    await tester.tap(find.text('동안구'));
    await tester.pumpAndSettle();
    expect(find.text('병설유치원 2027 추첨 결과 나왔나요?'), findsNothing);
    expect(find.text('중앙공원 놀이터 오늘 붐벼요'), findsOneWidget);
    await tester.tap(find.text('전체'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('write-post')));
    await tester.pumpAndSettle();
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsOneWidget);
    expect(find.text('안양7동으로 인증하고 글쓰기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();

    expect(find.text('글쓰기'), findsOneWidget);
    expect(find.textContaining('안양시 커뮤니티에 올라가요'), findsOneWidget);
    await tester.tap(find.text('나눔'));
    await tester.enterText(find.byKey(const Key('post-title')), '아기 옷 나눔해요');
    await tester.enterText(
      find.byKey(const Key('post-body')),
      '90 사이즈 겨울옷이에요.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('submit-post')));
    await tester.pumpAndSettle();

    expect(find.text('아기 옷 나눔해요'), findsOneWidget);
    expect(find.byKey(const Key('verify-banner')), findsNothing);
    expect(find.text('근처'), findsNothing);
    final post = (await api.posts(DemoCommunityApi.anyang)).first;
    expect(post.topic, '나눔');
    expect(post.district, '만안구');
    expect(post.dong, '안양7동');
    expect(post.authorName, '테스트맘');
  });

  testWidgets('댓글 입력은 인증을 먼저 요청하고, 인증 뒤 답글을 남긴다', (tester) async {
    await _open(tester, _api());
    await tester.tap(find.text('병설유치원 2027 추첨 결과 나왔나요?'));
    await tester.pumpAndSettle();
    expect(find.text('하늘아빠'), findsOneWidget);
    expect(find.text('· 작성자 · 5분 전'), findsOneWidget);

    await tester.tap(find.text('답글 달기').first);
    await tester.pumpAndSettle();
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();

    expect(find.text('하늘아빠님에게 답글'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('comment-input')), '저도 받았어요');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-comment')));
    await tester.pumpAndSettle();
    expect(find.text('저도 받았어요'), findsOneWidget);
    expect(find.text('댓글 4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('like-post')));
    await tester.pumpAndSettle();
    expect(find.text('공감 4'), findsOneWidget);
  });

  testWidgets('동네가 2곳이면 바꿀 동네를 고른 뒤 인증한다', (tester) async {
    final api = _api();
    await api.verify(
      const LocatedArea(community: _gunpo, district: null, dong: '산본동'),
    );
    await api.verify(
      const LocatedArea(community: _uiwang, district: null, dong: '내손동'),
    );
    await _open(tester, api);

    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('내 동네 설정'), findsOneWidget);
    expect(find.byKey(const Key('add-neighborhood')), findsNothing);
    expect(find.textContaining('2곳을 모두 인증했어요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('browse-communities')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('community-search')), '만안');
    await tester.pumpAndSettle();
    await tester.tap(find.text('안양시'));
    await tester.pumpAndSettle();
    expect(find.text('안양7동 근처예요'), findsOneWidget);

    await tester.tap(find.byKey(const Key('write-post')));
    await tester.pumpAndSettle();
    expect(find.text('동네 바꾸고 인증하기'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect(find.text('어느 동네를 바꿀까요?'), findsOneWidget);
    await tester.tap(find.text('내손동'));
    await tester.pumpAndSettle();

    expect(find.text('글쓰기'), findsOneWidget);
    final mine = await api.myNeighborhoods();
    expect(mine.map((n) => n.dong), ['산본동', '안양7동']);
  });

  testWidgets('다른 동네를 둘러보다 글쓰기를 누르면 인증하지 않고 안내만 한다', (tester) async {
    final api = _api(
      area: const LocatedArea(community: _gunpo, district: null, dong: '산본동'),
    );
    await _open(tester, api, fixes: [const LocationFailed()]);
    await tester.tap(find.text('안양시'));
    await tester.pumpAndSettle();
    expect(find.text('이 동네에 있다면 인증하고 글을 쓸 수 있어요.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('write-post')));
    await tester.pumpAndSettle();
    expect(find.text('안양시는 지금 인증할 수 없어요'), findsOneWidget);
    expect(find.text('산본동'), findsOneWidget);
    expect(find.textContaining('인증하기'), findsNothing);
    await tester.tap(find.byKey(const Key('keep-browsing')));
    await tester.pumpAndSettle();

    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.text('지금 위치는 산본동이라 안양시에는 글을 쓸 수 없어요.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('verify-banner')),
        matching: find.text('인증'),
      ),
      findsNothing,
    );
    expect(find.byKey(const Key('write-post')), findsNothing);

    // 글 상세의 공감에서도 같은 안내가 뜨고, 이동하면 상세를 닫고 피드로 간다.
    await tester.tap(find.text('병설유치원 2027 추첨 결과 나왔나요?'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('like-post')));
    await tester.pumpAndSettle();
    expect(find.text('안양시는 지금 인증할 수 없어요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('go-to-here')));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
    expect(find.text('산본동 근처예요'), findsOneWidget);
    expect(find.byKey(const Key('write-post')), findsOneWidget);
    expect(await api.myNeighborhoods(), isEmpty);
  });

  testWidgets('인증한 동네가 있어도 다른 동네 둘러보기에서 인증할 수 없는 이유를 보여준다', (tester) async {
    final api = _api();
    await api.verify(
      const LocatedArea(community: _gunpo, district: null, dong: '산본동'),
    );
    await _open(tester, api);
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('browse-communities')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('의왕시'));
    await tester.pumpAndSettle();

    expect(find.text('동네 이야기 - 의왕시'), findsOneWidget);
    expect(find.text('둘러보기'), findsOneWidget);
    expect(find.text('의왕시를 둘러보는 중이에요'), findsOneWidget);
    expect(find.text('지금 위치는 안양7동이라 의왕시에는 글을 쓸 수 없어요.'), findsOneWidget);
    expect(find.byKey(const Key('write-post')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('verify-banner')),
        matching: find.text('인증'),
      ),
      findsNothing,
    );
  });

  testWidgets('내 동네 설정의 동네 추가는 지금 위치로 인증하고 그 동네로 간다', (tester) async {
    final api = _api(
      area: const LocatedArea(community: _gunpo, district: null, dong: '산본동'),
    );
    await _open(tester, api, fixes: [const LocationFailed()]);
    await tester.tap(find.text('안양시'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-neighborhood')));
    await tester.pumpAndSettle();
    expect(find.text('지금 위치로 동네를 인증할까요?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
    expect((await api.myNeighborhoods()).map((n) => n.dong), ['산본동']);
  });

  testWidgets('위치 권한이 없으면 시군구를 골라 읽기 모드로 들어간다', (tester) async {
    await _open(tester, _api(), fix: const LocationDenied());
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    expect(find.text('설정에서 위치 권한 켜기'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('community-search')), '상록구');
    await tester.pumpAndSettle();
    expect(find.text('안산시'), findsOneWidget);
    expect(find.text('안양시'), findsNothing);
    await tester.tap(find.text('안산시'));
    await tester.pumpAndSettle();
    expect(find.text('안산시를 둘러보는 중이에요'), findsOneWidget);
  });

  testWidgets('매핑 없는 지역은 준비 중 안내와 알림 신청을 보여준다', (tester) async {
    final api = _UnmappedApi();
    await _open(tester, api);
    expect(
      find.text(
        '화성시 동탄구는 최근 행정구역이 바뀐 곳이라 커뮤니티를 연결하고 있어요. '
        '준비되면 알림으로 알려드릴게요.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('알림 받기'));
    await tester.pumpAndSettle();
    expect(api.alertRequests, {'화성시 동탄구'});
    expect(find.text('준비되면 알려드릴게요.'), findsOneWidget);
    expect(find.byKey(const Key('community-search')), findsOneWidget);
  });

  testWidgets('내 동네 설정에서 동네를 바꿔 보고, 지우고, 다시 추가한다', (tester) async {
    final api = _api();
    await api.verify(
      const LocatedArea(community: _gunpo, district: null, dong: '산본동'),
    );
    await api.verify(DemoCommunityApi(seed: false).demoArea);
    await _open(tester, api);
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);

    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(
      find.text('군포시 · ${DateTime.now().month}월 ${DateTime.now().day}일 인증'),
      findsOneWidget,
    );
    expect(find.textContaining('안양시 만안구 ·'), findsOneWidget);
    expect(find.text('내 동네 설정이 무엇인가요?'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(NeighborhoodSettingsSheet),
        matching: find.text('안양7동'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);

    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('안양7동 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('안양7동을 삭제할까요?'), findsOneWidget);
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(NeighborhoodSettingsSheet),
        matching: find.text('안양7동'),
      ),
      findsNothing,
    );
    expect(find.text('내 동네 설정'), findsOneWidget);
    expect((await api.myNeighborhoods()).map((n) => n.dong), ['산본동']);

    await tester.tap(find.byKey(const Key('add-neighborhood')));
    await tester.pumpAndSettle();
    expect(find.text('지금 위치로 동네를 인증할까요?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect((await api.myNeighborhoods()).map((n) => n.dong), ['산본동', '안양7동']);
    expect(find.byKey(const Key('verify-banner')), findsNothing);
  });

  testWidgets('인증 전 내 동네 설정은 근처 동네를 안내한다', (tester) async {
    await _open(tester, _api());
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('아직 인증한 동네가 없어요'), findsOneWidget);
    expect(find.text('지금 안양7동 근처를 보고 있어요.'), findsOneWidget);
    expect(find.byKey(const Key('add-neighborhood')), findsOneWidget);
  });

  testWidgets('홈 질문 카드는 질문을 돌아가며 보여주고 눌린 질문을 알려준다', (tester) async {
    SuggestedQuestion? asked;
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: StoriesEntryCard(
              onAsk: (q) => asked = q,
              onOpen: () => opened++,
            ),
          ),
        ),
      ),
    );
    String shown() => tester
        .widgetList<Text>(find.textContaining('Q. '))
        .last
        .data!
        .substring(3);
    final first = shown();
    expect(suggestedQuestions.map((q) => q.text), contains(first));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final second = shown();
    expect(second, isNot(first));
    await tester.tap(find.byKey(const Key('ask-suggested-question')));
    expect(asked?.text, second);
    await tester.tap(find.byKey(const Key('open-stories-feed')));
    expect(opened, 1);
  });

  testWidgets('질문 카드에서 들어오면 인증 뒤 그 질문으로 글쓰기를 시작한다', (tester) async {
    await _open(tester, _api(), question: suggestedQuestions[1]);
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect(find.text('주말에 진료 가능한 소아과 있을까요?'), findsOneWidget);
    final selected = tester
        .widgetList<Pill>(find.byType(Pill))
        .where((p) => p.selected)
        .map((p) => p.label);
    expect(selected, contains('병원'));
  });

  testWidgets('질문 카드로 들어와도 지금 위치를 모르면 피드만 연다', (tester) async {
    await _open(
      tester,
      _api(),
      question: suggestedQuestions.first,
      fix: const LocationDenied(),
    );
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsNothing);
  });

  testWidgets('여는 동안에는 내비게이션 제목을 보여주지 않는다', (tester) async {
    final located = Completer<LocationFix>();
    await tester.pumpWidget(
      MaterialApp(
        home: NeighborhoodStoriesScreen(
          services: CommunityServices(
            api: _api(),
            locate: () => located.future,
            signIn: (_) async => true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('동네이야기'), findsNothing);
    located.complete(const GotLocation(NLatLng(37.39, 126.92)));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
  });

  testWidgets('질문 카드 테두리는 동작 줄이기 설정에서도 계속 돈다', (tester) async {
    StoriesEntryCard.animateBorder = true;
    addTearDown(() => StoriesEntryCard.animateBorder = false);
    Widget card({bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Center(
            child: StoriesEntryCard(onAsk: (_) {}, onOpen: () {}),
          ),
        ),
      ),
    );
    await tester.pumpWidget(card());
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(card(still: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
