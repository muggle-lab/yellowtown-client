import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_sheet.dart';
import 'catalog.dart' show brandYellow;
import 'profile_avatar.dart';
import 'profile_name.dart';

/// 프로필 사진을 올리는 Supabase Storage 공개 버킷. 경로는 `<user id>/<파일>`.
const avatarBucket = 'avatars';
const nicknameMaxLength = 10;
const nicknameMinLength = 2;

const _changedBlue = Color(0xff3d5afe);
const _errorRed = Color(0xfff04452);
const _okGreen = Color(0xff12b886);

final _nicknameCharacters = RegExp(r'^[가-힣a-zA-Z0-9]+$');

bool nicknameLengthValid(String name) {
  final length = name.characters.length;
  return length >= nicknameMinLength && length <= nicknameMaxLength;
}

bool nicknameCharactersValid(String name) =>
    _nicknameCharacters.hasMatch(name);

/// 프로필 사진과 닉네임을 수정하는 시트. 저장하면 안내 메시지를 띄운다.
Future<void> showProfileSheet(BuildContext context, User user) async {
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ProfileSheet(user: user),
  );
  if (saved == true) {
    messenger.showSnackBar(const SnackBar(content: Text('프로필을 저장했어요')));
  }
}

class _Photo {
  const _Photo(this.source, {this.bytes, this.extension});
  final ProfileImageSource source;
  final Uint8List? bytes;
  final String? extension;
}

