import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/map_tiles.dart';
import '../../core/widgets/truck_svg.dart';
import '../../data/fleet.dart' show VehicleStatus, fleetNow;
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../vehicles/vehicle_detail_screen.dart';

/// Live fleet map: top-down trucks that glide between GPS fixes and point
/// along their course, clustered when zoomed out so hundreds stay readable.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.active});

  /// Only animate while the tab is visible.
  final bool active;

  @override
  State<MapScreen> createState() => MapScreenState();
}

class MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  final _map = MapController();
  late final Ticker _ticker = createTicker(_onTick);
  bool _ready = false;
  bool _fitted = false;
  double _zoom = _initialZoom;
  VehicleStatus? _filter;
  String? _selectedId;
  bool _follow = false;
  bool _animating = false;

  static const _initialZoom = 10.9;
  static const _clusterBelow = 13.0;
  static const _initialCenter = LatLng(19.14, 72.95);

  FleetSource get _src => fleetSource;
  TrackedVehicle? get _selected =>
      _selectedId == null ? null : _src.byId(_selectedId!);

  @override
  void initState() {
    super.initState();
    if (widget.active) _ticker.start();
  }

  @override
  void didUpdateWidget(MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ticker.isActive) _ticker.start();
    if (!widget.active && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration _) {
    if (!mounted) return;
    // First time real data arrives, frame the whole fleet.
    if (_ready && !_fitted && _src.vehicles.isNotEmpty) {
      _fitted = true;
      if (!_src.isDemo) _fitFleet(animate: false);
    }
    final sel = _selected;
    if (_ready && _follow && !_animating && sel != null) {
      final p = _src.fix(sel, fleetNow).pos;
      if (p != null) _map.move(p, _map.camera.zoom);
    }
    setState(() {});
  }

  /// Called from other tabs ("Track live").
  void focus(TrackedVehicle v) {
    setState(() {
      _filter = null;
      _selectedId = v.id;
      _follow = v.status == VehicleStatus.moving;
    });
    final p = _src.fix(v, fleetNow).pos;
    if (p != null) _flyTo(p, 15);
  }

  void _select(TrackedVehicle v) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedId = v.id;
      _follow = v.status == VehicleStatus.moving;
    });
    final p = _src.fix(v, fleetNow).pos;
    if (p != null) _flyTo(p, math.max(_map.camera.zoom, 14.5));
  }

  void _clearSelection() => setState(() {
    _selectedId = null;
    _follow = false;
  });

  void _flyTo(LatLng dest, double zoom) {
    if (!_ready) return;
    final cam = _map.camera;
    final lat = Tween(begin: cam.center.latitude, end: dest.latitude);
    final lng = Tween(begin: cam.center.longitude, end: dest.longitude);
    final z = Tween(begin: cam.zoom, end: zoom);
    final c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    final a = CurvedAnimation(parent: c, curve: Curves.easeInOutCubic);
    _animating = true;
    c.addListener(() {
      // While following, aim at the truck's *current* position.
      final sel = _selected;
      final target = (_follow && sel != null)
          ? (_src.fix(sel, fleetNow).pos ?? dest)
          : dest;
      lat.end = target.latitude;
      lng.end = target.longitude;
      _map.move(LatLng(lat.evaluate(a), lng.evaluate(a)), z.evaluate(a));
    });
    c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _animating = false;
        c.dispose();
      }
    });
    c.forward();
  }

  void _fitFleet({bool animate = true}) {
    _clearSelection();
    final now = fleetNow;
    final pts = [for (final v in _visible()) ?_src.fix(v, now).pos];
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _flyTo(pts.first, 14);
      return;
    }
    final fit = CameraFit.coordinates(
      coordinates: pts,
      padding: const EdgeInsets.fromLTRB(40, 170, 40, 140),
      maxZoom: 15,
    ).fit(_map.camera);
    if (animate) {
      _flyTo(fit.center, fit.zoom);
    } else {
      _map.move(fit.center, fit.zoom);
    }
  }

  List<TrackedVehicle> _visible() => _filter == null
      ? _src.vehicles
      : _src.vehicles.where((v) => v.status == _filter).toList();

  Future<void> _openSearch() async {
    final v = await showModalBottomSheet<TrackedVehicle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _SearchSheet(),
    );
    if (v != null) focus(v);
  }

  @override
  Widget build(BuildContext context) {
    final now = fleetNow;
    final src = _src;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final sel = _selected;
    final selFix = sel == null ? null : src.fix(sel, now);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: _initialZoom,
              minZoom: 4,
              maxZoom: 18,
              backgroundColor: const Color(0xFFF2F3F5),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () => _ready = true,
              onTap: (_, _) {
                if (_selectedId != null) _clearSelection();
              },
              onPositionChanged: (camera, hasGesture) {
                _zoom = camera.zoom;
                if (hasGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              mutedTileLayer(),
              if (sel != null) PolylineLayer(polylines: _trail(sel, now)),
              MarkerLayer(markers: _markers(now)),
            ],
          ),

          // Search + filters
          Positioned(
            top: top + 10,
            left: 16,
            right: 16,
            child: _SearchPill(total: src.vehicles.length, onTap: _openSearch),
          ),
          Positioned(
            top: top + 70,
            left: 0,
            right: 0,
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _MapChip(
                  label: 'All',
                  count: src.vehicles.length,
                  selected: _filter == null,
                  onTap: () => setState(() => _filter = null),
                ),
                for (final s in VehicleStatus.values)
                  _MapChip(
                    label: s.label,
                    count: src.count(s),
                    dot: s.color,
                    selected: _filter == s,
                    onTap: () => setState(() {
                      _filter = s;
                      if (_selected?.status != s) {
                        _selectedId = null;
                        _follow = false;
                      }
                    }),
                  ),
              ],
            ),
          ),
          if (src.error != null || src.loading)
            Positioned(
              top: top + 118,
              left: 0,
              right: 0,
              child: Center(
                child: _StatusToast(
                  text: src.loading
                      ? 'Connecting to GPS…'
                      : 'Offline · retrying',
                  busy: src.loading,
                ),
              ),
            ),

          // Fit-fleet control
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            right: 16,
            bottom: bottom + (sel == null ? 12 : 222),
            child: RoundIconButton(
              icon: LucideIcons.scan,
              shadow: true,
              onTap: _fitFleet,
            ),
          ),

          // Selected vehicle card
          Positioned(
            left: 12,
            right: 12,
            bottom: bottom + 10,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.15),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: sel == null
                  ? const SizedBox.shrink()
                  : _VehicleCard(
                      key: ValueKey(sel.id),
                      vehicle: sel,
                      fix: selFix!,
                      following: _follow,
                      onClose: _clearSelection,
                      onFollow: () {
                        setState(() => _follow = !_follow);
                        if (_follow && selFix.pos != null) {
                          _flyTo(selFix.pos!, math.max(_zoom, 15));
                        }
                      },
                      onDetails: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              VehicleDetailScreen(id: sel.id, onTrack: focus),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  List<Polyline> _trail(TrackedVehicle v, double now) {
    final pts = _src.trail(v, now);
    if (pts.length < 2) return const [];
    return [
      Polyline(points: pts, strokeWidth: 8, color: Colors.white),
      Polyline(
        points: pts,
        strokeWidth: 4.5,
        color: AppColors.brand,
        strokeCap: StrokeCap.round,
        strokeJoin: StrokeJoin.round,
      ),
    ];
  }

  List<Marker> _markers(double now) {
    final fixes = <TrackedVehicle, LiveFix>{};
    for (final v in _visible()) {
      final f = _src.fix(v, now);
      if (f.pos != null) fixes[v] = f;
    }
    final truckW = _zoom >= 15 ? 24.0 : (_zoom >= 13.6 ? 18.0 : 14.0);
    final selId = _selectedId;
    final out = <Marker>[];

    Marker truck(TrackedVehicle v, LiveFix f) {
      final isSel = v.id == selId;
      final w = isSel ? truckW + 6 : truckW;
      return Marker(
        key: ValueKey('v${v.id}'),
        point: f.pos!,
        width: w * 3,
        height: w * 3,
        child: GestureDetector(
          onTap: () => _select(v),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (isSel) _Pulse(color: v.status.color, size: w * 3),
              Opacity(
                opacity: v.status == VehicleStatus.offline ? 0.75 : 1,
                child: TruckSvg(status: v.status, width: w, heading: f.heading),
              ),
            ],
          ),
        ),
      );
    }

    MapEntry<TrackedVehicle, LiveFix>? selEntry;
    if (!_ready || _zoom >= _clusterBelow) {
      for (final e in fixes.entries) {
        if (e.key.id == selId) {
          selEntry = e;
        } else {
          out.add(truck(e.key, e.value));
        }
      }
    } else {
      // Greedy screen-space clustering: a truck joins the first cluster
      // whose centre is within [radius] px, so bubbles never overlap.
      const radius = 46.0;
      final centres = <Offset>[];
      final groups = <List<TrackedVehicle>>[];
      for (final e in fixes.entries) {
        if (e.key.id == selId) {
          selEntry = e;
          continue;
        }
        final p = _map.camera.projectAtZoom(e.value.pos!, _zoom);
        var joined = false;
        for (var i = 0; i < centres.length; i++) {
          if ((centres[i] - p).distanceSquared < radius * radius) {
            groups[i].add(e.key);
            joined = true;
            break;
          }
        }
        if (!joined) {
          centres.add(p);
          groups.add([e.key]);
        }
      }
      for (final group in groups) {
        if (group.length == 1) {
          out.add(truck(group.first, fixes[group.first]!));
          continue;
        }
        var lat = 0.0, lng = 0.0, moving = 0;
        for (final v in group) {
          lat += fixes[v]!.pos!.latitude;
          lng += fixes[v]!.pos!.longitude;
          if (v.status == VehicleStatus.moving) moving++;
        }
        final c = LatLng(lat / group.length, lng / group.length);
        final size = 38.0 + math.min(group.length, 40) * 0.5;
        out.add(
          Marker(
            point: c,
            width: size,
            height: size,
            child: GestureDetector(
              onTap: () => _flyTo(c, math.min(_zoom + 2, _clusterBelow + 0.6)),
              child: _ClusterBubble(
                count: group.length,
                movingShare: moving / group.length,
              ),
            ),
          ),
        );
      }
    }
    // Selected truck always on top.
    if (selEntry != null) out.add(truck(selEntry.key, selEntry.value));
    return out;
  }
}

