import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'proctor_events.dart';

class ExamProctor {
  ExamProctor({
    required DateTime serverNow,
    required this.deadline,
    required Map<String, dynamic>? config,
    required this.send,
    required this.onChanged,
  })  : _serverNow = serverNow,
        _cameraRequired = config != null {
    if (config != null) {
      _faces = ProctorEvents(
        faceHold: Duration(milliseconds: config['face_hold_ms'] as int),
        awayHold: Duration(milliseconds: config['away_hold_ms'] as int),
        yawLimit: config['yaw_degrees'] as int,
        pitchLimit: config['pitch_degrees'] as int,
        emit: _add,
      );
    }
    if (Platform.isIOS) {
      _capture = const EventChannel('uz.onlinedars.student/screen/events')
          .receiveBroadcastStream()
          .listen((state) {
        if (state == true && !_captured && _active) {
          _add(ProctorEvents.event(
              'screen_capture_detected', _now, Duration.zero));
        }
        _captured = state == true;
      }, onError: (Object _) {});
    }
    _delivery =
        Timer.periodic(const Duration(seconds: 5), (_) => unawaited(flush()));
  }

  static const _permission = MethodChannel('uz.onlinedars.student/exam-camera');
  static Future<bool> requestPermission() async {
    try {
      return await _permission.invokeMethod<bool>('requestPermission') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  final DateTime _serverNow;
  final DateTime deadline;
  final bool _cameraRequired;
  final Future<void> Function(List<ProctorEvent>) send;
  final void Function() onChanged;
  final _elapsed = Stopwatch()..start();
  final _queue = <ProctorEvent>[];
  late final Timer _delivery;
  ProctorEvents? _faces;
  CameraController? camera;
  FaceDetector? _detector;
  Future<void> _cameraTask = Future.value();
  Future<void>? _frame;
  Future<void>? _sending;
  StreamSubscription<Object?>? _capture;
  DateTime? _pausedAt;
  DateTime? _nextFrame;
  bool _foreground = true;
  bool _captured = false;
  bool _closed = false;
  bool cameraError = false;
  bool deliveryError = false;

  DateTime get _now => _serverNow.add(_elapsed.elapsed);
  bool get _active => !_closed && _now.isBefore(deadline);

  void _add(ProctorEvent event) {
    if (_queue.length >= 250) {
      deliveryError = true;
      if (!_closed) onChanged();
      return;
    }
    _queue.add(event);
  }

  Future<void> flush() async {
    if (_sending case final previous?) return previous;
    if (!_active || _queue.isEmpty) return;
    final task = _deliver();
    _sending = task;
    try {
      await task;
    } finally {
      _sending = null;
    }
  }

  Future<void> _deliver() async {
    try {
      while (_queue.isNotEmpty && _active) {
        final batch = _queue.take(40).toList();
        await send(batch);
        _queue.removeRange(0, batch.length);
      }
      deliveryError = false;
    } on Exception {
      deliveryError = true;
    }
    if (!_closed) onChanged();
  }

  void foreground(bool value) {
    if (_closed || _foreground == value) return;
    _foreground = value;
    if (!value) {
      _pausedAt = _now;
      _faces?.end(_now);
    } else if (_pausedAt case final paused?) {
      _pausedAt = null;
      if (_active) {
        _add(ProctorEvents.event(
            'app_backgrounded', paused, _now.difference(paused)));
        unawaited(flush());
      }
    }
    updateCamera();
  }

  void updateCamera() {
    _cameraTask = _cameraTask.then((_) async {
      if (!_active || !_foreground || !_cameraRequired) {
        await _stopCamera();
      } else if (camera == null) {
        await _startCamera();
      }
    });
  }

  // On-device frame handling. The camera plugin streams frames in memory.
  // https://developers.google.com/ml-kit/vision/face-detection/android
  // https://pub.dev/packages/google_mlkit_commons#creating-an-inputimage
  // https://pub.dev/documentation/camera/latest/camera/CameraController/startImageStream.html
  Future<void> _startCamera() async {
    CameraController? pending;
    try {
      final devices = await availableCameras();
      final front = devices
          .where((camera) => camera.lensDirection == CameraLensDirection.front);
      if (front.isEmpty) {
        throw CameraException(
            'CameraAccessRestricted', 'Front camera unavailable');
      }
      pending = CameraController(front.first, ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: Platform.isAndroid
              ? ImageFormatGroup.nv21
              : ImageFormatGroup.bgra8888);
      await pending.initialize();
      if (!_active || !_foreground) {
        await pending.dispose();
        return;
      }
      _detector ??= FaceDetector(
          options: FaceDetectorOptions(
              enableLandmarks: false, enableTracking: false));
      camera = pending;
      await pending.startImageStream(_onFrame);
      cameraError = false;
    } on CameraException catch (error) {
      camera = null;
      await pending?.dispose();
      _cameraFailed(error.code.startsWith('CameraAccess')
          ? 'camera_blocked'
          : 'camera_error');
    } on Exception {
      camera = null;
      await pending?.dispose();
      _cameraFailed('camera_error');
    }
    if (!_closed) onChanged();
  }

  void _cameraFailed(String type) {
    if (_active && _foreground && !cameraError) {
      _faces?.end(_now);
      _add(ProctorEvents.event(type, _now, Duration.zero));
      cameraError = true;
    }
  }

  static const _orientation = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  void _onFrame(CameraImage image) {
    final time = _now;
    if (!_active ||
        !_foreground ||
        _frame != null ||
        (_nextFrame?.isAfter(time) ?? false)) {
      return;
    }
    _nextFrame = time.add(const Duration(milliseconds: 350));
    _frame = _process(image, time).whenComplete(() => _frame = null);
  }

  Future<void> _process(CameraImage image, DateTime time) async {
    try {
      final controller = camera!;
      final description = controller.description;
      final angle = Platform.isAndroid
          ? (description.sensorOrientation +
                  (_orientation[controller.value.deviceOrientation] ?? 0)) %
              360
          : description.sensorOrientation;
      final rotation = InputImageRotationValue.fromRawValue(angle);
      // CameraX returns NV21 data even when CameraImage labels it YUV420.
      // https://pub.dev/packages/camera_android_camerax#limitations
      if (rotation == null || image.planes.length != 1) {
        throw StateError('Unsupported camera image format');
      }
      final plane = image.planes.single;
      final frame = InputImage.fromBytes(
          bytes: plane.bytes,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: rotation,
            format: Platform.isAndroid
                ? InputImageFormat.nv21
                : InputImageFormat.bgra8888,
            bytesPerRow: plane.bytesPerRow,
          ));
      final faces = await _detector!.processImage(frame);
      if (!_active || !_foreground) return;
      final face = faces.length == 1 ? faces.first : null;
      _faces!.observe(time, faces.length,
          yaw: face?.headEulerAngleY?.round() ?? 0,
          pitch: face?.headEulerAngleX?.round() ?? 0);
      if (cameraError) {
        cameraError = false;
        onChanged();
      }
    } catch (_) {
      _cameraFailed('camera_error');
      if (!_closed) onChanged();
    }
  }

  Future<void> _stopCamera() async {
    final old = camera;
    if (old == null) return;
    camera = null;
    try {
      if (old.value.isStreamingImages) await old.stopImageStream();
    } on CameraException {
      // The OS may already have reclaimed the camera when the app moved to the background.
    }
    await old.dispose();
    if (!_closed) onChanged();
  }

  void finishObservations() => _faces?.end(_now);

  Future<void> close() async {
    _closed = true;
    _delivery.cancel();
    await _capture?.cancel();
    updateCamera();
    await _cameraTask;
    await _frame;
    await _detector?.close();
  }
}
