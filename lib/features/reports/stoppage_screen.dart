import 'package:flutter/material.dart';

import '../../core/theme/palette.dart';
import '../../data/reports/reports.dart';
import 'report_widgets.dart';

/// Stoppage Summary: total stopped time per vehicle; detail lists each
/// stop with arrival/departure, alerts, distance and running time.
class StoppageScreen extends StatelessWidget {
  const StoppageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ReportFrame<StoppageRow>(
      title: 'Stoppage Summary',
      load: reports.stoppage,
      matches: (r, q) => r.vehicle.toLowerCase().contains(q),
      itemBuilder: (context, r, range) => ReportCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DetailFrame<Stop>(
              title: r.vehicle,
              range: range,
              future: reports.stops(r.id, range),
              itemBuilder: (context, s) => _StopCard(stop: s),
            ),
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
              child: CardHeader(
                title: r.vehicle,
                subtitle: r.company,
                value: hms(r.stop),
                valueColor: AppPalette.stop,
                unit: 'Stop',
              ),
            ),
            Divider(height: 1, color: context.pal.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 14, 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 100,
                    child: Column(
                      children: [
                        StatBox(
                          value: hms(r.running),
                          label: 'Running',
                          color: AppPalette.running,
                          center: false,
                        ),
                        const SizedBox(height: 6),
                        StatBox(
                          value: hms(r.idle),
                          label: 'Idle',
                          color: AppPalette.idle,
                          center: false,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: KvTable(
                      labelWidth: 80,
                      rows: [
                        ('Avg.Speed', '${r.avgSpeed} km/h', null),
                        ('Max.Speed', '${r.maxSpeed} km/h', null),
                        ('Distance', r.km.toStringAsFixed(2), null),
                        ('TotalStop', '${r.totalStops}', null),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({required this.stop});

  final Stop stop;

  @override
  Widget build(BuildContext context) {
    final s = stop;
    final p = context.pal;
    String stamp(DateTime t) =>
        '${dmy(t)}\n${hm(t)}:${t.second.toString().padLeft(2, '0')}';
    return ReportCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 36,
                  child: s.index == 0
                      ? const Icon(
                          Icons.flag,
                          size: 30,
                          color: Color(0xFF2EA84A),
                        )
                      : Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            const Icon(
                              Icons.location_on,
                              size: 36,
                              color: Color(0xFFE53935),
                            ),
                            Positioned(
                              top: 6,
                              child: Text(
                                '${s.index}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.location,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      hms(s.duration),
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.stop,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Duration',
                      style: TextStyle(fontSize: 11, color: p.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.divider),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 14, 14),
            child: SplitTable(
              // Narrow labels so "dd-mm-yyyy" fits on one line on phones.
              leftLabelWidth: 66,
              rightLabelWidth: 70,
              left: [
                ('Arrival', stamp(s.arrival), null),
                ('Departure', stamp(s.departure), null),
              ],
              right: [
                ('Alert', '${s.alerts}', null),
                ('Distance', s.km == 0 ? '0' : s.km.toStringAsFixed(2), null),
                ('Running', hms(s.running), null),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
