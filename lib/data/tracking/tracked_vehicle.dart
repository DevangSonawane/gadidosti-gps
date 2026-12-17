import 'package:latlong2/latlong.dart';

import '../fleet.dart' show VehicleStatus, Vehicle;
import '../json_read.dart';
import 'geo_address.dart';

/// One GPS device as the UI sees it — built from a Bolt/Roadcast device
/// object (`/api/tracking/devices`) or from the demo simulation.
class TrackedVehicle {
  const TrackedVehicle({
    required this.imei,
    required this.deviceName,
    required this.status,
    this.deviceId,
    this.registration,
    this.truckId,
    this.deviceType,
    this.simPhone,
    this.rawStatus,
    this.speed,
    this.course,
    this.ignition,
    this.alarm,
    this.fixTime,
    this.lastUpdate,
    this.cached = false,
    this.lastSeenAt,
    this.position,
    this.demo,
    this.address,
    this.odometerKm,
    this.odometerOverridden = false,
    this.todayKm,
    this.fuelPct,
    this.driverName,
    this.driverPhone,
    this.immobilized = false,
    this.batteryLevel,
    this.externalPower,
    this.externalVoltage,
    this.vendorStatus,
    this.deviceTime,
    this.gpsValid,
    this.nameOverridden = false,
    this.phoneOverridden = false,
    this.currentStop,
  });

  /// Parse one device object from the tracking API.
  factory TrackedVehicle.fromJson(Map<String, dynamic> j) {
    final lat = _d(j['latitude']), lng = _d(j['longitude']);
    final speed = _d(j['speed']);
    final ignition = _b(j['ignition']);
    final raw = j['status']?.toString().trim();
    final cached = j['source']?.toString() == 'cached';
    final hasPos = lat != null && lng != null && !(lat == 0 && lng == 0);
    final reg = j['truckRegistration']?.toString().trim();
    final x = J(j);
    final driver = x.obj(['driver']);
    final power = _power(j['external_power'] ?? j['externalPower']);
    final overridden = x.boolean(['odometerOverridden']) ?? false;

    final VehicleStatus status;
    if (cached || !hasPos || (raw?.toLowerCase() == 'offline')) {
      status = VehicleStatus.offline;
    } else if ((speed ?? 0) >= 3) {
      status = VehicleStatus.moving;
    } else if (ignition == true) {
      status = VehicleStatus.idle;
    } else {
      status = VehicleStatus.stopped;
    }

    return TrackedVehicle(
      deviceId: j['deviceId']?.toString() ?? j['id']?.toString(),
      imei: j['deviceImei']?.toString() ?? j['imei']?.toString() ?? '',
      deviceName: j['name']?.toString().trim() ?? '',
      registration: (reg == null || reg.isEmpty) ? null : reg,
      truckId: j['truckId']?.toString(),
      deviceType: _s(j['type']),
      simPhone: _s(j['phone']),
      rawStatus: raw,
      speed: speed,
      course: _d(j['course']),
      ignition: ignition,
      alarm: _s(j['alarm']),
      fixTime: _t(j['deviceFixTime']),
      lastUpdate: _t(j['lastUpdate']),
      cached: cached,
      lastSeenAt: _t(j['lastSeenAt']),
      position: hasPos ? LatLng(lat, lng) : null,
      status: status,
      address: x.str(['address']),
      odometerKm: _odometer(x, j, overridden: overridden),
      odometerOverridden: overridden,
      todayKm:
          x.dbl(['todayKm', 'today_km']) ??
          _metresToKm(_d(j['daily_distance'])),
      fuelPct: _fuel(x, j),
      driverName: driver.str(['name']) ?? x.str(['driverName']),
      driverPhone: driver.str(['phone']) ?? x.str(['driverPhone']),
      immobilized: x.boolean(['immobilized']) ?? false,
      batteryLevel: _pct(x.dbl(['batteryLevel', 'battery_level'])),
      externalPower: power.$1,
      externalVoltage: _volts(x.dbl(['voltage'])) ?? power.$2,
      vendorStatus: _s(j['vehicle_status']),
      deviceTime: _t(j['deviceTime']),
      gpsValid: _b(j['valid']),
      nameOverridden: x.boolean(['nameOverridden']) ?? false,
      phoneOverridden: x.boolean(['phoneOverridden']) ?? false,
      currentStop: CurrentStop.tryParse(j['currentStop']),
    );
  }

