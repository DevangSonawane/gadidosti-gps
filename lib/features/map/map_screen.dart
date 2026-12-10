import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/app_widgets.dart' show mapsUri;
import '../../core/widgets/gmap.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/fleet.dart' show VehicleStatus, fleetNow;
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../vehicles/vehicle_detail_screen.dart';

/// Live Tracking: full-bleed map, scale bar and "Total" chip top-left,
/// locate / layers / share down the right. Tapping a vehicle opens it.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.active, required this.onTrack});

  /// Only animate while visible.
  final bool active;
  final ValueChanged<TrackedVehicle> onTrack;

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  GoogleMapController? _map;
  late final Ticker _ticker = createTicker(_onTick);
  bool _ready = false;
  bool _fitted = false;
  double _zoom = 11;
  LatLng _center = _initialCenter;
  Size _size = Size.zero;
  Duration _lastPaint = Duration.zero;
  FleetFilter _filter = FleetFilter.all;
  String? _selectedId;

  static const _clusterBelow = 12.5;
  static const _initialCenter = LatLng(19.14, 72.95);

  FleetSource get _src => fleetSource;

  @override
  void initState() {
    super.initState();
    if (widget.active) _ticker.start();
    prefs.addListener(_onPrefs);
    markerIcons.addListener(_onPrefs);
    _src.addListener(_onPrefs);
  }

  @override
  void didUpdateWidget(MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ticker.isActive) _ticker.start();
    if (!widget.active && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    prefs.removeListener(_onPrefs);
    markerIcons.removeListener(_onPrefs);
    _src.removeListener(_onPrefs);
    _ticker.dispose();
    super.dispose();
  }

  void _onPrefs() {
    if (mounted && widget.active) setState(() {});
  }

  /// A glide was running on the previous tick (so one last paint lands the
  /// markers exactly on their final spot).
  bool _wasGliding = false;

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    if (_ready && !_fitted && _src.vehicles.isNotEmpty) {
      _fitted = true;
      _fitFleet(animate: false);
    }
    // Markers live in the native map: push positions ~8×/s, not every frame.
    if (elapsed - _lastPaint < const Duration(milliseconds: 120) &&
        elapsed >= _lastPaint) {
      return;
    }
    _lastPaint = elapsed;
    // Parked fleet: nothing moves between polls, so don't rebuild every
    // marker 8×/s for nothing; the poll listener repaints on new data.
    final gliding = _src.animating(fleetNow);
    if (!gliding && !_wasGliding) return;
    _wasGliding = gliding;
    setState(() {});
  }

  /// Called from other screens ("show on live map").
  void focus(TrackedVehicle v) {
    setState(() {
      _filter = FleetFilter.all;
      _selectedId = v.id;
      _fitted = true;
    });
    final p = _src.fix(v, fleetNow).pos;
    if (p != null) _flyTo(p, 15.5);
  }

  void _flyTo(LatLng dest, double zoom) {
    _map?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: dest.g, zoom: zoom),
      ),
      duration: const Duration(milliseconds: 700),
    );
  }

  void _jumpTo(CameraPosition cam) =>
      _map?.moveCamera(CameraUpdate.newCameraPosition(cam));

  List<TrackedVehicle> _visible() => _filter == FleetFilter.all
      ? _src.vehicles
      : _src.vehicles.where(_filter.matches).toList();

  void _fitFleet({bool animate = true}) {
    final now = fleetNow;
    final pts = [for (final v in _visible()) ?_src.fix(v, now).pos];
    if (pts.isEmpty || !_ready) return;
    if (pts.length == 1) {
      animate
          ? _flyTo(pts.first, 15)
          : _jumpTo(CameraPosition(target: pts.first.g, zoom: 15));
      return;
    }
    final fit = fitCamera(
      pts,
      _size,
      const EdgeInsets.fromLTRB(50, 100, 60, 40),
      maxZoom: 15,
    );
    animate ? _flyTo(fit.target.ll, fit.zoom) : _jumpTo(fit);
  }

  void _open(TrackedVehicle v) {
    HapticFeedback.selectionClick();
    setState(() => _selectedId = v.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VehicleDetailScreen(id: v.id, onTrack: widget.onTrack),
      ),
    );
  }

  Future<void> _pickFilter() async {
    var pick = _filter;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => IllustratedDialog(
          icon: LucideIcons.funnel,
          title: 'Filter',
          onApply: () {
            Navigator.pop(ctx);
            setState(() {
              _filter = pick;
              _selectedId = null;
            });
            _fitFleet();
          },
          children: [
            DropdownRow(
              label: 'Status',
              value: pick == FleetFilter.all
                  ? 'Status : All'
                  : 'Status : ${pick.label}',
              onTap: () async {
                final f = await _statusMenu(ctx, pick);
                if (f != null) set(() => pick = f);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<FleetFilter?> _statusMenu(BuildContext ctx, FleetFilter current) =>
      showModalBottomSheet<FleetFilter>(
        context: ctx,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in [FleetFilter.all, ...FleetFilter.buckets])
                ListTile(
                  title: Text(f == FleetFilter.all ? 'All' : f.label),
                  trailing: f == current
                      ? Icon(LucideIcons.check, color: c.pal.accent)
                      : null,
                  onTap: () => Navigator.pop(c, f),
                ),
            ],
          ),
        ),
      );

  Future<void> _openSettings() async {
    var geofence = prefs.showGeofence;
    var labels = prefs.showLabels;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ChoiceDialog(
          title: 'Settings',
          children: [
            CheckRow(
              label: 'Show Geofence',
              checked: geofence,
              onTap: () => set(() => geofence = !geofence),
            ),
            CheckRow(
              label: 'Show Label',
              checked: labels,
              onTap: () => set(() => labels = !labels),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      prefs.showGeofence = geofence;
      prefs.showLabels = labels;
    }
  }

  void _share() {
    final now = fleetNow;
    final lines = [
      for (final v in _visible().take(25))
        () {
          final p = _src.fix(v, now).pos;
          return '${v.title} · ${FleetFilter.of(v).label}'
              '${p == null ? '' : ' · ${mapsUri(p.latitude, p.longitude)}'}';
        }(),
    ];
    SharePlus.instance.share(
      ShareParams(
        text:
            'Live Tracking — ${_visible().length} vehicles\n${lines.join('\n')}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = fleetNow;
    final src = _src;
    return Scaffold(
      appBar: ShellBar(
        title: 'Live Tracking',
        actions: [
          BarAction(
            icon: LucideIcons.funnel,
            tooltip: 'Filter',
            badge: _filter != FleetFilter.all,
            onTap: _pickFilter,
          ),
          BarAction(
            icon: LucideIcons.settings,
            tooltip: 'Settings',
            onTap: _openSettings,
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, c) {
                _size = c.biggest;
                return ColoredBox(
                  color: p.mapBg,
                  child: AppGoogleMap(
                    initialCamera: CameraPosition(
                      target: _initialCenter.g,
                      zoom: _zoom,
                    ),
                    markers: _markers(now),
                    onMapCreated: (m) => setState(() {
                      _map = m;
                      _ready = true;
                    }),
                    onCameraMove: (cam) {
                      _zoom = cam.zoom;
                      _center = cam.target.ll;
                    },
                  ),
                );
              },
            ),
          ),
          Positioned(top: 6, left: 10, child: ScaleBar(metersPerPixel: _mpp())),
          Positioned(
            top: 46,
            left: 10,
            child: _CountChip(
              label: _filter.label,
              count: _visible().length,
              onTap: _pickFilter,
            ),
          ),
          if (src.loading || src.error != null)
            Positioned(
              top: 92,
              left: 0,
              right: 0,
              child: Center(
                child: _Toast(
                  text: src.loading ? 'Loading…' : 'Offline · retrying',
                  busy: src.loading,
                ),
              ),
            ),
          Positioned(
            top: 20,
            right: 10,
            child: Column(
              children: [
                MapFab(
                  icon: Icons.my_location,
                  tooltip: 'Show all',
                  onTap: _fitFleet,
                ),
                MapFab(
                  icon: Icons.layers,
                  tooltip: 'Map type',
                  onTap: () => showMapTypeDialog(context),
                ),
                MapFab(icon: Icons.share, tooltip: 'Share', onTap: _share),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _mpp() => _ready ? metersPerPixel(_center.latitude, _zoom) : 40;

  Set<Marker> _markers(double now) {
    final fixes = <TrackedVehicle, LiveFix>{};
    for (final v in _visible()) {
      final f = _src.fix(v, now);
      if (f.pos != null) fixes[v] = f;
    }
    final w = _zoom >= 15 ? 22.0 : (_zoom >= 13.5 ? 17.0 : 14.0);
    final labels = prefs.showLabels;

    final truckH = w * 2;
    Iterable<Marker> one(TrackedVehicle v, LiveFix f) sync* {
      final selected = v.id == _selectedId;
      final icon = markerIcons.truck(v.status, w);
      if (icon != null) {
        yield Marker(
          markerId: MarkerId('v${v.id}'),
          position: f.pos!.g,
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          rotation: f.heading,
          flat: true,
          alpha: v.status == VehicleStatus.offline ? 0.8 : 1,
          zIndexInt: selected ? 2 : 1,
          consumeTapEvents: true,
          onTap: () => _open(v),
        );
      }
      if (labels) {
        final plate = markerIcons.plate(v.title, truckH / 2 + 2);
        if (plate != null) {
          yield Marker(
            markerId: MarkerId('l${v.id}'),
            position: f.pos!.g,
            icon: plate,
            anchor: const Offset(0.5, 0),
            zIndexInt: selected ? 2 : 0,
            consumeTapEvents: true,
            onTap: () => _open(v),
          );
        }
      }
    }

    if (!_ready || _zoom >= _clusterBelow) {
      return {for (final e in fixes.entries) ...one(e.key, e.value)};
    }
    // Greedy screen-space clustering.
    const radius = 46.0;
    final centres = <Offset>[];
    final groups = <List<TrackedVehicle>>[];
    for (final e in fixes.entries) {
      final pt = worldPx(e.value.pos!, _zoom);
      var joined = false;
      for (var i = 0; i < centres.length; i++) {
        if ((centres[i] - pt).distanceSquared < radius * radius) {
          groups[i].add(e.key);
          joined = true;
          break;
        }
      }
      if (!joined) {
        centres.add(pt);
        groups.add([e.key]);
      }
    }
    return {
      for (final g in groups)
        if (g.length == 1)
          ...one(g.first, fixes[g.first]!)
        else
          ?() {
            var lat = 0.0, lng = 0.0;
            for (final v in g) {
              lat += fixes[v]!.pos!.latitude;
              lng += fixes[v]!.pos!.longitude;
            }
            final c = LatLng(lat / g.length, lng / g.length);
            final size = 36.0 + math.min(g.length, 40) * 0.5;
            final icon = markerIcons.cluster(g.length, size);
            if (icon == null) return null;
            return Marker(
              markerId: MarkerId('c${g.first.id}'),
              position: c.g,
              icon: icon,
              anchor: const Offset(0.5, 0.5),
              zIndexInt: 3,
              consumeTapEvents: true,
              onTap: () => _flyTo(c, math.min(_zoom + 2, _clusterBelow + 0.6)),
            );
          }(),
    };
  }
}

/// White "◉ Total   12" chip.
class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF202026);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 139,
          height: 32,
          child: Row(
            children: [
              const SizedBox(width: 10),
              Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF6B6B72),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF6B6B72),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: ink,
                  ),
                ),
              ),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: ink,
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast({required this.text, required this.busy});

  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xE6202026),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const SizedBox.square(
              dimension: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: Colors.white,
              ),
            )
          else
            const Icon(LucideIcons.wifi_off, size: 13, color: Colors.white),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 12.5, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
