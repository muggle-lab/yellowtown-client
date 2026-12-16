import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_sheet.dart';
import '../login_screen.dart';
import 'community_data.dart';
import 'community_map.dart';
import 'community_widgets.dart';
import 'supabase_community_api.dart';

sealed class LocationFix {
  const LocationFix();
}

class GotLocation extends LocationFix {
  const GotLocation(this.position);
  final NLatLng position;
}

class LocationDenied extends LocationFix {
  const LocationDenied();
}

class LocationFailed extends LocationFix {
  const LocationFailed();
}

typedef LocateUser = Future<LocationFix> Function();
typedef SignIn = Future<bool> Function(BuildContext context);

Future<LocationFix> locateWithNaver() async {
  try {
    final tracker = NDefaultMyLocationTracker();
    final permission = await tracker.requestLocationPermission();
    if (permission != NDefaultMyLocationTrackerPermissionStatus.granted) {
      return const LocationDenied();
    }
    return GotLocation(
      await tracker.getCurrentPositionOnce().timeout(
        const Duration(seconds: 12),
      ),
    );
  } catch (_) {
    return const LocationFailed();
  }
}

Future<bool> signInWithSupabase(BuildContext context) async {
  final auth = Supabase.instance.client.auth;
  if (auth.currentSession != null) return true;
  await Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen()));
  return auth.currentSession != null;
}

Future<bool> launchLocationSettings() async {
  try {
    return kIsWeb
        ? false
        : switch (defaultTargetPlatform) {
            TargetPlatform.iOS => await launchUrl(Uri.parse('app-settings:')),
            TargetPlatform.android =>
              await const MethodChannel(
                    'yellowtown/settings',
                  ).invokeMethod<bool>('openAppSettings') ??
                  false,
            _ => false,
          };
  } catch (_) {
    return false;
  }
}

Future<bool> _readLocationPermission() async {
  try {
    return await const MethodChannel(
          'yellowtown/settings',
        ).invokeMethod<bool>('hasLocationPermission') ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

bool _settingsOpen = false;
final _permissionSheets = Expando<bool>();
bool locationPermissionFlowActive(BuildContext context) =>
    _settingsOpen || _permissionSheets[Navigator.of(context)] == true;

/// Recheck after returning from the app's permission settings.
Future<bool> openLocationSettings(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final resumed = Completer<void>();
  final listener = AppLifecycleListener(
    onResume: () {
      if (!resumed.isCompleted) resumed.complete();
    },
  );
  try {
    _settingsOpen = true;
    final opened = await launchLocationSettings();
    if (opened) {
      await resumed.future;
      return context.mounted && await hasLocationPermissionWithNaver();
    }
  } catch (_) {
    // Some devices do not provide an app settings activity.
  } finally {
    _settingsOpen = false;
    listener.dispose();
  }
  if (!messenger.mounted) return false;
  messenger.showSnackBar(
    const SnackBar(content: Text('휴대폰 설정에서 노란동네의 위치 권한을 허용해 주세요.')),
  );
  return false;
}

/// Asks for location permission if it was never asked, and says whether
/// the app has it.
Future<bool> hasLocationPermissionWithNaver() async {
  try {
    return await NDefaultMyLocationTracker().requestLocationPermission() ==
        NDefaultMyLocationTrackerPermissionStatus.granted;
  } catch (_) {
    return false;
  }
}

typedef CheckLocationPermission = Future<bool> Function();

class CommunityServices {
  CommunityServices({
    CommunityApi? api,
    LocateUser? locate,
    SignIn? signIn,
    CheckLocationPermission? hasLocationPermission,
  }) : api = api ?? SupabaseCommunityApi(),
       locate = locate ?? locateWithNaver,
       signIn = signIn ?? signInWithSupabase,
       readLocationPermission =
           hasLocationPermission ?? _readLocationPermission,
       hasLocationPermission =
           hasLocationPermission ?? hasLocationPermissionWithNaver;

  final CommunityApi api;
  final LocateUser locate;
  final SignIn signIn;
  final CheckLocationPermission hasLocationPermission;
  final CheckLocationPermission readLocationPermission;
}

enum VerifyReason { write, add }

/// Verifies the user's current location as a neighborhood.
///
/// [wanted] is the community on screen. When the current location belongs
/// to another community, nothing is verified: a sheet says so and
/// [onGoTo] runs if the user chooses to open the community they are in.
/// [onLocated] receives every successful lookup.
/// Returns the verified neighborhood, or null when the user stopped.
Future<Neighborhood?> verifyCurrentLocation(
  BuildContext context,
  CommunityServices services, {
  required VerifyReason reason,
  Community? wanted,
  Neighborhood? replacing,
  ValueChanged<Community>? onGoTo,
  ValueChanged<LocatedArea>? onLocated,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await services.signIn(context) || !context.mounted) return null;
  final fix = await services.locate();
  if (!context.mounted) return null;
  switch (fix) {
    case LocationDenied():
      if (await showLocationPermissionSheet(context, showMap: false) &&
          context.mounted) {
        return verifyCurrentLocation(
          context,
          services,
          reason: reason,
          wanted: wanted,
          replacing: replacing,
          onGoTo: onGoTo,
          onLocated: onLocated,
        );
      }
      return null;
    case LocationFailed():
      messenger.showSnackBar(
        const SnackBar(content: Text('현재 위치를 확인하지 못했어요. 다시 시도해 주세요.')),
      );
      return null;
    case GotLocation(:final position):
      final AreaLookup area;
      final List<Neighborhood> mine;
      try {
        area = await services.api.lookup(position);
        mine = await services.api.myNeighborhoods();
      } catch (_) {
        messenger.showSnackBar(
          const SnackBar(content: Text('동네를 확인하지 못했어요. 다시 시도해 주세요.')),
        );
        return null;
      }
      if (!context.mounted) return null;
      switch (area) {
        case UnmappedArea():
          await showUnmappedAreaSheet(context, services, area);
          return null;
        case LocatedArea():
          onLocated?.call(area);
          if (wanted != null && wanted != area.community) {
            final go = await showCannotVerifyHereSheet(
              context,
              here: area,
              wanted: wanted,
            );
            if (go == true) onGoTo?.call(area.community);
            return null;
          }
          return _confirmAndVerify(
            context,
            services,
            area,
            mine,
            reason: reason,
            wanted: wanted,
            replacing: replacing,
          );
      }
  }
}

Future<void> _showAlreadyVerified(
  BuildContext context,
  LocatedArea area,
) => showAppSheet<void>(
  context: context,
  builder: (ctx) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('이미 인증한 동네예요', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            '현재 위치는 ${josa(area.fullName, '이에요', '예요')}.\n'
            '${josa(area.community.name, '은', '는')} 이미 인증했어요. 다른 지역을 추가하려면 해당 지역에서 인증해 주세요.',
            style: const TextStyle(fontSize: 15, height: 1.5),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('확인'),
          ),
        ],
      ),
    ),
  ),
);

