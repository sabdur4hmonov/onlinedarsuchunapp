import 'package:uuid/uuid.dart';

typedef ProctorEvent = Map<String, dynamic>;

class ProctorEvents {
  ProctorEvents({
    required this.faceHold,
    required this.awayHold,
    required this.yawLimit,
    required this.pitchLimit,
    required this.emit,
  });

  final Duration faceHold;
  final Duration awayHold;
  final int yawLimit;
  final int pitchLimit;
  final void Function(ProctorEvent) emit;

  String? _type;
  DateTime? _start;
  Map<String, int> _details = const {};

  void observe(DateTime time, int count, {int yaw = 0, int pitch = 0}) {
    String? type;
    Map<String, int> details = const {};
    if (count == 0) {
      type = 'no_face';
      details = const {'face_count': 0};
    } else if (count > 1) {
      type = 'multiple_faces';
      details = {'face_count': count.clamp(2, 20).toInt()};
    } else if (yaw.abs() >= yawLimit || pitch.abs() >= pitchLimit) {
      type = 'looking_away';
      details = {
        'yaw': yaw.clamp(-180, 180).toInt(),
        'pitch': pitch.clamp(-180, 180).toInt()
      };
    }
    if (type != _type) {
      end(time);
      _type = type;
      _start = type == null ? null : time;
      _details = details;
    } else if (_start != null &&
        time.difference(_start!) >= const Duration(seconds: 20)) {
      end(time);
      _type = type;
      _start = time;
      _details = details;
    }
  }

  void end(DateTime time) {
    final start = _start;
    final type = _type;
    if (start == null || type == null) return;
    final duration = time.difference(start);
    if (duration >= (type == 'looking_away' ? awayHold : faceHold)) {
      emit(event(type, start, duration, _details));
    }
    _start = null;
    _type = null;
  }

  static ProctorEvent event(String type, DateTime start, Duration duration,
          [Map<String, int> details = const {}]) =>
      {
        'id': const Uuid().v4(),
        'event_type': type,
        'started_at': start.toUtc().toIso8601String(),
        'duration_ms': duration.inMilliseconds,
        'details': details,
      };
}
