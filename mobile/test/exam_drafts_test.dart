import 'package:flutter_test/flutter_test.dart';
import 'package:student/exams/exam_drafts.dart';

void main() {
  test('server time anchors countdown and elapsed time cannot go below zero',
      () {
    final server = DateTime.utc(2026, 12, 5, 10);
    var elapsed = Duration.zero;
    final clock = ExamCountdown(server.add(const Duration(seconds: 10)), server,
        elapsed: () => elapsed);
    expect(clock.remaining, const Duration(seconds: 10));
    elapsed = const Duration(seconds: 7);
    expect(clock.remaining, const Duration(seconds: 3));
    elapsed = const Duration(seconds: 11);
    expect(clock.remaining, Duration.zero);
  });

  test(
      'draft coalesces offline edits, survives a new queue, and clears after acknowledgment',
      () async {
    String? persisted;
    var online = false;
    final sent = <int>[];
    ExamDrafts create() => ExamDrafts(
        read: () async => persisted,
        write: (value) async => persisted = value,
        send: (_, data) async {
          if (!online) throw StateError('offline');
          sent.add(data['revision'] as int);
        });
    final queue = create();
    await queue.put('first', {'revision': 1, 'text': 'A'});
    await expectLater(queue.flush(), throwsStateError);
    await queue.put('first', {'revision': 2, 'text': 'AB'});
    final resumed = create();
    await resumed.load();
    expect(resumed.pending('first')?['text'], 'AB');
    online = true;
    await resumed.flush();
    expect(sent, [2]);
    expect(resumed.count, 0);
    expect(persisted, isNull);
  });
}
