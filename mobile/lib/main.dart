import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'api/api_client.dart';
import 'api/token_store.dart';
import 'app_state.dart';
import 'config.dart';
import 'device/device_identity.dart';
import 'i18n/uz.dart';
import 'screens/courses_screen.dart';
import 'screens/login_screen.dart';
import 'version_policy.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorWidget.builder = (_) => const Directionality(
        textDirection: TextDirection.ltr,
        child: Material(
            child: Center(
                child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(S.appError, textAlign: TextAlign.center),
        ))),
      );
  runApp(const StudentBootstrap());
}

typedef StartupResult = ({AppState? state, String? requiredVersion});

Future<StartupResult> _startup() async {
  const storage = FlutterSecureStorage();
  final device = await DeviceIdentityService(storage).load();
  final api = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    deviceId: device.deviceId,
    tokens: SecureTokenStore(storage),
  );
  try {
    // https://pub.dev/packages/package_info_plus
    final version = await PackageInfo.fromPlatform();
    final minimum = await api.minimumSupportedVersion();
    if (updateRequired(version.version, minimum)) {
      api.close();
      return (state: null, requiredVersion: minimum);
    }
    final state = AppState(api: api, device: device);
    await state.init();
    return (state: state, requiredVersion: null);
  } catch (_) {
    api.close();
    rethrow;
  }
}

class StudentBootstrap extends StatefulWidget {
  const StudentBootstrap({super.key, this.start = _startup});

  final Future<StartupResult> Function() start;

  @override
  State<StudentBootstrap> createState() => _StudentBootstrapState();
}

class _StudentBootstrapState extends State<StudentBootstrap> {
  late Future<StartupResult> _pending = _launch();

  Future<StartupResult> _launch() async {
    try {
      return await widget.start();
    } catch (_) {
      return (state: null, requiredVersion: null);
    }
  }

  void _retry() {
    final launch = _launch();
    setState(() {
      _pending = launch;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<StartupResult>(
        future: _pending,
        builder: (context, snapshot) {
          final ready = snapshot.connectionState == ConnectionState.done;
          final state = ready ? snapshot.data?.state : null;
          if (state != null) return StudentApp(state: state);
          final minimum = ready ? snapshot.data?.requiredVersion : null;
          return MaterialApp(
            title: S.appTitle,
            debugShowCheckedModeBanner: false,
            theme: _theme,
            home: Scaffold(
                body: SafeArea(
                    child: Center(
                        child: Padding(
              padding: const EdgeInsets.all(24),
              child: !ready
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      if (minimum != null) ...[
                        Text(S.updateRequiredTitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 8),
                      ],
                      Text(
                          minimum == null
                              ? S.startupFailed
                              : S.updateRequiredMessage(minimum),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                          onPressed: _retry, child: const Text(S.retry)),
                    ]),
            )))),
          );
        },
      );
}

final _theme =
    ThemeData(colorSchemeSeed: const Color(0xFF1E6FD9), useMaterial3: true);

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
        theme: _theme,
        home: switch (state.status) {
          AuthStatus.loggedIn => CoursesScreen(state: state),
          AuthStatus.loggedOut => LoginScreen(state: state),
          AuthStatus.unknown =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        },
      ),
    );
  }
}
