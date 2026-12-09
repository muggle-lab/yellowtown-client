import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// A missing marker image used to terminate the app on iOS (the Naver map
// plugin force-unwraps asset images natively), so every asset path the code
// mentions must be declared in pubspec.yaml and exist on disk.
void main() {
  test('every asset referenced in lib/ is declared and exists', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final declared = RegExp(r'^\s*-\s*(?:asset:\s*)?(assets/\S+)', multiLine: true)
        .allMatches(pubspec)
        .map((m) => m.group(1)!)
        .toSet();

    final referenced = <String, String>{};
    final pattern = RegExp(r'''['"](assets/[^'"$]+\.\w+)['"]''');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final match in pattern.allMatches(file.readAsStringSync())) {
        referenced[match.group(1)!] = file.path;
      }
    }

    expect(referenced, isNotEmpty);
    for (final MapEntry(key: asset, value: source) in referenced.entries) {
      expect(
        declared.contains(asset),
        isTrue,
        reason: '$asset (used in $source) is not listed in pubspec.yaml',
      );
      expect(
        File(asset).existsSync(),
        isTrue,
        reason: '$asset (used in $source) does not exist',
      );
    }
  });
}
