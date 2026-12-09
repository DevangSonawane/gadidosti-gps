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
    expect(v.externalPower, false);
    expect(placeLabel(v, v.position, null), 'Tilak Nagar, Mumbai');
    expect(driverOf(v), 'Samsher Singh');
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
}
