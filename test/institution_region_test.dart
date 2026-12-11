import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/catalog.dart';

Institution _at(String address) => Institution.publicRecord(
  name: '테스트 유치원',
  code: 'code',
  timing: '20262',
  hours: '',
  address: address,
  position: null,
  operator: '',
);

void main() {
  test('region follows the institution address', () {
    expect(_at('경기도 안양시 만안구 전파로 27').region, '안양시 만안구');
    expect(_at('경기도 수원시 영통구 매탄로 1').region, '수원시 영통구');
    expect(_at('서울특별시 강남구 테헤란로 1').region, '서울특별시 강남구');
    expect(_at('경기도 양평군 양평읍 1').region, '경기도 양평군');
    expect(_at('세종특별자치시 한누리대로 1').region, '세종특별자치시');
    expect(_at('').region, '');
  });

  test('example institutions keep their 만안구 region', () {
    expect(institutions.first.region, '안양시 만안구');
  });
}
