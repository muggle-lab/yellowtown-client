import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yellow_town/main.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    '두 계정이 실제 기관 상세에서 후기를 공유한다',
    (tester) async {
      await app.main();
      await Supabase.instance.client.auth.signOut();
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byKey(const Key('open-institution-search')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('institution-search')),
        '전파로 27',
      );
      await tester.pumpAndSettle();
      await tap('덕천초등학교병설유치원');
      await tap('학부모 후기');
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final first = 'A의 시뮬레이터 후기 $stamp';
      Future<void> login(String email, String password) async {
        await tester.tap(find.textContaining('후기 작성하기').last);
        await tester.pumpAndSettle();
        expect(find.text('카카오 로그인'), findsOneWidget);
        await Supabase.instance.client.auth.signInWithPassword(
          email: email,
          password: password,
        );
        await tester.pumpAndSettle();
        expect(find.text('후기 작성'), findsOneWidget);
      }

      Future<void> write(String text) async {
        await tester.enterText(find.byKey(const Key('review-body')), text);
        await tap('작성 완료');
      }

      await login(
        const String.fromEnvironment('QA_EMAIL_A'),
        const String.fromEnvironment('QA_PASSWORD_A'),
      );
      await write(first);
      expect(find.text(first), findsOneWidget);
      await tester.tap(find.textContaining('후기 작성하기').last);
      await tester.pumpAndSettle();
      expect(find.text('후기 작성'), findsOneWidget);
      await tester.tap(find.byTooltip('후기 작성 닫기'));
      await tester.pumpAndSettle();
      await Supabase.instance.client.auth.signOut();
      await login(
        const String.fromEnvironment('QA_EMAIL_B'),
        const String.fromEnvironment('QA_PASSWORD_B'),
      );
      expect(find.text(first), findsNothing);
      await write('B의 시뮬레이터 후기 $stamp');
      expect(find.text(first), findsOneWidget);
      await Supabase.instance.client.auth.signOut();
    },
    skip: const String.fromEnvironment('QA_EMAIL_A').isEmpty,
  );
}
