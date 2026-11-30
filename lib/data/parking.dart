import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fleet.dart' show fleetNow;
import 'tracking/fleet_source.dart';
import 'tracking/tracked_vehicle.dart';

/// Parking mode: remember where a vehicle was parked and raise an in-app
/// alert if it moves more than [threshold] metres while the app is open.
class ParkingWatch extends ChangeNotifier {
  static const _k = 'parking.v1';
  static const threshold = 150.0;

  final Map<String, LatLng> _parked = {};
  final Set<String> _alerted = {};
  SharedPreferences? _p;

  /// Shows alerts; set by the app root.
  GlobalKey<ScaffoldMessengerState>? messenger;

  bool isParked(String id) => _parked.containsKey(id);

  Future<void> load() async {
    try {
      final p = _p = await SharedPreferences.getInstance();
      for (final e in p.getStringList(_k) ?? const <String>[]) {
        final parts = e.split('|');
        if (parts.length != 3) continue;
        final lat = double.tryParse(parts[1]), lng = double.tryParse(parts[2]);
        if (lat != null && lng != null) _parked[parts[0]] = LatLng(lat, lng);
      }
    } catch (_) {}
  }

  void _save() => _p?.setStringList(_k, [
    for (final e in _parked.entries)
      '${e.key}|${e.value.latitude}|${e.value.longitude}',
  ]);

  void set(TrackedVehicle v, bool on, LatLng at) {
    if (on) {
      _parked[v.id] = at;
    } else {
      _parked.remove(v.id);
    }
    _alerted.remove(v.id);
    _save();
    notifyListeners();
  }

  /// Call after each position update.
  void check(FleetSource src) {
    if (_parked.isEmpty) return;
    const dist = Distance();
    for (final e in _parked.entries) {
      final v = src.byId(e.key);
      final pos = v == null ? null : src.fix(v, fleetNow).pos;
      if (v == null || pos == null || _alerted.contains(v.id)) continue;
      if (dist.as(LengthUnit.Meter, e.value, pos) > threshold) {
        _alerted.add(v.id);
        messenger?.currentState?.showSnackBar(
          SnackBar(
            content: Text('Parking alert: ${v.title} has moved'),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    }
  }
}

final parking = ParkingWatch();
