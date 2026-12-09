import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

import 'core/prefs.dart';
import 'core/push.dart';
import 'data/parking.dart';
import 'core/theme/app_theme.dart';
import 'data/auth/auth_controller.dart';
import 'data/tracking/fleet_source.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/no_access_screen.dart';
import 'features/shell/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Some phones (seen on an Oppo CPH2757) never redraw Google Maps when
  // it is shown through a texture: only the beige background appears.
  // Hybrid composition hosts the native map view directly and avoids that.
  final maps = GoogleMapsFlutterPlatform.instance;
  if (maps is GoogleMapsFlutterAndroid) maps.useAndroidViewSurface = true;
  await Future.wait([auth.restore(), prefs.load(), parking.load()]);
  parking.messenger = _messenger;
  runApp(const GadidostGpsApp());
  // After the first frame so a slow Firebase start never delays the UI.
  await push.init();
}

final _messenger = GlobalKey<ScaffoldMessengerState>();

class GadidostGpsApp extends StatelessWidget {
  const GadidostGpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => MaterialApp(
        title: 'Gadidost GPS',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: prefs.themeMode,
        // Android draws edge-to-edge: keep every screen above the system
        // navigation bar, which gets the page colour behind it.
        builder: (context, child) => ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SafeArea(top: false, left: false, right: false, child: child!),
        ),
        home: const _Root(),
      ),
    );
  }
}

/// Switches between login and the app as the session changes — including
/// when a refresh fails and the session is cleared from under us.
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

enum _Stage { login, noAccess, app }

class _RootState extends State<_Root> {
  late _Stage _stage = _stageNow();

  @override
  void initState() {
    super.initState();
    _enter(_stage);
    auth.addListener(_onAuth);
  }

  @override
  void dispose() {
    auth.removeListener(_onAuth);
    super.dispose();
  }

  _Stage _stageNow() {
    if (!auth.isSignedIn) return _Stage.login;
    return (auth.user?.hasTrackingAccess ?? false)
        ? _Stage.app
        : _Stage.noAccess;
  }

  void _enter(_Stage s) {
    switch (s) {
      case _Stage.app:
        startFleet(demo: auth.isDemo);
        if (!auth.isDemo) auth.refreshProfile();
      case _Stage.noAccess:
        stopFleet();
        // A restored session may predate a fresh grant — check quietly.
        auth.checkTrackingAccess();
      case _Stage.login:
        stopFleet();
    }
  }

  void _onAuth() {
    final next = _stageNow();
    if (next == _stage) return;
    _enter(next);
    // Pop any pushed routes (detail screens) before swapping roots.
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _stage = next);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: switch (_stage) {
        _Stage.app => HomeShell(key: ValueKey('app-${auth.isDemo}')),
        _Stage.noAccess => const NoAccessScreen(key: ValueKey('no-access')),
        _Stage.login => LoginScreen(
          key: const ValueKey('login'),
          notice: auth.signOutReason,
        ),
      },
    );
  }
}
