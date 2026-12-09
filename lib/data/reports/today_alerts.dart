import 'dart:async';

import 'package:flutter/foundation.dart';

import 'reports.dart';

/// Today's alerts (since 00:00 IST), refreshed every minute while the app
/// shell is open. Drives the dashboard Alerts gauge and the alert badge on
/// a vehicle's detail screen, so both count real alerts rather than only
/// vehicles whose live feed carries an `alarm` flag.
class TodayAlerts extends ChangeNotifier {
  TodayAlerts._();

  List<AlertItem> _items = const [];
  bool _loaded = false;
  Timer? _timer;
  int _users = 0;

  /// Null until the first load finishes (the gauge then shows "--").
  int? get count => _loaded ? _items.length : null;

  /// Today's alerts for the device [imei].
  int countFor(String imei) => _items.where((a) => a.id == imei).length;

  void start() {
    if (_users++ > 0) return;
    unawaited(refresh());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  void stop() {
    if (--_users > 0) return;
    _timer?.cancel();
    _timer = null;
    _items = const [];
    _loaded = false;
  }

  Future<void> refresh() async {
    try {
      final now = DateTime.now();
      _items = await reports.alerts(DateTime(now.year, now.month, now.day));
      _loaded = true;
      notifyListeners();
    } catch (_) {
      // Keep the last count; the next tick retries.
    }
  }
}

final todayAlerts = TodayAlerts._();
