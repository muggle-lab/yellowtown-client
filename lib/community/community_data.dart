import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile_name.dart';

/// Users may verify at most this many neighborhoods. Verification never
/// expires; moving means replacing one of them.
const maxNeighborhoods = 2;

class AlreadyVerifiedException implements Exception {
  const AlreadyVerifiedException();
}

const postTopics = ['유치원', '놀이·체험', '병원', '나눔', '일반'];

/// One city community. General districts (일반구) of a city share one
/// community, so 안양시 has the districts 만안구 and 동안구.
class Community {
  const Community({
    required this.id,
    required this.province,
    required this.name,
    this.districts = const [],
  });

  /// Representative 시군구 code (server `communities.id`).
  final String id;
  final String province;
  final String name;

  /// District labels inside the city, empty when the city has none.
  final List<String> districts;

  bool get hasDistricts => districts.length > 1;

  @override
  bool operator ==(Object other) => other is Community && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A neighborhood the user verified by being there.
class Neighborhood {
  const Neighborhood({
    required this.community,
    required this.district,
    required this.dong,
    required this.verifiedAt,
    this.code = '',
  });

  final Community community;

  /// 시군구 code the user verified in (server `user_neighborhoods.district`).
  final String code;

  /// District label inside the community, null for cities without 일반구.
  final String? district;

  /// 행정동 name, shown next to the user's posts and comments.
  final String dong;
  final DateTime verifiedAt;
}

/// Where the server placed the user's coordinates.
sealed class AreaLookup {
  const AreaLookup();
}

class LocatedArea extends AreaLookup {
  const LocatedArea({
    required this.community,
    required this.district,
    required this.dong,
    this.code = '',
    this.position,
  });

  final Community community;
  final String? district;
  final String dong;

  /// 시군구 code of the area.
  final String code;

  /// Coordinates the area was looked up from, sent again to verify so the
  /// server decides the neighborhood itself. Never stored.
  final NLatLng? position;

  String get fullName => [community.name, ?district, dong].join(' ');
}

/// The 시군구 is not in the community mapping yet, usually right after an
/// administrative change.
class UnmappedArea extends AreaLookup {
  const UnmappedArea(this.areaName, {this.district = ''});
  final String areaName;

  /// 시군구 code that has no community yet.
  final String district;
}

class CommunityPost {
  CommunityPost({
    required this.id,
    required this.communityId,
    required this.topic,
    required this.district,
    required this.title,
    required this.body,
    required this.authorId,
    required this.authorName,
    required this.dong,
    required this.createdAt,
    this.photos = const [],
    this.likes = 0,
    this.liked = false,
    this.comments = 0,
  });

  final String id;
  final String communityId;
  final String topic;
  bool get hasTopicTag => topic != '일반' && topic.isNotEmpty;

  /// District the post is about; null means the whole city.
  final String? district;
  final String title;
  final String body;
  final String authorId;
  final String authorName;
  final String dong;
  final DateTime createdAt;
  final List<ImageProvider> photos;
  int likes;
  bool liked;
  int comments;
}

class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorName,
    required this.dong,
    required this.body,
    required this.createdAt,
    this.parentId,
    this.replyToCommentId,
  });

  final String id;
  final String postId;
  final String? parentId;
  final String? replyToCommentId;
  final String authorId;
  final String authorName;
  final String dong;
  final String body;
  final DateTime createdAt;
}

/// Everything the 동네이야기 screens need from the server.
///
/// The app sends coordinates only to [lookup]; the server reverse-geocodes
/// them and never stores them (see supabase/community-regions.md).
abstract class CommunityApi {
  String? get currentUserId;
  User? get profileUser;
  Future<Map<String, ImageProvider>> authorPhotos(
    String postId,
    Set<String> ids,
  );

  Future<AreaLookup> lookup(NLatLng position);
  Future<List<Neighborhood>> myNeighborhoods();

  /// Verifies [area]. Replaces [replacing], or the neighborhood already in
  /// the same community, and otherwise adds one while under the limit.
  Future<Neighborhood> verify(LocatedArea area, {Neighborhood? replacing});
  Future<void> removeNeighborhood(Neighborhood neighborhood);

  Future<List<CommunityPost>> posts(Community community);
  Future<CommunityPost> createPost({
    required Neighborhood author,
    required String topic,
    required String? district,
    required String title,
    required String body,
    List<Uint8List> photos = const [],
  });
  Future<void> deletePost(CommunityPost post);
  Future<void> reportPost(CommunityPost post);
  Future<void> blockAuthor(CommunityPost post);
  Future<void> setLiked(CommunityPost post, bool liked);

