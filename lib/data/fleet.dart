import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme/app_colors.dart';
import 'route_geometry.dart';

enum VehicleStatus {
  moving('Moving', AppColors.moving),
  idle('Idle', AppColors.idle),
  stopped('Stopped', AppColors.stopped),
  offline('Offline', AppColors.offline);

  const VehicleStatus(this.label, this.color);

  final String label;
  final Color color;
}

/// A named waypoint on a road corridor.
class _Wp {
  const _Wp(this.lat, this.lng, this.area);
  final double lat;
  final double lng;
  final String area;
  LatLng get ll => LatLng(lat, lng);
}

/// A road corridor trucks drive back and forth on (UI simulation only).
///
/// Uses real road geometry from [routeGeometry] when available; the named
/// waypoints are only used to label the nearest area.
class FleetRoute {
  FleetRoute(this.name, this._areas) {
    final g = routeGeometry[name];
    if (g != null) {
      for (var i = 0; i + 1 < g.length; i += 2) {
        _pts.add(LatLng(g[i], g[i + 1]));
      }
    } else {
      _pts.addAll(_areas.map((w) => w.ll));
    }
    var acc = 0.0;
    _cum.add(0);
    for (var i = 1; i < _pts.length; i++) {
      acc += _dist.as(LengthUnit.Meter, _pts[i - 1], _pts[i]);
      _cum.add(acc);
    }
    length = acc;
  }

  final String name;
  final List<_Wp> _areas;
  final List<LatLng> _pts = [];
  final List<double> _cum = [];
  late final double length;

  LatLng _pointAt(double meters) {
    final m = meters.clamp(0.0, length);
    // Binary search for the segment containing m.
    var lo = 1, hi = _cum.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_cum[mid] < m) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final a = _pts[lo - 1], b = _pts[lo];
    final seg = _cum[lo] - _cum[lo - 1];
    final t = seg == 0 ? 0.0 : (m - _cum[lo - 1]) / seg;
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  String _areaNear(LatLng p) {
    var best = _areas.first.area;
    var bestD = double.infinity;
    for (final w in _areas) {
      final d =
          math.pow(w.lat - p.latitude, 2) + math.pow(w.lng - p.longitude, 2);
      if (d < bestD) {
        bestD = d.toDouble();
        best = w.area;
      }
    }
    return best;
  }

  /// Point, smoothed bearing and nearest area name at [meters] along the
  /// route.
  ({LatLng pos, double heading, String area}) at(double meters) {
    final pos = _pointAt(meters);
    // Bearing over a short window so tiny road segments don't jitter.
    final heading = _bearing(_pointAt(meters - 18), _pointAt(meters + 18));
    return (pos: pos, heading: heading, area: _areaNear(pos));
  }
}

const _dist = Distance();

