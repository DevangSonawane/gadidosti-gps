import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/fleet.dart' show fleetNow;
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/geo_address.dart';
import '../../data/tracking/tracked_vehicle.dart';
import 'vehicle_detail_screen.dart';
import 'vehicle_widgets.dart';

/// Vehicle Status: search field, then one card per vehicle.
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({
    super.key,
    required this.filter,
    required this.onTrack,
    this.active = true,
  });

  /// Shown in the shell right now; the "4m ago" refresh pauses otherwise.
  final bool active;

  /// Owned by the shell so the dashboard can open this screen pre-filtered.
  final ValueNotifier<FleetFilter> filter;
  final ValueChanged<TrackedVehicle> onTrack;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  final _search = TextEditingController();
  Timer? _tick;

  FleetSource get _src => fleetSource;

  @override
  void initState() {
    super.initState();
    // Keeps "4m ago" labels current; only while this tab is on screen and
    // no page is pushed over it.
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && widget.active && TickerMode.valuesOf(context).enabled) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _search.dispose();
    super.dispose();
  }

  List<(TrackedVehicle, LiveFix)> _rows(FleetFilter filter) {
    final now = fleetNow;
    final q = _search.text.trim().toLowerCase().replaceAll(' ', '');
    bool hit(String? s) =>
        s != null && s.toLowerCase().replaceAll(' ', '').contains(q);
    final out = <(TrackedVehicle, LiveFix)>[];
    for (final v in _src.vehicles) {
      if (!filter.matches(v)) continue;
      final f = _src.fix(v, now);
      if (q.isNotEmpty &&
          !hit(v.title) &&
          !hit(v.deviceName) &&
          !hit(v.imei) &&
          !hit(f.area)) {
        continue;
      }
      out.add((v, f));
    }
    out.sort(
      (a, b) => (b.$1.lastActivity ?? DateTime(2000)).compareTo(
        a.$1.lastActivity ?? DateTime(2000),
      ),
    );
    return out;
  }

  void _open(TrackedVehicle v) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => VehicleDetailScreen(id: v.id, onTrack: widget.onTrack),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: const ShellBar(title: 'Vehicle Status'),
      body: ListenableBuilder(
        listenable: Listenable.merge([_src, widget.filter, prefs]),
        builder: (context, _) {
          final filter = widget.filter.value;
          final rows = _rows(filter);
          return Column(
            children: [
              const SizedBox(height: 4),
              SearchField(
                controller: _search,
                onChanged: (_) => setState(() {}),
              ),
              if (filter != FleetFilter.all)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(
                    children: [
                      Text(
                        '${filter.label} (${rows.length})',
                        style: TextStyle(fontSize: 14, color: p.textSecondary),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => widget.filter.value = FleetFilter.all,
                        child: Row(
                          children: [
                            Text(
                              'Clear',
                              style: TextStyle(fontSize: 14, color: p.accent),
                            ),
                            const SizedBox(width: 2),
                            Icon(LucideIcons.x, size: 16, color: p.accent),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _src.refresh,
                  child: _list(rows),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _list(List<(TrackedVehicle, LiveFix)> rows) {
    if (_src.loading && _src.vehicles.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (rows.isEmpty) {
      return LayoutBuilder(
        builder: (context, c) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: c.maxHeight,
              child: NoDataView(
                text: _src.error != null && _src.vehicles.isEmpty
                    ? _src.error!.message
                    : 'No Data',
              ),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 16),
      itemCount: rows.length,
      itemBuilder: (context, i) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: VehicleStatusCard(
          vehicle: rows[i].$1,
          fix: rows[i].$2,
          onTap: () => _open(rows[i].$1),
        ),
      ),
    );
  }
}

/// The reference card: status stripe · badge + speed panel · plate, time,
/// address, divider, ports.
class VehicleStatusCard extends StatelessWidget {
  const VehicleStatusCard({
    super.key,
    required this.vehicle,
    required this.fix,
    required this.onTap,
  });

  final TrackedVehicle vehicle;
  final LiveFix fix;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final v = vehicle;
    final color = statusColor(v);
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      elevation: p.isDark ? 0 : 1,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 7, color: color),
              Container(
                width: 70,
                decoration: BoxDecoration(
                  color: p.surface2,
                  border: Border(right: BorderSide(color: p.divider)),
                ),
                child: Column(
                  children: [
                    const Spacer(flex: 5),
                    VehicleBadge(color: color),
                    const Spacer(flex: 4),
                    Text(
                      '${fix.speed} km/h',
                      style: TextStyle(fontSize: 11.5, color: p.text),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 17, 0, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 7),
                      _Line(
                        icon: Icons.calendar_month,
                        text: formatStamp(v.lastActivity),
                      ),
                      const SizedBox(height: 6),
                      ListenableBuilder(
                        listenable: geoAddress,
                        builder: (_, _) => _Line(
                          icon: Icons.location_on,
                          text: placeLabel(v, fix.pos, fix.area),
                          maxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Divider(height: 1, color: p.divider),
                      const SizedBox(height: 7),
                      PortStrip(
                        vehicle: v,
                        voltage: v.demo == null ? v.externalVoltage : 12.7,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.maxLines = 1});

  final IconData icon;
  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 14, color: p.text),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                fontWeight: FontWeight.w400,
                color: p.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
