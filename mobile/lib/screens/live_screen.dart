import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../api/models.dart';
import '../i18n/uz.dart';
import '../widgets/watermark_overlay.dart';
import 'consent_prompt.dart';
import 'courses_screen.dart' show ErrorView;

enum LivePhase { connecting, connected, reconnecting, ended }

String? liveStatusMessage(LivePhase phase,
        {required bool video, required bool audio}) =>
    switch (phase) {
      LivePhase.connecting => S.liveConnecting,
      LivePhase.reconnecting => S.liveReconnecting,
      LivePhase.ended => S.liveEnded,
      LivePhase.connected when video => null,
      LivePhase.connected when audio => S.liveAudio,
      LivePhase.connected => S.waitingForTeacher,
    };

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key, required this.api, required this.session});

  final ApiClient api;
  final LiveSessionInfo session;

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _events;
  LiveJoin? _join;
  Object? _error;
  LivePhase _phase = LivePhase.connecting;

  @override
  void initState() {
    super.initState();
    unawaited(_connect());
  }

  void _setPhase(LivePhase phase) {
    if (mounted) setState(() => _phase = phase);
  }

  void _refreshMedia(lk.RoomEvent _) {
    if (mounted) setState(() {});
  }

  Future<void> _connect() async {
    try {
      final join = await widget.api.joinLive(widget.session.id);
      if (!mounted) return;
      _join = join;

      // https://docs.livekit.io/reference/client-sdk-flutter/livekit_client/RoomOptions-class.html
      final room = lk.Room(
        roomOptions: lk.RoomOptions(
          adaptiveStream: join.options.adaptiveStream,
          dynacast: join.options.dynacast,
        ),
      );
      _room = room;
      _events = room.createListener()
        ..on<lk.RoomConnectedEvent>((_) => _setPhase(LivePhase.connected))
        ..on<lk.RoomResumingEvent>((_) => _setPhase(LivePhase.reconnecting))
        ..on<lk.RoomReconnectingEvent>((_) => _setPhase(LivePhase.reconnecting))
        ..on<lk.RoomReconnectedEvent>((_) => _setPhase(LivePhase.connected))
        ..on<lk.RoomDisconnectedEvent>((_) => _onDisconnected())
        ..on<lk.TrackSubscribedEvent>(_refreshMedia)
        ..on<lk.TrackUnsubscribedEvent>(_refreshMedia)
        ..on<lk.TrackMutedEvent>(_refreshMedia)
        ..on<lk.TrackUnmutedEvent>(_refreshMedia)
        ..on<lk.ParticipantDisconnectedEvent>(_refreshMedia);

      // https://docs.livekit.io/transport/sdk-platforms/flutter/
      await room.connect(
        join.url,
        join.token,
        connectOptions:
            lk.ConnectOptions(autoSubscribe: join.options.autoSubscribe),
      );
      if (_phase == LivePhase.connecting) _setPhase(LivePhase.connected);
    } catch (failure) {
      await _releaseRoom();
      if (mounted && _phase != LivePhase.ended) {
        setState(() => _error = failure);
      }
    }
  }

  void _onDisconnected() {
    if (!mounted || _phase == LivePhase.connecting || _phase == LivePhase.ended) {
      return;
    }
    _setPhase(LivePhase.ended);
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop(true);
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _phase = LivePhase.connecting;
    });
    unawaited(_connect());
  }

  Future<void> _releaseRoom() async {
    final events = _events;
    final room = _room;
    _events = null;
    _room = null;
    await events?.dispose();
    await room?.dispose();
  }

  @override
  void dispose() {
    unawaited(_releaseRoom());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.session.title)),
        body: SafeArea(child: _body()),
      );

  Widget _body() {
    final error = _error;
    if (error is ApiException && error.code == 'consent_required') {
      return ConsentPrompt(
        api: widget.api,
        missing: ConsentPrompt.missingFrom(error),
        onGranted: _retry,
      );
    }
    if (error != null) {
      return ErrorView(
          error: error,
          onRetry: _retry,
          fallbackMessage: S.liveConnectionFailed);
    }

    lk.RemoteTrackPublication<lk.RemoteVideoTrack>? camera;
    lk.RemoteTrackPublication<lk.RemoteVideoTrack>? screen;
    var hasAudio = false;
    final participants =
        _room?.remoteParticipants.values ?? const <lk.RemoteParticipant>[];
    for (final participant in participants) {
      // The backend grants publishing only to the teacher.
      if (!participant.permissions.canPublish) continue;
      for (final publication in participant.videoTrackPublications) {
        if (publication.muted || publication.track == null) continue;
        if (publication.isScreenShare) {
          screen ??= publication;
        } else {
          camera ??= publication;
        }
      }
      hasAudio = hasAudio ||
          participant.audioTrackPublications.any(
            (publication) => !publication.muted && publication.track != null,
          );
    }

    final primary = screen ?? camera;
    final message =
        liveStatusMessage(_phase, video: primary != null, audio: hasAudio);
    if (message != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_phase == LivePhase.connecting ||
                _phase == LivePhase.reconnecting)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: CircularProgressIndicator(),
              ),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Column(
        children: [
          Expanded(flex: 3, child: _renderVideo(primary!)),
          if (screen != null && camera != null)
            Expanded(child: _renderVideo(camera)),
        ],
      ),
    );
  }

  Widget _renderVideo(
      lk.RemoteTrackPublication<lk.RemoteVideoTrack> publication) {
    final dimensions = publication.dimensions;
    final ratio =
        dimensions != null && dimensions.width > 0 && dimensions.height > 0
            ? dimensions.width / dimensions.height
            : 16 / 9;
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // https://docs.livekit.io/reference/client-sdk-flutter/livekit_client/VideoTrackRenderer-class.html
            lk.VideoTrackRenderer(publication.track!,
                key: ValueKey(publication.sid)),
            WatermarkOverlay(text: _join!.watermark.text),
          ],
        ),
      ),
    );
  }
}
