import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Screen the app opens on after sign-in (Settings → Start Up Screen).
enum StartScreen {
  dashboard('Dashboard'),
  live('Live Tracking'),
  status('Vehicle Status');

  const StartScreen(this.label);
  final String label;
}

/// Base map (Settings → Map Setting, and the layers button on maps).
enum MapType {
  roadmap('Roadmap'),
  satellite('Satellite'),
  hybrid('Hybrid'),
  terrain('Terrain');

  const MapType(this.label);
  final String label;
}

/// Small on-device preferences, persisted with shared_preferences.
class AppPrefs extends ChangeNotifier {
  static const _kStart = 'pref.startScreen';
  static const _kMap = 'pref.mapType';
  static const _kLabels = 'pref.showLabels';
  static const _kTheme = 'pref.theme';
  static const _kGeofence = 'pref.showGeofence';
  static const _kNotify = 'pref.alertNotify';
  static const _kVibrate = 'pref.alertVibrate';
  static const _kSound = 'pref.alertSound';
  static const _kRingtone = 'pref.alertRingtone';
  static const _kPorts = 'pref.ports';
  static const _kStopMin = 'pref.playbackStopMin';
  static const _kShowStop = 'pref.playbackShowStop';
  static const _kApplySpeed = 'pref.playbackApplySpeed';
  static const _kShowRoute = 'pref.playbackShowRoute';
  static const _kTraffic = 'pref.traffic';
  static const _kBattPct = 'pref.showBatteryPct';
  static const _kBattVolt = 'pref.showBatteryVolt';

  /// Every port the Port page can order; the first four checked ones show
  /// on Vehicle Status.
  static const allPorts = ['IGN', 'AC', 'Power', 'GPS', 'Door', 'Seatbelt'];

  SharedPreferences? _p;
  StartScreen _start = StartScreen.dashboard;
  MapType _map = MapType.roadmap;
  bool _labels = false;
  ThemeMode _theme = ThemeMode.dark;
  final Map<String, bool> _flags = {};
  List<(String, bool)> _ports = [
    for (final p in allPorts) (p, p != 'Seatbelt'),
  ];
  int _stopMin = 0;

  StartScreen get startScreen => _start;
  MapType get mapType => _map;

  /// Show the vehicle number under each truck on the live map.
  bool get showLabels => _labels;

  Future<void> load() async {
    try {
      final p = _p = await SharedPreferences.getInstance();
      _start = StartScreen.values.asNameMap()[p.getString(_kStart)] ?? _start;
      _map = MapType.values.asNameMap()[p.getString(_kMap)] ?? _map;
      _labels = p.getBool(_kLabels) ?? _labels;
      _theme = ThemeMode.values.asNameMap()[p.getString(_kTheme)] ?? _theme;
      for (final k in [
        _kGeofence,
        _kNotify,
        _kVibrate,
        _kSound,
        _kRingtone,
        _kShowStop,
        _kApplySpeed,
        _kShowRoute,
        _kTraffic,
        _kBattPct,
        _kBattVolt,
      ]) {
        final v = p.getBool(k);
        if (v != null) _flags[k] = v;
      }
      _stopMin = p.getInt(_kStopMin) ?? _stopMin;
      final ports = p.getStringList(_kPorts);
      if (ports != null) {
        final parsed = <(String, bool)>[
          for (final e in ports)
            if (allPorts.contains(e.substring(1)))
              (e.substring(1), e[0] == '1'),
        ];
        for (final x in allPorts) {
          if (!parsed.any((e) => e.$1 == x)) parsed.add((x, false));
        }
        _ports = parsed;
      }
    } catch (_) {
      // Preferences are a convenience; defaults are fine.
    }
  }

  ThemeMode get themeMode => _theme;
  set themeMode(ThemeMode v) {
    _theme = v;
    _p?.setString(_kTheme, v.name);
    notifyListeners();
  }

  bool _flag(String k, bool def) => _flags[k] ?? def;
  void _setFlag(String k, bool v) {
    _flags[k] = v;
    _p?.setBool(k, v);
    notifyListeners();
  }

  bool get showGeofence => _flag(_kGeofence, false);
  set showGeofence(bool v) => _setFlag(_kGeofence, v);
  bool get alertNotify => _flag(_kNotify, true);
  set alertNotify(bool v) => _setFlag(_kNotify, v);
  bool get alertVibrate => _flag(_kVibrate, true);
  set alertVibrate(bool v) => _setFlag(_kVibrate, v);
  bool get alertSound => _flag(_kSound, true);
  set alertSound(bool v) => _setFlag(_kSound, v);
  bool get alertRingtone => _flag(_kRingtone, false);
  set alertRingtone(bool v) => _setFlag(_kRingtone, v);
  bool get playbackShowStop => _flag(_kShowStop, true);
  set playbackShowStop(bool v) => _setFlag(_kShowStop, v);
  bool get playbackApplySpeed => _flag(_kApplySpeed, false);
  set playbackApplySpeed(bool v) => _setFlag(_kApplySpeed, v);
  bool get playbackShowRoute => _flag(_kShowRoute, true);
  set playbackShowRoute(bool v) => _setFlag(_kShowRoute, v);
  bool get traffic => _flag(_kTraffic, false);
  set traffic(bool v) => _setFlag(_kTraffic, v);
  bool get showBatteryPct => _flag(_kBattPct, false);
  set showBatteryPct(bool v) => _setFlag(_kBattPct, v);
  bool get showBatteryVolt => _flag(_kBattVolt, true);
  set showBatteryVolt(bool v) => _setFlag(_kBattVolt, v);

  /// Minimum stop length shown on playback, in minutes.
  int get playbackStopMin => _stopMin;
  set playbackStopMin(int v) {
    _stopMin = v;
    _p?.setInt(_kStopMin, v);
    notifyListeners();
  }

  /// Ordered ports with their checked state.
  List<(String, bool)> get ports => List.unmodifiable(_ports);
  set ports(List<(String, bool)> v) {
    _ports = [...v];
    _p?.setStringList(_kPorts, [for (final e in v) '${e.$2 ? 1 : 0}${e.$1}']);
    notifyListeners();
  }

  /// Checked ports in order — what Vehicle Status shows.
  List<String> get shownPorts => [
    for (final e in _ports)
      if (e.$2) e.$1,
  ];

  set startScreen(StartScreen v) {
    _start = v;
    _p?.setString(_kStart, v.name);
    notifyListeners();
  }

  set mapType(MapType v) {
    _map = v;
    _p?.setString(_kMap, v.name);
    notifyListeners();
  }

  set showLabels(bool v) {
    _labels = v;
    _p?.setBool(_kLabels, v);
    notifyListeners();
  }
}

final prefs = AppPrefs();
