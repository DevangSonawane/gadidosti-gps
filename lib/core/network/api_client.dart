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
  bool get isNotImplemented => statusCode == 501;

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

  /// `PATCH /api/tracking/devices/{imei}/odometer` with `{odometer}` (km):
  /// corrects the lifetime odometer when the vendor's reading is wrong
  /// (e.g. after a device swap). The device then reports
  /// `odometerOverridden: true`.
  Future<Map<String, dynamic>> setOdometer(
    String token,
    String imei,
    double km,
  ) => _send(
    () => _dio.patch<Map<String, dynamic>>(
      '/api/tracking/devices/${Uri.encodeComponent(imei)}/odometer',
      data: {'odometer': km},
      options: _auth(token),
    ),
  );

  /// `PATCH /api/tracking/devices/{imei}/override` with `{display_name,
  /// display_phone}` (admin/staff): replaces the vendor's tracker name
  /// and/or SIM number when it's wrong or badly formatted. Send only the
  /// field(s) being corrected; the backend keeps the other as it was.
  Future<Map<String, dynamic>> setDeviceOverride(
    String token,
    String imei, {
    String? displayName,
    String? displayPhone,
  }) => _send(
    () => _dio.patch<Map<String, dynamic>>(
      '/api/tracking/devices/${Uri.encodeComponent(imei)}/override',
      data: {'display_name': ?displayName, 'display_phone': ?displayPhone},
      options: _auth(token),
    ),
  );

  // ─── History, reports & alerts (built from `gps_position_history`) ─────

  /// Any `GET` on the reporting surface, e.g.
  /// `/api/tracking/reports/trips` with `{from, to}`.
  Future<Map<String, dynamic>> getJson(
    String token,
    String path, {
    Map<String, dynamic>? query,
  }) => _send(
    () => _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: query == null
          ? null
          : {
              for (final e in query.entries)
                if (e.value != null) e.key: e.value,
            },
      options: _auth(token),
    ),
  );

  /// `GET /api/tracking/devices/{imei}/history` — Playback.
  Future<Map<String, dynamic>> history(
    String token,
    String imei, {
    required String from,
    required String to,
    int? intervalSec,
  }) => getJson(
    token,
    '/api/tracking/devices/${Uri.encodeComponent(imei)}/history',
    query: {'from': from, 'to': to, 'interval_sec': intervalSec},
  );

  // ─── Immobilize (admin/staff; 501 while GPS_IMMOBILIZE_ENABLED is off)

  /// `POST /api/tracking/devices/{imei}/immobilize` with `{action: on|off}`.
  Future<Map<String, dynamic>> immobilize(
    String token,
    String imei, {
    required bool on,
  }) => _send(
    () => _dio.post<Map<String, dynamic>>(
      '/api/tracking/devices/${Uri.encodeComponent(imei)}/immobilize',
      data: {'action': on ? 'on' : 'off'},
      options: _auth(token),
    ),
  );

  /// `GET /api/tracking/devices/{imei}/immobilize/history`.
  Future<Map<String, dynamic>> immobilizeHistory(String token, String imei) =>
      getJson(
        token,
        '/api/tracking/devices/${Uri.encodeComponent(imei)}/immobilize/history',
      );

  // ─── Account ───────────────────────────────────────────────────────────

  /// `POST /api/auth/change-password` → `{ data: { accessToken, refreshToken } }`.
  Future<Map<String, dynamic>> changePassword(
    String token, {
    required String oldPassword,
    required String newPassword,
  }) => _send(
    () => _dio.post<Map<String, dynamic>>(
      '/api/auth/change-password',
      data: {'old_password': oldPassword, 'new_password': newPassword},
      options: _auth(token),
    ),
  );

  /// `POST /api/users/devices` — register an FCM token for push alerts.
  Future<Map<String, dynamic>> registerPushToken(
    String token, {
    required String fcmToken,
    required String platform,
  }) => _send(
    () => _dio.post<Map<String, dynamic>>(
      '/api/users/devices',
      data: {'fcm_token': fcmToken, 'platform': platform},
      options: _auth(token),
    ),
  );

  /// `DELETE /api/users/devices` — stop pushes to this phone (on logout).
  Future<Map<String, dynamic>> unregisterPushToken(
    String token, {
    required String fcmToken,
  }) => _send(
    () => _dio.delete<Map<String, dynamic>>(
      '/api/users/devices',
      data: {'fcm_token': fcmToken},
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