  /// Roadcast sends `external_power` as the supply voltage (`"12.8"`), with
  /// `"0"` from units that don't measure it; older feeds send a boolean.
  static (bool?, double?) _power(Object? v) {
    if (v is bool) return (v, null);
    final volts = _d(v);
    if (volts == null) return (_b(v), null);
    return volts > 0 ? (true, volts) : (null, null);
  }

  /// The backend's `fuelPct` comes from `fuel` or `soc`. On these trackers
  /// `soc` repeats the supply voltage (12.8 → "13 %") and both are `0`/empty
  /// with no fuel sensor fitted, so only a real, non-zero `fuel` counts.
  static double? _fuel(J x, Map<String, dynamic> j) {
    final fuel = _d(j['fuel']);
    if (fuel != null && fuel > 0) return _pct(fuel);
    final pct = x.dbl(['fuelPct', 'fuel_pct']);
    if (pct == null || pct <= 0) return null;
    final soc = _d(j['soc']), volts = _d(j['external_power']);
    if (soc != null && volts != null && soc == volts) return null;
    return _pct(pct);
  }

  /// The backend's `voltage`: the vehicle's supply in volts, null without
  /// a reading. Older backends omit it; then `external_power` is used.
  static double? _volts(double? v) => v == null || v <= 0 ? null : v;

  /// Odometer in km. The backend rounds its `odometer` to whole km; the
  /// vendor's `totalDistance` is the same reading in metres, so use it for
  /// the decimals when the two agree (guards against a unit change). An
  /// admin-corrected `odometer` ([overridden]) is used exactly as sent.
  static double? _odometer(
    J x,
    Map<String, dynamic> j, {
    required bool overridden,
  }) {
    final km = x.dbl(['odometer', 'odometerKm', 'odometer_km']);
    if (overridden && km != null) return km;
    final precise = _metresToKm(_d(j['totalDistance']));
    if (precise == null) return km;
    if (km == null || (precise - km).abs() < 1) return precise;
    return km;
  }

  static double? _metresToKm(double? m) => m == null ? null : m / 1000;

  /// A percentage, or null when out of range (some units report 240).
  static double? _pct(double? v) => v == null || v < 0 || v > 100 ? null : v;

  final String? deviceId;
  final String imei;
  final String deviceName;

  /// Linked truck (from `truckRegistration` / `truckId`), null if unlinked.
  final String? registration;
  final String? truckId;
  final String? deviceType;
  final String? simPhone;
  final String? rawStatus;
  final double? speed;
  final double? course;
  final bool? ignition;
  final String? alarm;
  final DateTime? fixTime;
  final DateTime? lastUpdate;

  /// `source: "cached"` — the vendor call failed; this is the last known row.
  final bool cached;
  final DateTime? lastSeenAt;
  final LatLng? position;
  final VehicleStatus status;

  /// Demo-only extras (driver, model, route); null for live devices.
  final Vehicle? demo;

  /// Reverse-geocoded street address (backend-cached), when known.
  final String? address;

  /// Odometer in km (backend converts the vendor's metre `totalDistance`).
  final double? odometerKm;

  /// An admin has corrected [odometerKm] on the dashboard at least once.
  final bool odometerOverridden;

  /// Distance since 00:00 IST, from the position history.
  final double? todayKm;

  /// Fuel level, only when a sensor reports one.
  final double? fuelPct;
  final String? driverName;
  final String? driverPhone;

  /// True only once a confirmed immobilize command is on the device.
  final bool immobilized;

