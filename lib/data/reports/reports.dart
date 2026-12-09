import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:latlong2/latlong.dart';

import '../auth/auth_controller.dart';
import '../fleet.dart';
import '../json_read.dart';
import '../tracking/fleet_source.dart';
import '../tracking/tracked_vehicle.dart';

// ─── Models ──────────────────────────────────────────────────────────────

class DateTimeRange2 {
  const DateTimeRange2(this.from, this.to);

  final DateTime from;
  final DateTime to;

  /// Today 00:00 → now.
  factory DateTimeRange2.today() {
    final n = DateTime.now();
    return DateTimeRange2(DateTime(n.year, n.month, n.day), n);
  }

  Duration get span => to.difference(from);
}

/// Travel Summary row (one vehicle over the range) or one day of it.
class TravelRow {
  const TravelRow({
    required this.vehicle,
    required this.company,
    required this.km,
    required this.running,
    required this.idle,
    required this.stop,
    required this.inactive,
    required this.startOdo,
    required this.endOdo,
    required this.startLocation,
    required this.endLocation,
    required this.avgSpeed,
    required this.maxSpeed,
    required this.alerts,
    this.date,
    this.id,
  });

  final String vehicle;
  final String? id;
  final String company;
  final double km;
  final Duration running, idle, stop, inactive;
  final int startOdo, endOdo;
  final String startLocation, endLocation;
  final int avgSpeed, maxSpeed, alerts;

  /// Set on the per-day rows of the detail page.
  final DateTime? date;
}

class TripRow {
  const TripRow({
    required this.vehicle,
    required this.id,
    required this.trips,
    required this.km,
    required this.running,
    required this.idle,
    required this.stop,
    required this.avgSpeed,
    required this.maxSpeed,
    required this.overSpeed,
    required this.alerts,
    required this.driver,
  });

  final String vehicle;
  final String id;
  final int trips;
  final double km;
  final Duration running, idle;

  /// Null when the backend doesn't report it (its trip summary has no
  /// stop time), so the card shows "--" rather than a made-up 00:00:00.
  final Duration? stop;
  final int avgSpeed, maxSpeed, overSpeed, alerts;
  final String driver;
}

class Trip {
  const Trip({
    required this.no,
    required this.driver,
    required this.start,
    required this.end,
    required this.startOdo,
    required this.endOdo,
    required this.startLocation,
    required this.endLocation,
    required this.running,
    required this.idle,
    required this.stop,
    required this.km,
    required this.avgSpeed,
    required this.maxSpeed,
    required this.alerts,
    required this.overSpeed,
  });

  final int no;
  final String driver;
  final DateTime start, end;
  final int startOdo, endOdo;
  final String startLocation, endLocation;
  final Duration running, idle, stop;
  final double km;
  final int avgSpeed, maxSpeed, alerts, overSpeed;
}

class StoppageRow {
  const StoppageRow({
    required this.vehicle,
    required this.id,
    required this.company,
    required this.stop,
    required this.running,
    required this.idle,
    required this.avgSpeed,
    required this.maxSpeed,
    required this.km,
    required this.totalStops,
  });

  final String vehicle;
  final String id;
  final String company;
  final Duration stop, running, idle;
  final int avgSpeed, maxSpeed, totalStops;
  final double km;
}

class Stop {
  const Stop({
    required this.index,
    required this.location,
    required this.duration,
    required this.arrival,
    required this.departure,
    required this.alerts,
    required this.km,
    required this.running,
  });

  /// 0 is the starting point (flag); 1… are numbered stops.
  final int index;
  final String location;
  final Duration duration;
  final DateTime arrival, departure;
  final int alerts;
  final double km;
  final Duration running;
}

class DistanceRow {
  const DistanceRow({required this.vehicle, required this.km});

  final String vehicle;
  final double km;
}

class PortStat {
  const PortStat({
    required this.port,
    required this.openCount,
    required this.openFor,
    required this.closeCount,
    required this.closeFor,
  });

  final String port;
  final int openCount, closeCount;
  final Duration openFor, closeFor;
}

class PortSummary {
  const PortSummary({
    required this.vehicle,
    required this.id,
    required this.ports,
  });

  final String vehicle;
  final String id;
  final List<PortStat> ports;
}

class PortEvent {
  const PortEvent({
    required this.on,
    required this.duration,
    required this.fromLocation,
    required this.from,
    required this.toLocation,
    required this.to,
  });

  final bool on;
  final Duration duration;
  final String fromLocation, toLocation;
  final DateTime from, to;
}

class AlertItem {
  const AlertItem({
    this.id,
    required this.vehicle,
    required this.type,
    required this.at,
    required this.location,
    this.kind = '',
  });

  /// Device IMEI, when the backend sends it.
  final String? id;
  final String vehicle;

  /// Readable label, e.g. "Harsh Braking".
  final String type;
  final DateTime at;
  final String location;

  /// Raw backend type, e.g. `harsh_braking`; drives the icon and colour.
  final String kind;
}

class Announcement {
  const Announcement({
    required this.title,
    required this.body,
    required this.at,
  });

  final String title;
  final String body;
  final DateTime at;
}

enum ExpiryStatus {
  active('Active'),
  soon('Soon Expired'),
  expired('Expired'),
  inactive('Inactive license');

  const ExpiryStatus(this.label);
  final String label;
}

class ExpiryRow {
  const ExpiryRow({
    required this.vehicle,
    required this.expires,
    required this.status,
  });

  final String vehicle;

  /// Null when no expiry date has been set for the vehicle.
  final DateTime? expires;
  final ExpiryStatus status;
}

class PlaybackPoint {
  const PlaybackPoint(this.pos, this.at, this.speed, this.heading, this.km);

  final LatLng pos;
  final DateTime at;
  final int speed;
  final double heading;

  /// Cumulative distance from the start.
  final double km;
}

class PlaybackData {
  const PlaybackData({
    required this.points,
    required this.stops,
    required this.trips,
    required this.km,
    required this.alerts,
  });

  final List<PlaybackPoint> points;

  /// Numbered stop markers with how long the vehicle stood there.
  final List<(LatLng, Duration)> stops;
  final int trips;
  final double km;
  final int alerts;

