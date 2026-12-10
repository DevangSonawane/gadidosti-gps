import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/prefs.dart';
import '../../core/push.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/parking.dart';
import '../../data/tracking/fleet_source.dart';
import '../../core/network/api_client.dart';
import '../../data/reports/reports.dart';
import '../../data/reports/today_alerts.dart';
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../alerts/alerts_screen.dart';
import '../announcements/announcements_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../expiry/expiry_screen.dart';
import '../map/map_screen.dart';
import '../mechanics/mechanics_screen.dart';
import '../reports/distance_screen.dart';
import '../reports/port_screen.dart';
import '../reports/stoppage_screen.dart';
import '../reports/travel_screen.dart';
import '../reports/trip_screen.dart';
import '../settings/settings_screen.dart';
import '../vehicles/vehicle_detail_screen.dart';
import '../vehicles/vehicles_screen.dart';

/// Drawer entries, in the reference order.
enum _Item {
  dashboard('Dashboard', LucideIcons.gauge),
  live('Live Tracking', LucideIcons.map_pin),
  status('Vehicle Status', LucideIcons.truck),
  announcement('Announcement Detail', LucideIcons.megaphone),
  travel('Travel Summary', LucideIcons.car_front),
  trip('Trip Summary', LucideIcons.route),
  stoppage('Stoppage Summary', LucideIcons.octagon),
  alert('Alert', LucideIcons.triangle_exclamation_point),
  mechanics('Nearby Mechanics', LucideIcons.wrench),
  port('Digital Port Summary', LucideIcons.plug),
  distance('Distance Summary', LucideIcons.waypoints),
  expiry('Vehicle Expiry', LucideIcons.calendar_clock),
  settings('Settings', LucideIcons.settings);

  const _Item(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Alert, Nearby Mechanics, Distance Summary and Settings open as pushed
  /// pages with a back arrow; the rest replace the shell's content.
  bool get pushed =>
      this == alert ||
      this == mechanics ||
      this == distance ||
      this == settings;
}

/// App shell: a full-height menu behind the current screen, which shrinks
/// into a rounded card on the right when the menu opens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  late final _menu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late _Item _page = _startItem;
  final _statusFilter = ValueNotifier(FleetFilter.all);
  final _mapKey = GlobalKey<MapScreenState>();
  bool _mapBuilt = false;

  _Item get _startItem => switch (prefs.startScreen) {
    StartScreen.dashboard => _Item.dashboard,
    StartScreen.live => _Item.live,
    StartScreen.status => _Item.status,
  };

  @override
  void initState() {
    super.initState();
    registerMenuOpener(_openMenu);
    fleetSource.addListener(_onFleet);
    pushTarget.addListener(_onPush);
    todayAlerts.start();
    // A notification tapped before sign-in or while the app was closed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPush());
  }

  void _onFleet() {
    parking.check(fleetSource);
    if (_pendingPush != null) _onPush();
  }

  /// IMEI from a tapped notification, held until the fleet has loaded it.
  String? _pendingPush;

