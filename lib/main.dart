import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme/app_theme.dart';
import 'data/auth/auth_controller.dart';
import 'data/tracking/fleet_source.dart';
import 'features/auth/login_screen.dart';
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

class _RootState extends State<_Root> {
  bool _signedIn = auth.isSignedIn;
  bool _wasLive = false;

  @override
  void initState() {
    super.initState();
    if (_signedIn) _start();
    auth.addListener(_onAuth);
  }

  @override
  void dispose() {
    auth.removeListener(_onAuth);
    super.dispose();
  }

  void _start() {
    _wasLive = !auth.isDemo;
    startFleet(demo: auth.isDemo);
    if (!auth.isDemo) auth.refreshProfile();
  }

  void _onAuth() {
    final now = auth.isSignedIn;
    if (now == _signedIn) return;
    if (now) {
      _start();
    } else {
      stopFleet();
    }
    // Pop any pushed routes (detail screens) before swapping roots.
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _signedIn = now);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: _signedIn
          ? HomeShell(key: ValueKey(_wasLive))
          : LoginScreen(
              key: const ValueKey('login'),
              notice: auth.signOutReason,
            ),
    );
  }
}
