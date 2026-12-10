import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yellow_town/profile_avatar.dart';
import 'package:yellow_town/profile_sheet.dart';

User user(Map<String, dynamic> metadata, {String provider = 'kakao'}) =>
    User.fromJson({
      'id': 'user-a',
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
      'app_metadata': {'provider': provider},
      'user_metadata': metadata,
    })!;

void main() {
  const kakao = 'http://k.kakaocdn.net/dn/photo.jpg';
  const custom =
      'https://x.supabase.co/storage/v1/object/public/avatars/user-a/1.jpg';

  test('카카오 사진이 있으면 기본으로 보여준다', () {
    final u = user({'avatar_url': kakao});
    expect(profileImageSource(u), ProfileImageSource.provider);
    expect(profileImageUri(u).toString(), kakao.replaceFirst('http', 'https'));
    expect(signedInWithKakao(u), isTrue);
  });

  test('사진이 없으면 기본 이미지', () {
    expect(profileImageSource(user({})), ProfileImageSource.none);
    expect(profileImageUri(user({})), isNull);
  });

  test('직접 올린 사진은 카카오 사진보다 우선한다', () {
    final u = user({
      'avatar_url': kakao,
      profileImageKey: 'custom',
      profileImageUrlKey: custom,
    });
    expect(profileImageSource(u), ProfileImageSource.custom);
    expect(profileImageUri(u).toString(), custom);
  });

  test('기본 이미지를 고르면 카카오 사진이 있어도 숨긴다', () {
    final u = user({'avatar_url': kakao, profileImageKey: 'default'});
    expect(profileImageSource(u), ProfileImageSource.none);
    expect(profileImageUri(u), isNull);
  });

  test('직접 올린 사진 주소가 없으면 카카오 사진으로 돌아간다', () {
    final u = user({'avatar_url': kakao, profileImageKey: 'custom'});
    expect(profileImageSource(u), ProfileImageSource.provider);
  });

  test('닉네임은 2~10자의 한글·영문·숫자', () {
    expect(nicknameLengthValid('햇'), isFalse);
    expect(nicknameLengthValid('햇살맘'), isTrue);
    expect(nicknameLengthValid('가' * 11), isFalse);
    expect(nicknameCharactersValid('햇살맘2'), isTrue);
    expect(nicknameCharactersValid('햇살 맘'), isFalse);
    expect(nicknameCharactersValid('햇살맘!'), isFalse);
  });
}