double _bearing(LatLng a, LatLng b) {
  final la1 = a.latitudeInRad, la2 = b.latitudeInRad;
  final dl = b.longitudeInRad - a.longitudeInRad;
  final y = math.sin(dl) * math.cos(la2);
  final x =
      math.cos(la1) * math.sin(la2) -
      math.sin(la1) * math.cos(la2) * math.cos(dl);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

final fleetRoutes = <FleetRoute>[
  FleetRoute('Western Express Hwy', const [
    _Wp(19.0544, 72.8402, 'Bandra East'),
    _Wp(19.0760, 72.8460, 'Santacruz'),
    _Wp(19.0990, 72.8530, 'Vile Parle'),
    _Wp(19.1176, 72.8560, 'Andheri East'),
    _Wp(19.1420, 72.8570, 'Jogeshwari'),
    _Wp(19.1640, 72.8590, 'Goregaon'),
    _Wp(19.1870, 72.8600, 'Malad East'),
    _Wp(19.2050, 72.8620, 'Kandivali'),
    _Wp(19.2290, 72.8640, 'Borivali'),
    _Wp(19.2560, 72.8690, 'Dahisar'),
    _Wp(19.2810, 72.8710, 'Mira Road'),
  ]),
  FleetRoute('Eastern Express Hwy', const [
    _Wp(19.0390, 72.8640, 'Sion'),
    _Wp(19.0550, 72.8830, 'Chunabhatti'),
    _Wp(19.0700, 72.9000, 'Ghatkopar'),
    _Wp(19.0900, 72.9150, 'Vikhroli'),
    _Wp(19.1100, 72.9290, 'Kanjurmarg'),
    _Wp(19.1330, 72.9370, 'Bhandup'),
    _Wp(19.1550, 72.9440, 'Mulund'),
    _Wp(19.1780, 72.9600, 'Teen Hath Naka'),
    _Wp(19.1960, 72.9720, 'Thane'),
  ]),
  FleetRoute('Sion–Panvel Hwy', const [
    _Wp(19.0390, 72.8640, 'Sion'),
    _Wp(19.0480, 72.8930, 'Chembur'),
    _Wp(19.0560, 72.9300, 'Mankhurd'),
    _Wp(19.0640, 72.9700, 'Vashi Bridge'),
    _Wp(19.0700, 72.9980, 'Vashi'),
    _Wp(19.0480, 73.0170, 'Sanpada'),
    _Wp(19.0330, 73.0290, 'Nerul'),
    _Wp(19.0180, 73.0400, 'CBD Belapur'),
    _Wp(19.0110, 73.0750, 'Kharghar'),
    _Wp(18.9990, 73.1100, 'Panvel'),
  ]),
  FleetRoute('Thane–Belapur Rd', const [
    _Wp(19.1900, 72.9800, 'Kalwa'),
    _Wp(19.1700, 72.9950, 'Airoli'),
    _Wp(19.1450, 73.0040, 'Rabale'),
    _Wp(19.1170, 73.0080, 'Ghansoli'),
    _Wp(19.0950, 73.0060, 'Koparkhairane'),
    _Wp(19.0770, 73.0000, 'Turbhe'),
  ]),
  FleetRoute('Mumbai–Nashik Hwy', const [
    _Wp(19.1990, 72.9790, 'Majiwada'),
    _Wp(19.2200, 73.0050, 'Balkum'),
    _Wp(19.2420, 73.0300, 'Kalher'),
    _Wp(19.2650, 73.0450, 'Purna'),
    _Wp(19.2960, 73.0630, 'Bhiwandi'),
    _Wp(19.3260, 73.0880, 'Padgha Rd'),
  ]),
  FleetRoute('Ghodbunder Rd', const [
    _Wp(19.2050, 72.9720, 'Kapurbawdi'),
    _Wp(19.2320, 72.9700, 'Manpada'),
    _Wp(19.2600, 72.9620, 'Kasarvadavali'),
    _Wp(19.2800, 72.9350, 'Gaimukh'),
    _Wp(19.2900, 72.8950, 'Kashimira'),
  ]),
  FleetRoute('JVLR', const [
    _Wp(19.1176, 72.8560, 'Andheri East'),
    _Wp(19.1230, 72.8780, 'Saki Naka'),
    _Wp(19.1250, 72.9000, 'Powai'),
    _Wp(19.1190, 72.9200, 'Vikhroli West'),
    _Wp(19.1100, 72.9290, 'Kanjurmarg'),
  ]),
  FleetRoute('Mumbai–Pune Expy', const [
    _Wp(18.9990, 73.1100, 'Panvel'),
    _Wp(18.9750, 73.1550, 'Shedung'),
    _Wp(18.9450, 73.2050, 'Chowk'),
    _Wp(18.9050, 73.2600, 'Khalapur'),
    _Wp(18.8650, 73.3050, 'Khopoli'),
  ]),
  FleetRoute('Western Coastal Rd', const [
    _Wp(18.9750, 72.8100, 'Haji Ali'),
    _Wp(18.9950, 72.8150, 'Worli'),
    _Wp(19.0170, 72.8170, 'Worli Sea Face'),
    _Wp(19.0420, 72.8200, 'Bandra West'),
  ]),
];

class Vehicle {
  const Vehicle({
    required this.id,
    required this.plate,
    required this.model,
    required this.type,
    required this.driver,
    required this.phone,
    required this.status,
    required this.route,
    required this.offsetM,
    required this.direction,
    required this.baseSpeed,
    required this.statusMinutes,
    required this.odometerKm,
    required this.todayKm,
    required this.fuelPct,
    required this.imei,
  });

  final int id;
  final String plate;
  final String model;
  final String type;
  final String driver;
  final String phone;
  final VehicleStatus status;
  final FleetRoute route;
  final double offsetM;
  final int direction;
  final int baseSpeed;

  /// How long the vehicle has been in its current (non-moving) state.
  final int statusMinutes;
  final int odometerKm;
  final int todayKm;
  final int fuelPct;
  final String imei;

  String get initials =>
      driver.split(' ').take(2).map((p) => p.isEmpty ? '' : p[0]).join();

  String get durationLabel => formatMinutes(statusMinutes);
}

String formatMinutes(int m) {
  if (m < 60) return '${m}m';
  final h = m ~/ 60, r = m % 60;
  if (h >= 24) return '${h ~/ 24}d ${h % 24}h';
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

/// Live state of a vehicle at a given simulation time.
class VehicleState {
  const VehicleState({
    required this.pos,
    required this.heading,
    required this.speed,
    required this.area,
  });

  final LatLng pos;
  final double heading;
  final int speed;
  final String area;
}

/// Simulated time scale: trucks move faster than real life so motion is
/// visible on screen.
const double _simSpeedUp = 7;

VehicleState stateAt(Vehicle v, double seconds) {
  final r = v.route;
  if (v.status != VehicleStatus.moving) {
    final p = r.at(v.offsetM);
    // Parked on the roadside, not in the lane.
    final side = (v.id.isEven ? 90 : -90) + p.heading;
    final rad = side * math.pi / 180;
    const d = 14.0; // metres
    final pos = LatLng(
      p.pos.latitude + math.cos(rad) * d / 111320,
      p.pos.longitude +
          math.sin(rad) * d / (111320 * math.cos(p.pos.latitudeInRad)),
    );
    return VehicleState(
      pos: pos,
      heading: v.direction > 0 ? p.heading : (p.heading + 180) % 360,
      speed: 0,
      area: p.area,
    );
  }
  // Gentle speed variation so the numbers feel live.
  final wobble = math.sin(seconds / 6 + v.id) * 6;
  final mps = v.baseSpeed / 3.6 * _simSpeedUp;
  final travelled = v.offsetM + mps * seconds;
  final loop = travelled % (2 * r.length);
  final forward = (loop <= r.length) == (v.direction > 0);
  final m = loop <= r.length ? loop : 2 * r.length - loop;
  final meters = v.direction > 0 ? m : r.length - m;
  final p = r.at(meters);
  return VehicleState(
    pos: p.pos,
    heading: forward ? p.heading : (p.heading + 180) % 360,
    speed: (v.baseSpeed + wobble).round().clamp(8, 90),
    area: p.area,
  );
}

/// Seconds since app start — shared clock for list + map.
final Stopwatch fleetClock = Stopwatch()..start();
double get fleetNow => fleetClock.elapsedMilliseconds / 1000;

// ─── Demo fleet generator ────────────────────────────────────────────────

const _first = [
  'Rohit',
  'Suresh',
  'Imran',
  'Vikram',
  'Ajay',
  'Prakash',
  'Sanjay',
  'Nitin',
  'Rahul',
  'Amit',
  'Sachin',
  'Ganesh',
  'Mahesh',
  'Ravi',
  'Deepak',
  'Anil',
  'Santosh',
  'Manoj',
  'Arif',
  'Kiran',
  'Yogesh',
  'Sunil',
  'Pradeep',
  'Rakesh',
];
const _last = [
  'Sharma',
  'Yadav',
  'Shaikh',
  'Patil',
  'Singh',
  'Jadhav',
  'Kale',
  'Pawar',
  'More',
  'Gupta',
  'Chavan',
  'Khan',
  'Shinde',
  'Mishra',
  'Deshmukh',
  'Pandey',
];
const _models = [
  ('Tata 407', 'Cargo'),
  ('Eicher Pro 2049', 'Cargo'),
  ('BharatBenz 1617', 'Container'),
  ('Ashok Leyland Dost', 'Pickup'),
  ('Tata 1109', 'Open body'),
  ('Mahindra Furio 14', 'Cargo'),
  ('Tata Ace Gold', 'Mini truck'),
  ('Eicher Pro 3015', 'Container'),
  ('Tata Signa 2823', 'Trailer'),
  ('Ashok Leyland 1920', 'Tipper'),
];
const _rtos = ['01', '02', '03', '04', '05', '12', '14', '43', '46', '47'];

final double _totalRouteM = fleetRoutes.fold(0.0, (a, r) => a + r.length);

List<Vehicle> _generate(int count) {
  final rnd = math.Random(42);
  final used = <String>{};
  String letters() =>
      String.fromCharCodes([65 + rnd.nextInt(26), 65 + rnd.nextInt(26)]);

  return List.generate(count, (i) {
    String plate;
    do {
      plate =
          'MH${_rtos[rnd.nextInt(_rtos.length)]} ${letters()} '
          '${(1000 + rnd.nextInt(9000))}';
    } while (!used.add(plate));

    final roll = rnd.nextDouble();
    final status = roll < 0.46
        ? VehicleStatus.moving
        : roll < 0.58
        ? VehicleStatus.idle
        : roll < 0.87
        ? VehicleStatus.stopped
        : VehicleStatus.offline;

    // Spread vehicles by road length so short corridors don't pile up.
    var pick = rnd.nextDouble() * _totalRouteM;
    var route = fleetRoutes.last;
    for (final r in fleetRoutes) {
      if ((pick -= r.length) <= 0) {
        route = r;
        break;
      }
    }
    final model = _models[rnd.nextInt(_models.length)];
    final mins = switch (status) {
      VehicleStatus.moving => 0,
      VehicleStatus.idle => 2 + rnd.nextInt(25),
      VehicleStatus.stopped => 8 + rnd.nextInt(300),
      VehicleStatus.offline => 90 + rnd.nextInt(3000),
    };
    final phoneTail = (10000 + rnd.nextInt(89999)).toString();

    return Vehicle(
      id: i,
      plate: plate,
      model: model.$1,
      type: model.$2,
      driver:
          '${_first[rnd.nextInt(_first.length)]} '
          '${_last[rnd.nextInt(_last.length)]}',
      phone:
          '+91 98${rnd.nextInt(10)}${rnd.nextInt(10)}${rnd.nextInt(10)} $phoneTail',
      status: status,
      route: route,
      offsetM: rnd.nextDouble() * route.length,
      direction: rnd.nextBool() ? 1 : -1,
      baseSpeed: 32 + rnd.nextInt(36),
      statusMinutes: mins,
      odometerKm: 12000 + rnd.nextInt(160000),
      todayKm: status == VehicleStatus.offline ? 0 : 20 + rnd.nextInt(240),
      fuelPct: status == VehicleStatus.offline ? 0 : 12 + rnd.nextInt(86),
      imei: '8645120${(10000000 + rnd.nextInt(89999999))}',
    );
  });
}

final List<Vehicle> fleet = _generate(140);

int countOf(VehicleStatus s) => fleet.where((v) => v.status == s).length;
