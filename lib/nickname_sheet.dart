import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'profile_name.dart';

Future<void> showNicknameSheet(BuildContext context, User user) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _NicknameSheet(user: user),
    );

class _NicknameSheet extends StatefulWidget {
  const _NicknameSheet({required this.user});
  final User user;

  @override
  State<_NicknameSheet> createState() => _NicknameSheetState();
}

class _NicknameSheetState extends State<_NicknameSheet> {
  late final initial = profileName(widget.user.userMetadata) ?? '';
  late String name = initial;
  bool saving = false;
  String? error;

  Future<void> save() async {
    if (saving || name.isEmpty || name == initial) return;
    setState(() {
      saving = true;
      error = null;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (auth.currentUser?.id != widget.user.id) {
        setState(() => error = '로그인 정보를 확인한 뒤 다시 시도해 주세요.');
        return;
      }
      await auth.updateUser(UserAttributes(data: {'nickname': name}));
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) setState(() => error = '저장하지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: theme.colorScheme.outlineVariant,
        width: 1.5,
      ),
    );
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
              initial.isEmpty ? '닉네임 설정' : '닉네임 변경',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            TextFormField(
              initialValue: initial,
              autofocus: true,
              readOnly: saving,
              onChanged: (value) => setState(() {
                name = value.trim();
                error = null;
              }),
              onFieldSubmitted: (_) => save(),
              decoration: InputDecoration(
                hintText: '닉네임을 입력해 주세요',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                border: outline,
                enabledBorder: outline,
                focusedBorder: outline.copyWith(
                  borderSide: BorderSide(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.45,
                    ),
                    width: 1.5,
                  ),
                ),
                filled: true,
                fillColor: theme.colorScheme.surface,
                errorText: error,
                helperText: name.isEmpty
                    ? null
                    : '새 후기에 표시되는 이름  ${reviewAuthorName(name)}',
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: saving || name.isEmpty || name == initial
                  ? null
                  : save,
              child: Text(saving ? '저장 중…' : '저장하기'),
            ),
          ],
        ),
      ),
    );
  }
}
