import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadidostgps/core/theme/app_theme.dart';
import 'package:gadidostgps/data/tracking/fleet_source.dart';
import 'package:gadidostgps/features/shell/home_shell.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => Directory.systemTemp.path,
        );
  });

  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // The test font is wider than Inter; overflow warnings aren't the point.
    final prev = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.toString().contains('overflowed')) prev?.call(d);
    };
    addTearDown(() => FlutterError.onError = prev);
    startFleet(demo: true);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const HomeShell()),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  testWidgets('swiping right from the left edge opens the menu', (
    tester,
  ) async {
    await pumpShell(tester);
    expect(find.text('Trip Summary'), findsNothing);

    await tester.dragFrom(const Offset(4, 400), const Offset(250, 0));
    await settle(tester);
    expect(find.text('Trip Summary'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a short slow edge swipe snaps back closed', (tester) async {
    await pumpShell(tester);
    final g = await tester.startGesture(const Offset(4, 400));
    await g.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await g.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 400));
    await g.up();
    await settle(tester);
    expect(find.text('Trip Summary'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
