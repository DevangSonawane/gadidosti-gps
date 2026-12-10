import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart' hide Circle;

import '../../core/theme/palette.dart';
import '../../core/widgets/app_widgets.dart' show openLink;
import '../../core/widgets/gmap.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/fleet.dart' show fleetNow;
import '../../data/mechanics/mechanics.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/geo_address.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../vehicles/vehicle_widgets.dart' show statusColor;

/// Nearby Mechanics: truck repair workshops around a truck's current
/// location, within a chosen radius (10 / 25 / 50 / 100 km) and category.
/// The map shows the truck, the search circle and every workshop found;
/// each result can be called or opened for driving directions from the
/// truck. Opened from the menu (pick any truck) or from a vehicle's detail
/// screen (that truck preselected).
class MechanicsScreen extends StatefulWidget {
  const MechanicsScreen({super.key, this.vehicleId});

  /// Truck to start with; null picks the first truck with a position.
  final String? vehicleId;

  @override
  State<MechanicsScreen> createState() => _MechanicsScreenState();
}

class _MechanicsScreenState extends State<MechanicsScreen> {
  String? _vehicleId;
  MechanicCategory _category = MechanicCategory.truckRepair;
  int _radiusKm = 25;

  /// Where the last search was centred (the truck's position then).
  LatLng? _center;
  NearbyMechanicsResult? _result;
  String? _error;
  bool _loading = false;
  int _seq = 0;
  String? _selectedId;

