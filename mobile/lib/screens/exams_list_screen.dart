import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../exams/exam_proctor.dart';
import '../i18n/uz.dart';
import 'courses_screen.dart' show ErrorView;
import 'exam_screen.dart';

class ExamsListScreen extends StatefulWidget {
  const ExamsListScreen({super.key, required this.api, required this.courseId});

  final ApiClient api;
  final String courseId;

  @override
  State<ExamsListScreen> createState() => _ExamsListScreenState();
}

class _ExamsListScreenState extends State<ExamsListScreen> {
  late Future<List<Map<String, dynamic>>> _list =
      widget.api.courseExams(widget.courseId);

  Future<void> _reload() async {
    final exams = widget.api.courseExams(widget.courseId)..ignore();
    setState(() {
      _list = exams;
    });
  }

  Future<void> _open(Map<String, dynamic> exam, {String? attemptId}) async {
    final needsConsent =
        attemptId == null && exam['proctoring_enabled'] == true;
    if (needsConsent) {
      final agreed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text(S.examCameraTitle),
                content: const Text(S.examCameraCollects),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text(S.bindCancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text(S.consentAccept)),
                ],
              ));
      if (!mounted || agreed != true) return;
      final allowed = await ExamProctor.requestPermission();
      if (!mounted) return;
      if (!allowed) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.examCameraDenied)));
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ExamScreen(
              api: widget.api,
              title: exam['title'] as String,
              examId: exam['id'] as String,
              attemptId: attemptId,
              cameraConsent: needsConsent,
            )));
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.exams)),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _list,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ErrorView(error: snapshot.error!, onRetry: _reload);
            }
            final exams = snapshot.data!;
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                  padding: const EdgeInsets.all(16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    if (exams.isEmpty) const Text(S.noExams),
                    for (final exam in exams)
                      Card(
                          child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(exam['title'] as String,
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              if ((exam['description'] as String).isNotEmpty)
                                Text(exam['description'] as String),
                              Text(S.minutes(
                                  (exam['duration_minutes'] as int) * 60)),
                              for (final attempt
                                  in (exam['attempts'] as List<dynamic>)
                                      .cast<Map<String, dynamic>>())
                                TextButton(
                                    onPressed: () => _open(exam,
                                        attemptId: attempt['id'] as String),
                                    child: Text(S.examAttempt(
                                        attempt['number'] as int,
                                        attempt['status'] as String))),
                              if (exam['can_start'] == true &&
                                  !(exam['attempts'] as List<dynamic>)
                                      .any((a) => a['status'] == 'in_progress'))
                                FilledButton(
                                    onPressed: () => _open(exam),
                                    child: const Text(S.examStart)),
                            ]),
                      )),
                  ]),
            );
          },
        ),
      );
}