// ─── Pieces ──────────────────────────────────────────────────────────────

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.total, required this.onTap});

  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppShadows.float,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                const SizedBox(width: 16),
                const Icon(
                  LucideIcons.search,
                  size: 19,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    total == 0 ? 'Search vehicles' : 'Search $total vehicles',
                    style: const TextStyle(
                      fontSize: 15,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                Container(width: 1, height: 22, color: AppColors.line),
                const SizedBox(width: 12),
                const GdLogo(height: 16),
                const SizedBox(width: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusToast extends StatelessWidget {
  const _StatusToast({required this.text, required this.busy});

  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.text,
        borderRadius: BorderRadius.circular(999),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: Colors.white,
              ),
            )
          else
            const Icon(LucideIcons.wifi_off, size: 13, color: Colors.white),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapChip extends StatelessWidget {
  const _MapChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.brand : Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: AppShadows.soft,
          ),
          child: Row(
            children: [
              if (dot != null) ...[
                Dot(selected ? Colors.white : dot!, size: 7),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.text,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? Colors.white.withValues(alpha: 0.75)
                      : AppColors.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClusterBubble extends StatelessWidget {
  const _ClusterBubble({required this.count, required this.movingShare});

  final int count;
  final double movingShare;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RingPainter(movingShare),
      child: Container(
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: AppShadows.soft,
        ),
        alignment: Alignment.center,
        child: Text(
          '$count',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
      ),
    );
  }
}

/// Ring showing the share of moving vehicles in a cluster.
class _RingPainter extends CustomPainter {
  _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(1.5, 1.5, size.width - 3, size.height - 3);
    canvas.drawOval(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AppColors.lineStrong,
    );
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * share,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = AppColors.brand,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.share != share;
}

class _Pulse extends StatelessWidget {
  const _Pulse({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = (fleetNow % 1.8) / 1.8;
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size * (0.45 + 0.55 * t),
          height: size * (0.45 + 0.55 * t),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.22 * (1 - t)),
          ),
        ),
        Container(
          width: size * 0.5,
          height: size * 0.5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.12),
          ),
        ),
      ],
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    super.key,
    required this.vehicle,
    required this.fix,
    required this.following,
    required this.onClose,
    required this.onFollow,
    required this.onDetails,
  });

  final TrackedVehicle vehicle;
  final LiveFix fix;
  final bool following;
  final VoidCallback onClose;
  final VoidCallback onFollow;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final moving = v.status == VehicleStatus.moving;
    final demo = v.demo;
    final pos = fix.pos;
    final phone = demo?.phone ?? v.simPhone;
    final subtitle = demo != null
        ? '${demo.driver} · ${demo.model}'
        : v.isLinked
        ? 'Tracker ${v.deviceName}'
        : 'Not linked · IMEI ${v.imei}';
    final place =
        fix.area ??
        (pos == null
            ? 'No position'
            : '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}');
    final placeSub =
        demo?.route.name ??
        (v.cached
            ? 'Last known · ${timeAgo(v.lastSeenAt ?? v.lastActivity)}'
            : 'Updated ${timeAgo(v.lastActivity).toLowerCase()}');

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: AppShadows.float,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(
                  LucideIcons.x,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: moving ? '${fix.speed}' : since(v.lastActivity),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                          height: 1.1,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                        children: [
                          if (moving)
                            const TextSpan(
                              text: ' km/h',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Dot(v.status.color, size: 6),
                        const SizedBox(width: 5),
                        Text(
                          v.cached ? 'Last known' : v.status.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: v.status == VehicleStatus.offline
                                ? AppColors.textSecondary
                                : v.status.color,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Container(width: 1, height: 40, color: AppColors.line),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        placeSub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              children: [
                if (moving) ...[
                  _CardAction(
                    icon: LucideIcons.locate_fixed,
                    label: following ? 'Following' : 'Follow',
                    active: following,
                    onTap: onFollow,
                  ),
                  const SizedBox(width: 8),
                ],
                if (phone != null) ...[
                  _CardAction(
                    icon: LucideIcons.phone,
                    label: 'Call',
                    onTap: () =>
                        openLink(context, Uri(scheme: 'tel', path: phone)),
                  ),
                  const SizedBox(width: 8),
                ] else if (pos != null) ...[
                  _CardAction(
                    icon: LucideIcons.map,
                    tooltip: 'Open in Maps',
                    onTap: () =>
                        openLink(context, mapsUri(pos.latitude, pos.longitude)),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: onDetails,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Details'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  const _CardAction({
    required this.icon,
    this.label,
    this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.brandInk : AppColors.text;
    final iconWidget = Icon(icon, size: 16, color: fg);
    final message = tooltip ?? label;
    final child = SizedBox(
      height: 44,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: label == null ? 12 : 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconWidget,
            if (label != null) ...[
              const SizedBox(width: 6),
              Text(
                label!,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return Material(
      color: active ? AppColors.brandTint : AppColors.fill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: message == null
            ? child
            : Tooltip(message: message, child: child),
      ),
    );
  }
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet();

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase().replaceAll(' ', '');
    bool hit(String? s) =>
        s != null && s.toLowerCase().replaceAll(' ', '').contains(q);
    final results = fleetSource.vehicles
        .where(
          (v) =>
              q.isEmpty ||
              hit(v.title) ||
              hit(v.deviceName) ||
              hit(v.imei) ||
              hit(v.demo?.driver),
        )
        .toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              style: const TextStyle(fontSize: 15),
              decoration: const InputDecoration(
                hintText: 'Truck number, tracker or IMEI',
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: results.length,
              separatorBuilder: (_, _) =>
                  const Divider(indent: 64, endIndent: 16),
              itemBuilder: (context, i) {
                final v = results[i];
                return ListTile(
                  onTap: () => Navigator.of(context).pop(v),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  leading: SizedBox(
                    width: 32,
                    child: Center(child: TruckSvg(status: v.status, width: 13)),
                  ),
                  title: Text(
                    v.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  subtitle: Text(
                    v.demo?.driver ??
                        (v.isLinked ? v.deviceName : 'IMEI ${v.imei}'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Dot(v.status.color, size: 6),
                      const SizedBox(width: 5),
                      Text(
                        v.status.label,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
