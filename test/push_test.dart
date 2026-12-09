import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/core/push.dart';

void main() {
  test('push payload names the vehicle by any IMEI key', () {
    expect(
      imeiOf({'imei': '869727073796771', 'alertId': 'a1'}),
      '869727073796771',
    );
    expect(imeiOf({'device_imei': ' 42 '}), '42');
    expect(imeiOf({'deviceImei': '7'}), '7');
    expect(imeiOf({'alertId': 'a1'}), isNull);
    expect(imeiOf({'imei': ''}), isNull);
  });
}
