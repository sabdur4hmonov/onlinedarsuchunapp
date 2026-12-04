import 'package:flutter/material.dart';

import '../api/api_error.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../i18n/uz.dart';
import 'consent_prompt.dart';
import 'courses_screen.dart' show ErrorView;
import 'exams_list_screen.dart';
import 'live_screen.dart';
import 'player_screen.dart';

class CourseScreen extends StatefulWidget {
  const CourseScreen({super.key, required this.state, required this.course});

  final AppState state;
  final Course course;

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  CourseContent? _content;
  List<LiveSessionInfo> _live = const [];
  Object? _error;
  List<String>? _missingConsents;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch(); // fields already start in the "loading" state; setState is not allowed here
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _missingConsents = null;
    });
    await _fetch();
  }

  Future<void> _fetch() async {
    final api = widget.state.api;
    try {
      final content = await api.courseContent(widget.course.id);
      // Live list is a bonus: if it fails, the video lessons are still shown
      List<LiveSessionInfo> live = const [];
      try {
        live = await api.liveSessions(widget.course.id);
      } on Exception {
        live = const [];
      }
      if (!mounted) return;
      setState(() {
        _content = content;
        _live = live;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'consent_required') {
        setState(() => _missingConsents = ConsentPrompt.missingFrom(e));
      } else {
        setState(() => _error = e);
      }
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinLive(LiveSessionInfo session) async {
    final ended = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LiveScreen(api: widget.state.api, session: session),
      ),
    );
    if (!mounted || ended != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(S.liveEnded)),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.course.title)),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final missing = _missingConsents;
    if (missing != null) {
      return ConsentPrompt(
          api: widget.state.api, missing: missing, onGranted: _load);
    }
    if (_error != null) return ErrorView(error: _error!, onRetry: _load);

    final lessons = _content?.lessons ?? const <Lesson>[];
    final textTheme = Theme.of(context).textTheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.assignment_outlined),
            title: const Text(S.exams),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ExamsListScreen(api: widget.state.api, courseId: widget.course.id),
            )),
          ),
          if (_live.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(S.liveLessons, style: textTheme.titleMedium),
            ),
            for (final session in _live)
              ListTile(
                leading: Icon(
                  Icons.sensors,
                  color: session.status == LiveStatus.live
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                title: Text(session.title),
                subtitle: Text(
                  session.status == LiveStatus.live
                      ? S.liveNow
                      : '${S.scheduled}: ${_formatDate(session.scheduledAt)}',
                ),
                enabled: session.status == LiveStatus.live,
                onTap: session.status == LiveStatus.live ? () => _joinLive(session) : null,
              ),
            const Divider(),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(S.lessons, style: textTheme.titleMedium),
          ),
          if (lessons.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text(S.noLessons))
          else
            for (final lesson in lessons)
              ListTile(
                leading: CircleAvatar(child: Text('${lesson.position}')),
                title: Text(lesson.title),
                subtitle: lesson.durationSeconds == null
                    ? null
                    : Text(S.minutes(lesson.durationSeconds!)),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PlayerScreen(api: widget.state.api, lesson: lesson),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
