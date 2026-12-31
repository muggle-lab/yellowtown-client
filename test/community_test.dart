import 'package:yellow_town/profile_avatar.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:yellow_town/community/post_detail.dart';
import 'package:yellow_town/community/community_push.dart';

import 'package:yellow_town/town_loading_indicator.dart';

import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/community_data.dart';
import 'package:yellow_town/community/community_map.dart';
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

class _SlowPostsApi extends DemoCommunityApi {
  _SlowPostsApi() : super(currentUserId: () => 'me');
  final loaded = Completer<void>();

  @override
  Future<List<CommunityPost>> posts(Community community) async {
    await loaded.future;
    return super.posts(community);
  }
}

DemoCommunityApi _api({LocatedArea? area}) => DemoCommunityApi(
  currentUserId: () => 'me',
  currentUserName: () => '테스트맘',
  area: area,
);

// Decode the real offline map in the test zone without starting a worker isolate.
class _MapAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      key == 'assets/community_map.json'
      ? File(key).readAsStringSync()
      : super.loadString(key, cache: cache);
}

Future<void> _open(
  WidgetTester tester,
  CommunityApi api, {

  LocationFix fix = const GotLocation(NLatLng(37.39, 126.92)),
  List<LocationFix>? fixes,
}) async {
  final queue = [...?fixes];
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: _MapAssets(),
      child: MaterialApp(
        home: NeighborhoodStoriesScreen(
          services: CommunityServices(
            api: api,
            locate: () async => queue.isEmpty ? fix : queue.removeAt(0),
            signIn: (_) async => true,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final isTeam in [true, false]) {
    testWidgets('같은 운영팀 닉네임이라도 계정 ID로 로고를 구분한다 (운영팀 $isTeam)', (tester) async {
      final api = _api();
      final post = CommunityPost(
        id: 'welcome',
        communityId: api.demoArea.community.id,
        topic: '일반',
        district: null,
        title: '반가워요',
        body: '환영합니다',
        authorId: isTeam ? '936a5706-3f35-4685-9840-9f9e46c7e3df' : 'other',
        authorName: '노란동네 운영팀',
        dong: '안양시',
        createdAt: DateTime.now(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PostDetailScreen(
            api: api,
            post: post,
            ensureWriter: () async => null,
            signIn: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final avatar = tester.widget<AvatarImage>(find.byType(AvatarImage).first);
      expect(find.text('운영자'), isTeam ? findsOneWidget : findsNothing);
      expect(avatar.blur, !isTeam);
      expect(
        avatar.image == const AssetImage('assets/community-team.png'),
        isTeam,
      );
    });
  }
  setUpAll(() => StoriesEntryCard.animateBorder = false);
  testWidgets('지도 공개 설정에 따라 진입 버튼을 표시하고 글쓰기를 유지한다', (tester) async {
    await _open(tester, _api());
    final map = find.text('전체 지도 보기');
    if (!showCommunityMap) {
      expect(map, findsNothing);
      expect(find.byKey(const Key('write-post')), findsOneWidget);
      return;
    }
    expect(
      tester.getCenter(map).dy,
      lessThan(tester.getCenter(find.byKey(const Key('write-post'))).dy),
    );
    await tester.tap(map);
    await tester.pumpAndSettle();
    final canvas = find.byKey(const Key('community-map-canvas'));
    expect(canvas, findsOneWidget);
    for (final label in ['경기도 안양시', '전국 보기', '내 동네', '선택한 동네']) {
      expect(find.text(label), findsNothing);
    }
    expect(find.byTooltip('확대'), findsNothing);
    expect(find.byTooltip('축소'), findsNothing);
    expect(
      tester.getBottomLeft(canvas).dy,
      tester.getSize(find.byType(Scaffold).last).height,
    );
    await tester.drag(canvas, const Offset(60, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('동네 이야기 지도'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      contains('통계청 SGIS'),
    );
    Navigator.of(tester.element(find.byType(AboutDialog))).pop();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
  });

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
    expect(find.text('안양7동 근처예요'), findsNothing);
    expect(find.text('병설유치원 2027 추첨 결과 나왔나요?'), findsOneWidget);

    expect(tester.widgetList<Pill>(find.byType(Pill)).map((p) => p.label), [
      '전체',
      '만안구',
      '동안구',
    ]);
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
    expect(find.text('주제'), findsNothing);
    expect(find.text('제목을 입력하세요.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('post-title')), '아기 옷 나눔해요');
    await tester.enterText(
      find.byKey(const Key('post-body')),
      '90 사이즈 겨울옷이에요.',
    );
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byKey(const Key('submit-post')));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    expect(find.text('아기 옷 나눔해요'), findsOneWidget);
    expect(find.byKey(const Key('verify-banner')), findsNothing);
    expect(find.text('근처'), findsNothing);
    final post = (await api.posts(DemoCommunityApi.anyang)).first;
    expect(post.topic, '일반');
    expect(post.district, '만안구');
    expect(post.dong, '안양7동');
    expect(post.authorName, '테스트맘');
  });

  testWidgets('다른 사람의 글을 신고하고 작성자를 차단하면 목록에서 숨긴다', (tester) async {
    await _open(tester, _api());
    final title = find.text('병설유치원 2027 추첨 결과 나왔나요?');
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();
    expect(find.text('삭제'), findsNothing);
    await tester.tap(find.text('신고하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('신고하기'));
    await tester.pumpAndSettle();
    expect(find.text('신고가 접수됐어요.'), findsOneWidget);
    await tester.tap(find.byTooltip('더보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('사용자 차단'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('차단하기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('community-switcher')), findsOneWidget);
    expect(title, findsNothing);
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

  testWidgets('대댓글에서 답글을 누르면 표시용 부모와 직접 수신 대상을 따로 저장한다', (tester) async {
    final api = _api();
    await _open(tester, api);
    await tester.tap(find.text('병설유치원 2027 추첨 결과 나왔나요?'));
    await tester.pumpAndSettle();
    final post = tester
        .widget<PostDetailScreen>(find.byType(PostDetailScreen))
        .post;
    final before = await api.comments(post);
    await tester.tap(find.text('답글 달기').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect(find.text('햇살맘님에게 답글'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('comment-input')), '직접 답글');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-comment')));
    await tester.pumpAndSettle();
    final saved = (await api.comments(post)).last;
    expect(saved.parentId, before.first.id);
    expect(saved.replyToCommentId, before[1].id);
  });

  testWidgets('키보드 위에 마지막 댓글 또는 선택한 답글 대상을 표시한다', (tester) async {
    final api = _api();
    final post = (await api.posts(api.demoArea.community)).first;
    final author = await api.verify(api.demoArea);
    for (var i = 0; i < 24; i++) {
      await api.addComment(post, author: author, body: '댓글 번호 $i');
    }
    await tester.pumpWidget(
      MaterialApp(
        home: PostDetailScreen(
          api: api,
          post: post,
          verified: author,
          ensureWriter: () async => author,
          signIn: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('comment-input'));
    await tester.tap(input);
    addTearDown(tester.view.resetViewInsets);
    for (final height in [120.0, 260.0]) {
      tester.view.viewInsets = FakeViewPadding(
        bottom: height * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
    }
    expect(find.text('댓글 번호 23').hitTestable(), findsOneWidget);
    tester.widget<TextField>(input).focusNode!.unfocus();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    final actions = find.text('답글 달기').hitTestable();
    for (final index in [22, 21]) {
      await tester.tap(actions.at(actions.evaluate().length - 2));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
      expect(find.text('댓글 번호 $index').hitTestable(), findsOneWidget);
      expect(find.text('댓글 번호 ${index + 1}').hitTestable(), findsNothing);
      final bottom = tester.getBottomLeft(find.byType(ListView)).dy;
      expect(tester.getBottomLeft(actions.last).dy, closeTo(bottom - 6, 1));
    }
  });

  testWidgets('알림으로 연 글은 해당 댓글까지 이동하고 실시간 알림에 새 댓글을 표시한다', (tester) async {
    final api = _api();
    final post = (await api.posts(api.demoArea.community)).first;
    final author = await api.verify(api.demoArea);
    for (var i = 0; i < 15; i++) {
      await api.addComment(post, author: author, body: '댓글 번호 $i');
    }
    final id = (await api.comments(post)).last.id;
    await tester.pumpWidget(
      MaterialApp(
        home: PostDetailScreen(
          api: api,
          post: post,
          focusCommentId: id,
          ensureWriter: () async => author,
          signIn: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('댓글 번호 14').hitTestable(), findsOneWidget);
    await api.addComment(post, author: author, body: '새 소식');
    communityPush.updates.add(post.id);
    await tester.pumpAndSettle();
    expect(find.text('새 소식'), findsOneWidget);
  });

  const sanbon = LocatedArea(community: _gunpo, district: null, dong: '산본동');

  for (final dong in ['안양7동', '평촌동']) {
    testWidgets('이미 인증한 안양시에서 동네 추가 시 인증을 갱신하지 않는다 ($dong)', (tester) async {
      final original = DemoCommunityApi(seed: false).demoArea;
      final api = _api(
        area: LocatedArea(
          community: original.community,
          district: dong == '평촌동' ? '동안구' : '만안구',
          dong: dong,
        ),
      );
      final saved = await api.verify(original);
      await _open(tester, api);
      await tester.tap(find.byKey(const Key('community-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-neighborhood')));
      await tester.pumpAndSettle();
      expect(find.text('이미 인증한 동네예요'), findsOneWidget);
      expect(find.byKey(const Key('confirm-verify')), findsNothing);
      await tester.tap(find.text('확인'));
      await tester.pumpAndSettle();
      expect((await api.myNeighborhoods()).single, same(saved));
    });
  }

  testWidgets('동네가 2곳이면 새 지역에서 동네 교체를 안내한다', (tester) async {
    final api = _api();
    await api.verify(sanbon);
    await api.verify(
      const LocatedArea(community: _uiwang, district: null, dong: '내손동'),
    );
    await _open(tester, api);

    // 지금 위치(안양)는 내 동네가 아니므로 첫 번째 내 동네를 연다.
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
    expect(find.text('전체'), findsNothing);
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('내 동네 설정'), findsOneWidget);
    expect(find.textContaining('둘러보기'), findsNothing);
    await tester.tap(find.byKey(const Key('add-neighborhood')));
    await tester.pumpAndSettle();
    expect(find.text('동네 바꾸고 인증하기'), findsOneWidget);
  });

  testWidgets('인증한 동네에는 다른 곳에 있어도 바로 글을 쓴다', (tester) async {
    final api = _api(area: sanbon);
    await api.verify(DemoCommunityApi(seed: false).demoArea);
    await _open(tester, api);

    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.byKey(const Key('verify-banner')), findsNothing);
    await tester.tap(find.byKey(const Key('write-post')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('post-title')), findsOneWidget);
    expect(find.textContaining('안양시 커뮤니티에 올라가요'), findsOneWidget);
  });

  testWidgets('내 동네 설정의 동네 추가는 지금 위치로 인증하고 그 동네로 간다', (tester) async {
    final api = _api(area: sanbon);
    await api.verify(DemoCommunityApi(seed: false).demoArea);
    await _open(tester, api);
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-neighborhood')));
    await tester.pumpAndSettle();
    expect(find.text('지금 위치로 동네를 인증할까요?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-verify')));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
    expect((await api.myNeighborhoods()).map((n) => n.dong), ['안양7동', '산본동']);
  });

  testWidgets('위치 권한이 없으면 내 동네가 있어도 권한 안내만 보여준다', (tester) async {
    final api = _api();
    await api.verify(sanbon);
    await _open(tester, api, fixes: [const LocationDenied()]);
    expect(find.text('위치 정보 사용 설정'), findsOneWidget);
    expect(find.text('내 위치 확인을 위해 설정에서 위치 정보 사용을 허용해 주세요.'), findsOneWidget);
    if (showCommunityMap) {
      await tester.tap(find.text('전체 지도 보기').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('community-map-canvas')), findsOneWidget);
      expect(find.text('내 동네'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
    } else {
      expect(find.text('전체 지도 보기', skipOffstage: false), findsNothing);
    }
    await tester.tap(find.byKey(const Key('location-permission-cancel')));
    await tester.pumpAndSettle();
    // 첫 화면이라 닫을 수 없을 때만 안내 화면이 남는다.
    expect(find.text('위치 권한이 꺼져 있어요'), findsOneWidget);
    expect(find.text('설정에서 위치 권한 켜기'), findsOneWidget);
    expect(find.byKey(const Key('community-switcher')), findsNothing);
    expect(find.byKey(const Key('write-post')), findsNothing);

    // 설정에서 권한을 켜고 앱으로 돌아오면 다시 확인한다.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);
  });

  testWidgets('위치를 확인하지 못하면 다시 시도할 수 있다', (tester) async {
    await _open(tester, _api(), fixes: [const LocationFailed()]);
    expect(find.text('현재 위치를 확인하지 못했어요'), findsOneWidget);
    await tester.tap(find.byKey(const Key('gate-action')));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.text('안양7동 근처예요'), findsNothing);
  });

  testWidgets('매핑 없는 지역은 준비 중 안내와 알림 신청을 보여준다', (tester) async {
    final api = _UnmappedApi();
    await _open(tester, api);
    expect(find.text('이 지역은 아직 준비 중이에요'), findsOneWidget);
    expect(
      find.text(
        '화성시 동탄구는 최근 행정구역이 바뀐 곳이라 커뮤니티를 연결하고 있어요. '
        '준비되면 알림으로 알려드릴게요.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('둘러보기'), findsNothing);
    await tester.tap(find.text('알림 받기'));
    await tester.pumpAndSettle();
    expect(api.alertRequests, {'화성시 동탄구'});
    expect(find.text('준비되면 알려드릴게요.'), findsOneWidget);
  });

  testWidgets('내 동네 설정에서 동네를 바꿔 보고, 지우면 남은 동네로 돌아간다', (tester) async {
    final api = _api();
    await api.verify(sanbon);
    await api.verify(DemoCommunityApi(seed: false).demoArea);
    await _open(tester, api);
    // 지금 위치(안양)가 내 동네라 안양을 먼저 연다.
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);

    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('군포시'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(NeighborhoodSettingsSheet),
        matching: find.text('산본동'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 군포시'), findsOneWidget);

    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('산본동 삭제'));
    await tester.pumpAndSettle();
    expect(find.text('산본동을 삭제할까요?'), findsOneWidget);
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(NeighborhoodSettingsSheet),
        matching: find.text('산본동'),
      ),
      findsNothing,
    );
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect((await api.myNeighborhoods()).map((n) => n.dong), ['안양7동']);
  });

  testWidgets('인증 전 내 동네 설정은 근처 동네를 안내한다', (tester) async {
    await _open(tester, _api());
    await tester.tap(find.byKey(const Key('community-switcher')));
    await tester.pumpAndSettle();
    expect(find.text('아직 인증한 동네가 없어요'), findsOneWidget);
    expect(find.text('지금 안양7동 근처를 보고 있어요.'), findsOneWidget);
    expect(find.byKey(const Key('add-neighborhood')), findsOneWidget);
  });

  testWidgets('홈 질문 카드는 질문을 돌아가며 보여주고 어디를 눌러도 목록을 연다', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: StoriesEntryCard(onOpen: () => opened++)),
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
    expect(opened, 1);
    await tester.tap(find.byKey(const Key('open-stories-feed')));
    expect(opened, 2);
  });

  testWidgets('목록 진입 시 자동으로 글쓰기나 인증을 시작하지 않는다', (tester) async {
    await _open(tester, _api());
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsNothing);
    expect(find.byKey(const Key('post-title')), findsNothing);
    expect(find.text('글쓰기'), findsOneWidget);
  });

  testWidgets('질문 카드로 들어와도 지금 위치를 모르면 피드만 연다', (tester) async {
    await _open(tester, _api(), fix: const LocationDenied());
    expect(find.text('위치 정보 사용 설정'), findsOneWidget);
    expect(find.text('글을 쓰려면 동네 인증이 필요해요'), findsNothing);
  });

  testWidgets('동네이야기 안에서 위치 권한 시트를 취소하면 이전 화면으로 돌아간다', (tester) async {
    final services = CommunityServices(
      api: _api(),
      locate: () async => const LocationDenied(),
      signIn: (_) async => true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NeighborhoodStoriesScreen(services: services),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('위치 정보 사용 설정'), findsOneWidget);
    await tester.tap(find.byKey(const Key('location-permission-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('열기'), findsOneWidget);
    expect(find.byType(NeighborhoodStoriesScreen), findsNothing);
  });

  testWidgets('여는 동안에는 빈 화면을 두고 다 불러오면 내용을 보여준다', (tester) async {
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
    expect(find.byType(TownLoadingIndicator), findsNothing);
    expect(find.byType(Text), findsNothing);
    expect(find.byType(CustomScrollView), findsNothing);
    expect(find.byKey(const Key('write-post')), findsNothing);
    located.complete(const GotLocation(NLatLng(37.39, 126.92)));
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byKey(const Key('write-post')), findsOneWidget);
  });

  testWidgets('동네가 정해져도 글을 다 가져올 때까지 아무것도 그리지 않는다', (tester) async {
    final api = _SlowPostsApi();
    await _open(tester, api);
    expect(find.byType(Text), findsNothing);
    expect(find.byKey(const Key('write-post')), findsNothing);
    api.loaded.complete();
    await tester.pumpAndSettle();
    expect(find.text('동네 이야기 - 안양시'), findsOneWidget);
    expect(find.text('병설유치원 2027 추첨 결과 나왔나요?'), findsOneWidget);
    expect(find.byKey(const Key('write-post')), findsOneWidget);
  });

  testWidgets('질문 카드 테두리는 동작 줄이기 설정에서도 계속 돈다', (tester) async {
    StoriesEntryCard.animateBorder = true;
    addTearDown(() => StoriesEntryCard.animateBorder = false);
    Widget card({bool still = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(
          body: Center(child: StoriesEntryCard(onOpen: () {})),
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
