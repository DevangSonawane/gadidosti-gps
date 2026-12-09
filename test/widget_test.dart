import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/data/auth/auth_controller.dart';
import 'package:gadidostgps/data/fleet.dart';
import 'package:gadidostgps/data/tracking/tracked_vehicle.dart';
import 'package:gadidostgps/main.dart';

void main() {
  testWidgets('Login screen renders', (tester) async {
    await tester.pumpWidget(const GadidostGpsApp());
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  group('Tracking API parsing', () {
    test('parses the device list and derives status', () {
      final list = parseDevices({
        'success': true,
        'data': {
          'devices': [
            {
              'deviceId': 7,
              'name': 'DL1AA1100',
              'deviceImei': '864512039847211',
              'type': 'GT06N',
              'phone': '9876543210',
              'latitude': '19.1176',
              'longitude': 72.8697,
              'speed': 42.5,
              'course': 90,
              'ignition': 'true',
              'status': 'online',
              'deviceFixTime': '2026-11-26T10:00:00Z',
              'lastUpdate': '2026-11-26T10:00:05Z',
              'truckId': 'abc',
              'truckRegistration': 'MH12AB1234',
            },
            {
              'name': 'OLD-UNIT',
              'deviceImei': '1',
              'latitude': 19.0,
              'longitude': 72.8,
              'speed': 0,
              'source': 'cached',
              'lastSeenAt': '2026-11-25T08:00:00Z',
              'truckRegistration': null,
            },
            {
              'name': 'VOLT-UNIT',
              'deviceImei': '3',
              'latitude': 19.0,
              'longitude': 72.8,
              'external_power': '12.8',
              'soc': '12.8',
              'fuelPct': 13,
              'batteryLevel': 240,
              'totalDistance': 34123129.23,
              'odometer': 34123,
              'daily_distance': 13791.3,
              'vehicle_status': 'Dormant',
            },
            {
              'name': 'IDLE-UNIT',
              'deviceImei': '2',
              'latitude': 19.0,
              'longitude': 72.8,
              'speed': 0,
              'ignition': true,
              'status': 'online',
            },
          ],
        },
      });

      expect(list, hasLength(4));
      final a = list[0];
      expect(a.title, 'MH12 AB 1234');
      expect(a.registration, 'MH12AB1234');
      expect(a.isLinked, isTrue);
      expect(a.status, VehicleStatus.moving);
      expect(a.position!.latitude, closeTo(19.1176, 1e-6));
      expect(a.ignition, isTrue);

      final b = list[1];
      expect(b.cached, isTrue);
      expect(b.status, VehicleStatus.offline);
      expect(b.isLinked, isFalse);
      expect(b.title, 'OLD-UNIT');

      expect(list[3].status, VehicleStatus.idle);
      final volt = list[2];
      expect(volt.externalVoltage, 12.8);
      expect(volt.externalPower, true);
      expect(volt.fuelPct, isNull);
      expect(volt.batteryLevel, isNull);
      expect(volt.odometerKm, closeTo(34123.13, 0.01));
      expect(volt.todayKm, closeTo(13.79, 0.01));
      expect(volt.vendorStatus, 'Dormant');
    });

    test('formats registrations for display', () {
      expect(prettyPlate('MH12AB1234'), 'MH12 AB 1234');
      expect(prettyPlate('dl1aa1100'), 'DL1 AA 1100');
      expect(prettyPlate('MH04 X 12'), 'MH04 X 12');
      expect(prettyPlate('TRACKER-7'), 'TRACKER-7');
    });

    test('parses a single device response', () {
      final d = parseDevice({
        'data': {
          'device': {'name': 'X', 'deviceImei': '9', 'speed': 0},
        },
      });
      expect(d!.imei, '9');
      expect(d.position, isNull);
      expect(d.status, VehicleStatus.offline);
    });
  });

  group('GPS owner access (GPS_OWNER_FULL_FLOW.md)', () {
    AppUser user(String role, Object? pages) => AppUser.fromJson({
      'id': '1',
      'name': 'Harsh',
      'email': 'gps@gmail.com',
      'role': role,
      'page_permissions': pages,
    });

    test('gps_owner needs the tracking page granted', () {
      expect(user('gps_owner', null).hasTrackingAccess, isFalse);
      expect(user('gps_owner', <String>[]).hasTrackingAccess, isFalse);
      expect(user('gps_owner', ['tracking']).hasTrackingAccess, isTrue);
      expect(user('gps_owner', '["tracking"]').hasTrackingAccess, isTrue);
    });

    test('admin always has access; only admin/staff can link trucks', () {
      expect(user('admin', null).hasTrackingAccess, isTrue);
      expect(user('admin', null).canLinkTrucks, isTrue);
      expect(user('staff', ['tracking']).canLinkTrucks, isTrue);
      expect(user('gps_owner', ['tracking']).canLinkTrucks, isFalse);
    });

    test('non-tracking roles are rejected', () {
      expect(user('client', null).isTrackingRole, isFalse);
      expect(user('driver', null).isTrackingRole, isFalse);
      expect(user('gps_owner', null).isTrackingRole, isTrue);
    });

    test('permissions survive a save/restore round trip', () {
      final u = user('gps_owner', ['tracking']);
      final back = AppUser.fromJson(u.toJson());
      expect(back.pagePermissions, ['tracking']);
      expect(back.isGpsOwner, isTrue);
    });
  });
}
