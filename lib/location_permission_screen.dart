import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'community/neighborhood_verification.dart';
import 'permission_page.dart';

enum MapLocationPermission { granted, denied, blocked }

Future<MapLocationPermission> requestAndroidMapLocation() async {
  final result = await const MethodChannel(
    'yellowtown/settings',
  ).invokeMethod<String>('requestMapLocation');
  return MapLocationPermission.values.byName(result!);
}

class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key, this.continueOnDenial = false});
  final bool continueOnDenial;

  @override
  State<LocationPermissionScreen> createState() =>
      _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> {
  bool _opening = false;
  bool _failed = false;
  bool _blocked = false;

  Future<void> _allowLocation() async {
    if (_opening) return;
    setState(() => _opening = true);
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !_blocked) {
      try {
        final result = await requestAndroidMapLocation();
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (result == MapLocationPermission.granted ||
            (result == MapLocationPermission.denied &&
                widget.continueOnDenial)) {
          Navigator.pop(context, result == MapLocationPermission.granted);
          return;
        }
        setState(() {
          _blocked = result == MapLocationPermission.blocked;
          _opening = false;
        });
      } catch (_) {
        if (mounted) {
          setState(() {
            _failed = true;
            _opening = false;
          });
        }
      }
      return;
    }
    // iOS only lists Location in Settings after the first system request.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final first = await const MethodChannel(
          'yellowtown/settings',
        ).invokeMethod<bool>('locationUndetermined');
        if (first == true && mounted) {
          final granted = await hasLocationPermissionWithNaver().timeout(
            const Duration(seconds: 15),
            onTimeout: () => false,
          );
          if (!mounted) return;
          if ((granted || widget.continueOnDenial) &&
              ModalRoute.of(context)?.isCurrent == true) {
            Navigator.pop(context, granted);
          } else {
            setState(() => _opening = false);
          }
          return;
        }
      } on PlatformException {
        // Fall through to app settings.
      }
    }
    if (!mounted) return;
    final opened = await launchLocationSettings();
    if (!mounted) return;
    setState(() {
      _opening = false;
      _failed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) => PermissionPage(
    preview: const _MapPreview(),
    title: '내 위치에서 가까운 곳부터\n지도에서 찾아보세요',
    description: '위치 권한을 허용하면 주변 어린이집과 유치원을\n확인하고 동네이야기에서 내 동네를 인증할 수 있어요.',
    primary: _blocked ? '앱 설정 열기' : '위치 권한 허용하기',
    secondary: '위치 없이 둘러보기',
    onAllow: _opening ? null : _allowLocation,
    error: _failed
        ? '위치 권한을 요청하지 못했어요. 다시 시도해 주세요.'
        : _blocked
        ? '앱 설정의 권한에서 위치를 허용해 주세요.'
        : null,
  );
}

// An illustrative map only. No location or network access is needed.
class _MapPreview extends StatelessWidget {
  const _MapPreview();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scale = math.min(bounds.maxWidth / 390, bounds.maxHeight / 496);
      final center = Offset(bounds.maxWidth / 2, bounds.maxHeight * 264 / 496);
      return Stack(
        children: [
          Positioned.fill(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Image.asset(
                'assets/neighborhood-map.webp',
                width: bounds.maxWidth,
                height: bounds.maxHeight * 570 / 496,
                fit: BoxFit.cover,
                alignment: const Alignment(.1, -1),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: center,
              width: 204 * scale,
              height: 204 * scale,
            ),
            child: const CustomPaint(painter: _LocationRadius()),
          ),
          for (final offset in const [
            Offset(-130, -143),
            Offset(80, -90),
            Offset(-106, 76),
          ])
            Positioned(
              left: center.dx + offset.dx * scale,
              top: center.dy + offset.dy * scale,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16 * scale),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0x446e5016),
                      offset: Offset(0, 5 * scale),
                      spreadRadius: -6 * scale,
                      blurRadius: 8 * scale,
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/kindergarten-marker.png',
                  width: 46 * scale,
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _LocationRadius extends CustomPainter {
  const _LocationRadius();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 204);
    const center = Offset(102, 102);
    final paint = Paint()..color = const Color(0x2277a6ff);
    canvas.drawCircle(center, 102, paint);
    paint
      ..color = const Color(0xff6194f0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const circle = Rect.fromLTWH(.75, .75, 202.5, 202.5);
    for (var i = 0; i < 106; i++) {
      canvas.drawArc(circle, i * math.pi / 53, math.pi / 106, false, paint);
    }
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0x244585ff);
    canvas.drawCircle(center, 25, paint);
    canvas.drawCircle(center, 13, paint..color = Colors.white);
    canvas.drawCircle(center, 9, paint..color = const Color(0xff4585ff));
  }

  @override
  bool shouldRepaint(_LocationRadius oldDelegate) => false;
}
