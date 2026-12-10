import 'dart:async';
import 'dart:collection' show Queue;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

/// Turns a position into a street address on the phone itself (Android
/// Geocoder / Apple CLGeocoder), for devices whose backend `address` is
/// still null. Results are cached per ~11 m cell and looked up one at a
/// time, since the platform geocoders throttle bursts. Listeners are told
/// when a new address arrives so place labels can redraw.
class GeoAddress extends ChangeNotifier {
  GeoAddress._();

  static const _maxEntries = 600;
  static const _retryAfter = Duration(minutes: 2);
  static const _gap = Duration(milliseconds: 350);

  final _cache = <String, String>{};
  final _failedAt = <String, DateTime>{};
  final _queue = Queue<(String, LatLng)>();
  final _queued = <String>{};
  bool _running = false;
  Geocoding? _geocoder;
  bool _unavailable = false;

  /// Test hook: replaces the platform lookup.
  @visibleForTesting
  Future<String?> Function(LatLng p)? lookupOverride;

  static String _key(LatLng p) =>
      '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  /// The address for [p] if already known; otherwise schedules a lookup
  /// and returns null (listeners fire once it resolves).
  String? lookup(LatLng p) {
    final k = _key(p);
    final hit = _cache[k];
    if (hit != null) return hit;
    if (_unavailable && lookupOverride == null) return null;
    final failed = _failedAt[k];
    if (failed != null && DateTime.now().difference(failed) < _retryAfter) {
      return null;
    }
    if (_queued.add(k)) {
      _queue.add((k, p));
      unawaited(_drain());
    }
    return null;
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        final (k, p) = _queue.removeFirst();
        String? text;
        try {
          text = await (lookupOverride ?? _platformLookup)(p);
        } on MissingPluginException {
          _unavailable = true;
        } catch (_) {
          // Network/throttle error: retried after [_retryAfter].
        }
        _queued.remove(k);
        if (text == null || text.isEmpty) {
          _failedAt[k] = DateTime.now();
        } else {
          _failedAt.remove(k);
          _cache[k] = text;
          if (_cache.length > _maxEntries) _cache.remove(_cache.keys.first);
          notifyListeners();
        }
        if (_unavailable && lookupOverride == null) {
          _queue.clear();
          _queued.clear();
          break;
        }
        if (_queue.isNotEmpty) await Future<void>.delayed(_gap);
      }
    } finally {
      _running = false;
    }
  }

  Future<String?> _platformLookup(LatLng p) async {
    _geocoder ??= Geocoding();
    final marks = await _geocoder!.placemarkFromCoordinates(
      p.latitude,
      p.longitude,
    );
    return marks.isEmpty ? null : formatPlacemark(marks.first);
  }
}

/// "Sampla Bus Stand, Sampla, Haryana": the most specific name, then the
/// area, town and state, skipping blanks, repeats and bare plus-codes.
String formatPlacemark(Placemark m) {
  final parts = <String>[];
  void add(String? s) {
    final t = s?.trim();
    if (t == null || t.isEmpty) return;
    // Plus codes ("Q3C5+8M") and bare house numbers read as noise.
    if (RegExp(r'^[A-Z0-9]{4,}\+[A-Z0-9]{2,}$').hasMatch(t)) return;
    if (RegExp(r'^\d+[A-Za-z]?$').hasMatch(t)) return;
    final lower = t.toLowerCase();
    if (parts.any((x) => x.toLowerCase() == lower)) return;
    parts.add(t);
  }

  add(m.name);
  add(m.street);
  add(m.subLocality);
  add(m.locality ?? m.subAdministrativeArea);
  add(m.administrativeArea);
  if (parts.isEmpty) add(m.country);
  return parts.join(', ');
}

final geoAddress = GeoAddress._();
