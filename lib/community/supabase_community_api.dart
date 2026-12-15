import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile_name.dart';
import 'community_data.dart';

/// The verified-neighborhood limit was hit on the server.
class NeighborhoodLimitException implements Exception {
  const NeighborhoodLimitException();
}

/// 동네이야기 backed by the Supabase tables in
/// supabase/migrations/20261211114900_community_posts.sql and the
/// `community-location` Edge Function.
class SupabaseCommunityApi implements CommunityApi {
  SupabaseCommunityApi([SupabaseClient? client]) : _given = client;

  final SupabaseClient? _given;
  SupabaseClient get _client => _given ?? Supabase.instance.client;

  static const _photoBucket = 'community-photos';

  Future<Map<String, Community>>? _communities;

  @override
  Future<Map<String, ImageProvider>> authorPhotos(
    String postId,
    Set<String> ids,
  ) async {
    final photos = <String, ImageProvider>{};
    const batchSize = 12;
    final authors = ids.toList();
    for (var start = 0; start < authors.length; start += batchSize) {
      final batch = authors.sublist(
        start,
        min(start + batchSize, authors.length),
      );
      try {
        final response = await _client.functions.invoke(
          'community-avatars',
          body: {'post_id': postId, 'authors': batch},
        );
        final data = response.data as Map;
        for (final id in batch) {
          if (data[id] case final String encoded) {
            photos[id] = MemoryImage(base64Decode(encoded));
          }
        }
      } on Exception {
        // Keep the default avatar if this batch is unavailable.
      }
    }
    return photos;
  }

  @override
  User? get profileUser => _client.auth.currentUser;

  @override
  String? get currentUserId => profileUser?.id;

  String get _nickname =>
      profileName(_client.auth.currentUser?.userMetadata) ?? '익명 보호자';

  Future<Map<String, Community>> _byId() => _communities ??=
      () async {
        final rows = await _client
            .from('communities')
            .select('id,name,full_name,community_districts(label)')
            .order('full_name', ascending: true);
        return {for (final row in rows) row['id'] as String: _community(row)};
      }().catchError((Object e) {
        _communities = null;
        throw e;
      });

  static Community _community(Map<String, dynamic> row) {
    final name = row['name'] as String;
    final full = row['full_name'] as String;
    final province = full.endsWith(' $name')
        ? full.substring(0, full.length - name.length - 1)
        : full;
    return Community(
      id: row['id'] as String,
      province: province,
      name: name,
      // communities 조회는 community_districts(label) 행, 함수 응답은 districts 문자열 목록이다.
      districts: [
        for (final d
            in (row['community_districts'] ?? row['districts'] ?? const [])
                as List)
          if ((d is Map ? d['label'] : d) case final String label) label,
      ],
    );
  }

