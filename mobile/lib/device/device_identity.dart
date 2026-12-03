import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Who this device is, as the backend sees it (`X-Device-ID` + name shown to the teacher).
class DeviceIdentity {
  const DeviceIdentity({required this.deviceId, required this.deviceName, required this.platform});

  /// 8–128 characters. Must NOT change when the app is reinstalled, otherwise every
  /// reinstall eats one of the student's 2 device slots.
  final String deviceId;
  final String deviceName;

  /// One of: android, ios, web, other (backend BindDeviceRequest.platform).
  final String platform;
}

class DeviceIdentityService {
  DeviceIdentityService(this._storage);

  final FlutterSecureStorage _storage;

  static const _channel = MethodChannel('uz.onlinedars.student/device');
  static const _storageKey = 'device_id';

  Future<DeviceIdentity> load() async {
    if (Platform.isAndroid) {
      final android = await _androidIdentity();
      if (android != null) return android;
    }
    // iOS: a random ID kept in the Keychain (Keychain items survive app reinstall).
    // Android fallback: same, but it is lost on reinstall.
    var id = await _storage.read(key: _storageKey);
    if (id == null || id.length < 8) {
      id = const Uuid().v4();
      await _storage.write(key: _storageKey, value: id);
    }
    return DeviceIdentity(
      deviceId: id,
      deviceName: Platform.isIOS ? 'iPhone / iPad' : 'Qurilma',
      platform: Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : 'other'),
    );
  }

  /// Android: hashed ANDROID_ID from MainActivity.kt. It is stable for (device, user,
  /// app signing key) and survives reinstall.
  Future<DeviceIdentity?> _androidIdentity() async {
    try {
      final info = await _channel.invokeMapMethod<String, String>('getDeviceInfo');
      final id = info?['deviceId'];
      if (id == null || id.length < 8) return null;
      return DeviceIdentity(
        deviceId: 'a-$id',
        deviceName: (info?['deviceName']?.isNotEmpty ?? false) ? info!['deviceName']! : 'Android',
        platform: 'android',
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
