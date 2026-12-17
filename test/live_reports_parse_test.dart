import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/data/json_read.dart';
import 'package:gadidostgps/data/reports/reports.dart';
import 'package:gadidostgps/data/tracking/tracked_vehicle.dart';

void main() {
  test('device object picks up the new fleet fields', () {
    final v = TrackedVehicle.fromJson({
      'deviceImei': '864943044253561',
      'name': 'GT06',
      'latitude': 19.07,
      'longitude': 72.87,
      'speed': 0,
      'odometer': 1234.5,
      'todayKm': 81.65,
      'fuelPct': null,
      'address': 'Tilak Nagar, Mumbai',
      'driver': {'name': 'Samsher Singh', 'phone': '+919876543210'},
      'immobilized': false,
      'external_power': 0,
    });
    expect(v.todayKm, 81.65);
    expect(v.odometerKm, 1234.5);
    expect(v.fuelPct, isNull);
    expect(v.driverName, 'Samsher Singh');
    expect(v.driverPhone, '+919876543210');
    // Roadcast sends 0 V from units that don't measure supply voltage.
    expect(v.externalPower, isNull);
    expect(placeLabel(v, v.position, null), 'Tilak Nagar, Mumbai');
    expect(driverOf(v), 'Samsher Singh');
  });

  test('v3 device fields: voltage, corrected odometer, address', () {
    final base = {
      'deviceImei': '869727073796771',
      'name': 'HR46G8875',
      'latitude': '28.770392',
      'longitude': '76.776455',
      'speed': 0,
    };
    final v = TrackedVehicle.fromJson({
      ...base,
      'address': 'Sampla Bus Stand, HR, India',
      'voltage': 25.4,
      'external_power': '12.8',
      // Admin correction after a device swap: the vendor's metre reading
      // no longer agrees and must not replace the corrected value.
      'odometer': 50000,
      'totalDistance': 50000400.0,
      'odometerOverridden': true,
      'today_km': 42.5,
    });
    expect(v.externalVoltage, 25.4);
    expect(v.odometerKm, 50000);
    expect(v.odometerOverridden, isTrue);
    expect(v.todayKm, 42.5);
    expect(placeLabel(v, v.position, null), 'Sampla Bus Stand, HR, India');

    final w = TrackedVehicle.fromJson({
      ...base,
      'address': null,
      'voltage': null,
      'odometer': 34123,
      'totalDistance': 34123129.23,
    });
    expect(w.externalVoltage, isNull);
    expect(w.odometerOverridden, isFalse);
    expect(w.odometerKm, closeTo(34123.13, 0.01));
    expect(placeLabel(w, w.position, null), '28.77039, 76.77645');
  });

  test('v4 device fields: current stop and name/phone override', () {
    final v = TrackedVehicle.fromJson({
      'deviceImei': '869727073796771',
      'name': 'HR46H2596 Tipper',
      'phone': '+91 98765 43210',
      'nameOverridden': true,
      'phoneOverridden': false,
      'latitude': '28.770247',
      'longitude': '76.776282',
      'speed': 0,
      'currentStop': {
        'address': 'QQCG+2HX, Sampla, Haryana 124501, India',
        'lat': 28.770247,
        'lng': 76.776282,
        'since': '2026-12-17T05:38:20.000Z',
        'durationSec': 0,
      },
    });
    expect(v.deviceName, 'HR46H2596 Tipper');
    expect(v.simPhone, '+91 98765 43210');
    expect(v.nameOverridden, isTrue);
    expect(v.phoneOverridden, isFalse);
    final stop = v.currentStop!;
    expect(stop.address, 'QQCG+2HX, Sampla, Haryana 124501, India');
    expect(stop.position!.latitude, 28.770247);
    expect(stop.since, DateTime.utc(2026, 12, 17, 5, 38, 20));
    // Frozen vendor fix time: an honest zero, not a missing stop.
    expect(stop.duration, Duration.zero);

    // Fleet list objects and moving vehicles carry no currentStop.
    final w = TrackedVehicle.fromJson({
      'deviceImei': '1',
      'name': 'x',
      'currentStop': null,
    });
    expect(w.currentStop, isNull);
    expect(w.nameOverridden, isFalse);
    expect(TrackedVehicle.fromJson({'currentStop': {}}).currentStop, isNull);

    // copyWith keeps the stop and the override flags.
    final c = v.copyWith(registration: 'HR46H2596');
    expect(c.currentStop, same(stop));
    expect(c.nameOverridden, isTrue);
  });

  test('travel row reads snake_case and camelCase alike', () {
    for (final j in [
      {
        'imei': '1',
        'truckRegistration': 'MH12AB1234',
        'km': 81.65,
        'running_sec': 7669,
        'idle_sec': 1171,
        'stop_sec': 600,
        'inactive_sec': 5,
        'start_odometer': 100,
        'end_odometer': 181,
        'start_address': 'A',
        'end_address': 'B',
        'avg_speed': 38,
        'max_speed': 87,
        'alerts': 2,
      },
      {
        'imei': '1',
        'truckRegistration': 'MH12AB1234',
        'km': 81.65,
        'runningSecs': 7669,
        'idleSecs': 1171,
        'stopSecs': 600,
        'inactiveSecs': 5,
        'startOdometer': 100,
        'endOdometer': 181,
        'startAddress': 'A',
        'endAddress': 'B',
        'avgSpeed': 38,
        'maxSpeed': 87,
        'alerts': 2,
      },
    ]) {
      final r = travelRow(J(j));
      expect(r.vehicle, 'MH12 AB 1234');
      expect(r.running, const Duration(seconds: 7669));
      expect(r.idle, const Duration(seconds: 1171));
      expect(r.stop, const Duration(seconds: 600));
      expect(r.inactive, const Duration(seconds: 5));
      expect((r.startOdo, r.endOdo), (100, 181));
      expect((r.startLocation, r.endLocation), ('A', 'B'));
      expect((r.avgSpeed, r.maxSpeed, r.alerts), (38, 87, 2));
    }
  });

  test('lists are found inside the data envelope', () {
    expect(
      listOf({
        'success': true,
        'data': [
          {'a': 1},
        ],
      }, const []).length,
      1,
    );
    expect(
      listOf(
        {
          'data': {
            'from': 'x',
            'trips': [
              {'a': 1},
              {'a': 2},
            ],
          },
        },
        ['trips'],
      ).length,
      2,
    );
    expect(
      listOf(
        {
          'data': {
            'rows': [{}],
          },
        },
        ['vehicles'],
      ).length,
      1,
    );
  });

  test('alerts get readable labels', () {
    final a = alertItem(
      J({
        'device_imei': '9',
        'type': 'overspeed',
        'occurred_at': '2026-12-09T08:45:12+05:30',
        'latitude': 28.81,
        'longitude': 76.72,
        'value': '92.4',
      }),
    );
    expect(a.type, 'Overspeed (92 km/h)');
    expect(a.location, '28.81000, 76.72000');
    expect(alertLabel('power_cut', null), 'Power Cut');
    expect(alertLabel('sos', '1'), 'SOS (1)');
    expect(a.kind, 'overspeed');
  });

  test('vendor-only alert types get readable labels', () {
    expect(alertLabel('geofence_in', null), 'Geofence Entered');
    expect(alertLabel('geofence_out', null), 'Geofence Exited');
    expect(alertLabel('harsh_braking', null), 'Harsh Braking');
    expect(alertLabel('power_restored', null), 'Power Restored');
    expect(alertLabel('tamper', null), 'Device Tampered');
    expect(alertItem(J({'type': 'CRASH'})).kind, 'crash');
  });

  test('immobilize reply and state', () {
    final r = immobilizeResult({
      'success': true,
      'message': 'Immobilize command sent to the device.',
      'data': {'command_id': 'c1', 'status': 'sent'},
    });
    expect(r.status, 'sent');
    expect(r.message, 'Immobilize command sent to the device.');
    expect(immobilizeResult({}).status, 'sent');

    ImmobilizeCommand cmd(bool on, String status) =>
        ImmobilizeCommand(on: on, status: status, at: null);
    expect(immobilizedNow(false, null), false);
    expect(immobilizedNow(false, cmd(true, 'confirmed')), true);
    expect(immobilizedNow(true, cmd(false, 'confirmed')), false);
    expect(immobilizedNow(false, cmd(true, 'sent')), false);
    expect(cmd(true, 'sent').isPending, true);
  });

  test('expiry status from the backend or from the date', () {
    expect(
      expiryRow(J({'imei': '1', 'status': 'expired'})).status,
      ExpiryStatus.expired,
    );
    expect(expiryRow(J({'imei': '1'})).status, ExpiryStatus.inactive);
    final soon = DateTime.now().add(const Duration(days: 5));
    expect(
      expiryRow(J({'imei': '1', 'expires_at': soon.toIso8601String()})).status,
      ExpiryStatus.soon,
    );
  });

  test('port summary accepts list or map of ports', () {
    final list = portSummary(
      J({
        'imei': '1',
        'ports': [
          {
            'port': 'IGN',
            'on_count': 3,
            'on_sec': 60,
            'off_count': 2,
            'off_sec': 30,
          },
        ],
      }),
    );
    expect(list.ports.single.port, 'Ignition/ACC');
    expect(list.ports.single.openCount, 3);
    expect(list.ports.single.openFor, const Duration(seconds: 60));
    final map = portSummary(
      J({
        'imei': '1',
        'ports': {
          'Power': {'onCount': 1, 'onSec': 10, 'offCount': 1, 'offSec': 5},
        },
      }),
    );
    expect(map.ports.single.port, 'Power');
    expect(map.ports.single.closeFor, const Duration(seconds: 5));
    expect(portParam('Ignition/ACC'), 'IGN');
    expect(portParam('GPS'), isNull);
  });

  test('playback points, stops and totals', () {
    final d = playbackData({
      'data': {
        'points': [
          {
            'latitude': 19.0,
            'longitude': 72.0,
            'recorded_at': '2026-12-09T08:00:00Z',
            'speed': 0,
          },
          {
            'latitude': 19.01,
            'longitude': 72.0,
            'recorded_at': '2026-12-09T08:01:00Z',
            'speed': 40,
          },
        ],
        'stops': [
          {'latitude': 19.0, 'longitude': 72.0, 'duration_sec': 600},
        ],
        'totals': {'trips': 1, 'km': 1.11, 'alerts': 0},
      },
    });
    expect(d.points.length, 2);
    expect(d.points.last.km, closeTo(1.11, 0.02));
    expect(d.stops.single.$2, const Duration(minutes: 10));
    expect((d.trips, d.km, d.alerts), (1, 1.11, 0));
  });

  test('nested backend locations read as addresses', () {
    final a = alertItem(
      J({
        'imei': '9',
        'type': 'vibration',
        'time': '2026-12-09T19:32:00.223Z',
        'location': {
          'address': 'Near 28.80, 76.76',
          'lat': 28.79,
          'lng': 76.76,
        },
      }),
    );
    expect(a.location, 'Near 28.80, 76.76');
    final s = stop(
      J({
        'index': 1,
        'location': {'lat': 28.7704, 'lng': 76.7764},
        'arrival': '2026-12-08T18:52:15.000Z',
        'departure': '2026-12-09T07:37:02.000Z',
        'duration_sec': 45887,
      }),
      1,
    );
    expect(s.location, '28.77040, 76.77640');
  });

  test('today counters from history and travel day', () {
    final t = vehicleToday(
      {
        'data': {
          'points': [
            {
              'lat': 28.0,
              'lng': 76.0,
              'time': '2026-12-10T04:00:00Z',
              'speed': 0,
              'ignition': false,
            },
            {
              'lat': 28.0,
              'lng': 76.0,
              'time': '2026-12-10T05:00:00Z',
              'speed': 0,
              'ignition': false,
            },
            {
              'lat': 28.0,
              'lng': 76.0,
              'time': '2026-12-10T05:10:00Z',
              'speed': 30,
              'ignition': true,
            },
            {
              'lat': 28.1,
              'lng': 76.0,
              'time': '2026-12-10T05:20:00Z',
              'speed': 40,
              'ignition': true,
            },
          ],
          'stops': [
            {
              'lat': 28.0,
              'lng': 76.0,
              'arrival': '2026-12-10T04:00:00Z',
              'duration_sec': 3900,
            },
          ],
        },
      },
      {
        'data': {
          'days': [
            {
              'date': '2026-12-10',
              'km': 11.1,
              'running_sec': 600,
              'idle_sec': 60,
              'stop_sec': 3900,
            },
          ],
        },
      },
      now: DateTime.parse('2026-12-10T05:20:00Z'),
    );
    expect(
      t.statusSince!.isAtSameMomentAs(DateTime.parse('2026-12-10T05:10:00Z')),
      isTrue,
    );
    expect(t.atStop, false);
    expect(t.sinceStopFor, const Duration(minutes: 15));
    expect(t.sinceStopKm, closeTo(11.1, 0.2));
    expect(t.running, const Duration(seconds: 600));
    expect(t.parked, const Duration(seconds: 3960));
  });
}
