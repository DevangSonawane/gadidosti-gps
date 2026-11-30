// Renders every screen to PNG at the reference phone's size so layouts can
// be compared side by side with screenshots of the reference app.
//
//   RENDER_DIR=/tmp/shots FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) \
//     flutter test test/render_screens_test.dart
//
// Skipped unless RENDER_DIR is set.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/core/prefs.dart';
import 'package:gadidostgps/core/theme/app_theme.dart';
import 'package:gadidostgps/core/widgets/shell_widgets.dart';
import 'package:gadidostgps/data/tracking/fleet_filter.dart';
import 'package:gadidostgps/data/tracking/fleet_source.dart';
import 'package:gadidostgps/features/alerts/alerts_screen.dart';
import 'package:gadidostgps/features/reports/distance_screen.dart';
import 'package:gadidostgps/features/reports/port_screen.dart';
import 'package:gadidostgps/features/reports/stoppage_screen.dart';
import 'package:gadidostgps/features/reports/travel_screen.dart';
import 'package:gadidostgps/features/reports/trip_screen.dart';
import 'package:gadidostgps/features/expiry/expiry_screen.dart';
import 'package:gadidostgps/features/settings/settings_screen.dart';
import 'package:gadidostgps/features/shell/home_shell.dart';
import 'package:gadidostgps/features/vehicles/immobilize_screen.dart';
import 'package:gadidostgps/features/vehicles/playback_screen.dart';
import 'package:gadidostgps/features/vehicles/vehicle_detail_screen.dart';
import 'package:gadidostgps/features/vehicles/vehicles_screen.dart';
import 'package:gadidostgps/features/map/map_screen.dart';

final _out = Platform.environment['RENDER_DIR'];

Future<void> _loadFonts() async {
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/tools/flutter';
  final mf = '$root/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      final b = File(f).readAsBytesSync();
      l.addFont(Future.value(ByteData.sublistView(b)));
    }
    await l.load();
  }

  await load('Roboto', [
    '$mf/Roboto-Light.ttf',
    '$mf/Roboto-Regular.ttf',
    '$mf/Roboto-Medium.ttf',
    '$mf/Roboto-Bold.ttf',
  ]);
  await load('MaterialIcons', ['$mf/MaterialIcons-Regular.otf']);
  final pub = '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev';
  await load('packages/flutter_lucide/lucide', [
    '$pub/flutter_lucide-1.80.0/lib/fonts/lucide.ttf',
  ]);
}

void main() {
  if (_out == null) {
    test('render screens (set RENDER_DIR to run)', () {}, skip: true);
    return;
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // flutter_map's tile cache asks path_provider for a folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
    await _loadFonts();
    Directory(_out!).createSync(recursive: true);
  });

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget child, {
    bool dark = true,
    Future<void> Function()? after,
  }) async {
    tester.view.physicalSize = const Size(1280, 2800);
    tester.view.devicePixelRatio = 3.5;
    tester.view.padding = const FakeViewPadding(top: 140, bottom: 154);
    prefs.themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    startFleet(demo: true);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light.copyWith(
            textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Roboto'),
          ),
          darkTheme: AppTheme.dark.copyWith(
            textTheme: AppTheme.dark.textTheme.apply(fontFamily: 'Roboto'),
          ),
          themeMode: prefs.themeMode,
          home: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'Roboto'),
            child: child,
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    if (after != null) {
      await after();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await tester.runAsync(() async {
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3.5);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final cases = <String, Widget Function()>{
    'dashboard': () => const HomeShell(),
    'status': () => VehiclesScreen(
      filter: ValueNotifier(FleetFilter.all),
      onTrack: (_) {},
    ),
    'live': () => MapScreen(active: false, onTrack: (_) {}),
    'detail': () => VehicleDetailScreen(
      id: fleetSource.vehicles[3].id,
      onTrack: (_) {},
    ),
    'playback': () => PlaybackScreen(vehicle: fleetSource.vehicles[0]),
    'immobilize': () => ImmobilizeScreen(vehicle: fleetSource.vehicles[0]),
    'travel': () => const TravelScreen(),
    'trip': () => const TripScreen(),
    'stoppage': () => const StoppageScreen(),
    'port': () => const PortScreen(),
    'distance': () => const DistanceScreen(),
    'alerts': () => const AlertsScreen(),
    'expiry': () => const ExpiryScreen(),
    'settings': () => const SettingsScreen(),
  };

  for (final dark in [true, false]) {
    for (final e in cases.entries) {
      testWidgets('${dark ? 'dark' : 'light'} ${e.key}', (tester) async {
        await shot(
          tester,
          '${dark ? 'dark' : 'light'}_${e.key}',
          Builder(builder: (_) => e.value()),
          dark: dark,
        );
      });
    }
    testWidgets('${dark ? 'dark' : 'light'} drawer', (tester) async {
      await shot(
        tester,
        '${dark ? 'dark' : 'light'}_drawer',
        const HomeShell(),
        dark: dark,
        after: () async => openMenu(),
      );
    });
  }
}
