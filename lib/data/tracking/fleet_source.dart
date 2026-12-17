import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

import '../../core/network/api_client.dart';
import '../auth/auth_controller.dart';
import '../fleet.dart';
import 'tracked_vehicle.dart';

/// Where a vehicle is drawn right now (interpolated between GPS fixes).
class LiveFix {
  const LiveFix({
    required this.pos,
    required this.heading,
    required this.speed,
    this.area,
  });

  final LatLng? pos;
  final double heading;
  final int speed;

  /// Human area name when known (demo only — live devices have no geocoding).
  final String? area;
}

/// Everything the screens need about the fleet, from the live API or demo.
abstract class FleetSource extends ChangeNotifier {
  List<TrackedVehicle> get vehicles;
  bool get loading;
  ApiException? get error;
  DateTime? get lastSync;
  bool get isDemo;

  Duration get pollInterval;

  int count(VehicleStatus s) => vehicles.where((v) => v.status == s).length;
  int get linkedCount => vehicles.where((v) => v.isLinked).length;
  bool get anyCached => vehicles.any((v) => v.cached);

  void start();
  void stop();
  Future<void> refresh();

  /// Re-fetch one device (`/devices/imei/{imei}`); returns the fresh copy.
  Future<TrackedVehicle?> refreshOne(TrackedVehicle v);

  /// Link to a truck by registration ("" unlinks). Throws [ApiException].
  Future<TrackedVehicle> linkTruck(TrackedVehicle v, String registration);

  /// Correct [v]'s lifetime odometer to [km]; returns the fresh device.
  /// Throws [ApiException] (or [UnsupportedError] in the demo).
  Future<TrackedVehicle?> setOdometer(TrackedVehicle v, double km);

  /// Correct [v]'s tracker name and/or SIM number (null leaves a field as
  /// it is); returns the fresh device. Throws [ApiException] (or
  /// [UnsupportedError] in the demo).
  Future<TrackedVehicle?> setDeviceOverride(
    TrackedVehicle v, {
    String? name,
    String? phone,
  });

  LiveFix fix(TrackedVehicle v, double now);

  /// Whether any marker is mid-glide at [now]. Map screens redraw on every
  /// tick only while this is true; otherwise they wait for the next poll.
  bool animating(double now) => true;

  /// Recent path, oldest first, ending at the current drawn position.
  List<LatLng> trail(TrackedVehicle v, double now);

  TrackedVehicle? byId(String id) {
    for (final v in vehicles) {
      if (v.id == id) return v;
    }
    return null;
  }
}

// ─── Live (Bolt / Roadcast via our backend) ──────────────────────────────

class _Motion {
  _Motion(LatLng p, this.at) : from = p, to = p;

  LatLng from;
  LatLng to;
  double at;
  double heading = 0;
  final List<LatLng> history = [];
}

class LiveFleetSource extends FleetSource with WidgetsBindingObserver {
  LiveFleetSource(this.auth);

  final AuthController auth;

  @override
  final Duration pollInterval = const Duration(seconds: 10);

  List<TrackedVehicle> _vehicles = const [];
  final Map<String, _Motion> _motion = {};
  bool _loading = true;
  ApiException? _error;
  DateTime? _lastSync;
  Timer? _timer;
  bool _inFlight = false;

  @override
  List<TrackedVehicle> get vehicles => _vehicles;
  @override
  bool get loading => _loading;
  @override
  ApiException? get error => _error;
  @override
  DateTime? get lastSync => _lastSync;
  @override
  bool get isDemo => false;

