import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'data/auth/auth_controller.dart';
import 'data/tracking/fleet_source.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/no_access_screen.dart';
import 'features/shell/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  await auth.restore();
  runApp(const GadidostGpsApp());
}

class GadidostGpsApp extends StatelessWidget {
  const GadidostGpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gadidost GPS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _Root(),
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
