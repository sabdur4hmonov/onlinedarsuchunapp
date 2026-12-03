import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:student/api/api_client.dart';
import 'package:student/api/api_error.dart';
import 'package:student/api/models.dart';
import 'package:student/api/token_store.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

Map<String, Object> tokenJson(String access, String refresh) => {
      'status': 'ok',
      'access_token': access,
      'refresh_token': refresh,
      'token_type': 'bearer',
      'expires_in': 900,
    };

const oldPair = TokenPair(accessToken: 'old-access', refreshToken: 'old-refresh');

ApiClient makeClient(MockClientHandler handler, TokenStore store, {void Function()? onExpired}) => ApiClient(
      baseUrl: 'http://api.test',
      deviceId: 'device-12345678',
      tokens: store,
      httpClient: MockClient(handler),
      onSessionExpired: onExpired,
    );

void main() {
  group('login', () {
    test('known device: saves tokens and sends X-Device-ID', () async {
      final store = MemoryTokenStore();
      late http.Request sent;
      final api = makeClient((request) async {
        sent = request;
        return jsonResponse(tokenJson('a1', 'r1'));
      }, store);

      final result = await api.login(phone: '+998901234567', password: 'secret123');

      expect(result, isA<LoginOk>());
      expect(sent.url.toString(), 'http://api.test/auth/login');
      expect(sent.headers['X-Device-ID'], 'device-12345678');
      expect(jsonDecode(sent.body), {'phone': '+998901234567', 'password': 'secret123'});
      expect((await store.read())!.refreshToken, 'r1');
    });

    test('new device: asks for binding and saves nothing', () async {
      final store = MemoryTokenStore();
      final api = makeClient(
        (_) async => jsonResponse({
          'status': 'device_binding_required',
          'binding_token': 'bind-1',
          'max_devices': 2,
          'bound_devices': 1,
          'message': "Bu akkauntga faqat 2 ta qurilma bog'lay olasiz",
        }),
        store,
      );

      final result = await api.login(phone: '+998901234567', password: 'secret123');

      expect(result, isA<BindingRequired>());
      expect((result as BindingRequired).bindingToken, 'bind-1');
      expect(result.boundDevices, 1);
      expect(await store.read(), isNull);
    });

    test('wrong password: ApiException with code and Uzbek message (UTF-8)', () async {
      final api = makeClient(
        (_) async => jsonResponse({
          'detail': {'code': 'invalid_credentials', 'message': 'Telefon raqam yoki parol notoʻgʻri'},
        }, 401),
        MemoryTokenStore(),
      );

      await expectLater(
        api.login(phone: '+998901234567', password: 'x'),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'invalid_credentials')
            .having((e) => e.message, 'message', 'Telefon raqam yoki parol notoʻgʻri')),
      );
    });
  });

  test('bindDevice saves the returned tokens', () async {
    final store = MemoryTokenStore();
    final api = makeClient((request) async {
      expect(jsonDecode(request.body), {
        'binding_token': 'bind-1',
        'device_name': 'Samsung A54',
        'platform': 'android',
      });
      return jsonResponse(tokenJson('a2', 'r2'));
    }, store);

    await api.bindDevice(bindingToken: 'bind-1', deviceName: 'Samsung A54', platform: 'android');

    expect((await store.read())!.accessToken, 'a2');
  });

  group('refresh', () {
    test('parallel 401s share ONE refresh request', () async {
      final store = MemoryTokenStore(oldPair);
      var refreshCalls = 0;
      final api = makeClient((request) async {
        if (request.url.path == '/auth/refresh') {
          refreshCalls++;
          expect(jsonDecode(request.body), {'refresh_token': 'old-refresh'});
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return jsonResponse(tokenJson('new-access', 'new-refresh'));
        }
        if (request.headers['Authorization'] == 'Bearer new-access') return jsonResponse([]);
        return jsonResponse({'detail': {'code': 'token_expired', 'message': 'expired'}}, 401);
      }, store);

      final results = await Future.wait([api.myCourses(), api.myCourses(), api.myCourses()]);

      expect(results, everyElement(isEmpty));
      expect(refreshCalls, 1);
      expect((await store.read())!.refreshToken, 'new-refresh');
    });

    test('a late 401 with the old token does NOT refresh again (reuse = theft on the server)', () async {
      final store = MemoryTokenStore(oldPair);
      var refreshCalls = 0;
      var coursesCalls = 0;
      final api = makeClient((request) async {
        if (request.url.path == '/auth/refresh') {
          refreshCalls++;
          return jsonResponse(tokenJson('new-access', 'new-refresh'));
        }
        if (request.headers['Authorization'] == 'Bearer new-access') return jsonResponse([]);
        // The second request's 401 arrives long after the first one already refreshed
        coursesCalls++;
        if (coursesCalls == 2) await Future<void>.delayed(const Duration(milliseconds: 100));
        return jsonResponse({'detail': {'code': 'token_expired', 'message': 'expired'}}, 401);
      }, store);

      await Future.wait([api.myCourses(), api.myCourses()]);

      expect(refreshCalls, 1);
    });

    test('rejected refresh: tokens cleared and session-expired callback fired', () async {
      final store = MemoryTokenStore(oldPair);
      var expired = 0;
      final api = makeClient(
        (request) async {
          if (request.url.path == '/auth/refresh') {
            return jsonResponse({'detail': {'code': 'session_revoked', 'message': 'Sessiya tugagan'}}, 401);
          }
          return jsonResponse({'detail': {'code': 'token_expired', 'message': 'expired'}}, 401);
        },
        store,
        onExpired: () => expired++,
      );

      await expectLater(
        api.myCourses(),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'session_revoked')),
      );
      expect(await store.read(), isNull);
      expect(expired, 1);
    });
  });

  test('consent_required keeps the extra "missing" list', () async {
    final api = makeClient(
      (_) async => jsonResponse({
        'detail': {
          'code': 'consent_required',
          'message': 'Rozilik bering',
          'missing': ['camera', 'data_processing'],
        },
      }, 403),
      MemoryTokenStore(oldPair),
    );

    await expectLater(
      api.courseContent('c1'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'consent_required')
          .having((e) => e.extra['missing'], 'missing', ['camera', 'data_processing'])),
    );
  });

  test('network failure becomes NetworkException and keeps tokens', () async {
    final store = MemoryTokenStore(oldPair);
    final api = makeClient((_) async => throw http.ClientException('no route'), store);

    await expectLater(api.myCourses(), throwsA(isA<NetworkException>()));
    expect(await store.read(), isNotNull);
  });

  test('FastAPI 422 validation list is turned into a readable error', () {
    final e = ApiException.fromBody(
      422,
      jsonEncode({
        'detail': [
          {'loc': ['body', 'phone'], 'msg': "Telefon raqam +998XXXXXXXXX formatida bo'lishi kerak"},
        ],
      }),
    );
    expect(e.code, 'validation_error');
    expect(e.message, "Telefon raqam +998XXXXXXXXX formatida bo'lishi kerak");
  });
}
