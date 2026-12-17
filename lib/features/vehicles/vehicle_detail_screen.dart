import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_client.dart';
import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/app_widgets.dart' show mapsUri, openLink;
import '../../core/widgets/gmap.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/fleet.dart' show VehicleStatus, fleetNow;
import '../../data/reports/reports.dart';
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/geo_address.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../alerts/alerts_screen.dart';
import '../mechanics/mechanics_screen.dart';
import 'immobilize_screen.dart';
import 'playback_screen.dart';
import 'vehicle_widgets.dart';
import '../../data/reports/today_alerts.dart';

const _cOdo = Color(0xFFBF59EE);
const _cSpeed = Color(0xFFEF6190);
const _cFuel = Color(0xFF91B417);
const _cDist = Color(0xFF30ABE4);
const _cPark = Color(0xFFE94646);
const _cDur = Color(0xFF40B40D);

/// One vehicle: map with five controls, a pull-up sheet (address, status
/// since, driver, licence, ports, stats grid, linked truck) and the
/// Playback · Alert · Share · Immobilize bar.
class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({
    super.key,
    required this.id,
    required this.onTrack,
  });

  final String id;
  final ValueChanged<TrackedVehicle> onTrack;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen>
    with SingleTickerProviderStateMixin {
  GoogleMapController? _map;
  late final Ticker _ticker;
  Duration _lastFrame = Duration.zero;
  bool _ready = false;
  bool _follow = true;
  final _frame = ValueNotifier(0);
  LatLng? _lastPos;
  double? _lastHeading;

  /// Redraw on the next tick even if the truck hasn't moved (zoom changed,
  /// follow turned back on…).
  bool _forceFrame = true;

  // The map fills the screen behind the pull-up sheet; these keep the
  // vehicle centred in the part of the map the sheet doesn't cover.
  double _bodyH = 0;
  double _extent = 0;
  Offset get _lift => Offset(0, -_bodyH * _extent / 2);

  /// Camera target that puts [p] in the middle of the uncovered map.
  LatLng _aim(LatLng p, double zoom) => shiftByPx(p, zoom, -_lift);
  double _zoom = 16.5;
  late TrackedVehicle _last = fleetSource.byId(widget.id)!;

  FleetSource get _src => fleetSource;

  /// Today's counters from the history (live devices only).
  VehicleToday? _today;
  Timer? _todayTimer;

  Future<void> _loadToday() async {
    try {
      final t = await reports.today(widget.id);
      if (mounted) setState(() => _today = t);
    } catch (_) {
      // Keep the last figures; the sheet shows "--" until one load works.
    }
  }

  TrackedVehicle get _v => _last = _src.byId(widget.id) ?? _last;

  /// `currentStop` from the last single-device fetch. The 10 s fleet-list
  /// poll replaces the vehicle with a copy that never carries it, so it's
  /// kept here and re-fetched with the minute timer.
  CurrentStop? _stop;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      if (!mounted) return;
      // The marker lives in the native map: update it ~8×/s, not per frame.
      if (elapsed - _lastFrame < const Duration(milliseconds: 120) &&
          elapsed >= _lastFrame) {
        return;
      }
      _lastFrame = elapsed;
      final f = _src.fix(_v, fleetNow);
      // Parked truck: same spot as last tick, so skip the native camera
      // call and the redraw (they used to run 8×/s regardless).
      final moved = f.pos != _lastPos || f.heading != _lastHeading;
      if (!moved && !_forceFrame) return;
      _forceFrame = false;
      _lastPos = f.pos;
      _lastHeading = f.heading;
      if (_ready && _follow && f.pos != null) {
        _map?.animateCamera(
          CameraUpdate.newLatLng(_aim(f.pos!, _zoom).g),
          duration: const Duration(milliseconds: 120),
        );
      }
      // Only the marker, trail and scale bar redraw on each tick; the rest
      // of the screen (and the pull-up sheet) rebuilds on new positions.
      _frame.value++;
    })..start();
    prefs.addListener(_onPrefs);
    markerIcons.addListener(_onPrefs);
    _src.addListener(_onPrefs);
    todayAlerts.addListener(_onPrefs);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refresh();
      _loadToday();
    });
    _todayTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _loadToday();
      _refresh();
    });
  }

  @override
  void dispose() {
    prefs.removeListener(_onPrefs);
    markerIcons.removeListener(_onPrefs);
    _src.removeListener(_onPrefs);
    todayAlerts.removeListener(_onPrefs);
    _todayTimer?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onPrefs() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    try {
      final fresh = await _src.refreshOne(_v);
      if (mounted && fresh != null) {
        setState(() => _stop = fresh.currentStop);
      }
    } on ApiException catch (_) {
      // Keep showing the last copy; the list poll will retry.
    }
  }

  void _recenter() {
    final p = _src.fix(_v, fleetNow).pos;
    if (p == null || !_ready) return;
    _forceFrame = true;
    setState(() => _follow = true);
    _map?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: _aim(p, 16.5).g, zoom: 16.5),
      ),
    );
  }

  void _directions(LatLng? p) {
    if (p == null) return toast(context, 'No position reported yet');
    openLink(
      context,
      Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}',
      ),
    );
  }

  void _share(TrackedVehicle v, LatLng? p) {
    if (p == null) return toast(context, 'No position reported yet');
    SharePlus.instance.share(
      ShareParams(
        text:
            '${v.title}\n${formatStamp(v.lastActivity)}\n${mapsUri(p.latitude, p.longitude)}',
      ),
    );
  }

  Future<void> _settings() async {
    var geo = prefs.showGeofence;
    var pct = prefs.showBatteryPct;
    var volt = prefs.showBatteryVolt;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ChoiceDialog(
          title: 'Settings',
          children: [
            CheckRow(
              label: 'Show Geofence',
              checked: geo,
              onTap: () => set(() => geo = !geo),
            ),
            CheckRow(
              label: 'Show Battery Percentage',
              checked: pct,
              onTap: () => set(() => pct = !pct),
            ),
            CheckRow(
              label: 'Show Battery Voltage',
              checked: volt,
              onTap: () => set(() => volt = !volt),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      prefs.showGeofence = geo;
      prefs.showBatteryPct = pct;
      prefs.showBatteryVolt = volt;
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_src.byId(widget.id) == null) return const _Unassigned();
    final v = _v;
    final f = _src.fix(v, fleetNow);
    final pos = f.pos;
    final color = statusColor(v);

    return Scaffold(
      appBar: ShellBar(
        back: true,
        title: v.title,
        subtitle: formatStamp(v.lastActivity),
        actions: [
          BarAction(
            icon: LucideIcons.settings,
            tooltip: 'Settings',
            onTap: _settings,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, c) {
          const mapH = 233.0;
          final peek = (c.maxHeight - mapH) / c.maxHeight;
          _bodyH = c.maxHeight;
          if (_extent == 0) _extent = peek;
          return Stack(
            children: [
              Positioned.fill(
                child: pos == null
                    ? ColoredBox(
                        color: p.mapBg,
                        child: Center(
                          child: Text(
                            'No position reported yet',
                            style: TextStyle(color: p.textSecondary),
                          ),
                        ),
                      )
                    : ColoredBox(
                        color: p.mapBg,
                        child: ValueListenableBuilder(
                          valueListenable: _frame,
                          builder: (context, _, _) {
                            final now = _src.fix(_v, fleetNow);
                            final icon = markerIcons.truck(_v.status, 24);
                            return AppGoogleMap(
                              initialCamera: CameraPosition(
                                target: _aim(pos, _zoom).g,
                                zoom: _zoom,
                              ),
                              polylines: _trail(_v),
                              markers: {
                                if (icon != null)
                                  Marker(
                                    markerId: const MarkerId('vehicle'),
                                    position: (now.pos ?? pos).g,
                                    icon: icon,
                                    anchor: const Offset(0.5, 0.5),
                                    rotation: now.heading,
                                    flat: true,
                                  ),
                              },
                              onMapCreated: (m) => setState(() {
                                _map = m;
                                _ready = true;
                              }),
                              onCameraMove: (cam) {
                                _zoom = cam.zoom;
                                _forceFrame = true;
                              },
                              onUserGesture: () {
                                if (_follow) setState(() => _follow = false);
                              },
                            );
                          },
                        ),
                      ),
              ),
              Positioned(
                top: 6,
                left: 10,
                child: ValueListenableBuilder(
                  valueListenable: _frame,
                  builder: (context, _, _) =>
                      ScaleBar(metersPerPixel: _mpp(pos)),
                ),
              ),
              Positioned(
                top: 20,
                right: 10,
                child: Column(
                  children: [
                    MapFab(
                      icon: Icons.my_location,
                      tooltip: 'Re-centre',
                      onTap: _recenter,
                    ),
                    MapFab(
                      icon: Icons.directions,
                      tooltip: 'Directions',
                      onTap: () => _directions(pos),
                    ),
                    MapFab(
                      icon: Icons.map,
                      tooltip: 'Open in Maps',
                      onTap: pos == null
                          ? () => toast(context, 'No position reported yet')
                          : () => openLink(
                              context,
                              mapsUri(pos.latitude, pos.longitude),
                            ),
                    ),
                    MapFab(
                      icon: Icons.layers,
                      tooltip: 'Map type',
                      onTap: () => showMapTypeDialog(context),
                    ),
                    MapFab(
                      icon: Icons.directions_car,
                      tooltip: 'Show on Live Tracking',
                      onTap: pos == null
                          ? () => toast(context, 'No position reported yet')
                          : () {
                              Navigator.of(context).pop();
                              widget.onTrack(v);
                            },
                    ),
                  ],
                ),
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _extent = n.extent;
                  return false;
                },
                child: DraggableScrollableSheet(
                  initialChildSize: peek,
                  minChildSize: 0.18,
                  maxChildSize: 1,
                  builder: (context, scroll) => Container(
                    decoration: BoxDecoration(
                      color: p.surface2,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(14),
                      ),
                    ),
                    child: ListView(
                      controller: scroll,
                      padding: EdgeInsets.zero,
                      children: _sheet(v, f, pos, color),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: _BottomBar(
        alertCount: todayAlerts.countFor(v.id),
        onPlayback: () => _push(PlaybackScreen(vehicle: v)),
        onAlert: () => _push(AlertsScreen(vehicle: v.title)),
        onShare: () => _share(v, pos),
        onImmobilize: () => _push(ImmobilizeScreen(vehicle: v)),
        onMechanics: () => _push(MechanicsScreen(vehicleId: v.id)),
      ),
    );
  }

  double _mpp(LatLng? pos) => metersPerPixel(pos?.latitude ?? 19, _zoom);

  Set<Polyline> _trail(TrackedVehicle v) {
    final pts = _src.trail(v, fleetNow);
    if (pts.length < 2) return const {};
    return {
      Polyline(
        polylineId: const PolylineId('trail'),
        points: [for (final x in pts) x.g],
        width: 4,
        color: const Color(0xFF1E4CFF),
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
        jointType: JointType.round,
      ),
    };
  }

  List<Widget> _sheet(TrackedVehicle v, LiveFix f, LatLng? pos, Color color) {
    final p = context.pal;
    final demo = v.demo;
    final bucket = FleetFilter.of(v);
    final sinceLabel = switch (bucket) {
      FleetFilter.running => 'Running Since',
      FleetFilter.idle => 'Idle Since',
      FleetFilter.stop => 'Stop Since',
      FleetFilter.inactive => 'Inactive Since',
      _ => 'No Data Since',
    };
    // When the current state began: demo figure, or worked out from the
    // live position history (the feed itself has no `statusSince`).
    final today = _today;
    final sinceAt = demo == null
        ? today?.statusSince
        : DateTime.now().subtract(Duration(minutes: demo.statusMinutes));
    final phone = v.driverPhone ?? v.simPhone ?? demo?.phone;
    String two(int n) => n.toString().padLeft(2, '0');
    String hhmm(Duration d) => '${two(d.inHours)}:${two(d.inMinutes % 60)}';
    final todayKm = todayKmOf(v) ?? today?.km;
    final odo = odometerText(v);
    // Demo-only derived figures: today's running time at ~35 km/h, the rest
    // of the day parked. Live devices only get the backend's real today-km.
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final runToday = todayKm == null || demo == null
        ? null
        : Duration(minutes: (todayKm / 35 * 60).round());
    final parkToday = runToday == null
        ? null
        : now.difference(dayStart) - runToday;
    final sinceLast = sinceAt == null ? null : now.difference(sinceAt);

    Widget row(
      IconData icon,
      Widget child, {
      Widget? trailing,
      double h = 40,
    }) => ConstrainedBox(
      constraints: BoxConstraints(minHeight: h),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 3, 6, 3),
        child: Row(
          children: [
            Icon(icon, size: 24, color: p.text),
            const SizedBox(width: 14),
            Expanded(child: child),
            ?trailing,
          ],
        ),
      ),
    );

    return [
      Center(
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 4),
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: p.isDark ? Colors.white : p.divider,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
      if (_stop != null && v.status != VehicleStatus.moving)
        _StopBanner(stop: _stop!),
      row(
        Icons.location_on,
        ListenableBuilder(
          listenable: geoAddress,
          builder: (_, _) => Text(
            placeLabel(v, pos, f.area),
            style: TextStyle(
              fontSize: 13.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
        ),
        h: 55,
      ),
      if (pos != null)
        InkWell(
          onTap: () => _push(MechanicsScreen(vehicleId: v.id)),
          child: row(
            Icons.build_rounded,
            Text(
              'Find mechanics near this location',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.action,
              ),
            ),
            trailing: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(LucideIcons.chevron_right, size: 20, color: p.action),
            ),
          ),
        ),
      Divider(height: 1, indent: 18, endIndent: 18, color: p.divider),
      row(
        Icons.watch_later_outlined,
        Row(
          children: [
            Text(sinceLabel, style: TextStyle(fontSize: 14, color: p.text)),
            const SizedBox(width: 10),
            if (sinceAt != null)
              Text(
                since(sinceAt),
                style: TextStyle(fontSize: 14, color: color),
              ),
          ],
        ),
      ),
      Divider(height: 1, indent: 18, endIndent: 18, color: p.divider),
      row(
        Icons.person,
        Text(
          driverOf(v) ?? 'Driver',
          style: TextStyle(fontSize: 14, color: p.text),
        ),
        trailing: IconButton(
          tooltip: 'Call',
          onPressed: phone == null
              ? () => toast(context, 'No phone number on record')
              : () => openLink(context, Uri(scheme: 'tel', path: phone)),
          icon: Icon(Icons.call, size: 22, color: p.action),
        ),
      ),
      Container(
        color: p.band,
        padding: const EdgeInsets.fromLTRB(30, 8, 12, 0),
        child: Row(
          children: [
            Text(
              'Licence Expire On',
              style: TextStyle(fontSize: 13.5, color: p.text),
            ),
            const SizedBox(width: 10),
            Text(
              ' : ${demo == null ? '--' : dmy(DateTime.now().add(Duration(days: 200 + demo.id * 3)))}',
              style: TextStyle(fontSize: 13.5, color: p.text),
            ),
          ],
        ),
      ),
      Container(
        color: p.band,
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
        child: Row(
          children: [
            if (prefs.showBatteryVolt)
              SizedBox(
                width: 80,
                child: Column(
                  children: [
                    const Icon(
                      Icons.battery_charging_full,
                      size: 24,
                      color: _cFuel,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      demo != null
                          ? '12.7 Voltage'
                          : v.externalVoltage == null
                          ? '-- Voltage'
                          : '${v.externalVoltage!.toStringAsFixed(1)} Voltage',
                      style: const TextStyle(fontSize: 10.5, color: _cFuel),
                    ),
                  ],
                ),
              ),
            Expanded(child: PortStrip(vehicle: v, iconSize: 20, spread: true)),
          ],
        ),
      ),
      _GridRow(
        cells: [
          _Cell(
            odo ?? '--',
            v.odometerOverridden ? 'Odometer (corrected)' : 'Odometer',
            _cOdo,
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => _OdometerSheet(vehicle: v),
            ),
          ),
          _Cell('${f.speed} km/h', 'Speed', _cSpeed),
          _Cell(fuelOf(v) == null ? '--' : '${fuelOf(v)}', 'Fuel', _cFuel),
        ],
      ),
      _GridRow(
        icon: Icons.add_road,
        middle: 'Distance',
        cells: [
          _Cell(
            demo != null
                ? (todayKm == null ? '--' : '${(todayKm * 0.27).round()} km')
                : today?.sinceStopKm == null
                ? '--'
                : '${today!.sinceStopKm!.toStringAsFixed(1)} km',
            'From Last Stop',
            _cDist,
          ),
          _Cell(
            todayKm == null ? '--' : '${todayKm.toStringAsFixed(1)} km',
            'Total',
            _cDist,
          ),
        ],
      ),
      _GridRow(
        icon: Icons.local_parking,
        middle: 'Parking',
        cells: [
          _Cell(
            demo == null
                ? (today?.atStopFor == null ? '--' : hhmm(today!.atStopFor!))
                : sinceLast == null
                ? '--'
                : (bucket == FleetFilter.running ? '00:00' : hhmm(sinceLast)),
            'At Last Stop',
            _cPark,
          ),
          _Cell(
            demo == null
                ? (today?.parked == null ? '--' : hhmm(today!.parked!))
                : parkToday == null || parkToday.isNegative
                ? '--'
                : hhmm(parkToday),
            'Total',
            _cPark,
          ),
        ],
      ),
      _GridRow(
        icon: Icons.timer_outlined,
        middle: 'Duration',
        cells: [
          _Cell(
            demo == null
                ? (today?.sinceStopFor == null
                      ? '--'
                      : hhmm(today!.sinceStopFor!))
                : sinceLast == null
                ? '--'
                : (bucket == FleetFilter.running ? hhmm(sinceLast) : '00:00'),
            'From Last Stop',
            _cDur,
          ),
          _Cell(
            demo == null
                ? (today?.running == null ? '--' : hhmm(today!.running!))
                : runToday == null
                ? '--'
                : hhmm(runToday),
            'Total',
            _cDur,
          ),
        ],
      ),
      _TrackerRow(vehicle: v, onSaved: _refresh),
      Divider(height: 1, indent: 18, endIndent: 18, color: p.divider),
      _LinkedTruckRow(vehicle: v),
      SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
    ];
  }
}

class _Cell {
  const _Cell(this.value, this.label, this.color, {this.onTap});

  final String value;
  final String label;
  final Color color;

  /// Makes the cell tappable and adds a small pencil to its label.
  final VoidCallback? onTap;
}

/// Three-column band; with [middle] the centre is an icon + label.
class _GridRow extends StatelessWidget {
  const _GridRow({required this.cells, this.icon, this.middle});

  final List<_Cell> cells;
  final IconData? icon;
  final String? middle;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget cell(_Cell c) {
      final body = Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            c.value,
            maxLines: 1,
            style: TextStyle(fontSize: 14.5, color: c.color),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  c.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: p.text),
                ),
              ),
              if (c.onTap != null) ...[
                const SizedBox(width: 3),
                Icon(LucideIcons.pencil, size: 11, color: p.textSecondary),
              ],
            ],
          ),
        ],
      );
      return Expanded(
        child: c.onTap == null
            ? body
            : InkWell(
                onTap: c.onTap,
                child: SizedBox.expand(child: body),
              ),
      );
    }

    return Container(
      height: 60,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.divider)),
      ),
      child: Row(
        children: middle == null
            ? [
                cell(cells[0]),
                VerticalDivider(width: 1, color: p.divider),
                cell(cells[1]),
                VerticalDivider(width: 1, color: p.divider),
                cell(cells[2]),
              ]
            : [
                cell(cells[0]),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: p.textSecondary),
                      const SizedBox(height: 2),
                      Text(
                        middle!,
                        style: TextStyle(fontSize: 15, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                cell(cells[1]),
              ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.alertCount,
    required this.onPlayback,
    required this.onAlert,
    required this.onShare,
    required this.onImmobilize,
    required this.onMechanics,
  });

  final int alertCount;
  final VoidCallback onPlayback, onAlert, onShare, onImmobilize, onMechanics;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget item(
      IconData icon,
      String label,
      VoidCallback onTap, {
      int? badge,
    }) => Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 30, color: p.text),
                if (badge != null)
                  Positioned(
                    right: -8,
                    top: -4,
                    child: Container(
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppPalette.stop,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 10, color: p.text)),
          ],
        ),
      ),
    );
    return Material(
      color: p.bar,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              item(Icons.play_arrow_rounded, 'Playback', onPlayback),
              item(Icons.warning_rounded, 'Alert', onAlert, badge: alertCount),
              item(Icons.build_rounded, 'Mechanic', onMechanics),
              item(Icons.share, 'Share', onShare),
              item(Icons.lock, 'Immobilize', onImmobilize),
            ],
          ),
        ),
      ),
    );
  }
}

