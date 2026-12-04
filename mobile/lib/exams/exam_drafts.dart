import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ExamCountdown {
  ExamCountdown(DateTime deadline, DateTime serverNow,
      {Duration Function()? elapsed})
      : _initial = deadline.difference(serverNow),
        _elapsed = elapsed ?? (() => Duration.zero) {
    if (elapsed == null) {
      final watch = Stopwatch()..start();
      _elapsed = () => watch.elapsed;
    }
  }

  final Duration _initial;
  late Duration Function() _elapsed;

  Duration get remaining {
    final value = _initial - _elapsed();
    return value.isNegative ? Duration.zero : value;
  }
}

class ExamDrafts {
  ExamDrafts({
    required this.read,
    required this.write,
    required this.send,
  });

  factory ExamDrafts.forAttempt(String attemptId,
      Future<void> Function(String, Map<String, dynamic>) send) {
    const storage = FlutterSecureStorage();
    final key = 'exam-drafts-$attemptId';
    return ExamDrafts(
      read: () => storage.read(key: key),
      write: (value) => value == null
          ? storage.delete(key: key)
          : storage.write(key: key, value: value),
      send: send,
    );
  }

  final Future<String?> Function() read;
  final Future<void> Function(String?) write;
  final Future<void> Function(String, Map<String, dynamic>) send;
  final _pending = <String, Map<String, dynamic>>{};
  Future<void> _lastWrite = Future.value();
  Future<void>? _sending;

  int get count => _pending.length;
  Map<String, dynamic>? pending(String id) => _pending[id];

  Future<void> load() async {
    final raw = await read();
    if (raw == null) return;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    for (final entry in decoded.entries) {
      _pending[entry.key] = entry.value as Map<String, dynamic>;
    }
  }

  Future<void> put(String questionId, Map<String, dynamic> answer) {
    _pending[questionId] = answer;
    return _persist();
  }

  Future<void> _persist() {
    final snapshot = _pending.isEmpty ? null : jsonEncode(_pending);
    final next =
        _lastWrite.catchError((Object _) {}).then((_) => write(snapshot));
    _lastWrite = next;
    return next;
  }

  Future<void> flush() async {
    if (_sending case final inFlight?) return inFlight;
    final task = _flush();
    _sending = task;
    try {
      await task;
    } finally {
      _sending = null;
    }
  }

  Future<void> _flush() async {
    await _lastWrite;
    while (_pending.isNotEmpty) {
      final item = _pending.entries.first;
      await send(item.key, item.value);
      if (identical(_pending[item.key], item.value)) {
        _pending.remove(item.key);
        await _persist();
      }
    }
  }
}