  /// Device battery %, null when unknown or out of range.
  final double? batteryLevel;

  /// Vehicle supply connected; null when the unit doesn't report it.
  final bool? externalPower;

  /// Vehicle supply voltage in volts (e.g. 12.8, or ~25 on 24 V trucks),
  /// null without a reading. Shown raw: no Good/Low judgement, since the
  /// fleet mixes 12 V and 24 V systems.
  final double? externalVoltage;

  /// Roadcast's own state: `In_Motion`, `Stop` or `Dormant`.
  final String? vendorStatus;

  /// When the device generated its latest packet.
  final DateTime? deviceTime;

  /// Whether the latest fix is a valid GPS fix.
  final bool? gpsValid;

  /// An admin replaced the vendor's tracker name ([deviceName]) / SIM
  /// number ([simPhone]) via `PATCH …/override`; the values here are
  /// already the corrected ones.
  final bool nameOverridden;
  final bool phoneOverridden;

  /// Where the vehicle is parked right now. Only the single-device
  /// endpoints send it (never the fleet list), and only while idle.
  final CurrentStop? currentStop;

  String get id => imei.isNotEmpty ? imei : (deviceId ?? deviceName);

  /// Primary label: the linked truck's number, else the tracker name.
  String get title => registration != null
      ? prettyPlate(registration!)
      : (deviceName.isNotEmpty ? deviceName : imei);

  bool get isLinked => registration != null;

  /// Most recent moment we heard from the device.
  DateTime? get lastActivity => lastUpdate ?? fixTime ?? lastSeenAt;

  TrackedVehicle copyWith({
    String? registration,
    bool clearRegistration = false,
    String? deviceName,
    String? simPhone,
    bool? nameOverridden,
    bool? phoneOverridden,
  }) => TrackedVehicle(
    deviceId: deviceId,
    imei: imei,
    deviceName: deviceName ?? this.deviceName,
    registration: clearRegistration
        ? null
        : (registration ?? this.registration),
    truckId: clearRegistration ? null : truckId,
    deviceType: deviceType,
    simPhone: simPhone ?? this.simPhone,
    rawStatus: rawStatus,
    speed: speed,
    course: course,
    ignition: ignition,
    alarm: alarm,
    fixTime: fixTime,
    lastUpdate: lastUpdate,
    cached: cached,
    lastSeenAt: lastSeenAt,
    position: position,
    status: status,
    demo: demo,
    address: address,
    odometerKm: odometerKm,
    odometerOverridden: odometerOverridden,
    todayKm: todayKm,
    fuelPct: fuelPct,
    driverName: driverName,
    driverPhone: driverPhone,
    immobilized: immobilized,
    batteryLevel: batteryLevel,
    externalPower: externalPower,
    externalVoltage: externalVoltage,
    vendorStatus: vendorStatus,
    deviceTime: deviceTime,
    gpsValid: gpsValid,
    nameOverridden: nameOverridden ?? this.nameOverridden,
    phoneOverridden: phoneOverridden ?? this.phoneOverridden,
    currentStop: currentStop,
  );
}

/// The backend's `currentStop`: where an idle vehicle is parked and since
/// when. [since] is the start of the unbroken idle run the backend saw;
/// [duration] is its honest length, which can be zero when the tracker
/// keeps repeating a frozen fix time while parked, so don't read zero as
/// "just stopped".
class CurrentStop {
  const CurrentStop({this.address, this.position, this.since, this.duration});

  final String? address;
  final LatLng? position;
  final DateTime? since;
  final Duration? duration;

  static CurrentStop? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final lat = _d(raw['lat']), lng = _d(raw['lng']);
    final secs = _d(raw['durationSec']);
    final stop = CurrentStop(
      address: _s(raw['address']),
      position: lat != null && lng != null && !(lat == 0 && lng == 0)
          ? LatLng(lat, lng)
          : null,
      since: _t(raw['since']),
      duration: secs == null || secs < 0
          ? null
          : Duration(seconds: secs.round()),
    );
    return stop.address == null && stop.position == null && stop.since == null
        ? null
        : stop;
  }
}