  static const empty = PlaybackData(
    points: [],
    stops: [],
    trips: 0,
    km: 0,
    alerts: 0,
  );
}

// ─── Source ──────────────────────────────────────────────────────────────

/// History, reports and account data that the live position feed doesn't
/// carry. The live implementation reads the backend's own position history
/// (`gps_position_history` / `gps_alerts`, filled by its GPS poller).
abstract class ReportSource {
  Future<List<TravelRow>> travel(DateTimeRange2 r);
  Future<List<TravelRow>> travelDays(String id, DateTimeRange2 r);
  Future<List<TripRow>> trips(DateTimeRange2 r);
  Future<List<Trip>> tripList(String id, DateTimeRange2 r);
  Future<List<StoppageRow>> stoppage(DateTimeRange2 r);
  Future<List<Stop>> stops(String id, DateTimeRange2 r);
  Future<List<DistanceRow>> distance(DateTimeRange2 r);
  Future<List<PortSummary>> ports(DateTime day);
  Future<List<PortEvent>> portEvents(String id, String port, DateTime day);
  Future<List<AlertItem>> alerts(DateTime day);
  Future<List<Announcement>> announcements();
  Future<List<ExpiryRow>> expiry();
  Future<PlaybackData> playback(String id, DateTimeRange2 r);

  /// Throws [ApiException] (e.g. wrong old password) or [UnsupportedError].
  Future<void> changePassword(String oldPassword, String newPassword);

  /// Ask the backend to cut ([on]) or restore the engine through the GPS
  /// vendor. Throws [ApiException]: 501 while the vendor command is switched
  /// off server-side (the engine is then untouched), 403 for non-admin/staff.
  Future<ImmobilizeResult> immobilize(String id, {required bool on});

  /// Every past immobilize attempt for [id], newest first.
  Future<List<ImmobilizeCommand>> immobilizeHistory(String id);

  /// Today's counters for the detail sheet, from the position history and
  /// today's travel row; null when there is nothing to work from (demo).
  Future<VehicleToday?> today(String id);
}

/// What the detail sheet shows beyond the live fix: since when the vehicle
/// is in its current state, its last stop, and today's totals.
class VehicleToday {
  const VehicleToday({
    this.statusSince,
    this.atStop = false,
    this.atStopFor,
    this.sinceStopKm,
    this.sinceStopFor,
    this.running,
    this.parked,
    this.km,
  });

  /// Start of the current moving / idle / stopped run.
  final DateTime? statusSince;

  /// Parked at a stop right now (the latest stop hasn't ended).
  final bool atStop;
  final Duration? atStopFor;

  /// Driven since the last stop ended (0 while at a stop).
  final double? sinceStopKm;
  final Duration? sinceStopFor;

  /// Since 00:00 IST.
  final Duration? running, parked;
  final double? km;
}

class ImmobilizeCommand {
  const ImmobilizeCommand({
    required this.on,
    required this.status,
    required this.at,
    this.note,
  });

  final bool on;

  /// `pending`, `sent`, `confirmed` or `failed`.
  final String status;
  final DateTime? at;
  final String? note;

  /// Sent to the vendor but not yet confirmed by the device.
  bool get isPending => status == 'pending' || status == 'sent';
  bool get isConfirmed => status == 'confirmed';
}

/// What the backend said about a command it accepted.
class ImmobilizeResult {
  const ImmobilizeResult({required this.status, this.message});

  /// `sent` (vendor accepted, device not confirmed yet) or `confirmed`.
  final String status;
  final String? message;
}

/// The vehicle's immobilize state given its latest command: a confirmed
/// command wins over the (possibly older) device-list flag.
bool immobilizedNow(bool listFlag, ImmobilizeCommand? latest) =>
    latest != null && latest.isConfirmed ? latest.on : listFlag;

ReportSource get reports => fleetSource.isDemo ? _demo : const _LiveReports();

final _demo = _DemoReports();

/// Reads the backend's reporting endpoints (all scoped server-side to the
/// devices this account was granted).
class _LiveReports implements ReportSource {
  const _LiveReports();

  // ─── Plumbing ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _get(String path, [Map<String, dynamic>? q]) =>
      auth.authorized((t) => api.getJson(t, path, query: q));

  static Map<String, dynamic> _range(DateTimeRange2 r) => {
    'from': isoParam(r.from),
    'to': isoParam(r.to),
  };

  static String _enc(String id) => Uri.encodeComponent(id);

  // ─── Reports ───────────────────────────────────────────────────────────

  @override
  Future<List<TravelRow>> travel(DateTimeRange2 r) async {
    final res = await _get('/api/tracking/reports/travel', _range(r));
    return [
      for (final j in listOf(res, ['vehicles', 'rows', 'items'])) travelRow(j),
    ];
  }

  @override
  Future<List<TravelRow>> travelDays(String id, DateTimeRange2 r) async {
    final res = await _get(
      '/api/tracking/reports/travel/${_enc(id)}/days',
      _range(r),
    );
    return [
      for (final j in listOf(res, ['days', 'rows', 'items']))
        travelRow(j, fallbackId: id),
    ];
  }

  @override
  Future<List<TripRow>> trips(DateTimeRange2 r) async {
    final res = await _get('/api/tracking/reports/trips', _range(r));
    return [
      for (final j in listOf(res, ['vehicles', 'rows', 'items'])) tripRow(j),
    ];
  }

  @override
  Future<List<Trip>> tripList(String id, DateTimeRange2 r) async {
    final res = await _get(
      '/api/tracking/reports/trips/${_enc(id)}',
      _range(r),
    );
    final list = listOf(res, ['trips', 'rows', 'items']);
    return [
      for (var i = 0; i < list.length; i++)
        trip(list[i], i + 1, fallbackId: id),
    ];
  }

  @override
  Future<List<StoppageRow>> stoppage(DateTimeRange2 r) async {
    final res = await _get('/api/tracking/reports/stoppage', _range(r));
    return [
      for (final j in listOf(res, ['vehicles', 'rows', 'items']))
        stoppageRow(j),
    ];
  }

  @override
  Future<List<Stop>> stops(String id, DateTimeRange2 r) async {
    final res = await _get(
      '/api/tracking/reports/stoppage/${_enc(id)}',
      _range(r),
    );
    final list = listOf(res, ['stops', 'rows', 'items']);
    return [for (var i = 0; i < list.length; i++) stop(list[i], i)];
  }

