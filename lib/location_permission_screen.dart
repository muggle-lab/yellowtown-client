import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import 'community/neighborhood_verification.dart';

class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key});

  @override
  State<LocationPermissionScreen> createState() =>
      _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _openSettings() async {
    if (_opening) return;
    setState(() => _opening = true);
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
          if (granted && ModalRoute.of(context)?.isCurrent == true) {
            Navigator.pop(context, true);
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
  Widget build(BuildContext context) {
    final bottom = math.max(26.0, MediaQuery.paddingOf(context).bottom);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: LayoutBuilder(
          builder: (context, bounds) {
            final height = bounds.maxHeight;
            final mapHeight = math.max(
              158.0,
              math.min(height * 462 / 844, height - 348 - bottom),
            );
            return SingleChildScrollView(
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: mapHeight + 34,
                    child: const ExcludeSemantics(child: _MapPreview()),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: mapHeight),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(34),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1250442e),
                            blurRadius: 30,
                            offset: Offset(0, -6),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        bottom: false,
                        child: Center(
                          child: Container(
                            constraints: BoxConstraints(
                              minHeight: height - mapHeight,
                              maxWidth: 560,
                            ),
                            padding: EdgeInsets.fromLTRB(23, 37, 23, bottom),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(3, 0, 3, 28),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '내 위치에서 가까운 곳부터\n지도에서 찾아보세요',
                                        style: TextStyle(
                                          color: Color(0xff202633),
                                          fontSize: 28,
                                          height: 1.29,
                                          letterSpacing: -1.25,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 15),
                                      Text(
                                        '위치 권한을 허용하면 주변 어린이집과 유치원을\n확인하고 동네이야기에서 내 동네를 인증할 수 있어요.',
                                        style: TextStyle(
                                          color: Color(0xff626a78),
                                          fontSize: 15.5,
                                          height: 1.6,
                                          letterSpacing: -.45,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (_failed)
                                      const Padding(
                                        padding: EdgeInsets.only(bottom: 16),
                                        child: Text(
                                          '휴대폰 설정에서 노란동네의 위치 권한을 허용해 주세요.',
                                        ),
                                      ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xffffda54,
                                        ),
                                        foregroundColor: const Color(
                                          0xff292511,
                                        ),
                                        minimumSize: const Size.fromHeight(58),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            17,
                                          ),
                                        ),
                                      ),
                                      onPressed: _opening
                                          ? null
                                          : _openSettings,
                                      child: const Text(
                                        '위치 권한 허용하기',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -.4,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text(
                                        '위치 없이 둘러보기',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: Color(0xff687180),
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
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
