import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/auth/auth_controller.dart';
import 'prefs.dart';

// The backend sends with the Firebase Admin SDK to classic FCM registration
// tokens, so this uses getToken/onTokenRefresh/deleteToken rather than the
// newer register()/onRegistered, which hand out installation IDs for
// direct-send — a different target the backend doesn't use.
// ignore_for_file: deprecated_member_use

/// IMEI of the vehicle a tapped alert notification should open (`''` for
/// the Alerts list when the push names no vehicle). The home shell
/// consumes it and resets it to null.
final pushTarget = ValueNotifier<String?>(null);

/// Firebase push for alert notifications (project `gadidosti-68f19`).
///
/// The backend sends a push for every alert its poller detects to the
/// accounts granted that vehicle; this registers the device's FCM token
/// with `POST /api/users/devices` while a real account is signed in and
/// the Settings → Alert → Notification switch is on, and removes it when
/// either stops being true. Pushes that arrive while the app is open are
/// shown as local notifications, honouring the Vibrate/Sound switches.
class PushService {
  PushService._();

  bool _ready = false;
  String? _registered; // "<user id>|<fcm token>" the backend has.
  final _local = FlutterLocalNotificationsPlugin();

  /// Call once after `WidgetsFlutterBinding.ensureInitialized()`. Never
  /// throws: without Firebase (tests, misconfigured builds) push is off.
  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
      await _initLocal();
      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      FirebaseMessaging.instance.onTokenRefresh.listen((_) {
        _registered = null;
        sync();
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _open(initial);
      _ready = true;
    } catch (e) {
      debugPrint('Push disabled: $e');
      return;
    }
    auth.beforeLogout = _unregister;
    auth.addListener(sync);
    prefs.addListener(sync);
    unawaited(sync());
  }

  // ─── Registration ──────────────────────────────────────────────────────

  bool _syncing = false;

  /// Bring the backend's token registration in line with the session and
  /// the Notification switch.
  Future<void> sync() async {
    if (!_ready || _syncing) return;
    _syncing = true;
    try {
      final user = auth.user;
      final want = auth.isSignedIn && !auth.isDemo && user != null;
      if (want && prefs.alertNotify) {
        await _register(user.id);
      } else if (_registered != null && want) {
        await _unregister(); // Switched off in Settings.
      } else if (!auth.isSignedIn && _registered != null) {
        // Signed out without a chance to tell the backend (expired
        // session): drop the token so this phone stops getting that
        // account's alerts.
        _registered = null;
        await FirebaseMessaging.instance.deleteToken();
      }
    } catch (e) {
      debugPrint('Push sync failed: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _register(String userId) async {
    final perm = await FirebaseMessaging.instance.requestPermission();
    if (perm.authorizationStatus == AuthorizationStatus.denied) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    final key = '$userId|$token';
    if (_registered == key) return;
    await auth.authorized(
      (t) => api.registerPushToken(t, fcmToken: token, platform: 'android'),
    );
    _registered = key;
  }

  Future<void> _unregister() async {
    final key = _registered;
    if (key == null) return;
    _registered = null;
    final token = key.substring(key.indexOf('|') + 1);
    try {
      await auth
          .authorized((t) => api.unregisterPushToken(t, fcmToken: token))
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Best effort; deleting the token below stops delivery anyway.
    }
    if (!auth.isSignedIn || !prefs.alertNotify) {
      await FirebaseMessaging.instance.deleteToken();
    }
  }

  // ─── Display ───────────────────────────────────────────────────────────

  /// One channel per Vibrate/Sound combination: Android fixes a channel's
  /// sound and vibration once created. `alerts` is also the default
  /// channel for pushes shown by the system while the app is closed.
  static AndroidNotificationChannel _channel({
    required bool sound,
    required bool vibrate,
  }) => switch ((sound, vibrate)) {
    (true, true) => const AndroidNotificationChannel(
      'alerts',
      'Vehicle alerts',
      description: 'Ignition, overspeed, power cut, SOS and other alerts',
      importance: Importance.high,
    ),
    (true, false) => const AndroidNotificationChannel(
      'alerts_sound',
      'Vehicle alerts (sound only)',
      importance: Importance.high,
      enableVibration: false,
    ),
    (false, true) => const AndroidNotificationChannel(
      'alerts_vibrate',
      'Vehicle alerts (vibrate only)',
      importance: Importance.high,
      playSound: false,
    ),
    (false, false) => const AndroidNotificationChannel(
      'alerts_silent',
      'Vehicle alerts (silent)',
      importance: Importance.high,
      playSound: false,
      enableVibration: false,
    ),
  };

  Future<void> _initLocal() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) => _openImei(r.payload),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final s in [true, false]) {
      for (final v in [true, false]) {
        await android?.createNotificationChannel(
          _channel(sound: s, vibrate: v),
        );
      }
    }
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _openImei(launch!.notificationResponse?.payload);
    }
  }

  Future<void> _onForeground(RemoteMessage m) async {
    if (!prefs.alertNotify) return;
    final n = m.notification;
    final title = n?.title ?? m.data['title']?.toString() ?? 'Vehicle alert';
    final body = n?.body ?? m.data['body']?.toString() ?? '';
    final ch = _channel(sound: prefs.alertSound, vibrate: prefs.alertVibrate);
    await _local.show(
      id: m.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          ch.id,
          ch.name,
          channelDescription: ch.description,
          importance: Importance.high,
          priority: Priority.high,
          playSound: ch.playSound,
          enableVibration: ch.enableVibration,
        ),
      ),
      payload: imeiOf(m.data) ?? '',
    );
  }

  // ─── Taps ──────────────────────────────────────────────────────────────

  void _open(RemoteMessage m) => _openImei(imeiOf(m.data));

  void _openImei(String? imei) => pushTarget.value = imei ?? '';
}

/// The vehicle a push is about (`{ imei, alertId }` per the API spec).
@visibleForTesting
String? imeiOf(Map<String, dynamic> data) {
  for (final k in ['imei', 'device_imei', 'deviceImei']) {
    final v = data[k]?.toString().trim();
    if (v != null && v.isNotEmpty) return v;
  }
  return null;
}

/// Runs in a background isolate; the system already shows notification
/// pushes, so it only needs Firebase up.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  await Firebase.initializeApp();
}

final push = PushService._();
