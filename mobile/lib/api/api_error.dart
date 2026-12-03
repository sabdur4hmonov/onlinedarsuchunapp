import 'dart:convert';

/// An error answer from the backend.
///
/// The backend always sends `{"detail": {"code": "...", "message": "...", ...extra}}`
/// (see backend/app/core/errors.py). The app switches on [code] and shows [message].
class ApiException implements Exception {
  ApiException(this.statusCode, this.code, this.message, [this.extra = const {}]);

  final int statusCode;
  final String code;
  final String message;

  /// Additional fields, e.g. `missing` for `consent_required`.
  final Map<String, dynamic> extra;

  factory ApiException.fromBody(int statusCode, String body) {
    try {
      final decoded = jsonDecode(body);
      final detail = decoded is Map<String, dynamic> ? decoded['detail'] : null;
      if (detail is Map<String, dynamic>) {
        final extra = Map<String, dynamic>.of(detail)
          ..remove('code')
          ..remove('message');
        return ApiException(
          statusCode,
          detail['code'] as String? ?? 'error',
          detail['message'] as String? ?? _fallbackMessage,
          extra,
        );
      }
      // FastAPI request validation errors (422): detail is a list
      if (detail is List && detail.isNotEmpty && detail.first is Map) {
        final first = detail.first as Map;
        return ApiException(
          statusCode,
          'validation_error',
          first['msg']?.toString() ?? _fallbackMessage,
        );
      }
    } on FormatException {
      // not JSON (e.g. a proxy error page) — fall through
    }
    return ApiException(statusCode, 'http_$statusCode', _fallbackMessage);
  }

  static const _fallbackMessage = "Xatolik yuz berdi. Keyinroq qayta urinib ko'ring";

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

/// No connection / timeout. Tokens are kept: the user is NOT logged out because of it.
class NetworkException implements Exception {
  const NetworkException();

  @override
  String toString() => 'NetworkException';
}
