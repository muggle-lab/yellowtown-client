import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:yellow_town/external_reviews.dart';

void main() {
  for (final result in ['success', 'unsupported', 'exception']) {
    testWidgets('네이버 후기 인앱 브라우저 $result', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final uri = Uri.parse('https://cafe.naver.com/example/123');
      final modes = <LaunchMode>[];
      await ExternalReviews.openPost(
        tester.element(find.byType(Scaffold)),
        uri,
        launch: (url, {required mode}) async {
          expect(url, uri);
          modes.add(mode);
          if (mode == LaunchMode.externalApplication) return true;
          if (result == 'exception') throw Exception();
          return result == 'success';
        },
      );
      expect(modes, [
        LaunchMode.inAppBrowserView,
        if (result != 'success') LaunchMode.externalApplication,
      ]);
    });
  }
}
