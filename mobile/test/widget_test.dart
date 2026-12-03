import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student/api/api_client.dart';
import 'package:student/api/token_store.dart';
import 'package:student/app_state.dart';
import 'package:student/device/device_identity.dart';
import 'package:student/i18n/uz.dart';
import 'package:student/main.dart';

void main() {
  testWidgets('logged-out user sees the login form; empty submit shows a hint', (tester) async {
    final api = ApiClient(
      baseUrl: 'http://api.test',
      deviceId: 'device-12345678',
      tokens: MemoryTokenStore(),
      httpClient: MockClient((_) async => http.Response('{}', 500)),
    );
    final state = AppState(
      api: api,
      device: const DeviceIdentity(deviceId: 'device-12345678', deviceName: 'Test', platform: 'android'),
    );
    await state.init();

    await tester.pumpWidget(StudentApp(state: state));

    expect(find.text(S.phoneLabel), findsOneWidget);
    expect(find.text(S.passwordLabel), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, S.loginButton));
    await tester.pump();

    expect(find.text(S.fillAllFields), findsOneWidget);
  });
}
