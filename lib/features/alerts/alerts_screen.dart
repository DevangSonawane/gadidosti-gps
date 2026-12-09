import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/date_range_picker.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

/// Alerts for one day (optionally one vehicle): date in the bar, calendar
/// action, search, list or "No Data".
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key, this.vehicle});

  /// Limit to one vehicle (opened from its detail screen).
  final String? vehicle;

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late Future<List<AlertItem>> _future = _load();
  final _q = TextEditingController();

  Future<List<AlertItem>> _load() async {
    // The backend records alarms (incl. SOS) from the feed itself.
    final list = await reports.alerts(_day);
    return [
      for (final a in list)
        if (widget.vehicle == null || a.vehicle == widget.vehicle) a,
    ];
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final d = await pickDay(context, _day);
    if (d != null) {
      setState(() {
        _day = DateUtils.dateOnly(d);
        _future = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellBar(
        back: true,
        title: 'Alerts',
        subtitle: dmy(_day),
        actions: [
          BarAction(
            icon: LucideIcons.calendar_clock,
            tooltip: 'Date',
            onTap: _pick,
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 4),
          SearchField(controller: _q, onChanged: (_) => setState(() {})),
          Expanded(
            child: FutureBuilder<List<AlertItem>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _q.text.trim().toLowerCase();
                final items = [
                  for (final a in snap.data ?? const <AlertItem>[])
                    if (q.isEmpty ||
                        a.vehicle.toLowerCase().contains(q) ||
                        a.type.toLowerCase().contains(q))
                      a,
                ];
                if (items.isEmpty) return const NoDataView();
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(13, 12, 13, 20),
                  itemCount: items.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _AlertCard(a: items[i]),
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

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.a});

  final AlertItem a;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final style = alertStyle(a.kind);
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 7, color: style.color),
            Container(
              width: 70,
              color: p.surface2,
              alignment: Alignment.center,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.isDark
                      ? const Color(0xFF2E2E34)
                      : const Color(0xFFE2E5EB),
                ),
                child: Icon(style.icon, size: 22, color: style.color),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            a.vehicle,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        Text(
                          hm(a.at),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      a.type,
                      style: TextStyle(fontSize: 13.5, color: style.color),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      a.location,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.text),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon and colour for a backend alert type: red for safety-critical
/// (SOS, crash, tamper, power loss), amber for driving behaviour, blue for
/// informational (geofence, door, parking), green for ignition on.
({IconData icon, Color color}) alertStyle(String kind) => switch (kind) {
  'sos' => (icon: LucideIcons.siren, color: AppPalette.stop),
  'crash' => (icon: LucideIcons.car_front, color: AppPalette.stop),
  'tamper' => (
    icon: LucideIcons.shield_exclamation_point,
    color: AppPalette.stop,
  ),
  'power_cut' ||
  'power_off' => (icon: LucideIcons.plug_zap, color: AppPalette.stop),
  'power_restored' => (icon: LucideIcons.plug, color: AppPalette.running),
  'low_battery' => (icon: LucideIcons.battery_low, color: AppPalette.stop),
  'overspeed' => (icon: LucideIcons.gauge, color: AppPalette.stop),
  'harsh_braking' ||
  'harsh_acceleration' ||
  'harsh_cornering' => (icon: LucideIcons.activity, color: AppPalette.idle),
  'fatigue' => (icon: LucideIcons.coffee, color: AppPalette.idle),
  'vibration' => (icon: LucideIcons.vibrate, color: AppPalette.idle),
  'geofence_in' ||
  'geofence_out' => (icon: LucideIcons.map_pin, color: AppPalette.inactive),
  'door' => (icon: LucideIcons.door_open, color: AppPalette.inactive),
  'parking' => (icon: LucideIcons.parking_meter, color: AppPalette.inactive),
  'ignition_on' => (icon: LucideIcons.key_round, color: AppPalette.running),
  'ignition_off' => (icon: LucideIcons.key_round, color: AppPalette.noData),
  _ => (icon: LucideIcons.triangle_exclamation_point, color: AppPalette.stop),
};
