import 'package:flutter/foundation.dart';

import 'api/api_client.dart';
import 'device/device_identity.dart';

enum AuthStatus { unknown, loggedOut, loggedIn }

/// App-wide state: who is logged in. Screens listen to it.
class AppState extends ChangeNotifier {
  AppState({required this.api, required this.device}) {
    api.onSessionExpired = _onSessionExpired;
  }

  final ApiClient api;
  final DeviceIdentity device;

  AuthStatus _status = AuthStatus.unknown;
  AuthStatus get status => _status;

  /// Message shown on the login screen after a forced logout.
  String? notice;

  Future<void> init() async {
    final tokens = await api.tokens.read();
    _set(tokens == null ? AuthStatus.loggedOut : AuthStatus.loggedIn);
  }

  void loggedIn() {
    notice = null;
    _set(AuthStatus.loggedIn);
  }

  Future<void> logout() async {
    await api.logout();
    _set(AuthStatus.loggedOut);
  }

  void _onSessionExpired() {
    if (_status != AuthStatus.loggedIn) return;
    notice = 'Sessiya tugadi yoki akkauntingizga boshqa qurilmadan kirildi. Qaytadan kiring.';
    _set(AuthStatus.loggedOut);
  }

  void _set(AuthStatus status) {
    if (_status == status) return;
    _status = status;
    notifyListeners();
  }
}