  Future<Map<String, dynamic>> _location(
    String action,
    NLatLng position, {
    String? replace,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'community-location',
        body: {
          'action': action,
          'lat': position.latitude,
          'lng': position.longitude,
          'replace_district': ?replace,
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on FunctionException catch (e) {
      if (e.status == 409) {
        if (e.details case {'error': 'already_verified'}) {
          throw const AlreadyVerifiedException();
        }
        throw const NeighborhoodLimitException();
      }
      rethrow;
    }
  }

  LocatedArea _located(Map<String, dynamic> data, NLatLng position) {
    final community = Map<String, dynamic>.from(data['community'] as Map);
    return LocatedArea(
      community: _community(community),
      district: data['district_label'] as String?,
      dong: data['dong'] as String,
      code: data['district'] as String,
      position: position,
    );
  }

  @override
  Future<AreaLookup> lookup(NLatLng position) async {
    final data = await _location('lookup', position);
    if (data['status'] == 'unmapped') {
      return UnmappedArea(
        data['area_name'] as String,
        district: data['district'] as String,
      );
    }
    return _located(data, position);
  }

  @override
  Future<List<Neighborhood>> myNeighborhoods() async {
    if (currentUserId == null) return const [];
    final communities = await _byId();
    final rows = await _client
        .from('my_neighborhoods')
        .select('district,dong_name,verified_at,district_label,community_id')
        .order('verified_at', ascending: true);
    return [
      for (final row in rows)
        if (communities[row['community_id']] case final community?)
          Neighborhood(
            community: community,
            district: row['district_label'] as String?,
            dong: row['dong_name'] as String,
            verifiedAt: DateTime.parse(row['verified_at'] as String).toLocal(),
            code: row['district'] as String,
          ),
    ];
  }

  @override
  Future<Neighborhood> verify(
    LocatedArea area, {
    Neighborhood? replacing,
  }) async {
    final position = area.position;
    if (position == null) throw StateError('위치 없이 인증할 수 없어요.');
    final data = await _location('verify', position, replace: replacing?.code);
    final located = _located(data, position);
    return Neighborhood(
      community: located.community,
      district: located.district,
      dong: located.dong,
      code: located.code,
      verifiedAt: DateTime.parse(data['verified_at'] as String).toLocal(),
    );
  }

  @override
  Future<void> removeNeighborhood(Neighborhood neighborhood) => _client
      .from('user_neighborhoods')
      .delete()
      .eq('district', neighborhood.code);

  CommunityPost _post(Map<String, dynamic> row) => CommunityPost(
    id: row['id'] as String,
    communityId: row['community_id'] as String,
    topic: row['topic'] as String,
    district: row['district_label'] as String?,
    title: row['title'] as String,
    body: row['body'] as String,
    authorId: row['author_id'] as String,
    authorName: row['nickname'] as String,
    dong: row['dong_name'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    photos: [
      for (final path in (row['photo_paths'] as List).cast<String>())
        NetworkImage(_client.storage.from(_photoBucket).getPublicUrl(path)),
    ],
    likes: row['like_count'] as int,
    liked: row['liked'] as bool? ?? false,
    comments: row['comment_count'] as int,
  );

  static const _postColumns =
      'id,community_id,district_label,topic,title,body,photo_paths,author_id,'
      'nickname,dong_name,like_count,comment_count,created_at,liked';

  @override
  Future<List<CommunityPost>> posts(Community community) async {
    final rows = await _client
        .from('community_feed')
        .select(_postColumns)
        .eq('community_id', community.id)
        .order('created_at', ascending: false)
        .limit(200);
    return [for (final row in rows) _post(row)];
  }

  Future<CommunityPost?> postById(String id) async {
    final row = await _client
        .from('community_feed')
        .select(_postColumns)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : _post(row);
  }

  Future<Community?> communityById(String id) async => (await _byId())[id];

  Future<List<CommunityPost>> myPosts({required bool preview}) async {
    final author = currentUserId;
    if (author == null) return [];
    final result = <CommunityPost>[];
    final size = preview ? 4 : 100;
    while (true) {
      final rows = await _client
          .from('community_feed')
          .select(_postColumns)
          .eq('author_id', author)
          .order('created_at', ascending: false)
          .order('id')
          .range(result.length, result.length + size - 1);
      result.addAll(rows.map(_post));
      if (preview || rows.length < size) return result;
    }
  }

  static String _randomName() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  @override
  Future<CommunityPost> createPost({
    required Neighborhood author,
    required String topic,
    required String? district,
    required String title,
    required String body,
    List<Uint8List> photos = const [],
  }) async {
    final user = currentUserId;
    if (user == null) throw StateError('로그인이 필요해요.');
    final bucket = _client.storage.from(_photoBucket);
    final paths = <String>[];
    try {
      for (final bytes in photos) {
        final path = '$user/${_randomName()}.jpg';
        await bucket.uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
        paths.add(path);
      }
      final inserted = await _client
          .from('community_posts')
          .insert({
            'community_id': author.community.id,
            'district_label': district,
            'topic': topic,
            'title': title,
            'body': body,
            'photo_paths': paths,
            'nickname': _nickname,
          })
          .select('id')
          .single();
      final row = await _client
          .from('community_feed')
          .select(_postColumns)
          .eq('id', inserted['id'] as String)
          .single();
      return _post(row);
    } catch (_) {
      if (paths.isNotEmpty) {
        await bucket.remove(paths).catchError((_) => <FileObject>[]);
      }
      rethrow;
    }
  }

  Future<void> _insertOnce(String table, Map<String, dynamic> row) async {
    try {
      await _client.from(table).insert(row);
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
    }
  }

  @override
  Future<void> reportPost(CommunityPost post) =>
      _insertOnce('community_post_reports', {'post_id': post.id});

  @override
  Future<void> blockAuthor(CommunityPost post) => _insertOnce('user_blocks', {
    'blocked_id': post.authorId,
    'nickname': post.authorName,
  });

  @override
  Future<void> deletePost(CommunityPost post) async {
    final rows = await _client
        .from('community_posts')
        .delete()
        .eq('id', post.id)
        .select('photo_paths');
    if (rows.isEmpty) throw StateError('내 글만 삭제할 수 있어요.');
    final paths = (rows.first['photo_paths'] as List).cast<String>();
    if (paths.isNotEmpty) {
      await _client.storage
          .from(_photoBucket)
          .remove(paths)
          .catchError((_) => <FileObject>[]);
    }
  }

  @override
  Future<void> setLiked(CommunityPost post, bool liked) async {
    if (post.liked == liked) return;
    if (liked) {
      await _client.from('community_post_likes').insert({'post_id': post.id});
    } else {
      await _client
          .from('community_post_likes')
          .delete()
          .eq('post_id', post.id)
          .eq('user_id', currentUserId!);
    }
    post
      ..liked = liked
      ..likes += liked ? 1 : -1;
  }

  @override
  Future<List<CommunityComment>> comments(CommunityPost post) async {
    final rows = await _client
        .from('community_comment_list')
        .select(
          'id,post_id,parent_id,body,author_id,nickname,dong_name,created_at',
        )
        .eq('post_id', post.id)
        .order('created_at', ascending: true);
    return [
      for (final row in rows)
        CommunityComment(
          id: row['id'] as String,
          postId: row['post_id'] as String,
          parentId: row['parent_id'] as String?,
          authorId: row['author_id'] as String,
          authorName: row['nickname'] as String,
          dong: row['dong_name'] as String,
          body: row['body'] as String,
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
        ),
    ];
  }

  @override
  Future<CommunityComment> addComment(
    CommunityPost post, {
    required Neighborhood author,
    required String body,
    String? parentId,
    String? replyToCommentId,
  }) async {
    final row = await _client
        .from('community_comments')
        .insert({
          'post_id': post.id,
          'parent_id': parentId,
          if (replyToCommentId != null) 'reply_to_comment_id': replyToCommentId,
          'body': body,
          'nickname': _nickname,
        })
        .select(
          'id,post_id,parent_id,body,author_id,nickname,dong_name,created_at',
        )
        .single();
    post.comments++;
    return CommunityComment(
      replyToCommentId: replyToCommentId,
      id: row['id'] as String,
      postId: row['post_id'] as String,
      parentId: row['parent_id'] as String?,
      authorId: row['author_id'] as String,
      authorName: row['nickname'] as String,
      dong: row['dong_name'] as String,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  @override
  Future<void> requestAreaAlert(UnmappedArea area) => _client
      .from('community_area_alerts')
      .upsert(
        {'district': area.district, 'area_name': area.areaName},
        onConflict: 'user_id,district',
        ignoreDuplicates: true,
      );
}
