import 'package:flutter_test/flutter_test.dart';
import 'package:student/api/models.dart';
import 'package:student/api/token_store.dart';
import 'package:student/video/playback_session.dart';
import 'package:video_player/video_player.dart';

import 'api_client_test.dart' show jsonResponse, makeClient, oldPair;

const _watermark =
    Watermark(userId: 'student-1', phone: '+998901000001', text: 'Watermark');

class _FakeController extends VideoPlayerController {
  _FakeController(super.url, {this.initializationFails = false})
      : super.networkUrl();

  final bool initializationFails;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    if (initializationFails) throw StateError('Media initialization failed');
    value = const VideoPlayerValue(
        duration: Duration(minutes: 1), isInitialized: true);
  }

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    value = value.copyWith(isPlaying: false);
  }

  void fail() {
    value = VideoPlayerValue.erroneous('HTTP 403');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}

Playback _hls(int request) => Playback(
      kind: PlaybackKind.hls,
      hlsUrl:
          Uri.parse('https://stream.example/playlist.m3u8?request=$request'),
      watermark: _watermark,
      expiresIn: 1800,
    );

void main() {
  test('playback POST parses signed HLS and keeps authentication headers',
      () async {
    final store = MemoryTokenStore();
    await store.save(oldPair);
    final api = makeClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/lessons/lesson-1/playback');
      expect(request.headers['Authorization'], 'Bearer old-access');
      expect(request.headers['X-Device-ID'], 'device-12345678');
      return jsonResponse({
        'kind': 'hls',
        'hls_url': 'https://stream.example/signed/playlist.m3u8',
        'expires_in': 2400,
        'watermark': {
          'user_id': 'student-1',
          'phone': '+998901000001',
          'text': 'Watermark'
        },
      });
    }, store);
    addTearDown(api.close);
    final result = await api.playback('lesson-1');
    expect(result.kind, PlaybackKind.hls);
    expect(result.hlsUrl?.host, 'stream.example');
    expect(result.expiresIn, 2400);
    expect(result.watermark.text, 'Watermark');
  });

  test('parses Premium playback without an HLS URL', () {
    final playback = Playback.fromJson({
      'kind': 'vdocipher_otp',
      'expires_in': 300,
      'watermark': {
        'user_id': 'student-1',
        'phone': '+998901000001',
        'text': 'Watermark'
      },
    });
    expect(playback.kind, PlaybackKind.vdocipherOtp);
    expect(playback.hlsUrl, isNull);
  });

  test('refreshes failed playback once and resumes from the last good position',
      () async {
    final controllers = <_FakeController>[];
    var requests = 0;
    final session = PlaybackSession(
      request: () async => _hls(++requests),
      createController: (url) {
        final controller = _FakeController(url);
        controllers.add(controller);
        return controller;
      },
    );
    addTearDown(session.dispose);
    await session.load();
    await session.togglePlay();
    await session.seek(const Duration(seconds: 23));
    controllers.first.fail();
    await Future<void>.delayed(Duration.zero);

    expect(controllers.first.disposed, isTrue);
    expect(requests, 2);
    expect(session.playback?.hlsUrl?.query, 'request=2');
    expect(controllers.last.value.position, const Duration(seconds: 23));
    expect(controllers.last.value.isPlaying, isTrue);

    session.setPlaybackAllowed(false);
    session.setPlaybackAllowed(true);
    expect(controllers.last.value.isPlaying, isFalse);
    controllers.last.fail();
    await Future<void>.delayed(Duration.zero);
    expect(requests, 2);
    expect(session.error, isA<StateError>());
    expect(session.controller, isNull);
  });

  test(
      'refreshes an initialization failure but never creates a third controller',
      () async {
    var requests = 0;
    final session = PlaybackSession(
      request: () async => _hls(++requests),
      createController: (url) =>
          _FakeController(url, initializationFails: true),
    );
    addTearDown(session.dispose);
    await session.load();
    expect(requests, 2);
    expect(session.error, isA<StateError>());
    expect(session.controller, isNull);
  });
}
