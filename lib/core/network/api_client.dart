import 'package:dio/dio.dart';

/// Same backend as the main Gadidost (SSK) app.
const String kApiBaseUrl = 'https://apigadidosti.asynk.in';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isNetwork => statusCode == null;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Thin wrapper over the Gadidost REST API — only the endpoints this app
/// uses (auth + Bolt/Roadcast GPS tracking).
class ApiClient {
  ApiClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: kApiBaseUrl,
              contentType: Headers.jsonContentType,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 15),
              headers: const {'Accept': 'application/json'},
            ),
          );

  final Dio _dio;

  // ─── Auth ──────────────────────────────────────────────────────────────

  /// `POST /api/auth/login` → `{ data: { user, tokens } }`.
  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) => _send(
    () => _dio.post<Map<String, dynamic>>(
      '/api/auth/login',
      data: {'email': email, 'password': password},
    ),
  );

  /// `POST /api/auth/refresh-token` → `{ data: { tokens } }`.
  Future<Map<String, dynamic>> refresh(String refreshToken) => _send(
    () => _dio.post<Map<String, dynamic>>(
      '/api/auth/refresh-token',
      data: {'refresh_token': refreshToken},
    ),
  );

  Future<void> logout(String refreshToken) async {
    await _send(
      () => _dio.post<Map<String, dynamic>>(
        '/api/auth/logout',
        data: {'refresh_token': refreshToken, 'all_devices': false},
      ),
    );
  }

  /// `GET /api/users/profile` → `{ data: { user } }`.
  Future<Map<String, dynamic>> profile(String token) => _send(
    () => _dio.get<Map<String, dynamic>>(
      '/api/users/profile',
      options: _auth(token),
    ),
  );

  // ─── GPS tracking (admin / staff / gps_owner with `tracking` page) ─────

  /// `GET /api/tracking/devices` — every device on the account.
  Future<Map<String, dynamic>> devices(String token) => _send(
    () => _dio.get<Map<String, dynamic>>(
      '/api/tracking/devices',
      options: _auth(token),
    ),
  );

  /// `GET /api/tracking/devices/imei/{imei}`.
  Future<Map<String, dynamic>> deviceByImei(String token, String imei) => _send(
    () => _dio.get<Map<String, dynamic>>(
      '/api/tracking/devices/imei/${Uri.encodeComponent(imei)}',
      options: _auth(token),
    ),
  );

  /// `GET /api/tracking/devices/name/{name}`.
  Future<Map<String, dynamic>> deviceByName(String token, String name) => _send(
    () => _dio.get<Map<String, dynamic>>(
      '/api/tracking/devices/name/${Uri.encodeComponent(name)}',
      options: _auth(token),
    ),
  );

  /// `PATCH /api/tracking/devices/{imei}/link-truck` — empty
  /// [registration] unlinks.
  Future<Map<String, dynamic>> linkTruck(
    String token,
    String imei,
    String registration,
  ) => _send(
    () => _dio.patch<Map<String, dynamic>>(
      '/api/tracking/devices/${Uri.encodeComponent(imei)}/link-truck',
      data: {'registration': registration},
      options: _auth(token),
    ),
  );

  // ─── Internals ─────────────────────────────────────────────────────────

  Options _auth(String token) =>
      Options(headers: {'Authorization': 'Bearer $token'});

  Future<Map<String, dynamic>> _send(
    Future<Response<Map<String, dynamic>>> Function() call,
  ) async {
    try {
      final res = await call();
      return res.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      throw ApiException(_message(e), statusCode: e.response?.statusCode);
    }
  }

  static String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final errors = data['errors'];
      final msg = data['message']?.toString().trim() ?? '';
      if (errors is List && errors.isNotEmpty) {
        final parts = [
          for (final x in errors)
            if (x is Map) (x['msg'] ?? x['message'])?.toString() ?? '',
        ].where((s) => s.trim().isNotEmpty).toList();
        if (parts.isNotEmpty &&
            (msg.isEmpty || msg.toLowerCase() == 'validation failed')) {
          return parts.join('; ');
        }
      }
      if (msg.isNotEmpty) return msg;
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => 'The server took too long to respond.',
      DioExceptionType.connectionError =>
        'No internet connection. Check your network and try again.',
      _ => 'Something went wrong. Please try again.',
    };
  }
}