  Future<List<CommunityComment>> comments(CommunityPost post);
  Future<CommunityComment> addComment(
    CommunityPost post, {
    required Neighborhood author,
    required String body,
    String? parentId,
    String? replyToCommentId,
  });

  /// Asks to be told when [area] gets a community.
  Future<void> requestAreaAlert(UnmappedArea area);
}

/// In-memory stand-in for tests and screen previews. Every location
/// resolves to [demoArea] and nothing survives an app restart.
class DemoCommunityApi implements CommunityApi {
  DemoCommunityApi({
    String? Function()? currentUserId,
    String Function()? currentUserName,
    LocatedArea? area,
    bool seed = true,
  }) : _userId = currentUserId ?? _supabaseUserId,
       _useSessionProfile = currentUserId == null,
       _userName = currentUserName ?? _supabaseUserName,
       demoArea = area ?? _defaultArea {
    if (seed) _seed();
  }

  @override
  Future<Map<String, ImageProvider>> authorPhotos(
    String postId,
    Set<String> ids,
  ) async => {};

  final bool _useSessionProfile;
  @override
  User? get profileUser =>
      _useSessionProfile ? Supabase.instance.client.auth.currentUser : null;

  final String? Function() _userId;
  final String Function() _userName;
  final LocatedArea demoArea;

  static String? _supabaseUserId() =>
      Supabase.instance.client.auth.currentUser?.id;
  static String _supabaseUserName() =>
      profileName(Supabase.instance.client.auth.currentUser?.userMetadata) ??
      '익명 보호자';

  static const anyang = Community(
    id: '41170',
    province: '경기도',
    name: '안양시',
    districts: ['만안구', '동안구'],
  );
  static const _defaultArea = LocatedArea(
    community: anyang,
    district: '만안구',
    dong: '안양7동',
  );

  final _neighborhoods = <Neighborhood>[];
  final _blocked = <(String?, String)>{};
  final _reports = <(String, String)>{};

  @override
  Future<void> reportPost(CommunityPost post) async {
    _reports.add((_requireUser(), post.id));
  }

  @override
  Future<void> blockAuthor(CommunityPost post) async {
    _blocked.add((_requireUser(), post.authorId));
  }

  final _posts = <CommunityPost>[];
  final _comments = <CommunityComment>[];
  final _alerts = <String>{};
  var _nextId = 0;

  Set<String> get alertRequests => Set.unmodifiable(_alerts);

  String _id() => 'demo-${_nextId++}';

  void _seed() {
    final now = DateTime.now();
    CommunityPost post(
      String topic,
      String? district,
      String title,
      String body,
      String author,
      String dong,
      Duration ago,
      int likes,
    ) {
      final item = CommunityPost(
        id: _id(),
        communityId: anyang.id,
        topic: topic,
        district: district,
        title: title,
        body: body,
        authorId: 'demo-$author',
        authorName: author,
        dong: dong,
        createdAt: now.subtract(ago),
        likes: likes,
      );
      _posts.add(item);
      return item;
    }

    final first = post(
      '유치원',
      '만안구',
      '병설유치원 2027 추첨 결과 나왔나요?',
      '처음학교로 일반모집 넣었는데 아직 문자가 안 와서요. 다른 분들은 결과 받으셨는지 궁금해요.',
      '햇살맘',
      '안양7동',
      const Duration(minutes: 12),
      3,
    );
    post(
      '놀이·체험',
      '동안구',
      '중앙공원 놀이터 오늘 붐벼요',
      '오후 3시 기준 미끄럼틀 줄이 길어요. 참고하세요.',
      '도토리',
      '평촌동',
      const Duration(minutes: 38),
      5,
    );
    post(
      '병원',
      '만안구',
      '주말 소아과 진료하는 곳 있을까요',
      '열이 38도인데 토요일 오후에도 여는 곳 찾아요.',
      '콩콩이네',
      '비산동',
      const Duration(hours: 1),
      1,
    );
    post(
      '나눔',
      '동안구',
      '유아 킥보드 나눔합니다',
      '바퀴 멀쩡해요. 호계동 근처 직거래 가능해요.',
      '하늘아빠',
      '호계동',
      const Duration(hours: 2),
      0,
    );
    CommunityComment comment(
      String author,
      String dong,
      String body,
      Duration ago, {
      String? parent,
    }) {
      final item = CommunityComment(
        id: _id(),
        postId: first.id,
        parentId: parent,
        authorId: 'demo-$author',
        authorName: author,
        dong: dong,
        body: body,
        createdAt: now.subtract(ago),
      );
      _comments.add(item);
      return item;
    }

    final top = comment(
      '하늘아빠',
      '석수동',
      '저는 어제 저녁에 문자 왔어요. 앱에서 먼저 확인해 보세요!',
      const Duration(minutes: 8),
    );
    comment(
      '햇살맘',
      '안양7동',
      '앗 앱에 떠 있었네요. 감사합니다',
      const Duration(minutes: 5),
      parent: top.id,
    );
    comment(
      '도토리',
      '박달동',
      '대기 3번 받았어요. 대기 순번 빠지는 속도 아시는 분?',
      const Duration(minutes: 2),
    );
    first.comments = 3;
  }

