import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../exams/exam_drafts.dart';
import '../i18n/uz.dart';
import 'courses_screen.dart' show ErrorView;

class ExamScreen extends StatefulWidget {
  const ExamScreen(
      {super.key,
      required this.api,
      required this.title,
      this.examId,
      this.attemptId});

  final ApiClient api;
  final String title;
  final String? examId;
  final String? attemptId;

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> with WidgetsBindingObserver {
  Map<String, dynamic>? _attempt;
  ExamDrafts? _drafts;
  ExamCountdown? _clock;
  Timer? _timer;
  Timer? _debounce;
  final _answers = <String, Map<String, dynamic>>{};
  Object? _error;
  bool _loading = true;
  bool _submitting = false;
  bool _checkingDeadline = false;
  String? _notice;

  String get _attemptId => _attempt!['id'] as String;
  bool get _open => _attempt?['status'] == 'in_progress';
  bool get _canEdit =>
      _open && _clock?.remaining != Duration.zero && !_submitting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _open) unawaited(_tick());
  }

  Future<void> _load() async {
    try {
      final id = widget.attemptId ?? _attempt?['id'] as String?;
      final attempt = id == null
          ? await widget.api.startExam(widget.examId!)
          : await widget.api.examAttempt(id);
      final attemptId = attempt['id'] as String;
      final drafts = ExamDrafts.forAttempt(
          attemptId,
          (question, answer) =>
              widget.api.saveExamAnswer(attemptId, question, answer));
      await drafts.load();
      if (!mounted) return;
      final questions = attempt['questions'] as List<dynamic>? ?? const [];
      _answers.clear();
      for (final question in questions.cast<Map<String, dynamic>>()) {
        final key = question['id'] as String;
        final known = question['answer'] as Map<String, dynamic>?;
        final pending = drafts.pending(key);
        if (pending != null &&
            (known == null ||
                (pending['revision'] as int) >= (known['revision'] as int))) {
          _answers[key] = pending;
        } else if (known != null) {
          _answers[key] = known;
        }
      }
      setState(() {
        _attempt = attempt;
        _drafts = drafts;
        _clock = ExamCountdown(DateTime.parse(attempt['deadline_at'] as String),
            DateTime.parse(attempt['server_now'] as String));
        _error = null;
        _loading = false;
      });
      _timer?.cancel();
      if (_open) {
        _timer = Timer.periodic(
            const Duration(seconds: 1), (_) => unawaited(_tick()));
        unawaited(_flush());
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  Future<void> _tick() async {
    if (!mounted || !_open) return;
    setState(() {});
    if (_clock?.remaining != Duration.zero) {
      if (!_submitting && (_drafts?.count ?? 0) > 0) await _flush();
      return;
    }
    if (_checkingDeadline) return;
    _checkingDeadline = true;
    try {
      final result = await widget.api.examAttempt(_attemptId);
      if (mounted && result['status'] != 'in_progress') {
        _timer?.cancel();
        setState(() => _attempt = result);
      }
    } on Exception {
      // Keep the local countdown closed. The server confirms results when connectivity returns.
    } finally {
      _checkingDeadline = false;
    }
  }

  Future<void> _change(String id,
      {List<String> options = const [], String? text}) async {
    final value = <String, dynamic>{
      'revision': ((_answers[id]?['revision'] as int?) ?? 0) + 1,
      'option_ids': options,
      'text': text,
    };
    setState(() => _answers[id] = value);
    try {
      await _drafts!.put(id, value);
    } on Exception {
      if (mounted) setState(() => _notice = S.examDraftError);
      return;
    }
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 350), () => unawaited(_flush()));
  }

  Future<void> _flush() async {
    if (!_open || _clock?.remaining == Duration.zero || _drafts!.count == 0) {
      return;
    }
    try {
      await _drafts!.flush();
      if (mounted) setState(() => _notice = null);
    } on Exception {
      if (mounted) setState(() => _notice = S.examUnsynced);
    }
  }

  Future<void> _submit() async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text(S.examSubmit),
              content: const Text(S.examConfirm),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text(S.bindCancel)),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text(S.examSubmit)),
              ],
            ));
    if (confirm != true || !mounted || !_canEdit) return;
    setState(() => _submitting = true);
    try {
      await _drafts!.flush();
      final result = await widget.api.submitExam(_attemptId);
      _timer?.cancel();
      if (mounted) {
        setState(() {
          _notice = null;
          _attempt = result;
        });
      }
    } on Exception {
      if (mounted) setState(() => _notice = S.examSubmitError);
      await _tick();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorView(error: _error!, onRetry: _load)
              : _open
                  ? _questions(context)
                  : _result(context),
    );
  }

  Widget _result(BuildContext context) {
    final status = _attempt!['status'] as String;
    final score = _attempt!['score'] as num?;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(S.examStatuses[status] ?? S.exams,
          style: Theme.of(context).textTheme.titleLarge),
      if (score != null) ...[
        Text(S.examScore(score)),
        Text(_attempt!['passed'] == true ? S.examPassed : S.examFailed),
      ] else
        const Text(S.examResultHidden),
      if ((_drafts?.count ?? 0) > 0) const Text(S.examDeadlineUnsynced),
      TextButton(onPressed: _load, child: const Text(S.retry)),
    ]);
  }

  Widget _questions(BuildContext context) {
    final remaining = _clock!.remaining;
    final seconds = (remaining.inMilliseconds + 999) ~/ 1000;
    final questions =
        (_attempt!['questions'] as List<dynamic>).cast<Map<String, dynamic>>();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(S.examRemaining(seconds),
          style: Theme.of(context).textTheme.titleLarge),
      if (remaining == Duration.zero) const Text(S.examCheckingResult),
      if (_notice != null)
        Text(_notice!,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if ((_drafts?.count ?? 0) > 0)
        TextButton(
            onPressed: _canEdit ? _flush : null,
            child: Text(S.examPending(_drafts!.count))),
      for (final question in questions) _question(question),
      FilledButton(
          onPressed: _canEdit ? _submit : null,
          child: const Text(S.examSubmit)),
    ]);
  }

  Widget _question(Map<String, dynamic> question) {
    final id = question['id'] as String;
    final options =
        (question['options'] as List<dynamic>).cast<Map<String, dynamic>>();
    final choice = (_answers[id]?['option_ids'] as List<dynamic>? ?? const [])
        .cast<String>();
    final single = question['kind'] == 'single_choice';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(question['prompt'] as String,
            style: Theme.of(context).textTheme.titleMedium),
        if (question['kind'] == 'short_text')
          TextFormField(
              key: ValueKey(id),
              initialValue: _answers[id]?['text'] as String?,
              enabled: _canEdit,
              maxLength: 4000,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: S.examAnswer),
              onChanged: (text) => unawaited(_change(id, text: text)))
        else
          for (final option in options)
            CheckboxListTile(
              title: Text(option['text'] as String),
              value: choice.contains(option['id']),
              onChanged: _canEdit
                  ? (checked) {
                      final selected = option['id'] as String;
                      final next = single ? <String>[] : [...choice]
                        ..remove(selected);
                      if (checked == true) next.add(selected);
                      unawaited(_change(id, options: next));
                    }
                  : null,
            ),
      ]),
    );
  }
}