  @override
  void start() {
    WidgetsBinding.instance.addObserver(this);
    refresh();
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) => refresh());
  }

  @override
  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Don't poll in the background.
    if (state == AppLifecycleState.resumed) {
      refresh();
      _timer ??= Timer.periodic(pollInterval, (_) => refresh());
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  Future<void> refresh() async {
    if (_inFlight || !auth.isSignedIn) return;
    _inFlight = true;
    try {
      final res = await auth.authorized(api.devices);
      _ingest(parseDevices(res));
      _error = null;
      _lastSync = DateTime.now();
    } on ApiException catch (e) {
      _error = e;
      // Live Tracking page was revoked by an admin.
      if (e.isForbidden) auth.markTrackingRevoked();
    } finally {
      _inFlight = false;
      _loading = false;
      notifyListeners();
    }
  }

  void _ingest(List<TrackedVehicle> list) {
    final now = fleetNow;
    for (final v in list) {
      final p = v.position;
      if (p == null) continue;
      final m = _motion[v.id];
      if (m == null) {
        _motion[v.id] = _Motion(p, now)
          ..heading = v.course ?? 0
          ..history.add(p);
        continue;
      }
      if (m.to == p) continue;
      // Start the next glide from wherever the marker is drawn now.
      m.from = _lerp(m, now);
      m.to = p;
      m.at = now;
      m.heading = v.course ?? _bearing(m.from, p);
      m.history.add(p);
      if (m.history.length > 40) m.history.removeAt(0);
    }
    _vehicles = list;
  }

  @override
  bool animating(double now) {
    final span = pollInterval.inSeconds;
    for (final m in _motion.values) {
      if (now - m.at < span && m.from != m.to) return true;
    }
    return false;
  }

  LatLng _lerp(_Motion m, double now) {
    final t = ((now - m.at) / pollInterval.inSeconds).clamp(0.0, 1.0);
    final e = Curves.easeInOut.transform(t);
    return LatLng(
      m.from.latitude + (m.to.latitude - m.from.latitude) * e,
      m.from.longitude + (m.to.longitude - m.from.longitude) * e,
    );
  }

  @override
  LiveFix fix(TrackedVehicle v, double now) {
    final m = _motion[v.id];
    return LiveFix(
      pos: m == null ? v.position : _lerp(m, now),
      heading: m?.heading ?? v.course ?? 0,
      speed: (v.speed ?? 0).round(),
    );
  }

  @override
  List<LatLng> trail(TrackedVehicle v, double now) {
    final m = _motion[v.id];
    if (m == null) return const [];
    final h = [...m.history];
    if (h.isNotEmpty) h.removeLast();
    return [...h, _lerp(m, now)];
  }

  /// Returns null if the device is no longer granted to this account — the
  /// backend answers 404 (never 403) for devices outside a gps_owner's set.
  @override
  Future<TrackedVehicle?> refreshOne(TrackedVehicle v) async {
    final Map<String, dynamic> res;
    try {
      res = await auth.authorized((t) => api.deviceByImei(t, v.imei));
    } on ApiException catch (e) {
      if (!e.isNotFound) rethrow;
      _vehicles = [
        for (final x in _vehicles)
          if (x.id != v.id) x,
      ];
      _motion.remove(v.id);
      notifyListeners();
      return null;
    }
    final fresh = parseDevice(res);
    if (fresh != null) {
      _ingest([for (final x in _vehicles) x.id == fresh.id ? fresh : x]);
      notifyListeners();
    }
    return fresh;
  }

  @override
  Future<TrackedVehicle> linkTruck(
    TrackedVehicle v,
    String registration,
  ) async {
    final reg = registration.trim().toUpperCase().replaceAll(' ', '');
    await auth.authorized((t) => api.linkTruck(t, v.imei, reg));
    // A device can only belong to one truck: clear it elsewhere locally too.
    final updated = reg.isEmpty
        ? v.copyWith(clearRegistration: true)
        : v.copyWith(registration: reg);
    _vehicles = [
      for (final x in _vehicles)
        if (x.id == v.id)
          updated
        else if (reg.isNotEmpty && x.registration == reg)
          x.copyWith(clearRegistration: true)
        else
          x,
    ];
    notifyListeners();
    // Pull the server's view (truckId etc.) without blocking the UI.
    unawaited(refreshOne(updated).catchError((_) => null));
    return updated;
  }

  @override
  Future<TrackedVehicle?> setOdometer(TrackedVehicle v, double km) async {
    await auth.authorized((t) => api.setOdometer(t, v.imei, km));
    return refreshOne(v);
  }

  @override
  Future<TrackedVehicle?> setDeviceOverride(
    TrackedVehicle v, {
    String? name,
    String? phone,
  }) async {
    await auth.authorized(
      (t) => api.setDeviceOverride(
        t,
        v.imei,
        displayName: name,
        displayPhone: phone,
      ),
    );
    return refreshOne(v);
  }
}

// ─── Demo (simulated fleet on real Mumbai roads) ─────────────────────────

class DemoFleetSource extends FleetSource {
  DemoFleetSource() {
    _vehicles = [for (final v in fleet) _toTracked(v)];
  }