  gm.GoogleMapController? _map;
  final _listKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _vehicleId = widget.vehicleId ?? _firstWithPosition()?.id;
    fleetSource.addListener(_onFleet);
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    fleetSource.removeListener(_onFleet);
    super.dispose();
  }

  void _onFleet() {
    if (!mounted) return;
    // Fleet arrived after the screen opened: pick a truck and search.
    if (_vehicleId == null) {
      _vehicleId = _firstWithPosition()?.id;
      if (_vehicleId != null) unawaited(_search());
    }
    setState(() {});
  }

  TrackedVehicle? _firstWithPosition() {
    for (final v in fleetSource.vehicles) {
      if (_posOf(v) != null) return v;
    }
    return null;
  }

  TrackedVehicle? get _vehicle =>
      _vehicleId == null ? null : fleetSource.byId(_vehicleId!);

  static LatLng? _posOf(TrackedVehicle v) =>
      fleetSource.fix(v, fleetNow).pos ?? v.position;

  Future<void> _search() async {
    final v = _vehicle;
    final at = v == null ? null : _posOf(v);
    if (at == null) {
      setState(() {
        _center = null;
        _result = null;
        _error = null;
      });
      return;
    }
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _center = at;
      _selectedId = null;
    });
    _fitMap();
    try {
      final r = await searchMechanics(
        at,
        radiusKm: _radiusKm,
        category: _category,
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        _result = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _result = null;
        _loading = false;
        _error = mechanicErrorText(e);
      });
    }
  }

  void _setCategory(MechanicCategory c) {
    if (c == _category || _loading) return;
    setState(() => _category = c);
    unawaited(_search());
  }

  void _setRadius(int km) {
    if (km == _radiusKm || _loading) return;
    setState(() => _radiusKm = km);
    unawaited(_search());
  }

  Future<void> _pickTruck() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TruckPicker(selectedId: _vehicleId),
    );
    if (picked == null || picked == _vehicleId || !mounted) return;
    setState(() {
      _vehicleId = picked;
      _result = null;
    });
    unawaited(_search());
  }

  /// The four compass points of the search circle, for fitting the map.
  List<LatLng> _circleBox(LatLng c) => [
    for (final b in const [0.0, 90.0, 180.0, 270.0])
      const Distance().offset(c, _radiusKm * 1000.0, b),
  ];

  Size _mapSize = const Size(360, 240);

  void _fitMap() {
    final c = _center;
    final m = _map;
    if (c == null || m == null) return;
    final cam = fitCamera(_circleBox(c), _mapSize, const EdgeInsets.all(18));
    unawaited(m.animateCamera(CameraUpdate.newCameraPosition(cam)));
  }

  void _focus(NearbyMechanic x) {
    setState(() => _selectedId = x.id);
    final p = x.position;
    if (p != null) {
      unawaited(_map?.animateCamera(CameraUpdate.newLatLng(p.g)));
      unawaited(_map?.showMarkerInfoWindow(MarkerId('m-${x.id}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = _vehicle;
    final mechanics = _result?.mechanics ?? const <NearbyMechanic>[];
    return Scaffold(
      backgroundColor: p.bg,
      appBar: ShellBar(
        title: 'Nearby Mechanics',
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.refresh_cw,
            tooltip: 'Search again from the truck’s latest location',
            onTap: _loading ? () {} : _search,
          ),
        ],
      ),
      body: fleetSource.vehicles.isEmpty
          ? (fleetSource.loading
                ? const Center(child: CircularProgressIndicator())
                : const NoDataView(text: 'No vehicles yet'))
          : RefreshIndicator(
              onRefresh: _search,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
                children: [
                  _TruckCard(vehicle: v, onTap: _pickTruck),
                  const SizedBox(height: 12),
                  if (v != null && _center == null)
                    const _Message(
                      icon: LucideIcons.map_pin_off,
                      title: 'No location for this truck yet',
                      text:
                          'Mechanics are searched around the truck’s live '
                          'GPS position. Pick another truck or try again '
                          'once it reports a location.',
                    )
                  else if (_center != null) ...[
                    _buildMap(v!, mechanics),
                    const SizedBox(height: 14),
                    _Label('Category'),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final c in MechanicCategory.values) ...[
                            _Chip(
                              label: c.label,
                              selected: c == _category,
                              onTap: () => _setCategory(c),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Label('Search radius around the truck'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var i = 0; i < mechanicRadiiKm.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _RadiusButton(
                              km: mechanicRadiiKm[i],
                              selected: mechanicRadiiKm[i] == _radiusKm,
                              onTap: () => _setRadius(mechanicRadiiKm[i]),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _loading
                          ? 'Searching within $_radiusKm km of ${v.title}…'
                          : _result == null
                          ? ''
                          : '${mechanics.length} '
                                '${mechanics.length == 1 ? 'mechanic' : 'mechanics'}'
                                ' within $_radiusKm km of ${v.title}',
                      key: _listKey,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      _Message(
                        icon: LucideIcons.circle_exclamation_point,
                        title: 'Couldn’t load mechanics',
                        text: _error!,
                        action: 'Try again',
                        onAction: _search,
                      )
                    else if (_result != null && mechanics.isEmpty)
                      _Message(
                        icon: LucideIcons.wrench,
                        title: 'No mechanics found',
                        text: _radiusKm < mechanicRadiiKm.last
                            ? 'Try a wider radius or another category.'
                            : 'Try another category.',
                        action: _radiusKm < mechanicRadiiKm.last
                            ? 'Search ${mechanicRadiiKm[mechanicRadiiKm.indexOf(_radiusKm) + 1]} km'
                            : null,
                        onAction: _radiusKm < mechanicRadiiKm.last
                            ? () => _setRadius(
                                mechanicRadiiKm[mechanicRadiiKm.indexOf(
                                      _radiusKm,
                                    ) +
                                    1],
                              )
                            : null,
                      )
                    else
                      for (var i = 0; i < mechanics.length; i++) ...[
                        _MechanicCard(
                          index: i + 1,
                          mechanic: mechanics[i],
                          truckAt: _center,
                          selected: mechanics[i].id == _selectedId,
                          onTap: () => _focus(mechanics[i]),
                        ),
                        const SizedBox(height: 10),
                      ],
                    if (!_loading && mechanics.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _result!.disclaimer ??
                            'Results come from Google and are suggestions '
                                'only — Gadidost hasn’t verified these '
                                'businesses. Call ahead to confirm they can '
                                'help.',
                        style: TextStyle(fontSize: 11.5, color: p.textTertiary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _result!.attribution ?? 'Powered by Google',
                        style: TextStyle(fontSize: 11.5, color: p.textTertiary),
                      ),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildMap(TrackedVehicle v, List<NearbyMechanic> mechanics) {
    final c = _center!;
    final truckIcon = markerIcons.truck(v.status, 30);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 240,
        child: LayoutBuilder(
          builder: (context, box) {
            _mapSize = Size(box.maxWidth, box.maxHeight);
            return Stack(
              children: [
                ListenableBuilder(
                  listenable: markerIcons,
                  builder: (_, _) => AppGoogleMap(
                    initialCamera: fitCamera(
                      _circleBox(c),
                      _mapSize,
                      const EdgeInsets.all(18),
                    ),
                    circles: {
                      Circle(
                        circleId: const CircleId('radius'),
                        center: c.g,
                        radius: _radiusKm * 1000.0,
                        strokeWidth: 2,
                        strokeColor: AppPalette.running,
                        fillColor: AppPalette.running.withValues(alpha: 0.08),
                      ),
                    },
                    markers: {
                      for (var i = 0; i < mechanics.length; i++)
                        if (mechanics[i].position != null)
                          Marker(
                            markerId: MarkerId('m-${mechanics[i].id}'),
                            position: mechanics[i].position!.g,
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              mechanics[i].id == _selectedId
                                  ? BitmapDescriptor.hueRed
                                  : BitmapDescriptor.hueOrange,
                            ),
                            infoWindow: InfoWindow(
                              title: '${i + 1}. ${mechanics[i].name}',
                              snippet: mechanics[i].distanceKm == null
                                  ? null
                                  : '${formatKm(mechanics[i].distanceKm!)} '
                                        'from ${v.title}',
                            ),
                            onTap: () =>
                                setState(() => _selectedId = mechanics[i].id),
                          ),
                      Marker(
                        markerId: const MarkerId('truck'),
                        position: c.g,
                        icon:
                            truckIcon ??
                            BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueAzure,
                            ),
                        anchor: truckIcon == null
                            ? const Offset(0.5, 1)
                            : const Offset(0.5, 0.5),
                        zIndexInt: 2,
                        infoWindow: InfoWindow(title: v.title),
                      ),
                    },
                    onMapCreated: (m) {
                      _map = m;
                      _fitMap();
                    },
                  ),
                ),
                Positioned(
                  left: 8,
                  top: 8,
                  child: _MapTag(
                    text: '$_radiusKm km radius',
                    icon: LucideIcons.circle_dot,
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _fitMap,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(
                          Icons.center_focus_strong,
                          size: 20,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The truck the search is centred on, with its live location; tap to
/// pick another.
class _TruckCard extends StatelessWidget {
  const _TruckCard({required this.vehicle, required this.onTap});

  final TrackedVehicle? vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = vehicle;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(10),
      elevation: p.isDark ? 0 : 1,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: (v == null ? p.divider : statusColor(v)).withValues(
                    alpha: 0.15,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  LucideIcons.truck,
                  color: v == null ? p.textSecondary : statusColor(v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mechanics near',
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      v?.title ?? 'Choose a truck',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    if (v != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.location_on,
                              size: 15,
                              color: p.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: ListenableBuilder(
                              listenable: geoAddress,
                              builder: (_, _) {
                                final f = fleetSource.fix(v, fleetNow);
                                return Text(
                                  placeLabel(v, f.pos, f.area),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: p.textSecondary,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Location updated ${timeAgo(v.lastActivity)}',
                        style: TextStyle(fontSize: 11.5, color: p.textTertiary),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                'Change',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.action,
                ),
              ),
              Icon(LucideIcons.chevron_down, size: 18, color: p.action),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet: every truck with a search box; trucks without a position
/// are listed but can't be picked.
class _TruckPicker extends StatefulWidget {
  const _TruckPicker({required this.selectedId});

  final String? selectedId;

  @override
  State<_TruckPicker> createState() => _TruckPickerState();
}

class _TruckPickerState extends State<_TruckPicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _q.text.trim().toLowerCase();
    final list = [
      for (final v in fleetSource.vehicles)
        if (q.isEmpty ||
            v.title.toLowerCase().contains(q) ||
            v.deviceName.toLowerCase().contains(q) ||
            v.imei.contains(q))
          v,
    ];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            const SizedBox(height: 14),
            Text(
              'Find mechanics near…',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: p.text,
              ),
            ),
            const SizedBox(height: 8),
            SearchField(controller: _q, onChanged: (_) => setState(() {})),
            Expanded(
              child: ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: p.divider),
                itemBuilder: (context, i) {
                  final v = list[i];
                  final f = fleetSource.fix(v, fleetNow);
                  final has = (f.pos ?? v.position) != null;
                  return ListTile(
                    enabled: has,
                    leading: Icon(
                      LucideIcons.truck,
                      color: has ? statusColor(v) : p.textTertiary,
                    ),
                    title: Text(v.title, style: TextStyle(color: p.text)),
                    subtitle: ListenableBuilder(
                      listenable: geoAddress,
                      builder: (_, _) => Text(
                        has ? placeLabel(v, f.pos, f.area) : 'No location yet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.textSecondary),
                      ),
                    ),
                    trailing: v.id == widget.selectedId
                        ? Icon(LucideIcons.check, color: p.action)
                        : null,
                    onTap: () => Navigator.pop(context, v.id),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MechanicCard extends StatelessWidget {
  const _MechanicCard({
    required this.index,
    required this.mechanic,
    required this.truckAt,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final NearbyMechanic mechanic;
  final LatLng? truckAt;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final m = mechanic;
    final directions = m.directionsFrom(truckAt);
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(10),
      elevation: p.isDark ? 0 : 1,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppPalette.idle : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppPalette.idle.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$index',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppPalette.idle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                        if (m.address.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            m.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (m.distanceKm != null)
                              _Pill(
                                icon: LucideIcons.route,
                                text: '${formatKm(m.distanceKm!)} from truck',
                                color: AppPalette.inactive,
                              ),
                            if (m.rating != null)
                              _Pill(
                                icon: LucideIcons.star,
                                text:
                                    '${m.rating!.toStringAsFixed(1)}'
                                    '${m.ratingCount == null ? '' : ' (${m.ratingCount})'}',
                                color: AppPalette.idle,
                              ),
                            if (m.openNow != null)
                              _Pill(
                                icon: LucideIcons.clock,
                                text: m.openNow! ? 'Open now' : 'Closed',
                                color: m.openNow!
                                    ? AppPalette.running
                                    : AppPalette.stop,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: m.phone == null
                          ? null
                          : () => openLink(
                              context,
                              Uri(
                                scheme: 'tel',
                                path: m.phone!.replaceAll(' ', ''),
                              ),
                            ),
                      icon: const Icon(LucideIcons.phone, size: 17),
                      label: Text(m.phone == null ? 'No phone' : 'Call'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: directions == null
                          ? null
                          : () => openLink(context, directions),
                      icon: const Icon(LucideIcons.navigation, size: 17),
                      label: const Text('Directions'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.13),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );
}

class _MapTag extends StatelessWidget {
  const _MapTag({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppPalette.running),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF333333),
          ),
        ),
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: context.pal.textSecondary,
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? p.action : p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? p.action : p.divider),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : p.text,
          ),
        ),
      ),
    );
  }
}

class _RadiusButton extends StatelessWidget {
  const _RadiusButton({
    required this.km,
    required this.selected,
    required this.onTap,
  });

  final int km;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppPalette.running : p.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? AppPalette.running : p.divider),
        ),
        child: Text(
          '$km km',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : p.text,
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.divider),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: p.textSecondary),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: p.textSecondary),
          ),
          if (action != null && onAction != null) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}
