import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yellow_town/catalog.dart';
import 'package:yellow_town/institution_search.dart';
import 'package:yellow_town/institution_suggestions.dart';

void main() {
  SearchEntry entry(String id, String name, String address) => SearchEntry(
    id: id,
    name: name,
    address: address,
    type: InstitutionType.kindergarten,
  );
  final entries = [
    entry('address', '새싹유치원', '행복로'),
    entry('part', '아이행복유치원', '서울'),
    entry('prefix', '행복숲유치원', '서울'),
    entry('remote', '행복유치원', '부산'),
    entry('local', '행복유치원', '양산시 물금읍'),
  ];
  Iterable<String> ids(String query) => InstitutionQuery(
    query,
  ).search(entries, {'local', 'part'}).map((e) => e.id);
  test('이름 일치 정도가 우선이고 동순위는 지도에 있는 기관부터 표시한다', () {
    expect(ids('행복'), ['local', 'remote', 'prefix', 'part', 'address']);
    expect(ids('행복 유치원').first, 'local');
    expect(ids('  '), isEmpty);
  });
  test('지역과 이름의 순서, 공백, 초성 조합을 지원한다', () {
    for (final q in ['양산 행복', '행복  물금', 'ㅁㄱ', '물금 ㅎㅂ', '양산 ᄒᄇ']) {
      expect(ids(q), ['local'], reason: q);
    }
    expect(ids('ㅎㅂ').last, 'address');
    expect(ids('부산 새싹'), isEmpty);
    expect(ids('호박'), isEmpty);
    final parts = InstitutionQuery('ㅎㅂ').fragments('행 복유치원');
    expect(parts.first, (text: '행 복', matched: true));
    expect(parts.last, (text: '유치원', matched: false));
  });
  test('주소에서 시 앞의 도 이름만 뺀다', () {
    expect(shortAddress('경기도 안양시 만안구 전파로 27'), '안양시 만안구 전파로 27');
    expect(shortAddress('경기도 양평군 양평읍'), '경기도 양평군 양평읍');
    expect(shortAddress('서울특별시 중구 세종대로'), '서울특별시 중구 세종대로');
  });
  testWidgets('이름과 주소로 찾은 유치원을 나눠 개수와 함께 표시한다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Institution school(String id, String name, String address) => Institution(
      id,
      name,
      InstitutionType.kindergarten,
      address,
      Offset.zero,
      '',
      '',
      '',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: InstitutionSearch(
          region: '',
          institutions: [
            school('a', '새싹유치원', '행복로 1'),
            school('b', '행복유치원', '장내로 2'),
            school('c', '햇살유치원', '행복로 3'),
          ],
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '행복');
    await tester.pumpAndSettle();
    final name = find.text('이름이 일치하는 유치원 1');
    final address = find.text('주소가 일치하는 유치원 2');
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    expect(top(name), lessThan(top(find.text('행복유치원'))));
    expect(top(find.text('행복유치원')), lessThan(top(address)));
    expect(top(address), lessThan(top(find.text('새싹유치원'))));
    await tester.enterText(find.byType(TextField), '장내로');
    await tester.pumpAndSettle();
    expect(find.textContaining('이름이 일치하는'), findsNothing);
    expect(find.text('주소가 일치하는 유치원 1'), findsOneWidget);
  });
  testWidgets('추천 6개에서 전체 보기로 전환하고 재입력하면 추천으로 돌아간다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: InstitutionSearch(
          region: '양산',
          institutions: [
            for (var i = 0; i < 7; i++)
              Institution(
                '$i',
                '행복$i유치원',
                InstitutionType.kindergarten,
                '물금읍',
                Offset.zero,
                '',
                '',
                '',
              ),
          ],
        ),
      ),
    );
    final input = find.byType(TextField);
    await tester.enterText(input, '행');
    await tester.pumpAndSettle();
    final more = find.text('검색 결과 전체 보기 (7)');
    await tester.scrollUntilVisible(
      more,
      150,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    // 떠 있는 검색창에 가리지 않도록 목록 끝까지 올린다.
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('result-6')), findsNothing);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('result-6')), findsOneWidget);
    await tester.enterText(input, '물금 ㅎㅂ');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      more,
      150,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(more, findsNothing);
    expect(find.byKey(const ValueKey('result-6')), findsOneWidget);
  });
}
