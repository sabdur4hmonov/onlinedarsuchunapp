import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api/api_client.dart';
import 'api/token_store.dart';
import 'app_state.dart';
import 'config.dart';
import 'device/device_identity.dart';
import 'i18n/uz.dart';
import 'screens/courses_screen.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  final device = await DeviceIdentityService(storage).load();
  final api = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    deviceId: device.deviceId,
    tokens: SecureTokenStore(storage),
  );
  final state = AppState(api: api, device: device);
  await state.init();
  runApp(StudentApp(state: state));
}

class StudentApp extends StatelessWidget {
  const StudentApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        // New key on login/logout: the whole navigation stack starts over
        key: ValueKey(state.status),
        title: S.appTitle,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF1E6FD9), useMaterial3: true),
        home: switch (state.status) {
          AuthStatus.loggedIn => CoursesScreen(state: state),
          AuthStatus.loggedOut => LoginScreen(state: state),
          AuthStatus.unknown => const Scaffold(body: Center(child: CircularProgressIndicator())),
        },
      ),
    );
  }
}
