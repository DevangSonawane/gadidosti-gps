import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../fleet.dart';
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
  final Duration running, idle, stop;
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
    required this.vehicle,
    required this.type,
    required this.at,
    required this.location,
  });

  final String vehicle;
  final String type;
  final DateTime at;
  final String location;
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
  final DateTime expires;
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
/// carry. The live implementation is where the vendor's report APIs plug in;
/// until then it returns nothing and screens show "No Data".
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

  /// Throws [UnsupportedError] when the backend has no endpoint yet.
  Future<void> changePassword(String oldPassword, String newPassword);
}

ReportSource get reports => fleetSource.isDemo ? _demo : const _LiveReports();

final _demo = _DemoReports();

class _LiveReports implements ReportSource {
  const _LiveReports();

  // TODO(api): wire these to the reporting endpoints.
  @override
  Future<List<TravelRow>> travel(DateTimeRange2 r) async => const [];
  @override
  Future<List<TravelRow>> travelDays(String id, DateTimeRange2 r) async =>
      const [];
  @override
  Future<List<TripRow>> trips(DateTimeRange2 r) async => const [];
  @override
  Future<List<Trip>> tripList(String id, DateTimeRange2 r) async => const [];
  @override
  Future<List<StoppageRow>> stoppage(DateTimeRange2 r) async => const [];
  @override
  Future<List<Stop>> stops(String id, DateTimeRange2 r) async => const [];
  @override
  Future<List<DistanceRow>> distance(DateTimeRange2 r) async => const [];
  @override
  Future<List<PortSummary>> ports(DateTime day) async => const [];
  @override
  Future<List<PortEvent>> portEvents(
    String id,
    String port,
    DateTime day,
  ) async => const [];
  @override
  Future<List<AlertItem>> alerts(DateTime day) async => const [];
  @override
  Future<List<Announcement>> announcements() async => const [];
  @override
  Future<List<ExpiryRow>> expiry() async => const [];
  @override
  Future<PlaybackData> playback(String id, DateTimeRange2 r) async =>
      PlaybackData.empty;
  @override
  Future<void> changePassword(String o, String n) async =>
      throw UnsupportedError('Changing the password isn’t available yet.');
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
        vehicle: v.title,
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

/// Demo-only helper: today's km for [v], else null.
double? todayKmOf(TrackedVehicle v) => v.demo?.todayKm.toDouble();

/// Demo-only helper: odometer for [v], else null.
int? odometerOf(TrackedVehicle v) => v.demo?.odometerKm;

/// Demo-only helper: fuel % for [v], else null.
int? fuelOf(TrackedVehicle v) => v.demo?.fuelPct;

/// The demo [Vehicle] behind [v], if any.
Vehicle? demoOf(TrackedVehicle v) => v.demo;
