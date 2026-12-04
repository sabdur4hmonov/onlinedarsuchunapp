import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'api_error.dart';
import 'models.dart';
import 'token_store.dart';

/// Talks to the backend.
///
/// Rules the backend enforces (backend/README.md, section 3):
/// * every request carries `X-Device-ID` (stable for this device);
/// * protected requests also carry `Authorization: Bearer <access>`;
/// * `/auth/refresh` ROTATES the refresh token. Sending an already used refresh token is treated
///   as theft and logs the user out everywhere — so only ONE refresh may run at a time
///   ([_refreshOnce]) and a request that hit 401 with an old token must not refresh again
///   if someone else already did.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.deviceId,
    required this.tokens,
    http.Client? httpClient,
    this.onSessionExpired,
    this.timeout = const Duration(seconds: 20),
  })  : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _http = httpClient ?? http.Client();

  final Uri _base;
  final String deviceId;
  final TokenStore tokens;
  final http.Client _http;
  final Duration timeout;

  /// Called when the session can no longer be used (tokens were cleared). The UI shows login.
  void Function()? onSessionExpired;

  Future<TokenPair>? _refreshing;

  // ---------------------------------------------------------------- auth

  Future<LoginResult> login({required String phone, required String password}) async {
    final json = await _publicJson('POST', 'auth/login', {'phone': phone, 'password': password})
        as Map<String, dynamic>;
    if (json['status'] == 'device_binding_required') {
      return BindingRequired.fromJson(json);
    }
    await tokens.save(TokenPair.fromJson(json));
    return const LoginOk();
  }

  /// The student pressed "Ha" on "bind this device?".
  Future<void> bindDevice({
    required String bindingToken,
    required String deviceName,
    required String platform,
  }) async {
    final json = await _publicJson('POST', 'auth/devices/bind', {
      'binding_token': bindingToken,
      'device_name': deviceName,
      'platform': platform,
    }) as Map<String, dynamic>;
    await tokens.save(TokenPair.fromJson(json));
  }

  /// Ends this session on the server (best effort) and forgets the tokens locally.
  Future<void> logout() async {
    try {
      await _authJson('POST', 'auth/logout');
    } on Exception {
      // Even offline, the user must be able to log out of this phone
    }
    await tokens.clear();
  }

  Future<UserInfo> me() async =>
      UserInfo.fromJson(await _authJson('GET', 'auth/me') as Map<String, dynamic>);

  // ---------------------------------------------------------------- content

  Future<List<Course>> myCourses() async {
    final list = await _authJson('GET', 'courses/my') as List<dynamic>;
    return list.map((e) => Course.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Throws [ApiException] with code `consent_required` (and `extra['missing']`) until the
  /// student agreed to the required consents.
  Future<CourseContent> courseContent(String courseId) async => CourseContent.fromJson(
        await _authJson('GET', 'courses/$courseId/content') as Map<String, dynamic>,
      );

  Future<Playback> playback(String lessonId) async => Playback.fromJson(
        await _authJson('POST', 'lessons/$lessonId/playback')
            as Map<String, dynamic>,
      );

  Future<List<LiveSessionInfo>> liveSessions(String courseId) async {
    final list = await _authJson('GET', 'courses/$courseId/live-sessions') as List<dynamic>;
    return list.map((e) => LiveSessionInfo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<LiveJoin> joinLive(String sessionId) async => LiveJoin.fromJson(
        await _authJson('POST', 'live-sessions/$sessionId/join') as Map<String, dynamic>,
      );

  Future<void> grantConsent(String type) => _authJson('POST', 'consents', {'type': type});

  Future<String> minimumSupportedVersion() async {
    final response = await _publicJson('GET', 'app/config') as Map<String, dynamic>;
    return response['min_supported_version'] as String;
  }

  Future<List<Map<String, dynamic>>> courseExams(String courseId) async =>
      (await _authJson('GET', 'courses/$courseId/exams') as List<dynamic>).cast<Map<String, dynamic>>();

  Future<Map<String, dynamic>> startExam(String id, {bool cameraConsent = false}) async =>
      await _authJson('POST', 'exams/$id/start', {'camera_consent': cameraConsent}) as Map<String, dynamic>;

  Future<void> uploadExamEvents(String id, List<Map<String, dynamic>> events) async {
    await _authJson('POST', 'exam-attempts/$id/events', {'events': events});
  }

  Future<Map<String, dynamic>> examAttempt(String id) async =>
      await _authJson('GET', 'exam-attempts/$id') as Map<String, dynamic>;

  Future<void> saveExamAnswer(String id, String question, Map<String, dynamic> answer) async {
    await _authJson('PUT', 'exam-attempts/$id/answers/$question', answer);
  }

  Future<Map<String, dynamic>> submitExam(String id) async =>
      await _authJson('POST', 'exam-attempts/$id/submit') as Map<String, dynamic>;

  // ---------------------------------------------------------------- plumbing

  Future<Object?> _publicJson(String method, String path, [Object? body]) async =>
      _decode(await _send(method, path, body, null));

  Future<Object?> _authJson(String method, String path, [Object? body]) async {
    final pair = await tokens.read();
    if (pair == null) {
      _expire();
      throw ApiException(401, 'unauthorized', 'Qaytadan kiring');
    }
    var response = await _send(method, path, body, pair.accessToken);
    if (response.statusCode == 401) {
      final fresh = await _refreshOnce(pair);
      response = await _send(method, path, body, fresh.accessToken);
      if (response.statusCode == 401) {
        // Fresh token rejected too: session revoked (new login elsewhere, device reset, ...)
        await tokens.clear();
        _expire();
      }
    }
    return _decode(response);
  }

  /// Single-flight: parallel callers share one refresh request.
  Future<TokenPair> _refreshOnce(TokenPair stale) async {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight;
    final refresh = _doRefresh(stale);
    _refreshing = refresh;
    try {
      return await refresh;
    } finally {
      if (identical(_refreshing, refresh)) _refreshing = null;
    }
  }

  Future<TokenPair> _doRefresh(TokenPair stale) async {
    final current = await tokens.read();
    if (current == null) {
      _expire();
      throw ApiException(401, 'unauthorized', 'Qaytadan kiring');
    }
    // Another request already rotated the tokens: use them, never resend the old refresh token
    if (current.refreshToken != stale.refreshToken) return current;

    final response = await _send('POST', 'auth/refresh', {'refresh_token': current.refreshToken}, null);
    if (response.statusCode == 200) {
      final pair = TokenPair.fromJson(jsonDecode(_text(response)) as Map<String, dynamic>);
      await tokens.save(pair);
      return pair;
    }
    if (response.statusCode == 401) {
      await tokens.clear();
      _expire();
    }
    throw ApiException.fromBody(response.statusCode, _text(response));
  }

  Future<http.Response> _send(String method, String path, Object? body, String? accessToken) async {
    final request = http.Request(method, _base.resolve(path))
      ..headers['Accept'] = 'application/json'
      ..headers['X-Device-ID'] = deviceId;
    if (accessToken != null) request.headers['Authorization'] = 'Bearer $accessToken';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final streamed = await _http.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const NetworkException();
    } on SocketException {
      throw const NetworkException();
    } on http.ClientException {
      throw const NetworkException();
    }
  }

  Object? _decode(http.Response response) {
    final text = _text(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return text.isEmpty ? null : jsonDecode(text);
    }
    throw ApiException.fromBody(response.statusCode, text);
  }

  /// The backend sends `application/json` without a charset; package:http would then
  /// decode as latin1 and break Uzbek letters (oʻ, gʻ). Always decode bytes as UTF-8.
  static String _text(http.Response response) => utf8.decode(response.bodyBytes, allowMalformed: true);

  void _expire() => onSessionExpired?.call();

  void close() => _http.close();
}
