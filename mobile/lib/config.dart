/// Build-time settings. Pass with `--dart-define`, e.g.
/// `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000`.
class AppConfig {
  AppConfig._();

  /// Backend address. Default works from the Android emulator (10.0.2.2 = the host PC).
  /// Production must use https://.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );
}
