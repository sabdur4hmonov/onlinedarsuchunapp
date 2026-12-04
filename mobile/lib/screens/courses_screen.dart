import 'package:flutter/material.dart';

import '../api/api_error.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../i18n/uz.dart';
import 'course_screen.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key, required this.state});

  final AppState state;

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  late Future<List<Course>> _courses;

  @override
  void initState() {
    super.initState();
    _courses = widget.state.api.myCourses();
  }

  Future<void> _reload() async {
    final next = widget.state.api.myCourses();
    setState(() => _courses = next);
    try {
      await next;
    } on Exception {
      // shown by the FutureBuilder
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.myCourses),
        actions: [
          IconButton(
            tooltip: S.logout,
            icon: const Icon(Icons.logout),
            onPressed: widget.state.logout,
          ),
        ],
      ),
      body: FutureBuilder<List<Course>>(
        future: _courses,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorView(error: snapshot.error!, onRetry: _reload);
          }
          final courses = snapshot.data!;
          return RefreshIndicator(
            onRefresh: _reload,
            child: courses.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(24),
                    children: const [
                      Text(S.noCourses, textAlign: TextAlign.center)
                    ],
                  )
                : ListView.separated(
                    itemCount: courses.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final course = courses[i];
                      return ListTile(
                        leading: const Icon(Icons.school_outlined),
                        title: Text(course.title),
                        subtitle: course.description == null
                            ? null
                            : Text(course.description!,
                                maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => CourseScreen(
                                state: widget.state, course: course),
                          ),
                        ),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }
}

/// Error text + retry button. Network problems get their own friendly message.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    this.fallbackMessage = S.networkError,
  });

  final Object error;
  final VoidCallback onRetry;
  final String fallbackMessage;

  @override
  Widget build(BuildContext context) {
    final message = switch (error) {
      ApiException(:final message) => message,
      NetworkException() => S.networkError,
      _ => fallbackMessage,
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text(S.retry)),
          ],
        ),
      ),
    );
  }
}
