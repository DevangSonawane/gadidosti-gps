import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../core/network/api_client.dart';
import '../auth/auth_controller.dart';
import '../tracking/fleet_source.dart';

/// Nearby truck mechanics around a vehicle's live position, from the
/// shared Gadidost backend's `GET /api/mechanics/nearby` (Google Places
/// workshop search — the same endpoint the Gadidost driver app uses).
/// The server rate-limits it to 10 searches a minute per account and
/// answers 503 when no Places provider is configured.

/// What kind of workshop to look for (`category` query value).
enum MechanicCategory {
  truckRepair('truck_repair', 'Truck Repair'),
  heavyVehicle('heavy_vehicle', 'Heavy Vehicle'),
  dieselEngine('diesel_engine', 'Diesel Engine'),
  tyreRepair('tyre_repair', 'Tyre Repair'),
  roadsideAssistance('roadside_assistance', 'Roadside Assistance');

  const MechanicCategory(this.value, this.label);
  final String value;
  final String label;
}

/// Radius choices, in km (the driver app offers the same four).
const mechanicRadiiKm = <int>[10, 25, 50, 100];

class NearbyMechanic {
  const NearbyMechanic({
    required this.id,
    required this.name,
    required this.address,
    this.phone,
    this.rating,
    this.ratingCount,
    this.openNow,
    this.distanceKm,
    this.position,
    this.mapsUrl,
  });

  /// Tolerant of Google Places (v1 and legacy) and camel/snake keys.
  factory NearbyMechanic.fromJson(Map<String, dynamic> j, {LatLng? from}) {
    final loc = _map(j['location']) ?? _map(j['geometry']);
    final src = _map(loc?['location']) ?? loc ?? j;
    final lat = _dbl(src, const ['latitude', 'lat']);
    final lng = _dbl(src, const ['longitude', 'lng', 'lon']);
    final pos = lat != null && lng != null ? LatLng(lat, lng) : null;
    final display = j['displayName'];
    var km = _dbl(j, const ['distanceKm', 'distance_km', 'distance']);
    if (km == null && pos != null && from != null) km = kmBetween(from, pos);
    return NearbyMechanic(
      id: _str(j, const ['id', 'placeId', 'place_id']),
      name: display is Map
          ? (display['text']?.toString() ?? '')
          : _str(j, const ['name', 'displayName', 'display_name']),
      address: _str(j, const [
        'address',
        'formattedAddress',
        'formatted_address',
        'shortFormattedAddress',
        'vicinity',
      ]),
      phone: _opt(
        _str(j, const [
          'phone',
          'phoneNumber',
          'phone_number',
          'nationalPhoneNumber',
          'national_phone_number',
          'internationalPhoneNumber',
          'international_phone_number',
        ]),
      ),
      rating: _dbl(j, const ['rating']),
      ratingCount: _dbl(j, const [
        'userRatingCount',
        'user_rating_count',
        'ratingCount',
        'rating_count',
        'userRatingsTotal',
        'user_ratings_total',
      ])?.round(),
      openNow: _bool(j, const ['openNow', 'open_now', 'isOpen', 'is_open']),
      distanceKm: km,
      position: pos,
      mapsUrl: _opt(
        _str(j, const [
          'googleMapsUrl',
          'google_maps_url',
          'googleMapsUri',
          'google_maps_uri',
          'mapsUrl',
          'maps_url',
        ]),
      ),
    );
  }

  final String id;
  final String name;
  final String address;
  final String? phone;
  final double? rating;
  final int? ratingCount;
  final bool? openNow;

  /// From the truck, in km.
  final double? distanceKm;
  final LatLng? position;
  final String? mapsUrl;

  /// Driving directions from the truck's location to the workshop.
  Uri? directionsFrom(LatLng? origin) {
    final o = origin == null
        ? ''
        : '&origin=${origin.latitude},${origin.longitude}';
    if (position != null) {
      return Uri.parse(
        'https://www.google.com/maps/dir/?api=1$o'
        '&destination=${position!.latitude},${position!.longitude}'
        '&travelmode=driving',
      );
    }
    if (mapsUrl != null) return Uri.tryParse(mapsUrl!);
    final q = '$name $address'.trim();
    if (q.isEmpty) return null;
    return Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(q)}',
    );
  }
}

class NearbyMechanicsResult {
  const NearbyMechanicsResult({
    required this.mechanics,
    this.disclaimer,
    this.attribution,
  });

