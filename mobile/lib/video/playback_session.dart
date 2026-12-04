import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';

/// Owns the media controller and the single automatic URL refresh per attempt.
class PlaybackSession extends ChangeNotifier {
  PlaybackSession({
    required Future<Playback> Function() request,
    required VideoPlayerController Function(Uri) createController,
  })  : _request = request,
        _createController = createController;

  final Future<Playback> Function() _request;
  final VideoPlayerController Function(Uri) _createController;

  Playback? playback;
  Object? error;
  bool loading = false;
  VideoPlayerController? get controller => _controller;

  VideoPlayerController? _controller;
  Duration _position = Duration.zero;
  bool _retried = false;
  bool _canPlay = true;
  bool _wantsPlayback = false;
  bool _closed = false;

  Future<void> load() async {
    if (loading || _closed) return;
    _retried = false;
    _wantsPlayback = false;
    _position = Duration.zero;
    await _open();
  }

  Future<void> _open() async {
    loading = true;
    error = null;
    final previous = _detachController();
    notifyListeners();
    try {
      if (previous != null) await Future<void>.microtask(previous.dispose);
      while (!_closed) {
        final credentials = await _request();
        if (_closed) return;
        playback = credentials;
        if (credentials.kind == PlaybackKind.vdocipherOtp) return;

        try {
          await _initialize(credentials.hlsUrl!);
          return;
        } catch (_) {
          if (_retried || _closed) rethrow;
          _retried = true;
        }
      }
    } catch (failure) {
      error = failure;
    } finally {
      loading = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> _initialize(Uri url) async {
    final candidate = _createController(url);
    try {
      await candidate.initialize();
      if (_closed) return;
      await candidate.seekTo(_position);
      if (_closed) return;
      if (_canPlay && _wantsPlayback) {
        await candidate.play();
        if (!_canPlay) await candidate.pause();
      }
      if (_closed) return;
      if (candidate.value.hasError) {
        throw StateError(
            candidate.value.errorDescription ?? 'Media player error');
      }
      _controller = candidate;
      candidate.addListener(_onMediaChanged);
    } finally {
      if (!identical(_controller, candidate)) await candidate.dispose();
    }
  }

  void _onMediaChanged() {
    final active = _controller!;
    final value = active.value;
    if (!value.hasError) {
      _position = value.position;
      return;
    }
    _onMediaError(
        active, StateError(value.errorDescription ?? 'Media player error'));
  }

  void _onMediaError(VideoPlayerController active, Object failure) {
    if (_closed || !identical(active, _controller)) return;
    if (!_retried) {
      _retried = true;
      unawaited(_open());
      return;
    }
    final failed = _detachController();
    error = failure;
    notifyListeners();
    if (failed != null) unawaited(Future<void>.microtask(failed.dispose));
  }

  Future<void> _control(
      Future<void> Function(VideoPlayerController) operation) async {
    final active = _controller;
    if (active == null) return;
    try {
      await operation(active);
    } catch (failure) {
      _onMediaError(active, failure);
    }
  }

  Future<void> togglePlay() async {
    if (!_canPlay || _controller == null) return;
    _wantsPlayback = !_controller!.value.isPlaying;
    await _control((active) => _wantsPlayback ? active.play() : active.pause());
  }

  Future<void> seek(Duration position) => _control((active) {
        final target = position.inMilliseconds
            .clamp(0, active.value.duration.inMilliseconds);
        return active.seekTo(Duration(milliseconds: target));
      });

  void setPlaybackAllowed(bool allowed) {
    _canPlay = allowed;
    if (!allowed) {
      _wantsPlayback = false;
      unawaited(_control((active) => active.pause()));
    }
  }

  VideoPlayerController? _detachController() {
    final previous = _controller;
    previous?.removeListener(_onMediaChanged);
    _controller = null;
    return previous;
  }

  @override
  void dispose() {
    _closed = true;
    final active = _detachController();
    if (active != null) unawaited(active.dispose());
    super.dispose();
  }
}
