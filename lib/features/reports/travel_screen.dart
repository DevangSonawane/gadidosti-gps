import 'package:flutter/material.dart';

import '../../core/theme/palette.dart';
import '../../data/reports/reports.dart';
import 'report_widgets.dart';

/// Travel Summary: per-vehicle distance, time split, odometer and route.
class TravelScreen extends StatelessWidget {
  const TravelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ReportFrame<TravelRow>(
      title: 'Travel Summary',
      load: reports.travel,
      matches: (r, q) => r.vehicle.toLowerCase().contains(q),
      itemBuilder: (context, r, range) => ReportCard(
        onTap: r.id == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DetailFrame<TravelRow>(
                    title: r.vehicle,
                    range: range,
                    future: reports.travelDays(r.id!, range),
                    itemBuilder: (context, d) => _DayCard(row: d),
                  ),
                ),
              ),
        child: Column(
          children: [
            CardHeader(
              title: r.vehicle,
              subtitle: r.company,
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
                  center: false,
                ),
                StatBox(
                  value: hms(r.idle),
                  label: 'Idle',
                  color: AppPalette.idle,
                  center: false,
                ),
                StatBox(
                  value: hms(r.stop),
                  label: 'Stop',
                  color: AppPalette.stop,
                  center: false,
                ),
                StatBox(
                  value: hms(r.inactive),
                  label: 'Inactive',
                  color: AppPalette.inactive,
                  center: false,
                ),
              ],
            ),
            const CardDivider(),
            OdoRoute(
              startOdo: r.startOdo,
              endOdo: r.endOdo,
              start: r.startLocation,
              end: r.endLocation,
            ),
            const SizedBox(height: 14),
            SplitTable(
              left: [
                ('Avg.Speed', '${r.avgSpeed} km/h', null),
                ('Max.Speed', '${r.maxSpeed} km/h', null),
              ],
              right: [('', '', null), ('Alert', '${r.alerts}', null)],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.row});

  final TravelRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    return ReportCard(
      child: Column(
        children: [
          CardHeader(
            title: dmy(r.date ?? DateTime.now()),
            subtitle: r.company,
            value: r.km.toStringAsFixed(2),
            unit: 'km',
            chevron: false,
          ),
          const CardDivider(),
          SplitTable(
            left: [
              ('Running', hms(r.running), AppPalette.running),
              ('Idle', hms(r.idle), AppPalette.idle),
              ('Stop', hms(r.stop), AppPalette.stop),
              ('Inactive', hms(r.inactive), AppPalette.inactive),
            ],
            right: [
              ('Avg.Speed', '${r.avgSpeed}', null),
              ('Max.Speed', '${r.maxSpeed}', null),
              ('Alert', '${r.alerts}', null),
            ],
          ),
          const CardDivider(),
          OdoRoute(
            startOdo: r.startOdo,
            endOdo: r.endOdo,
            start: r.startLocation,
            end: r.endLocation,
            maxLines: 5,
          ),
        ],
      ),
    );
  }
}
