import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../api/models.dart';
import '../i18n/uz.dart';
import '../video/playback_session.dart';
import '../widgets/watermark_overlay.dart';
import 'consent_prompt.dart';
import 'courses_screen.dart' show ErrorView;

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.api, required this.lesson});

  final ApiClient api;
  final Lesson lesson;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  static const _captureEvents =
      EventChannel('uz.onlinedars.student/screen/events');
  StreamSubscription<dynamic>? _captureSubscription;
  late final PlaybackSession _session;
  bool _fullscreen = false;
  bool _foreground = true;
  bool _captured = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    _foreground = binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    _session = PlaybackSession(
      request: () => widget.api.playback(widget.lesson.id),
      createController: (url) => VideoPlayerController.networkUrl(
        url,
        formatHint: VideoFormat.hls,
        // Disable the plugin's automatic pause/resume observer. This screen owns both.
        videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
      ),
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      // Cover the video until the first native capture state is available.
      _captured = true;
      _captureSubscription = _captureEvents.receiveBroadcastStream().listen(
            (value) => _setCaptured(value != false),
            onError: (Object _) => _setCaptured(true),
          );
    }
    _updatePlaybackAllowed();
    unawaited(_session.load());
  }

  void _setCaptured(bool value) {
    if (!mounted || _captured == value) return;
    setState(() => _captured = value);
    _updatePlaybackAllowed();
  }

  void _updatePlaybackAllowed() {
    _session.setPlaybackAllowed(_foreground && !_captured);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updatePlaybackAllowed();
  }

  void _setFullscreen(bool value) {
    setState(() => _fullscreen = value);
    _applyFullscreen(value);
  }

  void _applyFullscreen(bool value) {
    unawaited(SystemChrome.setEnabledSystemUIMode(
      value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    ));
    unawaited(SystemChrome.setPreferredOrientations(
      value
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight
            ]
          : const [],
    ));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_captureSubscription?.cancel());
    if (_fullscreen) _applyFullscreen(false);
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_fullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _fullscreen) _setFullscreen(false);
        },
        child: ListenableBuilder(
          listenable: _session,
          builder: (context, _) => Scaffold(
            appBar: _fullscreen && _session.controller != null && !_captured
                ? null
                : AppBar(
                    title: Text(widget.lesson.title),
                    leading: _fullscreen
                        ? BackButton(onPressed: () => _setFullscreen(false))
                        : null,
                  ),
            body: SafeArea(child: _body()),
          ),
        ),
      );

  Widget _body() {
    if (_session.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _session.error;
    if (error is ApiException && error.code == 'consent_required') {
      return ConsentPrompt(
        api: widget.api,
        missing: ConsentPrompt.missingFrom(error),
        onGranted: _session.load,
      );
    }
    if (error != null) {
      return ErrorView(
          error: error, onRetry: _session.load, fallbackMessage: S.playerError);
    }
    final playback = _session.playback;
    if (playback?.kind == PlaybackKind.vdocipherOtp) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(S.premiumPlayerRequired, textAlign: TextAlign.center),
        ),
      );
    }
    if (_captured) {
      return const SizedBox.expand(
        child: ColoredBox(
          color: Colors.black,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                S.screenCaptureWarning,
                style: TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }
    final controller = _session.controller!;
    return ColoredBox(
      color: Colors.black,
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoPlayer(controller),
                    WatermarkOverlay(text: playback!.watermark.text),
                  ],
                ),
              ),
            ),
          ),
          Theme(
            data: ThemeData.dark(),
            child: ValueListenableBuilder(
              valueListenable: controller,
              builder: (context, value, child) => _controls(value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls(VideoPlayerValue value) {
    final length = value.duration.inMilliseconds;
    final position = value.position.inMilliseconds.clamp(0, length);
    return Row(
      children: [
        IconButton(
          tooltip: S.backTenSeconds,
          onPressed: () =>
              _session.seek(value.position - const Duration(seconds: 10)),
          icon: const Icon(Icons.replay_10),
        ),
        IconButton(
          tooltip: value.isPlaying ? S.pause : S.play,
          onPressed: _session.togglePlay,
          icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
        ),
        IconButton(
          tooltip: S.forwardTenSeconds,
          onPressed: () =>
              _session.seek(value.position + const Duration(seconds: 10)),
          icon: const Icon(Icons.forward_10),
        ),
        Expanded(
          child: Semantics(
            label: S.videoPosition,
            child: Slider(
              value: position.toDouble(),
              max: length > 0 ? length.toDouble() : 1,
              onChanged: length > 0
                  ? (value) =>
                      _session.seek(Duration(milliseconds: value.round()))
                  : null,
            ),
          ),
        ),
        IconButton(
          tooltip: _fullscreen ? S.exitFullscreen : S.fullscreen,
          onPressed: () => _setFullscreen(!_fullscreen),
          icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
        ),
      ],
    );
  }
}
