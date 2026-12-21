import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yellow_town/favorites.dart';
import 'package:yellow_town/catalog.dart';

void main() {
  test('기존 찜을 사용자별로 분리하고 오래된 순서로 가져온다', () async {
    SharedPreferences.setMockInitialValues({
      'favorite.school.a/kindergarten:second': '{"time":2}',
      'favorite.school.a/kindergarten:first': '{"time":1}',
      'favorite.school.a/example': '{"time":3}',
      'favorite.school.b/kindergarten:other': '{"time":4}',
    });
    final store = SchoolFavorites.instance;
    final prefs = await store.ready;
    expect(store.localCodes(prefs, 'a'), ['first', 'second']);
    expect(store.localCodes(prefs, 'b'), ['other']);
    expect(store.localCodes(prefs, 'new'), isEmpty);
  });
  test('오프라인 변경과 찜 해제를 보관하고 탈퇴 시 해당 사용자만 정리한다', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SchoolFavorites.instance;
    const code = '1e1cd35b-d484-4ba4-a527-cdcc7d4a798f';
    final school = Institution.publicRecord(
      name: '테스트',
      code: code,
      hours: '',
      timing: '',
      address: '',
      position: null,
      operator: '',
      disclosure: const {'kindercode': code},
    );
    final prefs = await store.ready;
    await store.toggle('a', school);
    await store.toggle('b', school);
    expect(store.contains(prefs, 'a', school), isTrue);
    expect(jsonDecode(prefs.getString('favorite.sync.a')!)[code], true);
    await store.toggle('a', school);
    expect(store.contains(prefs, 'a', school), isFalse);
    expect(jsonDecode(prefs.getString('favorite.sync.a')!)[code], false);
    await store.clearForUser('a');
    expect(prefs.containsKey('favorite.sync.a'), false);
    expect(store.contains(prefs, 'b', school), true);
  });
}