  @override
  Future<List<DistanceRow>> distance(DateTimeRange2 r) async {
    final res = await _get('/api/tracking/reports/distance', _range(r));
    return [
      for (final j in listOf(res, ['vehicles', 'rows', 'items']))
        DistanceRow(
          vehicle: vehicleLabel(j),
          km:
              j.dbl(['total_km', 'totalKm', 'km', 'distance_km', 'distance']) ??
              0,
        ),
    ];
  }

  @override
  Future<List<PortSummary>> ports(DateTime day) async {
    final res = await _get('/api/tracking/reports/ports', {
      'date': dayParam(day),
    });
    return [
      for (final j in listOf(res, ['vehicles', 'rows', 'items']))
        portSummary(j),
    ];
  }

  @override
  Future<List<PortEvent>> portEvents(
    String id,
    String port,
    DateTime day,
  ) async {
    final apiPort = portParam(port);
    // Only IGN and Power are recorded in the position history.
    if (apiPort == null) return const [];
    final res = await _get('/api/tracking/reports/ports/${_enc(id)}', {
      'date': dayParam(day),
      'port': apiPort,
    });
    return [
      for (final j in listOf(res, ['events', 'intervals', 'rows', 'items']))
        portEvent(j),
    ];
  }

  // ─── Alerts, playback, account ─────────────────────────────────────────