enum _PhotoAction { album, camera, provider, reset }

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.user});
  final User user;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final initialName = profileName(widget.user.userMetadata) ?? '';
  late final initialSource = profileImageSource(widget.user);
  late final providerUri = providerImageUri(widget.user);
  late final controller = TextEditingController(text: initialName);
  final focus = FocusNode();
  late String name = initialName;

  /// 새로 고른 사진. null이면 기존 사진을 유지한다.
  _Photo? photo;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  ProfileImageSource get source => photo?.source ?? initialSource;
  bool get nameChanged => name != initialName;
  bool get photoChanged => photo != null;
  bool get nameValid =>
      nicknameLengthValid(name) && nicknameCharactersValid(name);
  bool get canSave =>
      !saving && (nameChanged || photoChanged) && (!nameChanged || nameValid);

  ImageProvider? get previewImage {
    final bytes = photo?.bytes;
    if (bytes != null) return MemoryImage(bytes);
    final uri = switch (source) {
      ProfileImageSource.custom => customImageUri(widget.user),
      ProfileImageSource.provider => providerUri,
      ProfileImageSource.none => null,
    };
    return uri == null ? null : NetworkImage(uri.toString());
  }

  void choose(ProfileImageSource next) => setState(() {
    error = null;
    photo = next == initialSource ? null : _Photo(next);
  });

  Future<void> choosePhoto() async {
    if (saving) return;
    focus.unfocus();
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      useSafeArea: true,
      builder: (_) => _PhotoMenu(
        providerLabel: signedInWithKakao(widget.user)
            ? '카카오톡 프로필 사진 사용'
            : '로그인 계정 사진 사용',
        showProvider:
            providerUri != null && source != ProfileImageSource.provider,
        showReset: source != ProfileImageSource.none,
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _PhotoAction.album:
        await pick(ImageSource.gallery);
      case _PhotoAction.camera:
        await pick(ImageSource.camera);
      case _PhotoAction.provider:
        choose(ProfileImageSource.provider);
      case _PhotoAction.reset:
        choose(ProfileImageSource.none);
      case null:
        break;
    }
  }

  Future<void> pick(ImageSource from) async {
    try {
      final file = await ImagePicker().pickImage(
        source: from,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        error = null;
        photo = _Photo(
          ProfileImageSource.custom,
          bytes: bytes,
          extension: file.name.split('.').last.toLowerCase(),
        );
      });
    } catch (e) {
      debugPrint('프로필 사진 선택 실패: $e');
      if (!mounted) return;
      final code = e is PlatformException ? e.code : null;
      setState(
        () => error = switch (code) {
          'camera_access_denied' => '카메라 권한이 꺼져 있어요. 설정에서 카메라 접근을 허용해 주세요.',
          'photo_access_denied' => '사진 권한이 꺼져 있어요. 설정에서 사진 접근을 허용해 주세요.',
          'no_available_camera' => '이 기기에서는 카메라를 사용할 수 없어요.',
          'invalid_image' => '이 사진은 사용할 수 없어요. 다른 사진을 골라 주세요.',
          _ => from == ImageSource.camera
              ? '카메라를 열지 못했어요. 다시 시도해 주세요.'
              : '사진을 불러오지 못했어요. 다시 시도해 주세요.',
        },
      );
    }
  }

  Future<String> upload(_Photo picked) async {
    final extension = switch (picked.extension) {
      'png' || 'webp' || 'heic' => picked.extension!,
      _ => 'jpg',
    };
    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    final path =
        '${widget.user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final bucket = Supabase.instance.client.storage.from(avatarBucket);
    await bucket.uploadBinary(
      path,
      picked.bytes!,
      fileOptions: FileOptions(contentType: contentType, cacheControl: '31536000'),
    );
    return bucket.getPublicUrl(path);
  }

  /// 공개 URL에서 이 사용자의 아바타 파일 경로를 꺼낸다.
  String? storedPath(Uri? uri) {
    final segments = uri?.pathSegments ?? const <String>[];
    final index = segments.indexOf(avatarBucket);
    if (index < 1 || segments[index - 1] != 'public') return null;
    final rest = segments.skip(index + 1).toList();
    if (rest.length < 2 || rest.first != widget.user.id) return null;
    return rest.join('/');
  }

  Future<void> save() async {
    if (!canSave) return;
    setState(() {
      saving = true;
      error = null;
    });
    final client = Supabase.instance.client;
    var uploaded = false;
    try {
      if (client.auth.currentUser?.id != widget.user.id) {
        setState(() => error = '로그인 정보를 확인한 뒤 다시 시도해 주세요.');
        return;
      }
      final data = <String, dynamic>{if (nameChanged) 'nickname': name};
      final picked = photo;
      if (picked != null) {
        switch (picked.source) {
          case ProfileImageSource.custom:
            data[profileImageKey] = 'custom';
            data[profileImageUrlKey] = await upload(picked);
            uploaded = true;
          case ProfileImageSource.provider:
            data[profileImageKey] = 'provider';
            data[profileImageUrlKey] = null;
          case ProfileImageSource.none:
            data[profileImageKey] = 'default';
            data[profileImageUrlKey] = null;
        }
      }
      await client.auth.updateUser(UserAttributes(data: data));
      final previous = initialSource == ProfileImageSource.custom && picked != null
          ? storedPath(customImageUri(widget.user))
          : null;
      if (previous != null) {
        unawaited(
          client.storage
              .from(avatarBucket)
              .remove([previous])
              .then((_) {}, onError: (_) {}),
        );
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = photo?.bytes != null && !uploaded
              ? '사진을 올리지 못했어요. 다시 시도해 주세요.'
              : '저장하지 못했어요. 다시 시도해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurface.withValues(alpha: .55);
    final focused = focus.hasFocus;
    final bad = nameChanged && name.isNotEmpty && !nameValid;
    final accent = bad ? _errorRed : brandYellow;

    Widget rule(String label, bool ok) {
      final color = name.isEmpty ? muted : (ok ? _okGreen : _errorRed);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            name.isNotEmpty && !ok ? Icons.close_rounded : Icons.check_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 12, color: color)),
        ],
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '프로필 수정',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 21),
            ),
            const SizedBox(height: 22),
            Center(
              child: Semantics(
                button: true,
                label: '프로필 사진 변경',
                child: GestureDetector(
                  onTap: choosePhoto,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AvatarImage(image: previewImage, size: 88),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: colors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.outlineVariant),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x14000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.photo_camera_outlined,
                            size: 16,
                            color: colors.onSurface.withValues(alpha: .75),
                          ),
                        ),
                      ),
                      Positioned(
                        top: -8,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: AnimatedOpacity(
                            opacity: photoChanged ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _changedBlue,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Text(
                                '변경됨',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '사진과 닉네임은 내가 쓴 후기에 표시돼요',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: muted),
            ),
            const SizedBox(height: 22),
            const Padding(
              padding: EdgeInsets.only(left: 2, bottom: 6),
              child: Text(
                '닉네임',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: focused || bad ? colors.surface : colors.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: focused || bad ? accent : Colors.transparent,
                  width: 1.5,
                ),
                boxShadow: focused || bad
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: bad ? .12 : .28),
                          spreadRadius: 4,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      readOnly: saving,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(nicknameMaxLength),
                      ],
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                      decoration: const InputDecoration.collapsed(
                        hintText: '닉네임을 입력해 주세요',
                      ),
                      onChanged: (value) => setState(() {
                        name = value.trim();
                        error = null;
                      }),
                      onSubmitted: (_) => save(),
                    ),
                  ),
                  if (focused && controller.text.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: '닉네임 지우기',
                      child: GestureDetector(
                        onTap: () => setState(() {
                          controller.clear();
                          name = '';
                        }),
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            color: Color(0xffc4cad1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Text(
                    '${name.characters.length}/$nicknameMaxLength',
                    style: TextStyle(
                      fontSize: 12,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Wrap(
                spacing: 12,
                children: [
                  rule('2~10자', nicknameLengthValid(name)),
                  rule('한글·영문·숫자만', nicknameCharactersValid(name)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _ReviewPreview(image: previewImage, name: name, muted: muted),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: const TextStyle(fontSize: 13, color: _errorRed),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: canSave ? save : null,
              child: Text(saving ? '저장 중…' : '저장하기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewPreview extends StatelessWidget {
  const _ReviewPreview({
    required this.image,
    required this.name,
    required this.muted,
  });
  final ImageProvider? image;
  final String name;
  final Color muted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '후기에는 이렇게 보여요',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: AvatarImage(image: image, size: 28, blur: true),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        reviewAuthorName(name),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '· 방금 전',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                      const Icon(
                        Icons.star_rounded,
                        color: brandYellow,
                        size: 14,
                      ),
                      const Text(
                        '5.0',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '선생님들이 정말 따뜻하고 아이가 매일 가고 싶어해요.',
                    style: TextStyle(fontSize: 12, color: muted, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _PhotoMenu extends StatelessWidget {
  const _PhotoMenu({
    required this.providerLabel,
    required this.showProvider,
    required this.showReset,
  });
  final String providerLabel;
  final bool showProvider, showReset;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget item(
      _PhotoAction action,
      IconData icon,
      String label, {
      Color? iconBackground,
      Color? iconColor,
      Color? textColor,
    }) => InkWell(
      onTap: () => Navigator.pop(context, action),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBackground ?? colors.surfaceContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: iconColor ?? colors.onSurface.withValues(alpha: .75),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: textColor ?? colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
    Widget group(List<Widget> children) => Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          group([
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text(
                '프로필 사진',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface.withValues(alpha: .55),
                ),
              ),
            ),
            item(_PhotoAction.album, Icons.photo_library_outlined, '앨범에서 선택'),
            item(_PhotoAction.camera, Icons.photo_camera_outlined, '사진 찍기'),
            if (showProvider)
              item(
                _PhotoAction.provider,
                Icons.chat_bubble_rounded,
                providerLabel,
                iconBackground: const Color(0xfffee500),
                iconColor: const Color(0xff3a1d1d),
              ),
            if (showReset)
              item(
                _PhotoAction.reset,
                Icons.delete_outline_rounded,
                '기본 이미지로 변경',
                iconBackground: const Color(0xffffeef0),
                iconColor: _errorRed,
                textColor: _errorRed,
              ),
            const SizedBox(height: 4),
          ]),
          const SizedBox(height: 8),
          group([
            InkWell(
              onTap: () => Navigator.pop(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    '취소',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
