import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 프로필 사진의 출처. 사용자 메타데이터 `profile_image`에 저장한다.
/// 로그인 공급자(카카오 등)가 메타데이터를 덮어써도 사용자가 고른 사진이 유지되도록
/// 공급자가 쓰는 `avatar_url`과 별도 키를 사용한다.
enum ProfileImageSource { provider, custom, none }

const profileImageKey = 'profile_image';
const profileImageUrlKey = 'profile_image_url';

Uri? _httpsUri(Object? raw, {bool allowKakaoHttp = false}) {
  if (raw is! String) return null;
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.isScheme('https')) return uri;
  if (allowKakaoHttp &&
      uri.isScheme('http') &&
      uri.host.endsWith('.kakaocdn.net')) {
    return uri.replace(scheme: 'https');
  }
  return null;
}

/// 로그인 공급자(카카오 등)에서 받아온 프로필 사진.
Uri? providerImageUri(User? user) {
  final metadata = [
    user?.userMetadata,
    ...?user?.identities?.map((identity) => identity.identityData),
  ];
  for (final data in metadata) {
    for (final field in ['avatar_url', 'picture']) {
      final uri = _httpsUri(data?[field], allowKakaoHttp: true);
      if (uri != null) return uri;
    }
  }
  return null;
}

bool signedInWithKakao(User? user) =>
    user?.appMetadata['provider'] == 'kakao' ||
    (user?.identities?.any((identity) => identity.provider == 'kakao') ??
        false);

Uri? customImageUri(User? user) =>
    _httpsUri(user?.userMetadata?[profileImageUrlKey]);

ProfileImageSource profileImageSource(User? user) {
  switch (user?.userMetadata?[profileImageKey]) {
    case 'default':
      return ProfileImageSource.none;
    case 'custom' when customImageUri(user) != null:
      return ProfileImageSource.custom;
  }
  return providerImageUri(user) == null
      ? ProfileImageSource.none
      : ProfileImageSource.provider;
}

Uri? profileImageUri(User? user) => switch (profileImageSource(user)) {
  ProfileImageSource.custom => customImageUri(user),
  ProfileImageSource.provider => providerImageUri(user),
  ProfileImageSource.none => null,
};

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.user,
    required this.size,
    this.blur = false,
  });
  final User? user;
  final double size;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final uri = profileImageUri(user);
    return AvatarImage(
      image: uri == null ? null : NetworkImage(uri.toString()),
      size: size,
      blur: blur,
    );
  }
}

/// 원형 프로필 이미지. [image]가 없거나 불러오지 못하면 기본 이미지를 보여준다.
class AvatarImage extends StatelessWidget {
  const AvatarImage({
    super.key,
    required this.image,
    required this.size,
    this.blur = false,
  });
  final ImageProvider? image;
  final double size;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final placeholder = Icon(Icons.person_outline_rounded, size: size * .65);
    final provider = image;
    final picture = provider == null
        ? placeholder
        : Image(
            image: provider,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: blur && provider != null
              ? ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: size * 7 / 52,
                    sigmaY: size * 7 / 52,
                    tileMode: TileMode.clamp,
                  ),
                  child: picture,
                )
              : picture,
        ),
      ),
    );
  }
}
