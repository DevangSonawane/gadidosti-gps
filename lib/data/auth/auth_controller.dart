import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_client.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: j['id']?.toString() ?? '',
    name: j['name']?.toString() ?? '',
    email: j['email']?.toString() ?? '',
    phone: j['phone']?.toString() ?? '',
    role: j['role']?.toString() ?? '',
  );

  final String id;
  final String name;
  final String email;
  final String phone;
  final String role;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
  };

  String get displayName => name.trim().isEmpty ? 'Fleet admin' : name.trim();

  String get initials {
    final parts = displayName.split(RegExp(r'\s+'));
    return parts.take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
  }

  String get roleLabel => switch (role) {
    'gps_owner' => 'GPS owner',
    'admin' => 'Admin',
    'staff' => 'Staff',
    _ => role.isEmpty ? 'Member' : role[0].toUpperCase() + role.substring(1),
  };
}

class _Tokens {
  const _Tokens(this.access, this.refresh);
  final String access;
  final String refresh;
}

/// Holds the signed-in session, persists it, and transparently refreshes the
/// access token when an authenticated call comes back 401.
class AuthController extends ChangeNotifier {
  AuthController(this.api);

  final ApiClient api;
  static const _prefsKey = 'gps.session.v1';

  AppUser? _user;
  _Tokens? _tokens;
  bool _demo = false;

  /// Why the last sign-out happened when it wasn't the user's choice.
  String? signOutReason;

  AppUser? get user => _user;
  bool get isSignedIn => _tokens != null || _demo;
  bool get isDemo => _demo;

  /// Restore a saved session on launch.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _user = AppUser.fromJson((j['user'] as Map).cast<String, dynamic>());
      _tokens = _Tokens(j['access'] as String, j['refresh'] as String);
    } catch (_) {
      await prefs.remove(_prefsKey);
    }
  }

  Future<void> login(String email, String password) async {
    final res = await api.login(email: email.trim(), password: password);
    final data = _map(res['data']);
    final tokens = _map(data['tokens']);
    final access = tokens['access_token']?.toString() ?? '';
    if (access.isEmpty) {
      throw const ApiException('Login failed. Please try again.');
    }
    _tokens = _Tokens(access, tokens['refresh_token']?.toString() ?? '');
    _user = AppUser.fromJson(_map(data['user']));
    _demo = false;
    signOutReason = null;
    await _persist();
    notifyListeners();
  }

  void enterDemo() {
    signOutReason = null;
    _demo = true;
    _user = const AppUser(
      id: 'demo',
      name: 'Demo Fleet',
      email: 'demo@gadidost.com',
      phone: '',
      role: 'gps_owner',
    );
    notifyListeners();
  }

  Future<void> logout() async {
    final refresh = _tokens?.refresh;
    _tokens = null;
    _user = null;
    _demo = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    notifyListeners();
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await api.logout(refresh);
      } catch (_) {
        // Session is already cleared locally.
      }
    }
  }

  /// Refresh the user's profile in the background (name/phone may change).
  Future<void> refreshProfile() async {
    try {
      final res = await authorized(api.profile);
      final u = _map(_map(res['data'])['user']);
      if (u.isNotEmpty) {
        _user = AppUser.fromJson(u);
        await _persist();
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Run an authenticated call; on 401 refresh tokens once and retry.
  /// If refresh fails the session is cleared and the error rethrown.
  Future<T> authorized<T>(Future<T> Function(String token) call) async {
    final t = _tokens;
    if (t == null) throw const ApiException('Not signed in', statusCode: 401);
    try {
      return await call(t.access);
    } on ApiException catch (e) {
      if (!e.isUnauthorized || !await _tryRefresh()) {
        if (e.isUnauthorized) {
          signOutReason = 'Your session expired. Please sign in again.';
          await logout();
        }
        rethrow;
      }
      return call(_tokens!.access);
    }
  }

  Future<bool> _tryRefresh() async {
    final t = _tokens;
    if (t == null || t.refresh.isEmpty) return false;
    try {
      final res = await api.refresh(t.refresh);
      final data = res['data'] is Map ? _map(res['data']) : res;
      final tokens = _map(data['tokens']);
      final access = tokens['access_token']?.toString() ?? '';
      if (access.isEmpty) return false;
      _tokens = _Tokens(
        access,
        tokens['refresh_token']?.toString() ?? t.refresh,
      );
      await _persist();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _persist() async {
    final t = _tokens, u = _user;
    if (t == null || u == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'user': u.toJson(),
        'access': t.access,
        'refresh': t.refresh,
      }),
    );
  }
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

/// App-wide singletons (small app; no DI framework needed).
final api = ApiClient();
final auth = AuthController(api);
