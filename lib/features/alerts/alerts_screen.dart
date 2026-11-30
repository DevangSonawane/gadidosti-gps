import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/date_range_picker.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';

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
    final list = await reports.alerts(_day);
    // Live alarms from the position feed count too.
    final live = [
      for (final v in fleetSource.vehicles)
        if (v.alarm != null && DateUtils.isSameDay(_day, DateTime.now()))
          AlertItem(
            vehicle: v.title,
            type: v.alarm!,
            at: v.lastActivity ?? DateTime.now(),
            location: placeLabel(v, v.position, null),
          ),
    ];
    return [
      for (final a in [...live, ...list])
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
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 7, color: AppPalette.stopStripe),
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
                child: const Icon(
                  LucideIcons.triangle_exclamation_point,
                  size: 22,
                  color: AppPalette.stop,
                ),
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
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppPalette.stop,
                      ),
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