  void _onPush() {
    final target = pushTarget.value ?? _pendingPush;
    if (target == null || !mounted) return;
    pushTarget.value = null;
    final nav = Navigator.of(context);
    if (target.isEmpty) {
      _pendingPush = null;
      nav.push(MaterialPageRoute<void>(builder: (_) => const AlertsScreen()));
      return;
    }
    if (fleetSource.byId(target) == null) {
      _pendingPush = target; // Fleet not loaded yet; retry on next update.
      return;
    }
    _pendingPush = null;
    nav.popUntil((r) => r.isFirst);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => VehicleDetailScreen(id: target, onTrack: _trackOnMap),
      ),
    );
  }

  @override
  void dispose() {
    registerMenuOpener(null);
    fleetSource.removeListener(_onFleet);
    pushTarget.removeListener(_onPush);
    todayAlerts.stop();
    _menu.dispose();
    _statusFilter.dispose();
    super.dispose();
  }

  /// A left-edge swipe is pulling the menu open.
  bool _edgeDrag = false;

  void _openMenu() {
    FocusManager.instance.primaryFocus?.unfocus();
    _menu.forward();
  }

  void _closeMenu() => _menu.reverse();

  void _select(_Item it) {
    HapticFeedback.selectionClick();
    if (it.pushed) {
      _closeMenu();
      final page = switch (it) {
        _Item.alert => const AlertsScreen(),
        _Item.mechanics => const MechanicsScreen(),
        _Item.distance => const DistanceScreen(),
        _ => const SettingsScreen(),
      };
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
      return;
    }
    setState(() => _page = it);
    _closeMenu();
  }

  void _openStatus(FleetFilter f) {
    _statusFilter.value = f;
    setState(() => _page = _Item.status);
  }

  void _trackOnMap(TrackedVehicle v) {
    setState(() => _page = _Item.live);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mapKey.currentState?.focus(v),
    );
  }

  Widget? _other() => switch (_page) {
    _Item.announcement => const AnnouncementsScreen(),
    _Item.travel => const TravelScreen(),
    _Item.trip => const TripScreen(),
    _Item.stoppage => const StoppageScreen(),
    _Item.port => const PortScreen(),
    _Item.expiry => const ExpiryScreen(),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final other = _other();
    if (_page == _Item.live) _mapBuilt = true;
    final mainIndex = switch (_page) {
      _Item.live => 1,
      _Item.status => 2,
      _ => 0,
    };
    final content = Stack(
      children: [
        Offstage(
          offstage: other != null,
          child: IndexedStack(
            index: mainIndex,
            children: [
              DashboardScreen(onOpen: _openStatus),
              // The Google Map (a native view) is only created once Live
              // Tracking is first opened, not at launch behind the dashboard.
              if (_mapBuilt || _page == _Item.live)
                MapScreen(
                  key: _mapKey,
                  active: _page == _Item.live,
                  onTrack: _trackOnMap,
                )
              else
                const SizedBox.shrink(),
              VehiclesScreen(
                filter: _statusFilter,
                onTrack: _trackOnMap,
                active: _page == _Item.status,
              ),
            ],
          ),
        ),
        ?other,
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_menu.value > 0) {
          _closeMenu();
        } else if (_page != _startItem) {
          setState(() => _page = _startItem);
        } else {
          SystemNavigator.pop();
        }
      },
      child: ColoredBox(
        color: p.isDark ? const Color(0xFF1C1C21) : const Color(0xFFF4F5F8),
        child: AnimatedBuilder(
          animation: _menu,
          builder: (context, _) {
            final t = Curves.easeOutCubic.transform(_menu.value);
            return LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final h = c.maxHeight;
                // Card geometry from the reference: scale 0.65, left edge
                // at 66% of the width, vertically centred.
                final scale = 1 - 0.35 * t;
                final dx = w * 0.657 * t;
                final ghostScale = 1 - 0.43 * t;
                final ghostDx = w * 0.628 * t;
                return Stack(
                  children: [
                    if (t > 0)
                      Opacity(
                        opacity: t,
                        child: Material(
                          type: MaterialType.transparency,
                          child: _Menu(
                            current: _page,
                            onSelect: _select,
                            width: w * 0.66,
                          ),
                        ),
                      ),
                    if (t > 0)
                      Transform(
                        transform: Matrix4.identity()
                          ..translateByDouble(
                            ghostDx,
                            h * (1 - ghostScale) / 2,
                            0,
                            1,
                          )
                          ..scaleByDouble(ghostScale, ghostScale, 1, 1),
                        child: Container(
                          width: w,
                          height: h,
                          decoration: BoxDecoration(
                            color: p.surface.withValues(alpha: 0.55 * t),
                            borderRadius: BorderRadius.circular(40),
                          ),
                        ),
                      ),
                    Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(dx, h * (1 - scale) / 2, 0, 1)
                        ..scaleByDouble(scale, scale, 1, 1),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(36 * t),
                        child: Stack(
                          children: [
                            SizedBox(width: w, height: h, child: content),
                            if (t > 0)
                              Positioned.fill(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _closeMenu,
                                  onHorizontalDragUpdate: (d) => _menu.value -=
                                      d.primaryDelta! / (w * 0.657),
                                  onHorizontalDragEnd: (d) =>
                                      (d.primaryVelocity ?? 0) < -200 ||
                                          _menu.value < 0.5
                                      ? _closeMenu()
                                      : _menu.forward(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // Swipe right from the left edge to pull the menu open.
                    // Edge-only so it doesn't fight map panning or lists.
                    if (t == 0 || _edgeDrag)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: 24,
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (_) {
                            _edgeDrag = true;
                            FocusManager.instance.primaryFocus?.unfocus();
                          },
                          onHorizontalDragCancel: () {
                            _edgeDrag = false;
                            if (_menu.value > 0) _closeMenu();
                          },
                          onHorizontalDragUpdate: (d) =>
                              _menu.value += d.primaryDelta! / (w * 0.657),
                          onHorizontalDragEnd: (d) {
                            _edgeDrag = false;
                            (d.primaryVelocity ?? 0) > 200 || _menu.value > 0.5
                                ? _menu.forward()
                                : _closeMenu();
                          },
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.current,
    required this.onSelect,
    required this.width,
  });

  final _Item current;
  final ValueChanged<_Item> onSelect;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final user = auth.user;
    final name = user == null
        ? (auth.isDemo ? 'demo' : '')
        : (user.email.contains('@') ? user.email.split('@').first : user.name);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: p.isDark
              ? const [Color(0xFF1C1C21), Color(0xFF26272E), Color(0xFF1C1C21)]
              : const [Color(0xFFF4F5F8), Color(0xFFFFFFFF), Color(0xFFF4F5F8)],
        ),
      ),
      child: SafeArea(
        child: SizedBox(
          width: math.max(width, 250),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 26, 8, 0),
                child: Row(
                  children: [
                    Container(
                      width: 57,
                      height: 57,
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF14536D),
                          width: 2.5,
                        ),
                      ),
                      child: const GdLogo(),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? 'Gadidost GPS' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, color: p.text),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                _Link(
                                  'Change Password',
                                  () => showChangePassword(context),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                  ),
                                  child: Text(
                                    '|',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                                _Link('Logout', () => _logout(context)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                child: GestureDetector(
                  onTap: () => openLink(
                    context,
                    Uri(scheme: 'mailto', path: 'support@gadidost.com'),
                  ),
                  child: Text.rich(
                    TextSpan(
                      text: 'Support : ',
                      style: const TextStyle(color: AppPalette.link),
                      children: [
                        TextSpan(
                          text: 'support@gadidost.com',
                          style: TextStyle(color: p.text),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final it in _Item.values)
                      InkWell(
                        onTap: () => onSelect(it),
                        child: SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              const SizedBox(width: 41),
                              Icon(it.icon, size: 20, color: AppPalette.link),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Text(
                                  it.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: it == current
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: it == current
                                        ? AppPalette.link
                                        : p.text,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const ChoiceDialog(
        title: 'Logout',
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Are you sure you want to logout?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await auth.logout();
  }
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Text(
      label,
      style: const TextStyle(fontSize: 12.5, color: AppPalette.link),
    ),
  );
}

/// The reference Change Password dialog: lock illustration on a grey band,
/// three underlined password fields with show/hide, Cancel · Apply.
Future<void> showChangePassword(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _ChangePassword());

class _ChangePassword extends StatefulWidget {
  const _ChangePassword();

  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  final _show = [false, false, false];
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final err = _old.text.isEmpty
        ? 'Enter your old password'
        : _new.text.length < 6
        ? 'New password must be at least 6 characters'
        : _new.text != _again.text
        ? 'Passwords don’t match'
        : null;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await reports.changePassword(_old.text, _new.text);
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'Password changed');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = switch (e) {
            UnsupportedError(:final message) => message,
            ApiException(:final message) => message,
            _ => 'Something went wrong',
          };
        });
      }
    }
  }

  Widget _field(int i, String hint, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: c,
      obscureText: !_show[i],
      style: const TextStyle(fontSize: 15, color: Color(0xFF202026)),
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 10),
        suffixIcon: IconButton(
          onPressed: () => setState(() => _show[i] = !_show[i]),
          icon: Icon(
            _show[i] ? LucideIcons.eye_off : LucideIcons.eye,
            color: const Color(0xFF8C8C8C),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return IllustratedDialog(
      icon: LucideIcons.lock_open,
      title: 'Change Password',
      grey: true,
      busy: _busy,
      onApply: _apply,
      children: [
        _field(0, 'Old password', _old),
        _field(1, 'New password', _new),
        _field(2, 'Retype password', _again),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: AppPalette.stop),
            ),
          ),
      ],
    );
  }
}
