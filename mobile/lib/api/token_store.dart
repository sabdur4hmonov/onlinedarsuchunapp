import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

/// Where the access/refresh tokens live between app starts.
abstract class TokenStore {
  Future<TokenPair?> read();
  Future<void> save(TokenPair pair);
  Future<void> clear();
}

/// Android Keystore / iOS Keychain. Tokens never go to plain SharedPreferences.
class SecureTokenStore implements TokenStore {
  SecureTokenStore(this._storage);

  final FlutterSecureStorage _storage;

  static const _accessKey = 'access_token';
  static const _refreshKey = 'refresh_token';

  @override
  Future<TokenPair?> read() async {
    final access = await _storage.read(key: _accessKey);
    final refresh = await _storage.read(key: _refreshKey);
    if (access == null || refresh == null) return null;
    return TokenPair(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> save(TokenPair pair) async {
    await _storage.write(key: _accessKey, value: pair.accessToken);
    await _storage.write(key: _refreshKey, value: pair.refreshToken);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}

/// For tests.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this._pair]);

  TokenPair? _pair;

  @override
  Future<TokenPair?> read() async => _pair;

  @override
  Future<void> save(TokenPair pair) async => _pair = pair;

  @override
  Future<void> clear() async => _pair = null;
}