  late List<TrackedVehicle> _vehicles;
  final Map<String, Vehicle> _byId = {for (final v in fleet) v.imei: v};
  DateTime? _lastSync = DateTime.now();

  @override
  final Duration pollInterval = const Duration(seconds: 10);

  @override
  List<TrackedVehicle> get vehicles => _vehicles;
  @override
  bool get loading => false;
  @override
  ApiException? get error => null;
  @override
  DateTime? get lastSync => _lastSync;
  @override
  bool get isDemo => true;

  @override
  void start() {}
  @override
  void stop() {}

  @override
  Future<void> refresh() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    _lastSync = DateTime.now();
    notifyListeners();
  }

  @override
  Future<TrackedVehicle?> refreshOne(TrackedVehicle v) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return byId(v.id);
  }

  @override
  Future<TrackedVehicle> linkTruck(
    TrackedVehicle v,
    String registration,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final reg = registration.trim().toUpperCase().replaceAll(' ', '');
    final updated = reg.isEmpty
        ? v.copyWith(clearRegistration: true)
        : v.copyWith(registration: reg);
    _vehicles = [
      for (final x in _vehicles)
        if (x.id == v.id)
          updated
        else if (reg.isNotEmpty && x.registration == reg)
          x.copyWith(clearRegistration: true)
        else
          x,
    ];
    notifyListeners();
    return updated;
  }

  @override
  Future<TrackedVehicle?> setOdometer(TrackedVehicle v, double km) =>
      throw UnsupportedError('Odometer correction isn’t available in the demo');

  @override
  Future<TrackedVehicle?> setDeviceOverride(
    TrackedVehicle v, {
    String? name,
    String? phone,
  }) => throw UnsupportedError(
    'Name and phone correction isn’t available in the demo',
  );

  @override
  LiveFix fix(TrackedVehicle v, double now) {
    final d = _byId[v.id];
    if (d == null) return LiveFix(pos: v.position, heading: 0, speed: 0);
    final s = stateAt(d, now);
    return LiveFix(
      pos: s.pos,
      heading: s.heading,
      speed: s.speed,
      area: s.area,
    );
  }

  @override
  List<LatLng> trail(TrackedVehicle v, double now) {
    final d = _byId[v.id];
    if (d == null || d.status != VehicleStatus.moving) return const [];
    return [
      for (var k = 24; k >= 0; k--) stateAt(d, math.max(0, now - k * 0.8)).pos,
    ];
  }

  static TrackedVehicle _toTracked(Vehicle d) {
    final s = stateAt(d, 0);
    final last = d.status == VehicleStatus.moving
        ? DateTime.now()
        : DateTime.now().subtract(Duration(minutes: d.statusMinutes));
    return TrackedVehicle(
      imei: d.imei,
      deviceName: 'GT06-${d.imei.substring(d.imei.length - 5)}',
      registration: d.id % 9 == 4 ? null : d.plate.replaceAll(' ', ''),
      deviceType: 'GT06N',
      simPhone: d.phone,
      rawStatus: d.status == VehicleStatus.offline ? 'offline' : 'online',
      speed: s.speed.toDouble(),
      course: s.heading,
      ignition:
          d.status == VehicleStatus.moving || d.status == VehicleStatus.idle,
      fixTime: last,
      lastUpdate: last,
      cached: d.status == VehicleStatus.offline && d.id.isEven,
      lastSeenAt: d.status == VehicleStatus.offline ? last : null,
      position: s.pos,
      status: d.status,
      demo: d,
    );
  }
}

double _bearing(LatLng a, LatLng b) {
  final la1 = a.latitudeInRad, la2 = b.latitudeInRad;
  final dl = b.longitudeInRad - a.longitudeInRad;
  final y = math.sin(dl) * math.cos(la2);
  final x =
      math.cos(la1) * math.sin(la2) -
      math.sin(la1) * math.cos(la2) * math.cos(dl);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

/// The active source for the signed-in session.
FleetSource? _current;
FleetSource get fleetSource => _current!;

void startFleet({required bool demo}) {
  _current?.stop();
  _current = demo ? DemoFleetSource() : LiveFleetSource(auth);
  _current!.start();
}

/// Stop polling. The last source stays readable so screens that are still
/// animating out don't crash; [startFleet] replaces it on next sign-in.
void stopFleet() => _current?.stop();