  @override
  Future<List<AlertItem>> alerts(DateTime day) async {
    final res = await _get('/api/tracking/alerts', {'date': dayParam(day)});
    final list = [
      for (final j in listOf(res, ['alerts', 'rows', 'items'])) alertItem(j),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  @override
  Future<List<Announcement>> announcements() async {
    final res = await _get('/api/announcements');
    final list = [
      for (final j in listOf(res, ['announcements', 'items', 'rows']))
        Announcement(
          title: j.str(['title']) ?? '',
          body: j.str(['body', 'message', 'text']) ?? '',
          at:
              j.time(['created_at', 'published_at', 'publishedAt', 'date']) ??
              DateTime.now(),
        ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  @override
  Future<List<ExpiryRow>> expiry() async {
    final res = await _get('/api/tracking/expiry');
    return [
      for (final j in listOf(res, ['devices', 'vehicles', 'rows', 'items']))
        expiryRow(j),
    ];
  }

  @override
  Future<PlaybackData> playback(String id, DateTimeRange2 r) async {
    // ~1 point per 10 s is plenty for the map; long ranges thin further.
    final hours = r.span.inHours;
    final interval = hours <= 24 ? 10 : (hours <= 72 ? 30 : 60);
    final res = await auth.authorized(
      (t) => api.history(
        t,
        id,
        from: isoParam(r.from),
        to: isoParam(r.to),
        intervalSec: interval,
      ),
    );
    return playbackData(res);
  }

  @override
  Future<void> changePassword(String o, String n) => auth.changePassword(o, n);

  @override
  Future<ImmobilizeResult> immobilize(String id, {required bool on}) async {
    final res = await auth.authorized((t) => api.immobilize(t, id, on: on));
    return immobilizeResult(res);
  }

  @override
  Future<VehicleToday?> today(String id) async {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final results = await Future.wait([
      auth.authorized(
        (t) => api.history(
          t,
          id,
          from: isoParam(now.subtract(const Duration(hours: 48))),
          to: isoParam(now),
          intervalSec: 60,
        ),
      ),
      _get('/api/tracking/reports/travel/${_enc(id)}/days', {
        'from': isoParam(midnight),
        'to': isoParam(now),
      }),
    ]);
    return vehicleToday(results[0], results[1], now: now);
  }

  @override
  Future<List<ImmobilizeCommand>> immobilizeHistory(String id) async {
    final res = await _get(
      '/api/tracking/devices/${_enc(id)}/immobilize/history',
    );
    final list = [
      for (final j in listOf(res, ['history', 'commands', 'items', 'rows']))
        ImmobilizeCommand(
          on: (j.str(['action']) ?? 'on') == 'on',
          status: (j.str(['status']) ?? 'failed').toLowerCase(),
          at: j.time(['sent_at', 'created_at', 'requested_at', 'at']),
          note: j.str(['note', 'message', 'error']),
        ),
    ];
    list.sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
    return list;
  }
}

// ─── Response mapping (lenient: snake_case or camelCase) ─────────────────

/// Builds [VehicleToday] from `/devices/{imei}/history` (a window reaching
/// back past today, so a vehicle parked since yesterday gets the right
/// "since") and today's `/reports/travel/{imei}/days` row.
@visibleForTesting
VehicleToday vehicleToday(
  Map<String, dynamic> history,
  Map<String, dynamic>? travelDays, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final d = objOf(history);
  final pts = [
    for (final p in d.list(['points', 'positions']))
      if (p.time(['time', 'recorded_at', 'at']) != null &&
          p.dbl(['lat', 'latitude']) != null &&
          p.dbl(['lng', 'longitude']) != null)
        p,
  ];
  DateTime tOf(J p) => p.time(['time', 'recorded_at', 'at'])!;
  LatLng posOf(J p) =>
      LatLng(p.dbl(['lat', 'latitude'])!, p.dbl(['lng', 'longitude'])!);
  String state(J p) {
    if ((p.dbl(['speed']) ?? 0) >= 3) return 'move';
    return p.boolean(['ignition']) == true ? 'idle' : 'stop';
  }

  // Since when: walk back while the state matches the latest point's.
  DateTime? since;
  if (pts.isNotEmpty) {
    final cur = state(pts.last);
    var i = pts.length - 1;
    while (i > 0 && state(pts[i - 1]) == cur) {
      i--;
    }
    since = tOf(pts[i]);
  }

  // Last stop (the backend's own, ≥ 2 min) and what happened after it.
  DateTime? stopFrom, stopTo;
  for (final s in d.list(['stops'])) {
    final a = s.time(['arrival', 'start', 'from']);
    if (a == null) continue;
    var b = s.time(['departure', 'end', 'to']);
    b ??= a.add(s.secs(['duration']));
    if (stopFrom == null || a.isAfter(stopFrom)) {
      stopFrom = a;
      stopTo = b;
    }
  }
  final last = pts.isEmpty ? null : tOf(pts.last);
  final atStop =
      stopTo != null &&
      last != null &&
      !stopTo.isBefore(last.subtract(const Duration(minutes: 1)));
  double? km;
  if (stopTo != null && !atStop) {
    const dist = Distance();
    km = 0;
    LatLng? prev;
    for (final p in pts) {
      if (tOf(p).isBefore(stopTo)) continue;
      final pos = posOf(p);
      if (prev != null) km = km! + dist.as(LengthUnit.Meter, prev, pos) / 1000;
      prev = pos;
    }
  }

  final day = travelDays == null
      ? null
      : (listOf(travelDays, ['days', 'rows', 'items']).lastOrNull);
  return VehicleToday(
    statusSince: since,
    atStop: atStop,
    atStopFor: atStop ? at.difference(stopFrom!) : Duration.zero,
    sinceStopKm: atStop ? 0 : km,
    sinceStopFor: atStop || stopTo == null
        ? Duration.zero
        : at.difference(stopTo),
    running: day?.secs(['running']),
    parked: day == null ? null : day.secs(['stop']) + day.secs(['idle']),
    km: day?.dbl(['km']),
  );
}

/// `from`/`to` query value: ISO-8601 (UTC, so the offset is explicit).
String isoParam(DateTime t) => t.toUtc().toIso8601String();

/// `date` query value: `YYYY-MM-DD` of the local (IST) day.
String dayParam(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String? _imeiOf(J j) => j.str(['imei', 'device_imei', 'deviceImei']);

/// The plate (or tracker name / IMEI) to show for a report row.
@visibleForTesting
String vehicleLabel(J j, {String? fallbackId}) {
  final reg = j.str([
    'truckRegistration',
    'truck_registration',
    'registration',
  ]);
  if (reg != null) return prettyPlate(reg);
  final imei = _imeiOf(j) ?? fallbackId;
  final known = imei == null ? null : _known(imei);
  if (known != null) return known.title;
  return j.str(['name', 'device_name', 'vehicle']) ?? imei ?? '—';
}

TrackedVehicle? _known(String imei) {
  try {
    return fleetSource.byId(imei);
  } catch (_) {
    return null; // No fleet started (tests).
  }
}

String _place(
  J j,
  List<String> addressKeys,
  List<String> lat,
  List<String> lng,
) {
  // The backend nests places: `location: { address, lat, lng }`.
  for (final k in addressKeys) {
    final v = j.any([k]);
    if (v is Map) {
      return _place(J(v), const ['address'], const ['lat', 'latitude'], const [
        'lng',
        'longitude',
      ]);
    }
  }
  final a = j.str(addressKeys);
  if (a != null) return a;
  final la = j.dbl(lat), lo = j.dbl(lng);
  if (la == null || lo == null) return '—';
  return '${la.toStringAsFixed(5)}, ${lo.toStringAsFixed(5)}';
}

int _odo(J j, List<String> keys) => (j.dbl(keys) ?? 0).round();

@visibleForTesting
TravelRow travelRow(J j, {String? fallbackId}) {
  final start = j.obj(['start']), end = j.obj(['end']);
  return TravelRow(
    vehicle: vehicleLabel(j, fallbackId: fallbackId),
    id: _imeiOf(j) ?? fallbackId,
    company: j.str(['company', 'company_name']) ?? '',
    km: j.dbl(['km', 'distance_km', 'total_km']) ?? 0,
    running: j.secs(['running', 'running_time']),
    idle: j.secs(['idle', 'idle_time']),
    stop: j.secs(['stop', 'stop_time', 'stopped']),
    inactive: j.secs(['inactive', 'inactive_time']),
    startOdo:
        _odo(j, ['start_odometer', 'start_odometer_km', 'startOdo']) +
        _odo(start, ['odometer', 'odometer_km']),
    endOdo:
        _odo(j, ['end_odometer', 'end_odometer_km', 'endOdo']) +
        _odo(end, ['odometer', 'odometer_km']),
    startLocation: !start.isEmpty
        ? _place(start, ['address', 'location'], ['lat', 'latitude'], [
            'lng',
            'longitude',
          ])
        : _place(
            j,
            ['start_address', 'start_location'],
            ['start_lat', 'start_latitude'],
            ['start_lng', 'start_longitude'],
          ),
    endLocation: !end.isEmpty
        ? _place(end, ['address', 'location'], ['lat', 'latitude'], [
            'lng',
            'longitude',
          ])
        : _place(
            j,
            ['end_address', 'end_location'],
            ['end_lat', 'end_latitude'],
            ['end_lng', 'end_longitude'],
          ),
    avgSpeed: j.integer(['avg_speed', 'average_speed', 'avgSpeed']) ?? 0,
    maxSpeed: j.integer(['max_speed', 'maxSpeed']) ?? 0,
    alerts: j.integer(['alerts', 'alert_count', 'alerts_count']) ?? 0,
    date: j.time(['date', 'day']),
  );
}

@visibleForTesting
TripRow tripRow(J j) {
  final imei = _imeiOf(j) ?? '';
  final v = _known(imei);
  return TripRow(
    vehicle: vehicleLabel(j),
    id: imei,
    trips: j.integer(['trips', 'trip_count', 'trips_count']) ?? 0,
    km: j.dbl(['km', 'distance_km', 'total_km']) ?? 0,
    running: j.secs(['running', 'running_time']),
    idle: j.secs(['idle', 'idle_time']),
    stop:
        j.any(const [
              'stop_sec',
              'stop_secs',
              'stop_seconds',
              'stop',
              'stop_time',
            ]) ==
            null
        ? null
        : j.secs(['stop', 'stop_time']),
    avgSpeed: j.integer(['avg_speed', 'average_speed']) ?? 0,
    maxSpeed: j.integer(['max_speed']) ?? 0,
    overSpeed: j.integer(['overspeed', 'over_speed', 'overspeed_count']) ?? 0,
    alerts: j.integer(['alerts', 'alert_count', 'alerts_count']) ?? 0,
    driver:
        j.str(['driver_name', 'driverName']) ??
        j.obj(['driver']).str(['name']) ??
        (v == null ? null : driverOf(v)) ??
        '',
  );
}

@visibleForTesting
Trip trip(J j, int n, {String? fallbackId}) {
  final v = fallbackId == null ? null : _known(fallbackId);
  final start = j.obj(['start']), end = j.obj(['end']);
  final startAt =
      j.time(['start_time', 'started_at', 'start_at', 'from', 'start']) ??
      start.time(['time', 'at', 'recorded_at']) ??
      DateTime.now();
  final endAt =
      j.time(['end_time', 'ended_at', 'end_at', 'to', 'end']) ??
      end.time(['time', 'at', 'recorded_at']) ??
      startAt;
  return Trip(
    no: j.integer(['no', 'trip_no', 'index']) ?? n,
    driver:
        j.str(['driver_name', 'driverName']) ??
        j.obj(['driver']).str(['name']) ??
        (v == null ? null : driverOf(v)) ??
        'Driver',
    start: startAt,
    end: endAt,
    startOdo:
        _odo(j, ['start_odometer', 'start_odometer_km']) +
        _odo(start, ['odometer', 'odometer_km']),
    endOdo:
        _odo(j, ['end_odometer', 'end_odometer_km']) +
        _odo(end, ['odometer', 'odometer_km']),
    startLocation: start.isEmpty
        ? _place(j, ['start_address', 'start_location'], ['start_lat'], [
            'start_lng',
          ])
        : _place(start, ['address', 'location'], ['lat', 'latitude'], [
            'lng',
            'longitude',
          ]),
    endLocation: end.isEmpty
        ? _place(j, ['end_address', 'end_location'], ['end_lat'], ['end_lng'])
        : _place(end, ['address', 'location'], ['lat', 'latitude'], [
            'lng',
            'longitude',
          ]),
    running: j.secs(['running', 'running_time']),
    idle: j.secs(['idle', 'idle_time']),
    stop: j.secs(['stop', 'stop_time']),
    km: j.dbl(['km', 'distance_km']) ?? 0,
    avgSpeed: j.integer(['avg_speed', 'average_speed']) ?? 0,
    maxSpeed: j.integer(['max_speed']) ?? 0,
    alerts: j.integer(['alerts', 'alert_count', 'alerts_count']) ?? 0,
    overSpeed: j.integer(['overspeed', 'over_speed', 'overspeed_count']) ?? 0,
  );
}

@visibleForTesting
StoppageRow stoppageRow(J j) => StoppageRow(
  vehicle: vehicleLabel(j),
  id: _imeiOf(j) ?? '',
  company: j.str(['company', 'company_name']) ?? '',
  stop: j.secs(['stop', 'stop_time', 'stopped', 'total_stop']),
  running: j.secs(['running', 'running_time']),
  idle: j.secs(['idle', 'idle_time']),
  avgSpeed: j.integer(['avg_speed', 'average_speed']) ?? 0,
  maxSpeed: j.integer(['max_speed']) ?? 0,
  km: j.dbl(['km', 'distance_km']) ?? 0,
  totalStops:
      j.integer(['total_stops', 'stops', 'stop_count', 'stops_count']) ?? 0,
);

@visibleForTesting
Stop stop(J j, int i) {
  final arrival =
      j.time(['arrival', 'arrived_at', 'start', 'start_time', 'from']) ??
      DateTime.now();
  final departure =
      j.time(['departure', 'departed_at', 'end', 'end_time', 'to']) ?? arrival;
  final dur = j.secs(['duration', 'stop', 'stop_time']);
  return Stop(
    index: j.integer(['index', 'no']) ?? i,
    location: _place(j, ['address', 'location'], ['lat', 'latitude'], [
      'lng',
      'longitude',
    ]),
    duration: dur == Duration.zero ? departure.difference(arrival) : dur,
    arrival: arrival,
    departure: departure,
    alerts: j.integer(['alerts', 'alert_count']) ?? 0,
    km: j.dbl(['km', 'distance_km']) ?? 0,
    running: j.secs(['running', 'running_time']),
  );
}

/// App port name → backend `port` param (`IGN` / `Power`), null if the
/// backend doesn't record that port.
@visibleForTesting
String? portParam(String port) => switch (port.toLowerCase()) {
  'ign' || 'ignition' || 'ignition/acc' || 'acc' => 'IGN',
  'power' => 'Power',
  _ => null,
};

String _portLabel(String p) => portParam(p) == 'IGN' ? 'Ignition/ACC' : p;

PortStat _portStat(String name, J s) => PortStat(
  port: _portLabel(name),
  openCount: s.integer(['on_count', 'onCount', 'open_count', 'openCount']) ?? 0,
  openFor: s.secs(['on', 'on_time', 'open', 'open_time', 'on_duration']),
  closeCount:
      s.integer(['off_count', 'offCount', 'close_count', 'closeCount']) ?? 0,
  closeFor: s.secs(['off', 'off_time', 'close', 'close_time', 'off_duration']),
);

@visibleForTesting
PortSummary portSummary(J j) {
  final raw = j.any(['ports']);
  final stats = <PortStat>[];
  if (raw is List) {
    for (final x in raw) {
      if (x is Map) {
        final s = J(x);
        stats.add(_portStat(s.str(['port', 'name']) ?? '?', s));
      }
    }
  } else if (raw is Map) {
    for (final e in raw.entries) {
      stats.add(_portStat('${e.key}', J.of(e.value)));
    }
  } else {
    // Flat: { ign: {...}, power: {...} }.
    for (final name in const ['IGN', 'Power']) {
      final s = j.obj([name]);
      if (!s.isEmpty) stats.add(_portStat(name, s));
    }
  }
  return PortSummary(
    vehicle: vehicleLabel(j),
    id: _imeiOf(j) ?? '',
    ports: stats,
  );
}

@visibleForTesting
PortEvent portEvent(J j) {
  final from =
      j.time(['from', 'start', 'started_at', 'start_time']) ?? DateTime.now();
  final to = j.time(['to', 'end', 'ended_at', 'end_time']) ?? from;
  final dur = j.secs(['duration']);
  final state = j.str(['state', 'status', 'value']);
  return PortEvent(
    on:
        j.boolean(['on', 'is_on']) ??
        (state == null ? true : state.toLowerCase() == 'on'),
    duration: dur == Duration.zero ? to.difference(from) : dur,
    fromLocation: _place(
      j,
      ['from_address', 'start_address', 'from_location', 'start_location'],
      ['from_lat', 'start_lat'],
      ['from_lng', 'start_lng'],
    ),
    from: from,
    toLocation: _place(
      j,
      ['to_address', 'end_address', 'to_location', 'end_location'],
      ['to_lat', 'end_lat'],
      ['to_lng', 'end_lng'],
    ),
    to: to,
  );
}

/// Labels that read better than the type's own words.
const _alertNames = {
  'sos': 'SOS',
  'geofence_in': 'Geofence Entered',
  'geofence_out': 'Geofence Exited',
  'power_off': 'Power Off',
  'power_restored': 'Power Restored',
  'ignition_on': 'Ignition On',
  'ignition_off': 'Ignition Off',
  'door': 'Door Opened',
  'fatigue': 'Driver Fatigue',
  'tamper': 'Device Tampered',
};

/// `power_cut` → "Power Cut"; overspeed carries its speed.
@visibleForTesting
String alertLabel(String type, String? value) {
  final words = _alertNames[type] ?? _titleWords(type);
  if (value == null) return words;
  return switch (type) {
    'overspeed' => '$words (${double.tryParse(value)?.round() ?? value} km/h)',
    'low_battery' => '$words (${double.tryParse(value)?.round() ?? value}%)',
    'sos' => '$words ($value)',
    _ => words,
  };
}

String _titleWords(String type) => type
    .split(RegExp(r'[_\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w == 'sos' ? 'SOS' : w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// Lenient read of the immobilize POST reply
/// (`{ message, data: { status, command_id, ... } }`).
@visibleForTesting
ImmobilizeResult immobilizeResult(Map<String, dynamic> res) {
  final j = J(res);
  final data = j.obj(['data']);
  return ImmobilizeResult(
    status: (data.str(['status']) ?? j.str(['status']) ?? 'sent').toLowerCase(),
    message: j.str(['message']),
  );
}

@visibleForTesting
AlertItem alertItem(J j) {
  final type = (j.str(['type']) ?? 'alert').toLowerCase();
  return AlertItem(
    kind: type,
    id: _imeiOf(j),
    vehicle: vehicleLabel(j),
    type: j.str(['label']) ?? alertLabel(type, j.str(['value'])),
    at: j.time(['occurred_at', 'time', 'at', 'created_at']) ?? DateTime.now(),
    location: _place(j, ['address', 'location'], ['latitude', 'lat'], [
      'longitude',
      'lng',
    ]),
  );
}

@visibleForTesting
ExpiryRow expiryRow(J j) {
  final at = j.time(['expires_at', 'expiresAt', 'expiry', 'gps_expiry_date']);
  final st = (j.str(['status']) ?? '').toLowerCase().replaceAll(' ', '_');
  final now = DateTime.now();
  final status = switch (st) {
    'active' => ExpiryStatus.active,
    'expired' => ExpiryStatus.expired,
    'soon' ||
    'soon_expired' ||
    'expiring' ||
    'expiring_soon' => ExpiryStatus.soon,
    'inactive' || 'unknown' || 'not_set' => ExpiryStatus.inactive,
    _ when at == null => ExpiryStatus.inactive,
    _ when at.isBefore(now) => ExpiryStatus.expired,
    _ when at.difference(now).inDays < 30 => ExpiryStatus.soon,
    _ => ExpiryStatus.active,
  };
  return ExpiryRow(vehicle: vehicleLabel(j), expires: at, status: status);
}

@visibleForTesting
PlaybackData playbackData(Map<String, dynamic> res) {
  final d = objOf(res);
  const dist = Distance();
  final pts = <PlaybackPoint>[];
  var km = 0.0;
  for (final p in d.list(['points', 'positions', 'history'])) {
    final lat = p.dbl(['lat', 'latitude']), lng = p.dbl(['lng', 'longitude']);
    if (lat == null || lng == null || (lat == 0 && lng == 0)) continue;
    final pos = LatLng(lat, lng);
    if (pts.isNotEmpty) {
      km += dist.as(LengthUnit.Meter, pts.last.pos, pos) / 1000;
    }
    pts.add(
      PlaybackPoint(
        pos,
        p.time(['recorded_at', 'time', 'at', 'timestamp']) ?? DateTime.now(),
        p.integer(['speed']) ?? 0,
        p.dbl(['course', 'heading']) ?? 0,
        km,
      ),
    );
  }
  final stops = <(LatLng, Duration)>[];
  for (final s in d.list(['stops'])) {
    final lat = s.dbl(['lat', 'latitude']), lng = s.dbl(['lng', 'longitude']);
    if (lat == null || lng == null) continue;
    var dur = s.secs(['duration']);
    if (dur == Duration.zero) {
      final a = s.time(['arrival', 'start', 'from']);
      final b = s.time(['departure', 'end', 'to']);
      if (a != null && b != null) dur = b.difference(a);
    }
    stops.add((LatLng(lat, lng), dur));
  }
  final totals = d.obj(['totals', 'summary']);
  J pick(List<String> k) => totals.any(k) != null ? totals : d;
  final tripsK = ['trips', 'trip_count', 'trips_count'];
  final kmK = ['km', 'total_km', 'distance_km'];
  final alertsK = ['alerts', 'alert_count', 'alerts_count'];
  final tripsV = pick(tripsK).any(tripsK);
  final alertsV = pick(alertsK).any(alertsK);
  return PlaybackData(
    points: pts,
    stops: stops,
    trips: tripsV is List ? tripsV.length : (pick(tripsK).integer(tripsK) ?? 0),
    km: pick(kmK).dbl(kmK) ?? km,
    alerts: alertsV is List
        ? alertsV.length
        : (pick(alertsK).integer(alertsK) ?? 0),
  );
}

/// Deterministic sample data from the demo fleet, so every screen can be
/// seen populated in demo mode.
class _DemoReports implements ReportSource {
  List<TrackedVehicle> get _vs => fleetSource.vehicles.take(30).toList();

  math.Random _rng(Object seed) => math.Random(seed.hashCode);

  Duration _d(math.Random r, int maxMin) =>
      Duration(seconds: r.nextInt(maxMin * 60));

  String _area(TrackedVehicle v, math.Random r) {
    final d = v.demo;
    if (d == null) return '—';
    return '${d.route.at(r.nextDouble() * d.route.length).area}, ${d.route.name}, Mumbai, Maharashtra';
  }

  TravelRow _travel(TrackedVehicle v, DateTimeRange2 range, {DateTime? day}) {
    final r = _rng('${v.id}${day ?? range.from}');
    final d = v.demo;
    final running = _d(r, 300);
    final idle = _d(r, 40);
    final total = day != null ? const Duration(hours: 24) : range.span;
    var stop = total - running - idle;
    if (stop.isNegative) stop = Duration.zero;
    final km = running.inMinutes * (25 + r.nextInt(20)) / 60;
    final odo = (d?.odometerKm ?? 100000) - r.nextInt(400);
    return TravelRow(
      vehicle: v.title,
      id: v.id,
      company: 'GADIDOST LOGISTICS',
      km: double.parse(km.toStringAsFixed(2)),
      running: running,
      idle: idle,
      stop: stop,
      inactive: Duration.zero,
      startOdo: odo,
      endOdo: odo + km.round(),
      startLocation: _area(v, r),
      endLocation: _area(v, r),
      avgSpeed: 25 + r.nextInt(20),
      maxSpeed: 55 + r.nextInt(35),
      alerts: r.nextInt(3),
      date: day,
    );
  }

  Future<T> _wait<T>(T v) =>
      Future.delayed(const Duration(milliseconds: 350), () => v);

  @override
  Future<List<TravelRow>> travel(DateTimeRange2 r) =>
      _wait([for (final v in _vs) _travel(v, r)]);

  @override
  Future<List<TravelRow>> travelDays(String id, DateTimeRange2 r) {
    final v = fleetSource.byId(id);
    if (v == null) return _wait(const []);
    final days = <TravelRow>[];
    var d = DateTime(r.from.year, r.from.month, r.from.day);
    while (!d.isAfter(r.to)) {
      days.add(_travel(v, r, day: d));
      d = d.add(const Duration(days: 1));
    }
    return _wait(days);
  }

  @override
  Future<List<TripRow>> trips(DateTimeRange2 range) => _wait([
    for (final v in _vs)
      () {
        final t = _travel(v, range);
        final r = _rng('trip${v.id}');
        return TripRow(
          vehicle: v.title,
          id: v.id,
          trips: 1 + r.nextInt(5),
          km: t.km,
          running: t.running,
          idle: t.idle,
          stop: t.stop,
          avgSpeed: t.avgSpeed,
          maxSpeed: t.maxSpeed,
          overSpeed: r.nextInt(2),
          alerts: t.alerts,
          driver: v.demo?.driver ?? '',
        );
      }(),
  ]);

  @override
  Future<List<Trip>> tripList(String id, DateTimeRange2 range) {
    final v = fleetSource.byId(id);
    if (v == null) return _wait(const []);
    final r = _rng('trips$id');
    final n = 1 + r.nextInt(5);
    var t = range.from.add(Duration(minutes: 300 + r.nextInt(120)));
    var odo = (v.demo?.odometerKm ?? 100000) - 300;
    final out = <Trip>[];
    for (var i = 1; i <= n; i++) {
      final running = Duration(minutes: 20 + r.nextInt(70));
      final idle = Duration(minutes: r.nextInt(10));
      final stop = Duration(minutes: 30 + r.nextInt(200));
      final km = running.inMinutes * (30 + r.nextInt(20)) / 60;
      final end = t.add(running + idle);
      out.add(
        Trip(
          no: i,
          driver: v.demo?.driver ?? 'Driver',
          start: t,
          end: end,
          startOdo: odo,
          endOdo: odo + km.round(),
          startLocation: _area(v, r),
          endLocation: _area(v, r),
          running: running,
          idle: idle,
          stop: stop,
          km: double.parse(km.toStringAsFixed(2)),
          avgSpeed: 30 + r.nextInt(20),
          maxSpeed: 60 + r.nextInt(30),
          alerts: 0,
          overSpeed: 0,
        ),
      );
      odo += km.round();
      t = end.add(stop);
    }
    return _wait(out);
  }

  @override
  Future<List<StoppageRow>> stoppage(DateTimeRange2 range) => _wait([
    for (final v in _vs)
      () {
        final t = _travel(v, range);
        return StoppageRow(
          vehicle: v.title,
          id: v.id,
          company: t.company,
          stop: t.stop,
          running: t.running,
          idle: t.idle,
          avgSpeed: t.avgSpeed,
          maxSpeed: t.maxSpeed,
          km: t.km,
          totalStops: 2 + _rng('st${v.id}').nextInt(6),
        );
      }(),
  ]);

  @override
  Future<List<Stop>> stops(String id, DateTimeRange2 range) async {
    final trips = await tripList(id, range);
    final v = fleetSource.byId(id);
    final r = _rng('stops$id');
    final out = <Stop>[
      Stop(
        index: 0,
        location: v == null ? '—' : _area(v, r),
        duration: trips.isEmpty
            ? Duration.zero
            : trips.first.start.difference(range.from),
        arrival: range.from,
        departure: trips.isEmpty ? range.from : trips.first.start,
        alerts: 0,
        km: 0,
        running: Duration.zero,
      ),
    ];
    for (final t in trips) {
      out.add(
        Stop(
          index: t.no,
          location: t.endLocation,
          duration: t.stop,
          arrival: t.end,
          departure: t.end.add(t.stop),
          alerts: 0,
          km: t.km,
          running: t.running,
        ),
      );
    }
    return out;
  }

  @override
  Future<List<DistanceRow>> distance(DateTimeRange2 range) {
    final days = math.max(1, range.span.inHours / 24).ceil();
    return _wait([
      for (final v in _vs)
        DistanceRow(
          vehicle: v.title,
          km: double.parse(
            ((v.demo?.todayKm ?? 40) *
                    days *
                    (0.7 + _rng(v.id).nextDouble() * 0.6))
                .toStringAsFixed(2),
          ),
        ),
    ]);
  }

  static const _portNames = ['GPS', 'Ignition/ACC', 'Power', 'Immobilize'];

  @override
  Future<List<PortSummary>> ports(DateTime day) => _wait([
    for (final v in _vs.take(12))
      PortSummary(
        vehicle: v.title,
        id: v.id,
        ports: [
          for (final p in _portNames)
            () {
              final r = _rng('$p${v.id}');
              final open = Duration(minutes: r.nextInt(1200));
              return PortStat(
                port: p,
                openCount: r.nextInt(9),
                openFor: open,
                closeCount: r.nextInt(8),
                closeFor: Duration(
                  minutes: math.max(0, 1440 - open.inMinutes - r.nextInt(30)),
                ),
              );
            }(),
        ],
      ),
  ]);

  @override
  Future<List<PortEvent>> portEvents(String id, String port, DateTime day) {
    final v = fleetSource.byId(id);
    if (v == null) return _wait(const []);
    final r = _rng('ev$id$port');
    var t = DateTime(day.year, day.month, day.day);
    var on = true;
    var loc = '--';
    final out = <PortEvent>[];
    for (var i = 0; i < 8; i++) {
      final dur = Duration(minutes: 1 + r.nextInt(240), seconds: r.nextInt(60));
      final next = _area(v, r);
      out.add(
        PortEvent(
          on: on,
          duration: dur,
          fromLocation: loc,
          from: t,
          toLocation: next,
          to: t.add(dur),
        ),
      );
      loc = next;
      t = t.add(dur);
      on = !on;
    }
    return _wait(out);
  }

  @override
  Future<List<AlertItem>> alerts(DateTime day) => _wait([
    for (final v in _vs.where((v) => v.alarm != null || v.id.hashCode % 7 == 0))
      AlertItem(
        id: v.id,
        vehicle: v.title,
        kind: v.alarm == null ? 'overspeed' : 'sos',
        type: v.alarm ?? 'Overspeed',
        at: day.add(Duration(minutes: v.id.hashCode % 1200)),
        location: _area(v, _rng('al${v.id}')),
      ),
  ]);

  @override
  Future<List<Announcement>> announcements() => _wait(const []);

  @override
  Future<List<ExpiryRow>> expiry() {
    final now = DateTime.now();
    return _wait([
      for (final v in _vs)
        () {
          final r = _rng('ex${v.id}');
          final days = r.nextInt(700) - 60;
          final at = now.add(Duration(days: days));
          return ExpiryRow(
            vehicle: v.title,
            expires: at,
            status: days < 0
                ? ExpiryStatus.expired
                : days < 30
                ? ExpiryStatus.soon
                : ExpiryStatus.active,
          );
        }(),
    ]);
  }

  @override
  Future<PlaybackData> playback(String id, DateTimeRange2 range) async {
    final v = fleetSource.byId(id);
    final d = v?.demo;
    if (d == null) return PlaybackData.empty;
    final route = d.route;
    final r = _rng('pb$id');
    final pts = <PlaybackPoint>[];
    const step = 120.0; // metres between samples
    var t = range.from.add(const Duration(hours: 8));
    var km = 0.0;
    final stopEvery = (route.length / 4).floor();
    final stops = <(LatLng, Duration)>[];
    for (var m = 0.0; m <= route.length; m += step) {
      final s = route.at(m);
      final speed = 25 + r.nextInt(45);
      km += step / 1000;
      pts.add(PlaybackPoint(s.pos, t, speed, s.heading, km));
      t = t.add(Duration(seconds: (step / (speed / 3.6)).round()));
      if (m > 0 && stopEvery > 0 && m.floor() % stopEvery < step) {
        final dur = Duration(minutes: 5 + r.nextInt(90));
        stops.add((s.pos, dur));
        t = t.add(dur);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return PlaybackData(
      points: pts,
      stops: stops,
      trips: stops.length + 1,
      km: km,
      alerts: 0,
    );
  }

  @override
  Future<void> changePassword(String o, String n) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    throw UnsupportedError('Demo account — password can’t be changed.');
  }

  @override
  Future<ImmobilizeResult> immobilize(String id, {required bool on}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    throw UnsupportedError('Demo account — no command was sent.');
  }

  @override
  Future<List<ImmobilizeCommand>> immobilizeHistory(String id) =>
      _wait(const []);

  @override
  Future<VehicleToday?> today(String id) async => null;
}

// ─── Formatting ──────────────────────────────────────────────────────────

/// "02:07:49".
String hms(Duration d) {
  final s = d.inSeconds.abs();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
}

/// "30-11-2026".
String dmy(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}-${two(t.month)}-${t.year}';
}

/// "21:34".
String hm(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}';
}

/// "30-11-2026 00:00 - 30-11-2026 21:31".
String rangeLabel(DateTimeRange2 r) =>
    '${dmy(r.from)} ${hm(r.from)} - ${dmy(r.to)} ${hm(r.to)}';

const _mon = [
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

/// "30-Nov-2026".
String dMonY(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}-${_mon[t.month - 1]}-${t.year}';

String monthShort(DateTime t) => _mon[t.month - 1];

/// Seven odometer digits, zero-padded.
String odoDigits(int km) => km.clamp(0, 9999999).toString().padLeft(7, '0');

String placeOf(TrackedVehicle v, LiveFix f) => placeLabel(v, f.pos, f.area);

/// Today's km for [v] (backend `todayKm`, or the demo figure), else null.
double? todayKmOf(TrackedVehicle v) => v.todayKm ?? v.demo?.todayKm.toDouble();

/// Odometer for [v], else null.
int? odometerOf(TrackedVehicle v) =>
    v.odometerKm?.round() ?? v.demo?.odometerKm;

/// "34,123.13 km" for [v]'s odometer, else null.
String? odometerText(TrackedVehicle v) {
  final km = v.odometerKm ?? v.demo?.odometerKm.toDouble();
  if (km == null) return null;
  final parts = km.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$whole.${parts[1]}';
}

/// Fuel % for [v], else null.
int? fuelOf(TrackedVehicle v) => v.fuelPct?.round() ?? v.demo?.fuelPct;

/// Driver name for [v], else null.
String? driverOf(TrackedVehicle v) => v.driverName ?? v.demo?.driver;

/// The demo [Vehicle] behind [v], if any.
Vehicle? demoOf(TrackedVehicle v) => v.demo;
