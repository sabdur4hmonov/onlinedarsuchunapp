import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student/i18n/uz.dart';
import 'package:student/main.dart';
import 'package:student/version_policy.dart';

void main() {
  test('version comparison uses numeric components before build metadata', () {
    expect(updateRequired('0.9.9', '0.10.0'), isTrue);
    expect(updateRequired('0.10.0+17', '0.10.0'), isFalse);
    expect(updateRequired('0.10.0-beta.1', '0.10.0'), isTrue);
    expect(updateRequired('1.0.0', '0.10.0'), isFalse);
  });

  testWidgets(
      'older version blocks launch with the minimum version and a retry',
      (tester) async {
    await tester.pumpWidget(StudentBootstrap(
        start: () async => (state: null, requiredVersion: '2.3.4')));
    await tester.pumpAndSettle();
    expect(find.text(S.updateRequiredTitle), findsOneWidget);
    expect(find.textContaining('2.3.4'), findsOneWidget);
    expect(find.text(S.loginTitle), findsNothing);
  });

  testWidgets('startup error shows a retry without displaying exception text',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(StudentBootstrap(start: () async {
      calls++;
      throw StateError('synthetic startup error');
    }));
    await tester.pumpAndSettle();
    expect(find.text(S.startupFailed), findsOneWidget);
    expect(find.textContaining('synthetic startup error'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, S.retry));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });
}