/// Our addition: which truck this tracker is linked to (admin/staff can
/// change it — PATCH …/link-truck).
class _LinkedTruckRow extends StatelessWidget {
  const _LinkedTruckRow({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = vehicle;
    final editable = auth.user?.canLinkTrucks ?? false;
    return InkWell(
      onTap: editable
          ? () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => _LinkSheet(vehicle: v),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Row(
          children: [
            Icon(
              v.isLinked ? LucideIcons.link : LucideIcons.unlink,
              size: 22,
              color: p.text,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Linked Truck',
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    v.registration == null
                        ? 'Not linked'
                        : prettyPlate(v.registration!),
                    style: TextStyle(fontSize: 15.5, color: p.text),
                  ),
                ],
              ),
            ),
            Text(
              'IMEI ${v.imei}',
              style: TextStyle(fontSize: 12, color: p.textTertiary),
            ),
            if (editable) ...[
              const SizedBox(width: 6),
              Icon(LucideIcons.chevron_right, size: 20, color: p.textSecondary),
            ],
          ],
        ),
      ),
    );
  }
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _ctrl = TextEditingController(
    text: widget.vehicle.registration ?? '',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save(String reg) async {
    reg = reg.trim().toUpperCase().replaceAll(' ', '');
    if (reg.isNotEmpty && reg.length < 6) {
      setState(() => _error = 'Enter a valid registration, e.g. MH12AB1234');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fleetSource.linkTruck(widget.vehicle, reg);
      if (mounted) {
        Navigator.of(context).pop();
        toast(
          context,
          reg.isEmpty ? 'Tracker unlinked' : 'Linked to ${prettyPlate(reg)}',
        );
      }
    } on ApiException catch (e) {
      setState(() {
        _busy = false;
        _error = e.isNotFound
            ? 'No truck with registration $reg on Gadidost.'
            : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = widget.vehicle;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            v.isLinked ? 'Change linked truck' : 'Link to a truck',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tracker ${v.deviceName} · IMEI ${v.imei}',
            style: TextStyle(fontSize: 13.5, color: p.textSecondary),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
            ],
            onSubmitted: _save,
            style: TextStyle(
              fontSize: 17,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
            decoration: InputDecoration(
              hintText: 'MH12AB1234',
              errorText: _error,
              errorMaxLines: 2,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (v.isLinked) ...[
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _save(''),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.stop,
                        side: const BorderSide(color: AppPalette.stop),
                      ),
                      child: const Text('Unlink'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: _busy ? null : () => _save(_ctrl.text),
                    style: FilledButton.styleFrom(backgroundColor: p.action),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(v.isLinked ? 'Save' : 'Link truck'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown when the device stops being granted to this account mid-view.
class _Unassigned extends StatelessWidget {
  const _Unassigned();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: const ShellBar(title: '', back: true),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.eye_off, size: 32, color: p.textSecondary),
              const SizedBox(height: 14),
              Text(
                'No longer assigned to you',
                style: TextStyle(fontSize: 19, color: p.text),
              ),
              const SizedBox(height: 6),
              Text(
                'Your Gadidost admin has removed your access to this tracker.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: p.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Correct the lifetime odometer (`PATCH …/odometer`) when the GPS
/// vendor's reading is wrong, e.g. after a device swap. Today's km is
/// unaffected. The backend decides who may do it; a refusal is shown.
class _OdometerSheet extends StatefulWidget {
  const _OdometerSheet({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<_OdometerSheet> createState() => _OdometerSheetState();
}

class _OdometerSheetState extends State<_OdometerSheet> {
  late final _ctrl = TextEditingController(
    text: widget.vehicle.odometerKm == null
        ? ''
        : widget.vehicle.odometerKm!.round().toString(),
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final km = double.tryParse(_ctrl.text.trim().replaceAll(',', ''));
    if (km == null || km < 0 || km > 9999999) {
      setState(() => _error = 'Enter the odometer in km, e.g. 50000');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fleetSource.setOdometer(widget.vehicle, km);
      if (mounted) {
        Navigator.of(context).pop();
        toast(context, 'Odometer set to ${km.round()} km');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isForbidden
            ? 'Your account can’t correct the odometer. Ask an admin.'
            : e.message;
      });
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = widget.vehicle;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text(
            'Correct odometer',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${v.title} · use this when the GPS reading is wrong, e.g. '
            'after a device swap. Today’s km is not changed.',
            style: TextStyle(fontSize: 13.5, color: p.textSecondary),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            onSubmitted: (_) => _save(),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
            decoration: InputDecoration(
              labelText: 'Odometer',
              suffixText: 'km',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Stopped at <address> since <time>" — shown only while the vehicle is
/// idle and the backend sent a `currentStop`.
class _StopBanner extends StatelessWidget {
  const _StopBanner({required this.stop});

  final CurrentStop stop;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final pos = stop.position;
    final where =
        stop.address ??
        (pos == null
            ? null
            : geoAddress.lookup(pos) ??
                  '${pos.latitude.toStringAsFixed(5)}, '
                      '${pos.longitude.toStringAsFixed(5)}');
    final d = stop.duration;
    // A zero duration means the tracker froze its fix time while parked,
    // not that it just stopped: show the time only, never "0m".
    final forText = d == null || d.inMinutes < 1 ? null : _dur(d);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppPalette.stop.withValues(alpha: p.isDark ? 0.18 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppPalette.stop.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.local_parking, size: 20, color: AppPalette.stop),
          const SizedBox(width: 10),
          Expanded(
            child: ListenableBuilder(
              listenable: geoAddress,
              builder: (_, _) => Text.rich(
                TextSpan(
                  style: TextStyle(fontSize: 13.5, height: 1.35, color: p.text),
                  children: [
                    const TextSpan(
                      text: 'Stopped',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (where != null) ...[
                      const TextSpan(text: ' at '),
                      TextSpan(
                        text: where,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                    if (stop.since != null)
                      TextSpan(text: ' since ${formatDateTime(stop.since)}'),
                    if (forText != null) TextSpan(text: ' ($forText)'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _dur(Duration d) {
    final m = d.inMinutes;
    if (m < 60) return '${m}m';
    final h = m ~/ 60;
    if (h < 24) return m % 60 == 0 ? '${h}h' : '${h}h ${m % 60}m';
    return '${h ~/ 24}d ${h % 24}h';
  }
}

/// The tracker's own name and SIM number, with an Edit link for
/// admin/staff to correct them (`PATCH …/override`) when the vendor's
/// value is wrong or badly formatted.
class _TrackerRow extends StatelessWidget {
  const _TrackerRow({required this.vehicle, required this.onSaved});

  final TrackedVehicle vehicle;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = vehicle;
    final editable = auth.user?.canLinkTrucks ?? false;
    final corrected = v.nameOverridden || v.phoneOverridden;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 6, 12),
      child: Row(
        children: [
          Icon(LucideIcons.radio_tower, size: 22, color: p.text),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  corrected ? 'Tracker (corrected)' : 'Tracker',
                  style: TextStyle(fontSize: 13, color: p.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  v.deviceName.isEmpty ? '--' : v.deviceName,
                  style: TextStyle(fontSize: 15.5, color: p.text),
                ),
                if (v.simPhone != null)
                  Text(
                    v.simPhone!,
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
              ],
            ),
          ),
          if (editable)
            TextButton(
              onPressed: () async {
                final saved = await showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => _TrackerSheet(vehicle: v),
                );
                if (saved == true) onSaved();
              },
              child: Text('Edit', style: TextStyle(color: p.action)),
            ),
        ],
      ),
    );
  }
}

/// Display Name / Phone Number correction, pre-filled with the current
/// values. Only a field that's been changed is sent, so fixing the name
/// leaves an earlier phone correction alone (and vice versa).
class _TrackerSheet extends StatefulWidget {
  const _TrackerSheet({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<_TrackerSheet> createState() => _TrackerSheetState();
}

class _TrackerSheetState extends State<_TrackerSheet> {
  late final _name = TextEditingController(text: widget.vehicle.deviceName);
  late final _phone = TextEditingController(
    text: widget.vehicle.simPhone ?? '',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = widget.vehicle;
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    final newName = name.isNotEmpty && name != v.deviceName ? name : null;
    final newPhone = phone.isNotEmpty && phone != (v.simPhone ?? '')
        ? phone
        : null;
    if (newName == null && newPhone == null) {
      setState(() => _error = 'Change the name or the phone number first.');
      return;
    }
    if (newPhone != null && phone.replaceAll(RegExp(r'\D'), '').length < 6) {
      setState(() => _error = 'Enter a valid phone number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fleetSource.setDeviceOverride(v, name: newName, phone: newPhone);
      if (mounted) {
        Navigator.of(context).pop(true);
        toast(context, 'Tracker details updated');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isForbidden
            ? 'Your account can’t edit tracker details. Ask an admin.'
            : e.message;
      });
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = widget.vehicle;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text(
            'Edit tracker details',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'IMEI ${v.imei} · use this when the GPS vendor’s name or phone '
            'is wrong. Change only the one you need to fix.',
            style: TextStyle(fontSize: 13.5, color: p.textSecondary),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.next,
            style: TextStyle(fontSize: 16, color: p.text),
            decoration: const InputDecoration(
              labelText: 'Display Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
            ],
            onSubmitted: (_) => _save(),
            style: TextStyle(fontSize: 16, color: p.text),
            decoration: InputDecoration(
              labelText: 'Phone Number',
              errorText: _error,
              errorMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
