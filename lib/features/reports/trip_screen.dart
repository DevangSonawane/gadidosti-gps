import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../data/reports/reports.dart';
import '../../data/tracking/fleet_source.dart';
import '../vehicles/playback_screen.dart';
import 'report_widgets.dart';

/// Trip Summary: trips, km and time split per vehicle; detail lists each
/// trip with start/end, stats and a Playback button.
class TripScreen extends StatelessWidget {
  const TripScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ReportFrame<TripRow>(
      title: 'Trip Summary',
      load: reports.trips,
      matches: (r, q) => r.vehicle.toLowerCase().contains(q),
      itemBuilder: (context, r, range) => ReportCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DetailFrame<Trip>(
              title: r.vehicle,
              range: range,
              future: reports.tripList(r.id, range),
              itemBuilder: (context, t) => _TripCard(trip: t, id: r.id),
            ),
          ),
        ),
        child: Column(
          children: [
            CardHeader(
              title: r.vehicle,
              subtitle: '${r.trips} trip(s)',
              subtitleColor: AppPalette.link,
              value: r.km.toStringAsFixed(2),
              unit: 'km',
            ),
            const SizedBox(height: 12),
            StatRow(
              boxes: [
                StatBox(
                  value: hms(r.running),
                  label: 'Running',
                  color: AppPalette.running,
                ),
                StatBox(
                  value: hms(r.idle),
                  label: 'Idle',
                  color: AppPalette.idle,
                ),
                StatBox(
                  value: r.stop == null ? '--' : hms(r.stop!),
                  label: 'Stop',
                  color: AppPalette.stop,
                ),
              ],
            ),
            const CardDivider(),
            SplitTable(
              left: [
                ('Avg.Speed', '${r.avgSpeed} km/h', null),
                ('Max.Speed', '${r.maxSpeed} km/h', null),
              ],
              right: [
                ('OverSpeed', '${r.overSpeed}', null),
                ('Alert', '${r.alerts}', null),
              ],
            ),
            const CardDivider(vertical: 8),
            Row(
              children: [
                Icon(
                  LucideIcons.user_round,
                  size: 16,
                  color: context.pal.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  r.driver.isEmpty ? 'Driver' : r.driver,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.pal.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.id});

  final Trip trip;
  final String id;

  @override
  Widget build(BuildContext context) {
    final t = trip;
    final p = context.pal;
    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardHeader(
            titlePrefix: 'trip${t.no} - ',
            title: dmy(t.start),
            subtitle: t.driver,
            chevron: false,
          ),
          const CardDivider(),
          OdoRoute(
            startOdo: t.startOdo,
            endOdo: t.endOdo,
            start: t.startLocation,
            end: t.endLocation,
            startTime:
                '${dmy(t.start)} ${hm(t.start)}:${t.start.second.toString().padLeft(2, '0')}',
            endTime:
                '${dmy(t.end)} ${hm(t.end)}:${t.end.second.toString().padLeft(2, '0')}',
          ),
          const CardDivider(),
          SplitTable(
            left: [
              ('Running', hms(t.running), AppPalette.running),
              ('Idle', hms(t.idle), AppPalette.idle),
              ('Stop', hms(t.stop), AppPalette.stop),
              ('Distance', '${t.km.toStringAsFixed(2)} km', p.text),
            ],
            right: [
              ('Avg.Speed', '${t.avgSpeed} km/h', null),
              ('Max.Speed', '${t.maxSpeed} km/h', null),
              ('Alert', '${t.alerts}', null),
              ('OverSpeed', '${t.overSpeed}', null),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: FilledButton.icon(
              onPressed: () {
                final v = fleetSource.byId(id);
                if (v == null) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlaybackScreen(vehicle: v),
                  ),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFCFE4FF),
                foregroundColor: const Color(0xFF1E6BFF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(Icons.play_arrow, size: 22),
              label: const Text('Playback', style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }
}
