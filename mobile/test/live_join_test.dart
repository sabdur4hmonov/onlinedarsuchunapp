import 'package:flutter_test/flutter_test.dart';
import 'package:student/api/models.dart';
import 'package:student/api/token_store.dart';
import 'package:student/i18n/uz.dart';
import 'package:student/screens/live_screen.dart';

import 'api_client_test.dart' show jsonResponse, makeClient, oldPair;

void main() {
  test('authenticated join parses endpoint, client options and watermark',
      () async {
    final store = MemoryTokenStore();
    await store.save(oldPair);
    final api = makeClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/live-sessions/live-1/join');
      expect(request.headers['Authorization'], 'Bearer old-access');
      expect(request.headers['X-Device-ID'], 'device-12345678');
      return jsonResponse({
        'url': 'wss://live.example',
        'token': 'subscribe-only-test-token',
        'expires_in': 600,
        'identity': 'student-1',
        'client_options': {
          'adaptive_stream': true,
          'dynacast': false,
          'auto_subscribe': true,
          'simulcast': true,
        },
        'watermark': {
          'user_id': 'student-1',
          'phone': '+998901000001',
          'text': 'Watermark'
        },
        'live_session': {
          'id': 'live-1',
          'title': 'Sinov darsi',
          'scheduled_at': '2026-12-04T09:00:00Z',
          'status': 'live',
        },
      });
    }, store);
    addTearDown(api.close);

    final join = await api.joinLive('live-1');
    expect(join.url, 'wss://live.example');
    expect(join.token, 'subscribe-only-test-token');
    expect(join.session.status, LiveStatus.live);
    expect(join.options.adaptiveStream, isTrue);
    expect(join.options.dynacast, isFalse);
    expect(join.options.autoSubscribe, isTrue);
    expect(join.watermark.userId, 'student-1');
  });

  test('viewer status tracks connecting, media, reconnection and room end', () {
    expect(liveStatusMessage(LivePhase.connecting, video: false, audio: false),
        S.liveConnecting);
    expect(liveStatusMessage(LivePhase.connected, video: false, audio: false),
        S.waitingForTeacher);
    expect(liveStatusMessage(LivePhase.connected, video: false, audio: true),
        S.liveAudio);
    expect(liveStatusMessage(LivePhase.connected, video: true, audio: true),
        isNull);
    expect(liveStatusMessage(LivePhase.reconnecting, video: true, audio: true),
        S.liveReconnecting);
    expect(liveStatusMessage(LivePhase.ended, video: false, audio: false),
        S.liveEnded);
  });
}