  String _requireUser() {
    final id = _userId();
    if (id == null) throw StateError('로그인이 필요해요.');
    return id;
  }

  @override
  String? get currentUserId => _userId();

  @override
  Future<AreaLookup> lookup(NLatLng position) async => demoArea;

  @override
  Future<List<Neighborhood>> myNeighborhoods() async =>
      _userId() == null ? const [] : List.unmodifiable(_neighborhoods);

  @override
  Future<Neighborhood> verify(
    LocatedArea area, {
    Neighborhood? replacing,
  }) async {
    _requireUser();
    final verified = Neighborhood(
      community: area.community,
      district: area.district,
      dong: area.dong,
      verifiedAt: DateTime.now(),
    );
    if (_neighborhoods.any((n) => n.community == area.community)) {
      throw const AlreadyVerifiedException();
    }
    final index = replacing == null ? -1 : _neighborhoods.indexOf(replacing);
    if (index >= 0) {
      _neighborhoods[index] = verified;
    } else if (_neighborhoods.length < maxNeighborhoods) {
      _neighborhoods.add(verified);
    } else {
      throw StateError('동네는 $maxNeighborhoods곳까지 인증할 수 있어요.');
    }
    return verified;
  }

  @override
  Future<void> removeNeighborhood(Neighborhood neighborhood) async {
    _neighborhoods.remove(neighborhood);
  }

  @override
  Future<List<CommunityPost>> posts(Community community) async =>
      _posts
          .where(
            (p) =>
                p.communityId == community.id &&
                !_blocked.contains((currentUserId, p.authorId)),
          )
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<CommunityPost> createPost({
    required Neighborhood author,
    required String topic,
    required String? district,
    required String title,
    required String body,
    List<Uint8List> photos = const [],
  }) async {
    final post = CommunityPost(
      id: _id(),
      communityId: author.community.id,
      topic: topic,
      district: district,
      title: title,
      body: body,
      authorId: _requireUser(),
      authorName: _userName(),
      dong: author.dong,
      createdAt: DateTime.now(),
      photos: [for (final bytes in photos) MemoryImage(bytes)],
    );
    _posts.add(post);
    return post;
  }

  @override
  Future<void> deletePost(CommunityPost post) async {
    if (post.authorId != _requireUser()) {
      throw StateError('내 글만 삭제할 수 있어요.');
    }
    _posts.remove(post);
    _comments.removeWhere((c) => c.postId == post.id);
  }

  @override
  Future<void> setLiked(CommunityPost post, bool liked) async {
    _requireUser();
    if (post.liked == liked) return;
    post
      ..liked = liked
      ..likes += liked ? 1 : -1;
  }

  @override
  Future<List<CommunityComment>> comments(CommunityPost post) async =>
      _comments
          .where(
            (c) =>
                c.postId == post.id &&
                !_blocked.contains((currentUserId, c.authorId)),
          )
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<CommunityComment> addComment(
    CommunityPost post, {
    required Neighborhood author,
    required String body,
    String? parentId,
    String? replyToCommentId,
  }) async {
    final comment = CommunityComment(
      id: _id(),
      postId: post.id,
      parentId: parentId,
      replyToCommentId: replyToCommentId,
      authorId: _requireUser(),
      authorName: _userName(),
      dong: author.dong,
      body: body,
      createdAt: DateTime.now(),
    );
    _comments.add(comment);
    post.comments++;
    return comment;
  }

  @override
  Future<void> requestAreaAlert(UnmappedArea area) async {
    _alerts.add(area.areaName);
  }
}
