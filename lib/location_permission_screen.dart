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
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 56,
                backgroundColor: Color(0xfffff4cc),
                child: Icon(
                  Icons.location_on_rounded,
                  size: 64,
                  color: Color(0xffb57800),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                '위치 권한을 허용해 주세요',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '내 주변 어린이집과 유치원을 찾고\n동네이야기에서 내 동네를 인증할 수 있어요.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.6, fontSize: 16),
              ),
              const SizedBox(height: 32),
              if (_failed)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text('휴대폰 설정에서 노란동네의 위치 권한을 허용해 주세요.'),
                ),
              FilledButton(
                onPressed: _opening ? null : _openSettings,
                child: const Text('설정에서 위치 권한 허용하기'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('나중에'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