Future<Neighborhood?> _confirmAndVerify(
  BuildContext context,
  CommunityServices services,
  LocatedArea area,
  List<Neighborhood> mine, {
  required VerifyReason reason,
  Community? wanted,
  Neighborhood? replacing,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final sameCommunity = mine
      .where((n) => n.community == area.community)
      .firstOrNull;
  if (sameCommunity != null) {
    if (reason == VerifyReason.write) return sameCommunity;
    await _showAlreadyVerified(context, area);
    return null;
  }
  final full = replacing == null && mine.length >= maxNeighborhoods;
  final confirmed = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _VerifySheet(
      area: area,
      reason: reason,
      wanted: wanted,
      replacing: replacing,
      full: full,
    ),
  );
  if (confirmed != true || !context.mounted) return null;
  if (full) {
    replacing = await showAppSheet<Neighborhood>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ReplaceSheet(mine: mine, area: area),
    );
    if (replacing == null || !context.mounted) return null;
  }
  try {
    final verified = await services.api.verify(area, replacing: replacing);
    // When writing, the editor or comment box opens next and says so.
    if (reason != VerifyReason.write || wanted != area.community) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('${josa(verified.dong, '을', '를')} 내 동네로 인증했어요.'),
        ),
      );
    }
    return verified;
  } on AlreadyVerifiedException {
    if (context.mounted) await _showAlreadyVerified(context, area);
    return null;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('동네를 인증하지 못했어요. 다시 시도해 주세요.')),
    );
    return null;
  }
}

class _VerifySheet extends StatelessWidget {
  const _VerifySheet({
    required this.area,
    required this.reason,
    required this.wanted,
    required this.replacing,
    required this.full,
  });

  final LocatedArea area;
  final VerifyReason reason;
  final Community? wanted;
  final Neighborhood? replacing;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final title = switch (reason) {
      VerifyReason.write => '글을 쓰려면 동네 인증이 필요해요',
      VerifyReason.add => '지금 위치로 동네를 인증할까요?',
    };
    final message = replacing != null && replacing!.dong != area.dong
        ? '지금 위치는 ${josa(area.fullName, '이에요', '예요')}. '
              '${replacing!.dong} 대신 ${josa(area.dong, '을', '를')} 내 동네로 인증해요.'
        : '지금 위치는 ${josa(area.fullName, '이에요', '예요')}. '
              '인증하면 ${area.community.name} 커뮤니티에 글을 쓸 수 있어요.';
    final action = full
        ? '동네 바꾸고 인증하기'
        : reason == VerifyReason.write
        ? '${josa(area.dong, '으로', '로')} 인증하고 글쓰기'
        : '${josa(area.dong, '으로', '로')} 인증하기';
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(fontSize: 15, height: 1.5)),
            const SizedBox(height: 16),
            _AreaCard(area: area),
            const SizedBox(height: 16),
            const CheckLine('시·구·동만 저장하고 정확한 위치는 남기지 않아요.'),
            const CheckLine('한 번 인증하면 계속 유지돼요. 동네는 2곳까지 인증할 수 있어요.'),
            if (full) const CheckLine('이미 2곳을 인증했어요. 다음 화면에서 바꿀 동네를 골라 주세요.'),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('confirm-verify'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.area});
  final LocatedArea area;

  @override
  Widget build(BuildContext context) => Container(
    height: 120,
    decoration: BoxDecoration(
      color: const Color(0xffeef3e8),
      image: const DecorationImage(
        image: AssetImage('assets/neighborhood-map.webp'),
        fit: BoxFit.cover,
      ),
      borderRadius: BorderRadius.circular(16),
    ),
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_rounded, size: 18, color: slateBlue),
              const SizedBox(width: 4),
              Text(
                area.dong,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [area.community.name, ?area.district].join(' '),
          style: const TextStyle(fontSize: 13, color: Color(0xff596577)),
        ),
      ],
    ),
  );
}