  factory NearbyMechanicsResult.fromResponse(
    Map<String, dynamic> res, {
    LatLng? from,
  }) {
    final data = res['data'];
    final m = data is Map ? Map<String, dynamic>.from(data) : null;
    final raw = data is List
        ? data
        : m?['mechanics'] ??
              m?['results'] ??
              m?['places'] ??
              m?['items'] ??
              res['mechanics'] ??
              res['results'];
    final list = [
      if (raw is List)
        for (final x in raw)
          if (x is Map)
            NearbyMechanic.fromJson(Map<String, dynamic>.from(x), from: from),
    ].where((x) => x.name.isNotEmpty).toList();
    list.sort(
      (a, b) => (a.distanceKm ?? double.infinity).compareTo(
        b.distanceKm ?? double.infinity,
      ),
    );
    final src = m ?? res;
    return NearbyMechanicsResult(
      mechanics: list,
      disclaimer: _opt(_str(src, const ['disclaimer'])),
      attribution: _opt(_str(src, const ['attribution', 'attributions'])),
    );
  }

  final List<NearbyMechanic> mechanics;
  final String? disclaimer;
  final String? attribution;
}

/// Search around [at]. Throws [ApiException] (401/403/429/503…).
Future<NearbyMechanicsResult> searchMechanics(
  LatLng at, {
  required int radiusKm,
  required MechanicCategory category,
}) async {
  if (fleetSource.isDemo) return _demo(at, radiusKm, category);
  final res = await auth.authorized(
    (t) => api.getJson(
      t,
      '/api/mechanics/nearby',
      query: {
        'latitude': at.latitude,
        'longitude': at.longitude,
        'radius_km': radiusKm,
        'category': category.value,
      },
    ),
  );
  final r = NearbyMechanicsResult.fromResponse(res, from: at);
  // Places may return a few just outside the circle; keep it honest.
  return NearbyMechanicsResult(
    mechanics: [
      for (final x in r.mechanics)
        if (x.distanceKm == null || x.distanceKm! <= radiusKm + 0.5) x,
    ],
    disclaimer: r.disclaimer,
    attribution: r.attribution,
  );
}

/// User-facing reason a search failed.
String mechanicErrorText(Object e) {
  if (e is ApiException) {
    if (e.statusCode == 503) {
      return 'Mechanic search isn’t available right now. Please try again '
          'later.';
    }
    if (e.statusCode == 429) {
      return 'Too many searches. Please wait a minute and try again.';
    }
    if (e.isForbidden) {
      return 'Your account isn’t allowed to search mechanics yet. Ask an '
          'admin to enable it.';
    }
    return e.message;
  }
  return 'Couldn’t load mechanics. Check your connection and try again.';
}

/// Great-circle distance in km.
double kmBetween(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b) / 1000;

/// "850 m" / "4.2 km" / "37 km".
String formatKm(double km) {
  if (km < 1) return '${(km * 1000).round()} m';
  if (km < 10) return '${km.toStringAsFixed(1)} km';
  return '${km.round()} km';
}

Future<NearbyMechanicsResult> _demo(
  LatLng at,
  int radiusKm,
  MechanicCategory c,
) async {
  await Future<void>.delayed(const Duration(milliseconds: 500));
  const names = [
    'Sharma Truck Repair Works',
    'Highway Diesel Garage',
    'Balaji Heavy Vehicle Service',
    'New India Tyre & Puncture',
    'Om Sai Auto Electricals',
    '24x7 Roadside Truck Help',
  ];
  final rnd = math.Random(at.latitude.hashCode ^ c.index ^ radiusKm);
  final list = <NearbyMechanic>[];
  for (var i = 0; i < names.length; i++) {
    final km = (rnd.nextDouble() * 0.9 + 0.05) * radiusKm;
    final bearing = rnd.nextDouble() * 360;
    final pos = const Distance().offset(at, km * 1000, bearing);
    list.add(
      NearbyMechanic(
        id: 'demo-$i',
        name: names[(i + c.index) % names.length],
        address: 'Near NH-48, ${(km * 3).round()} Road',
        phone: '+9198200${(10000 + rnd.nextInt(89999))}',
        rating: 3.6 + rnd.nextInt(14) / 10,
        ratingCount: 12 + rnd.nextInt(400),
        openNow: rnd.nextInt(4) != 0,
        distanceKm: km,
        position: pos,
      ),
    );
  }
  list.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
  return NearbyMechanicsResult(
    mechanics: list,
    disclaimer: 'Demo data — these workshops are made up.',
  );
}

Map<String, dynamic>? _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : null;

String _str(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v == null) continue;
    if (v is List) {
      final s = v
          .map((e) => e is Map ? (e['text'] ?? e['name'] ?? '') : e)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(' · ');
      if (s.isNotEmpty) return s;
      continue;
    }
    final s = v.toString().trim();
    if (s.isNotEmpty && s != 'null') return s;
  }
  return '';
}

String? _opt(String s) => s.isEmpty ? null : s;

double? _dbl(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is num) return v.toDouble();
    final d = double.tryParse(v?.toString() ?? '');
    if (d != null) return d;
  }
  return null;
}

bool? _bool(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is bool) return v;
    final s = v?.toString().trim().toLowerCase();
    if (s == 'true') return true;
    if (s == 'false') return false;
  }
  return null;
}
