import 'package:latlong2/latlong.dart';

import '../fleet.dart' show VehicleStatus, Vehicle;
import '../json_read.dart';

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
    this.todayKm,
    this.fuelPct,
    this.driverName,
    this.driverPhone,
    this.immobilized = false,
    this.batteryLevel,
    this.externalPower,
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
      odometerKm: x.dbl(['odometer', 'odometerKm', 'odometer_km']),
      todayKm: x.dbl(['todayKm', 'today_km']),
      fuelPct: x.dbl(['fuelPct', 'fuel_pct']),
      driverName: driver.str(['name']) ?? x.str(['driverName']),
      driverPhone: driver.str(['phone']) ?? x.str(['driverPhone']),
      immobilized: x.boolean(['immobilized']) ?? false,
      batteryLevel: x.dbl(['batteryLevel', 'battery_level']),
      externalPower: x.boolean(['external_power', 'externalPower']),
    );
  }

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

  /// Vendor `totalDistance` as the backend reports it.
  final double? odometerKm;

  /// Distance since 00:00 IST, from the position history.
  final double? todayKm;

  /// Fuel level, only when a sensor reports one.
  final double? fuelPct;
  final String? driverName;
  final String? driverPhone;

  /// True only once a confirmed immobilize command is on the device.
  final bool immobilized;
  final double? batteryLevel;
  final bool? externalPower;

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
  }) => TrackedVehicle(
    deviceId: deviceId,
    imei: imei,
    deviceName: deviceName,
    registration: clearRegistration
        ? null
        : (registration ?? this.registration),
    truckId: clearRegistration ? null : truckId,
    deviceType: deviceType,
    simPhone: simPhone,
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
    todayKm: todayKm,
    fuelPct: fuelPct,
    driverName: driverName,
    driverPhone: driverPhone,
    immobilized: immobilized,
    batteryLevel: batteryLevel,
    externalPower: externalPower,
  );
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
/// address, else coordinates.
String placeLabel(TrackedVehicle v, LatLng? pos, String? area) {
  if (area != null) return area;
  if (v.address != null) return v.address!;
  if (pos == null) return 'No position reported yet';
  return '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
}
