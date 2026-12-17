import 'profile_chevron.dart';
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
    final dark = colors.brightness == Brightness.dark;
    final background = dark
        ? colors.surfaceContainerLow
        : const Color(0xfff3f5f8);
    final muted = dark ? colors.onSurfaceVariant : const Color(0xff677384);
    final detailStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: muted,
      fontSize: 14,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.45,
    );
    final user = Supabase.instance.client.auth.currentUser;
    final provider = user?.appMetadata['provider'];
    final method = switch (provider) {
      'kakao' => '카카오',
      'apple' => 'Apple',
      'email' => '이메일',
      _ => provider?.toString(),
    };
    final email = user?.email;
    final kakao = provider == 'kakao';
    Widget card(List<Widget> children) => Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: muted,
        ),
      ),
    );

    final arrow = profileChevron(context);
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          '계정 관리',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        titleSpacing: 0,
        leading: const BackButton(),
        backgroundColor: background,
        scrolledUnderElevation: 0,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: muted,
              textStyle: detailStyle,
              minimumSize: const Size(64, 48),
            ),
            onPressed: busy || user == null ? null : () => leave(delete: true),
            child: const Text('회원탈퇴'),
          ),
        ),
      ),
      body: SafeArea(
        child: ListTileTheme(
          data: ListTileThemeData(
            minTileHeight: 65,
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            horizontalTitleGap: 13,
            minLeadingWidth: 0,
            iconColor: colors.onSurface,
            titleTextStyle: TextStyle(
              fontFamily: Theme.of(context).textTheme.titleMedium?.fontFamily,
              color: colors.onSurface,
              fontSize: 17,
              letterSpacing: -0.45,
              fontWeight: FontWeight.bold,
            ),
          ),
          child: ListView(
            padding: const EdgeInsets.all(19),
            children: [
              card([
                ListTile(
                  minTileHeight: 88,
                  titleAlignment: ListTileTitleAlignment.center,
                  leading: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: kakao
                          ? const Color(0xfffee500)
                          : colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      switch (provider) {
                        'kakao' => Icons.chat_bubble_rounded,
                        'apple' => Icons.apple,
                        'email' => Icons.mail_outline_rounded,
                        _ => Icons.person_outline_rounded,
                      },
                      color: kakao ? const Color(0xff391b1b) : colors.onSurface,
                    ),
                  ),
                  title: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        method == null || method.isEmpty
                            ? '로그인 정보'
                            : '$method 로그인',
                      ),
                      if (email != null && email.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(email, style: detailStyle),
                      ],
                    ],
                  ),
                ),
              ]),
              heading('활동 설정'),
              card([
                if (communityPush.ready && user != null) ...[
                  ListTile(
                    leading: const Icon(Icons.notifications_none_rounded),
                    title: const Text('알림'),
                    trailing: arrow,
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
                  Divider(
                    height: 1,
                    color: dark
                        ? colors.outlineVariant
                        : const Color(0xffeff1f4),
                  ),
                ],
                ListTile(
                  leading: const Icon(Icons.block_rounded),
                  title: const Text('차단한 사용자'),
                  trailing: arrow,
                  onTap: busy || user == null
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const BlockedUsersScreen(),
                          ),
                        ),
                ),
              ]),
              heading('앱 정보'),
              card([
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('앱 버전'),
                  trailing: FutureBuilder<PackageInfo>(
                    future: version,
                    builder: (_, snapshot) => Text(
                      snapshot.data?.version ?? '—',
                      style: detailStyle.copyWith(
                        fontSize: 15,
                        color: dark ? muted : const Color(0xff657183),
                      ),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              TextButton.icon(
                style: TextButton.styleFrom(
                  backgroundColor: colors.surface,
                  foregroundColor: colors.onSurface,
                  minimumSize: const Size(0, 55),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                icon: const Icon(Icons.logout_rounded, size: 22),
                label: const Text('로그아웃'),
                onPressed: busy || user == null
                    ? null
                    : () => leave(delete: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
