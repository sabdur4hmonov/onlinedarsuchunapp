/// Data returned by the backend (see backend/app/schemas/).
library;

class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
      );
}

/// Result of `POST /auth/login`.
sealed class LoginResult {
  const LoginResult();
}

/// The device is already bound: tokens were saved, the user is in.
class LoginOk extends LoginResult {
  const LoginOk();
}

/// New device: the user must confirm binding it (max 2 devices per account).
class BindingRequired extends LoginResult {
  const BindingRequired({
    required this.bindingToken,
    required this.maxDevices,
    required this.boundDevices,
    required this.message,
  });

  final String bindingToken;
  final int maxDevices;
  final int boundDevices;
  final String message;

  factory BindingRequired.fromJson(Map<String, dynamic> json) =>
      BindingRequired(
        bindingToken: json['binding_token'] as String,
        maxDevices: json['max_devices'] as int,
        boundDevices: json['bound_devices'] as int,
        message: json['message'] as String,
      );
}

class UserInfo {
  const UserInfo(
      {required this.id, required this.phone, required this.fullName});

  final String id;
  final String phone;
  final String fullName;

  factory UserInfo.fromJson(Map<String, dynamic> json) => UserInfo(
        id: json['id'] as String,
        phone: json['phone'] as String,
        fullName: json['full_name'] as String,
      );
}

class Course {
  const Course({required this.id, required this.title, this.description});

  final String id;
  final String title;
  final String? description;

  factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String?,
      );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.position,
    this.description,
    this.durationSeconds,
  });

  final String id;
  final String title;
  final String? description;
  final int position;
  final int? durationSeconds;

  factory Lesson.fromJson(Map<String, dynamic> json) => Lesson(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String?,
        position: json['position'] as int,
        durationSeconds: json['duration_seconds'] as int?,
      );
}

class CourseContent {
  const CourseContent({required this.course, required this.lessons});

  final Course course;

  /// Only lessons whose video is ready, in course order.
  final List<Lesson> lessons;

  factory CourseContent.fromJson(Map<String, dynamic> json) => CourseContent(
        course: Course.fromJson(json['course'] as Map<String, dynamic>),
        lessons: (json['lessons'] as List<dynamic>)
            .map((e) => Lesson.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Watermark {
  const Watermark(
      {required this.userId, required this.phone, required this.text});

  final String userId;
  final String phone;
  final String text;

  factory Watermark.fromJson(Map<String, dynamic> json) => Watermark(
        userId: json['user_id'] as String,
        phone: json['phone'] as String,
        text: json['text'] as String,
      );
}

enum PlaybackKind { hls, vdocipherOtp }

class Playback {
  const Playback({
    required this.kind,
    this.hlsUrl,
    required this.watermark,
    required this.expiresIn,
  });

  final PlaybackKind kind;
  final Uri? hlsUrl;
  final Watermark watermark;
  final int expiresIn;

  factory Playback.fromJson(Map<String, dynamic> json) {
    final kind = switch (json['kind']) {
      'hls' => PlaybackKind.hls,
      'vdocipher_otp' => PlaybackKind.vdocipherOtp,
      _ => throw const FormatException('Unknown playback kind'),
    };
    final url = kind == PlaybackKind.hls
        ? Uri.tryParse(json['hls_url'] as String? ?? '')
        : null;
    if (kind == PlaybackKind.hls &&
        (url == null ||
            url.host.isEmpty ||
            !['http', 'https'].contains(url.scheme))) {
      throw const FormatException('Invalid HLS URL');
    }
    return Playback(
      kind: kind,
      hlsUrl: url,
      watermark: Watermark.fromJson(json['watermark'] as Map<String, dynamic>),
      expiresIn: json['expires_in'] as int,
    );
  }
}

enum LiveStatus { scheduled, live, ended, cancelled, unknown }

class LiveSessionInfo {
  const LiveSessionInfo({
    required this.id,
    required this.title,
    required this.scheduledAt,
    required this.status,
  });

  final String id;
  final String title;
  final DateTime scheduledAt;
  final LiveStatus status;

  factory LiveSessionInfo.fromJson(Map<String, dynamic> json) =>
      LiveSessionInfo(
        id: json['id'] as String,
        title: json['title'] as String,
        scheduledAt: DateTime.parse(json['scheduled_at'] as String).toLocal(),
        status: LiveStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => LiveStatus.unknown,
        ),
      );
}

class LiveClientOptions {
  const LiveClientOptions({
    required this.adaptiveStream,
    required this.dynacast,
    required this.autoSubscribe,
  });

  final bool adaptiveStream;
  final bool dynacast;
  final bool autoSubscribe;

  factory LiveClientOptions.fromJson(Map<String, dynamic> json) => LiveClientOptions(
        adaptiveStream: json['adaptive_stream'] as bool,
        dynacast: json['dynacast'] as bool,
        autoSubscribe: json['auto_subscribe'] as bool,
      );
}

class LiveJoin {
  const LiveJoin({
    required this.url,
    required this.token,
    required this.options,
    required this.watermark,
    required this.session,
  });

  final String url;
  final String token;
  final LiveClientOptions options;
  final Watermark watermark;
  final LiveSessionInfo session;

  factory LiveJoin.fromJson(Map<String, dynamic> json) => LiveJoin(
        url: json['url'] as String,
        token: json['token'] as String,
        options: LiveClientOptions.fromJson(json['client_options'] as Map<String, dynamic>),
        watermark: Watermark.fromJson(json['watermark'] as Map<String, dynamic>),
        session: LiveSessionInfo.fromJson(json['live_session'] as Map<String, dynamic>),
      );
}

/// Consent types the backend requires before course content opens.
class ConsentType {
  ConsentType._();

  static const camera = 'camera';
  static const dataProcessing = 'data_processing';
}
