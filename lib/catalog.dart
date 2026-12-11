import 'dart:convert';
import 'recruitment_dates.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const brandYellow = Color(0xffffda64);
const onBrandYellow = Color(0xff272b32);

enum InstitutionType {
  kindergarten('유치원', Icons.account_balance_rounded, brandYellow),
  daycare('어린이집', Icons.spa, Color(0xffffedba));

  const InstitutionType(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

class Institution {
  const Institution(
    this.id,
    this.name,
    this.type,
    this.address,
    this.position,
    this.operator,
    this.hours,
    this.transport, {
    bool isRecruiting = false,
  }) : _exampleRecruiting = isRecruiting,
       isExample = true,
       timing = '',
       disclosure = const {};

  Institution.publicRecord({
    required this.name,
    required String code,
    required this.timing,
    required this.hours,
    required this.address,
    required this.position,
    required this.operator,

    this.disclosure = const {},
  }) : _exampleRecruiting = false,
       id = 'kindergarten:$code',
       type = InstitutionType.kindergarten,
       transport = '',
       isExample = false;

  final String id;
  final String name;
  final InstitutionType type;
  final String address;
  final Offset? position;
  final String operator;
  final String hours;
  final String transport;

  final bool _exampleRecruiting;
  Map<String, dynamic>? get recruitment =>
      activeRecruitment(disclosure['recruitments'], DateTime.now());
  bool get isRecruiting => isExample ? _exampleRecruiting : recruitment != null;
  bool get showRecruitmentLabel =>
      isRecruiting && type == InstitutionType.kindergarten;

  final bool isExample;
  final String timing;
  final Map<String, dynamic> disclosure;

  String get fullAddress => isExample ? '안양시 만안구 $address' : address;

  /// 주소 앞부분의 시·군·구 단위 (예: '경기도 안양시 만안구 전파로 27' → '안양시 만안구').
  /// 도 아래에 시가 오면 도는 생략하고, 군이나 특별·광역시는 그대로 둔다.
  String get region {
    final parts = fullAddress.trim().split(RegExp(r'\s+'));
    final units = <String>[];
    for (final part in parts) {
      if (!RegExp(r'[가-힣](?:도|시|군|구)$').hasMatch(part)) break;
      units.add(part);
    }
    if (units.length > 1 &&
        units.first.endsWith('도') &&
        units[1].endsWith('시')) {
      units.removeAt(0);
    }
    return units.join(' ');
  }

  String get source =>
      '교육부 · 유치원알리미 (${timing.substring(0, 4)}년 ${timing.substring(4)}차)';
}

const institutions = [
  Institution(
    'sun',
    '햇살유치원',
    InstitutionType.kindergarten,
    '안양천서로 177 인근',
    Offset(267, 291),
    '사립',
    '09:00–17:00',
    '통학차량 운영',
    isRecruiting: true,
  ),
  Institution(
    'sprout',
    '새싹어린이집',
    InstitutionType.daycare,
    '안양6동 남부시장 인근',
    Offset(108, 371),
    '민간',
    '07:30–19:30',
    '통학차량 미운영',
  ),
  Institution(
    'forest',
    '숲속유치원',
    InstitutionType.kindergarten,
    '안양6동 행정복지센터 인근',
    Offset(110, 552),
    '사립',
    '09:00–17:00',
    '통학차량 운영',
  ),
  Institution(
    'star',
    '별빛어린이집',
    InstitutionType.daycare,
    '안양천 산책로 인근',
    Offset(287, 531),
    '가정',
    '07:30–19:30',
    '통학차량 미운영',
  ),
];

class Review {
  const Review(this.body, this.date, {this.author = '익명 보호자', this.rating});

  final String body;
  final DateTime date;
  final String author;
  final int? rating;
}

final sampleReviews = {
  'sun': [
    Review(
      '등원 첫 주에 아이가 어떻게 지냈는지 매일 알려주셨어요. 덕분에 저도 안심하고 보낼 수 있었어요.',
      DateTime(2026, 11, 15),
      rating: 5,
      author: '동네 보호자 · 예시',
    ),
    Review(
      '아이가 집에서도 유치원 이야기를 자주 해요. 바깥 놀이 시간을 특히 좋아했어요.',
      DateTime(2026, 11, 10),
      rating: 4,
      author: '햇살 보호자 · 예시',
    ),
  ],
};

abstract interface class ReviewStore {
  Future<List<Review>> read(String institutionId);
  Future<Review> add(
    String institutionId,
    String body, {
    String nickname = '익명 보호자',
    int? rating,
  });
}

class DeviceReviewStore implements ReviewStore {
  DeviceReviewStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  String _key(String institutionId) => 'reviews.v1.$institutionId';

  @override
  Future<List<Review>> read(String institutionId) async {
    final entries = await _preferences.getStringList(_key(institutionId)) ?? [];
    return entries.map((entry) {
      final data = jsonDecode(entry) as Map<String, dynamic>;
      return Review(
        data['body'] as String,
        DateTime.parse(data['date'] as String),
        author: data['nickname'] ?? '익명 보호자',
        rating: data['rating'],
      );
    }).toList();
  }

  @override
  Future<Review> add(
    String institutionId,
    String body, {
    String nickname = '익명 보호자',
    int? rating,
  }) async {
    final review = Review(
      body.trim(),
      DateTime.now(),
      author: nickname,
      rating: rating,
    );
    if (review.body.isEmpty) throw ArgumentError('후기 내용을 입력해 주세요.');
    final key = _key(institutionId);
    final existing = await _preferences.getStringList(key) ?? [];
    await _preferences.setStringList(key, [
      jsonEncode({
        'nickname': nickname,
        'rating': rating,
        'body': review.body,
        'date': review.date.toIso8601String(),
      }),
      ...existing,
    ]);
    return review;
  }
}