class _ReplaceSheet extends StatelessWidget {
  const _ReplaceSheet({required this.mine, required this.area});
  final List<Neighborhood> mine;
  final LocatedArea area;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('어느 동네를 바꿀까요?', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('고른 동네 대신 ${josa(area.dong, '이', '가')} 내 동네가 돼요.'),
          const SizedBox(height: 16),
          for (final n in mine)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_rounded),
              title: Text(
                n.dong,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(n.community.name),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.pop(context, n),
            ),
        ],
      ),
    ),
  );
}

/// 위치 권한이 없을 때 띄우는 시트. "설정"을 누르면 위치 설정으로 보내고,
/// 그 자리에서 권한을 받았으면(Android) true를 돌려준다. "취소"는 닫기만 한다.
Future<bool> showLocationPermissionSheet(
  BuildContext context, {
  bool showMap = true,
}) async {
  if (locationPermissionFlowActive(context)) return false;
  final navigator = Navigator.of(context);
  _permissionSheets[navigator] = true;
  try {
    return await _showLocationPermissionSheet(context, showMap);
  } finally {
    _permissionSheets[navigator] = null;
  }
}

Future<bool> _showLocationPermissionSheet(
  BuildContext context,
  bool showMap,
) async {
  final settings = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('위치 정보 사용 설정', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              '내 위치 확인을 위해 설정에서 위치 정보 사용을 허용해 주세요.',
              style: TextStyle(fontSize: 15, height: 1.5),
            ),
            if (showCommunityMap && showMap) ...[
              const SizedBox(height: 16),
              const CommunityMapButton(),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const Key('location-permission-cancel'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFF0F1F3),
                      foregroundColor: Theme.of(ctx).colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('취소'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('location-permission-settings'),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('설정'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (settings != true || !context.mounted) return false;
  return openLocationSettings(context);
}

/// Says the area has no community yet and offers an alert when it opens.
Future<void> showUnmappedAreaSheet(
  BuildContext context,
  CommunityServices services,
  UnmappedArea area,
) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: noticeBackground,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.construction_rounded,
                size: 34,
                color: slateBlue,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '이 지역은 아직 준비 중이에요',
            textAlign: TextAlign.center,
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            '${josa(area.areaName, '은', '는')} 최근 행정구역이 바뀐 곳이라 커뮤니티를 연결하고 있어요. '
            '준비되면 알림으로 알려드릴게요.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(ctx);
              if (!await services.signIn(context)) return;
              try {
                await services.api.requestAreaAlert(area);
                messenger.showSnackBar(
                  const SnackBar(content: Text('준비되면 알려드릴게요.')),
                );
              } catch (_) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('알림을 신청하지 못했어요.')),
                );
              }
            },
            child: const Text('알림 받기'),
          ),
        ],
      ),
    ),
  ),
);

/// The user is browsing [wanted] but stands in [here]'s community, so
/// verification cannot happen here. Returns true to open [here]'s
/// community instead (without verifying).
Future<bool?> showCannotVerifyHereSheet(
  BuildContext context, {
  required LocatedArea here,
  required Community wanted,
}) => showAppSheet<bool>(
  context: context,
  isScrollControlled: true,
  builder: (ctx) {
    final colors = Theme.of(ctx).colorScheme;
    Widget box(
      String label,
      String title,
      String sub, {
      bool here = false,
    }) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: here ? noticeBackground : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: here ? slateBlue : const Color(0xff596577),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              sub,
              style: const TextStyle(fontSize: 13, color: Color(0xff596577)),
            ),
          ],
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${josa(wanted.name, '은', '는')} 지금 인증할 수 없어요',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '동네 인증은 지금 있는 곳으로만 할 수 있어요. '
              '${wanted.name}에 있을 때 다시 시도해 주세요.',
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 16),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  box(
                    '지금 위치',
                    here.dong,
                    [here.community.name, ?here.district].join(' '),
                    here: true,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.close_rounded, color: Color(0xffc0453a)),
                  ),
                  box('보고 있는 동네', wanted.name, wanted.province),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('close-cannot-verify'),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('닫기'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('go-to-here'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                foregroundColor: colors.onSurface,
                side: BorderSide(color: colors.outlineVariant, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'WantedSans',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('${here.community.name} 동네 이야기로 가기'),
            ),
          ],
        ),
      ),
    );
  },
);
