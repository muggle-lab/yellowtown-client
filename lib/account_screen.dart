import 'community/community_push.dart';
import 'notification_settings_screen.dart';
import 'blocked_users_screen.dart';
import 'confirmation_sheet.dart';
import 'favorites.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final version = PackageInfo.fromPlatform();
  bool busy = false;

  Future<void> leave({required bool delete}) async {
    if (busy) return;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;
    final action = delete ? '회원탈퇴' : '로그아웃';
    final confirmed = await showConfirmationSheet(
      context: context,
      title: '$action할까요?',
      action: action,
      message: delete ? '계정과 작성한 후기가 삭제돼요. 탈퇴 후에는 복구할 수 없어요.' : null,
    );
    if (!mounted ||
        confirmed != true ||
        client.auth.currentUser?.id != user.id) {
      return;
    }
    setState(() => busy = true);
    var deleted = false;
    try {
      if (delete) {
        await client.functions.invoke('delete-account');
        deleted = true;
        try {
          await SchoolFavorites.instance.clearForUser(user.id);
        } finally {
          if (client.auth.currentUser?.id == user.id) {
            await client.auth.signOut();
          }
        }
      } else {
        await communityPush.detach();
        await client.auth.signOut();
      }
      if (mounted) {
        final navigator = Navigator.of(context);
        navigator.popUntil((route) => route.isFirst);
        if (delete) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('회원탈퇴가 완료됐어요.')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              deleted
                  ? '회원탈퇴는 완료됐지만 기기 데이터 정리 중 오류가 발생했어요.'
                  : delete
                  ? '탈퇴 처리를 완료하지 못했어요. 다시 시도해 주세요.'
                  : '로그아웃하지 못했어요. 다시 시도해 주세요.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final user = Supabase.instance.client.auth.currentUser;
    final provider = user?.appMetadata['provider'];
    final method = switch (provider) {
      'kakao' => '카카오',
      'apple' => 'Apple',
      'email' => '이메일',
      _ => provider?.toString(),
    };
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        title: const Text(
          '계정 관리',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        backgroundColor: colors.surfaceContainerLow,
        scrolledUnderElevation: 0,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurface,
              textStyle: Theme.of(context).textTheme.bodySmall,
              minimumSize: const Size(64, 48),
            ),
            onPressed: busy || user == null ? null : () => leave(delete: true),
            child: const Text('회원탈퇴'),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Material(
              color: colors.surface,
              borderRadius: BorderRadius.circular(17),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    title: const Text('로그인정보'),
                    subtitle: Text(
                      [
                        if (method != null) method,
                        if (user?.email?.isNotEmpty == true) user!.email!,
                      ].join(' · '),
                    ),
                  ),
                  const Divider(height: 1),
                  if (communityPush.ready && user != null) ...[
                    ListTile(
                      title: const Text('알림'),
                      trailing: Transform.translate(
                        offset: const Offset(8, 0),
                        child: const Icon(Icons.chevron_right),
                      ),
                      onTap: busy
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => NotificationSettingsScreen(
                                  load: communityPush.loadPreferences,
                                  save: communityPush.save,
                                ),
                              ),
                            ),
                    ),
                    const Divider(height: 1),
                  ],
                  ListTile(
                    title: const Text('차단한 사용자'),
                    // 아이콘 안쪽 여백만큼 옮겨 앱버전 숫자와 오른쪽 끝을 맞춘다.
                    trailing: Transform.translate(
                      offset: const Offset(8, 0),
                      child: const Icon(Icons.chevron_right),
                    ),
                    onTap: busy || user == null
                        ? null
                        : () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const BlockedUsersScreen(),
                            ),
                          ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    title: const Text('앱버전'),
                    trailing: FutureBuilder<PackageInfo>(
                      future: version,
                      builder: (_, snapshot) =>
                          Text(snapshot.data?.version ?? '—'),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    title: const Text('로그아웃'),
                    onTap: busy || user == null
                        ? null
                        : () => leave(delete: false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
