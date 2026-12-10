import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/data/mechanics/mechanics.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const truck = LatLng(28.770392, 76.776455);

  test('Places-style results parse, get distance from truck, sort nearest', () {
    final r = NearbyMechanicsResult.fromResponse({
      'success': true,
      'data': {
        'mechanics': [
          {
            'id': 'far',
            'displayName': {'text': 'Highway Diesel Garage'},
            'formattedAddress': 'NH-9, Rohtak',
            'location': {'latitude': 28.90, 'longitude': 76.60},
            'rating': 4.3,
            'userRatingCount': 87,
            'openNow': true,
            'nationalPhoneNumber': '098120 12345',
          },
          {
            'place_id': 'near',
            'name': 'Sampla Truck Repair',
            'vicinity': 'Sampla Bus Stand',
            'geometry': {
              'location': {'lat': 28.7710, 'lng': 76.7770},
            },
            'open_now': false,
          },
          {'id': 'blank', 'name': ''},
        ],
        'attribution': 'Powered by Google',
      },
    }, from: truck);

    expect(r.mechanics.map((m) => m.id), ['near', 'far']);
    final near = r.mechanics.first;
    expect(near.distanceKm, lessThan(0.2));
    expect(near.openNow, isFalse);
    expect(near.address, 'Sampla Bus Stand');
    final far = r.mechanics.last;
    expect(far.name, 'Highway Diesel Garage');
    expect(far.ratingCount, 87);
    expect(far.phone, '098120 12345');
    expect(far.distanceKm, greaterThan(20));
    expect(r.attribution, 'Powered by Google');
    expect(
      far.directionsFrom(truck).toString(),
      contains('origin=28.770392,76.776455&destination=28.9,76.6'),
    );
  });

  test('backend distance wins over the computed one', () {
    final m = NearbyMechanic.fromJson({
      'name': 'X',
      'distance_km': 3.4,
      'lat': 28.9,
      'lng': 76.6,
    }, from: truck);
    expect(m.distanceKm, 3.4);
  });

  test('km formatting', () {
    expect(formatKm(0.45), '450 m');
    expect(formatKm(4.24), '4.2 km');
    expect(formatKm(37.6), '38 km');
  });
}
