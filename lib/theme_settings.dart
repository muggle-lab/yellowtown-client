import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _darkModeKey = 'darkMode';
final selectedThemeMode = ValueNotifier(ThemeMode.system);

Future<void> loadThemeMode() async {
  final dark = (await SharedPreferences.getInstance()).getBool(_darkModeKey);
  if (dark != null) {
    selectedThemeMode.value = dark ? ThemeMode.dark : ThemeMode.light;
  }
}

class ThemeSettingsScreen extends StatefulWidget {
  const ThemeSettingsScreen({super.key});

  @override
  State<ThemeSettingsScreen> createState() => _ThemeSettingsScreenState();
}

class _ThemeSettingsScreenState extends State<ThemeSettingsScreen> {
  bool saving = false;

  Future<void> _changeTheme(bool dark) async {
    setState(() => saving = true);
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setBool(_darkModeKey, dark)) {
        throw StateError('Theme preference write failed');
      }
      selectedThemeMode.value = dark ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('테마 설정을 저장하지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: SafeArea(
        child: SwitchListTile(
          title: const Text('다크 모드'),
          subtitle: Text(dark ? '현재 테마 · 다크' : '현재 테마 · 라이트'),
          value: dark,
          onChanged: saving ? null : _changeTheme,
        ),
      ),
    );
  }
}
