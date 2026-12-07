import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  Uri? _imageUri() {
    final metadata = [
      user?.userMetadata,
      ...?user?.identities?.map((identity) => identity.identityData),
    ];
    for (final data in metadata) {
      for (final field in ['avatar_url', 'picture']) {
        final raw = data?[field];
        if (raw is! String) continue;
        final uri = Uri.tryParse(raw.trim());
        if (uri == null || uri.host.isEmpty) continue;
        if (uri.isScheme('https')) return uri;
        if (uri.isScheme('http') && uri.host.endsWith('.kakaocdn.net')) {
          return uri.replace(scheme: 'https');
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final uri = _imageUri();
    final placeholder = Icon(Icons.person_outline_rounded, size: size * .65);
    final image = uri == null
        ? placeholder
        : Image.network(
            uri.toString(),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: blur && uri != null
              ? ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 7,
                    sigmaY: 7,
                    tileMode: TileMode.clamp,
                  ),
                  child: image,
                )
              : image,
        ),
      ),
    );
  }
}
