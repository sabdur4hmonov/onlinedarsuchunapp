import 'package:flutter_test/flutter_test.dart';
import 'package:student/exams/proctor_events.dart';

void main() {
  test(
      'short detections produce no event and sustained detections send only aggregate numeric details',
      () {
    final events = <ProctorEvent>[];
    final tracker = ProctorEvents(
        faceHold: const Duration(seconds: 3),
        awayHold: const Duration(seconds: 4),
        yawLimit: 35,
        pitchLimit: 25,
        emit: events.add);
    final base = DateTime.utc(2026, 12, 5, 10);
    DateTime at(int seconds) => base.add(Duration(seconds: seconds));
    tracker.observe(at(0), 0);
    tracker.observe(at(2), 1);
    expect(events, isEmpty);
    tracker.observe(at(4), 2);
    tracker.observe(at(8), 1, yaw: -40);
    tracker.observe(at(13), 1);
    expect(events.map((event) => event['event_type']),
        ['multiple_faces', 'looking_away']);
    expect(events.map((event) => event['duration_ms']), [4000, 5000]);
    expect(events.last['details'], {'yaw': -40, 'pitch': 0});
    expect(events.first['details'], {'face_count': 2});
  });
}
