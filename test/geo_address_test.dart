import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/data/tracking/geo_address.dart';
import 'package:gadidostgps/data/tracking/tracked_vehicle.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('placemark reads as a short address without noise', () {
    expect(
      formatPlacemark(
        Placemark(
          name: 'Q3C5+8M',
          street: 'Sampla Bus Stand',
          subLocality: 'Sampla',
          locality: 'Sampla',
          administrativeArea: 'Haryana',
          country: 'India',
        ),
      ),
      'Sampla Bus Stand, Sampla, Haryana',
    );
  });

  test('placeLabel shows coordinates until the address resolves', () async {
    final calls = <LatLng>[];
    geoAddress.lookupOverride = (p) async {
      calls.add(p);
      return 'Sampla Bus Stand, Sampla, Haryana';
    };
    addTearDown(() => geoAddress.lookupOverride = null);
    final v = TrackedVehicle.fromJson({
      'deviceImei': '869727073796771',
      'name': 'HR46G8875',
      'latitude': '28.770392',
      'longitude': '76.776455',
      'address': null,
    });
    var redraws = 0;
    void onChange() => redraws++;
    geoAddress.addListener(onChange);
    addTearDown(() => geoAddress.removeListener(onChange));

    expect(placeLabel(v, v.position, null), '28.77039, 76.77645');
    await pumpEventQueue();
    expect(redraws, 1);
    expect(
      placeLabel(v, v.position, null),
      'Sampla Bus Stand, Sampla, Haryana',
    );
    // Cached: a nearby fix in the same cell doesn't look up again.
    expect(
      placeLabel(v, const LatLng(28.77041, 76.77648), null),
      'Sampla Bus Stand, Sampla, Haryana',
    );
    expect(calls, hasLength(1));
  });
}
