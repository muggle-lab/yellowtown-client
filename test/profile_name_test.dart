import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/profile_name.dart';

void main() {
  test('후기에는 프로필 이름의 마지막 한 글자를 가려 표시한다', () {
    expect(reviewAuthorName(profileName({'nickname': ' 김민수 '})), '김**');
    expect(reviewAuthorName(profileName({'nickname': ' ', 'name': '봄'})), '봄');
    expect(reviewAuthorName('가족👨‍👩‍👧'), '가**');
    expect(reviewAuthorName('김민*'), '김**');
    expect(reviewAuthorName(null), '익명 보호자');
  });
}