/// Extract the device list from any of the response shapes the backend uses.
List<TrackedVehicle> parseDevices(Map<String, dynamic> res) {
  final data = res['data'];
  final list =
      (data is Map ? data['devices'] : null) ??
      res['devices'] ??
      (data is List ? data : null) ??
      const [];
  return [
    for (final x in list as List)
      if (x is Map) TrackedVehicle.fromJson(x.cast<String, dynamic>()),
  ];
}

TrackedVehicle? parseDevice(Map<String, dynamic> res) {
  final data = res['data'];
  final raw = (data is Map ? (data['device'] ?? data) : null) ?? res['device'];
  if (raw is List) {
    for (final x in raw) {
      if (x is Map) return TrackedVehicle.fromJson(x.cast<String, dynamic>());
    }
    return null;
  }
  return raw is Map
      ? TrackedVehicle.fromJson(raw.cast<String, dynamic>())
      : null;
}

/// "MH12AB1234" → "MH12 AB 1234" (display only; the API gets the raw form).
String prettyPlate(String reg) {
  final r = reg.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  final m = RegExp(r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{1,4})$').firstMatch(r);
  if (m == null) return reg;
  return ['${m[1]}${m[2]}', if (m[3]!.isNotEmpty) m[3], m[4]].join(' ');
}

/// "Just now", "4m ago", "2h ago", "3d ago".
String timeAgo(DateTime? t) {
  if (t == null) return '—';
  final d = DateTime.now().difference(t.toLocal());
  if (d.inSeconds < 45) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// "4m", "2h 10m", "3d 4h" — time since [t].
String since(DateTime? t) {
  if (t == null) return '—';
  final m = DateTime.now().difference(t.toLocal()).inMinutes.clamp(0, 1 << 30);
  if (m < 60) return '${m}m';
  final h = m ~/ 60;
  if (h < 24) return m % 60 == 0 ? '${h}h' : '${h}h ${m % 60}m';
  return '${h ~/ 24}d ${h % 24}h';
}

String formatDateTime(DateTime? t) {
  if (t == null) return '—';
  final l = t.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final mm = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${months[l.month - 1]}, $h:$mm ${l.hour >= 12 ? 'PM' : 'AM'}';
}

String compass(double? deg) {
  if (deg == null) return '—';
  const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  return dirs[((deg % 360) / 45).round() % 8];
}

double? _d(Object? v) =>
    v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

bool? _b(Object? v) {
  if (v == null) return null;
  if (v is bool) return v;
  final s = '$v'.toLowerCase();
  if (s == 'true' || s == '1' || s == 'on' || s == 'yes') return true;
  if (s == 'false' || s == '0' || s == 'off' || s == 'no') return false;
  return null;
}

String? _s(Object? v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty || s.toLowerCase() == 'null') ? null : s;
}

DateTime? _t(Object? v) {
  final s = v?.toString();
  return (s == null || s.isEmpty) ? null : DateTime.tryParse(s);
}

/// "30-11-2026 21:28:05" — the stamp format used on cards and headers.
String formatStamp(DateTime? t, {bool seconds = true}) {
  if (t == null) return '—';
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}-${two(l.month)}-${l.year} '
      '${two(l.hour)}:${two(l.minute)}${seconds ? ':${two(l.second)}' : ''}';
}

/// Where a vehicle is, in words: the demo area name, the backend's
/// address, else the phone's own reverse-geocoded address. Coordinates
/// show only until that lookup resolves (wrap the label in a
/// `ListenableBuilder` on [geoAddress] so it redraws then).
String placeLabel(TrackedVehicle v, LatLng? pos, String? area) {
  if (area != null) return area;
  if (v.address != null) return v.address!;
  if (pos == null) return 'No position reported yet';
  final local = geoAddress.lookup(pos);
  if (local != null) return local;
  return '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
}
