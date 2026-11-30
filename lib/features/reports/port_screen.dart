import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/date_range_picker.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

IconData _portIcon(String port) => switch (port) {
  'GPS' => LucideIcons.wifi,
  'Ignition/ACC' => LucideIcons.key_round,
  'Power' => LucideIcons.battery_charging,
  'Immobilize' => LucideIcons.lock,
  _ => LucideIcons.plug,
};

Color _portColor(String port) =>
    port == 'GPS' ? const Color(0xFF1E9BD7) : const Color(0xFF3B82F6);

/// Digital Port Summary: per vehicle, each port's open/close counts and
/// durations for one day.
class PortScreen extends StatefulWidget {
  const PortScreen({super.key});

  @override
  State<PortScreen> createState() => _PortScreenState();
}

class _PortScreenState extends State<PortScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late Future<List<PortSummary>> _future = reports.ports(_day);
  final _q = TextEditingController();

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
        _future = reports.ports(_day);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(
        title: 'Digital Port Summary',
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
            child: FutureBuilder<List<PortSummary>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _q.text.trim().toLowerCase();
                final items = [
                  for (final s in snap.data ?? const <PortSummary>[])
                    if (q.isEmpty || s.vehicle.toLowerCase().contains(q)) s,
                ];
                if (items.isEmpty) return const NoDataView();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(13, 0, 13, 20),
                  children: [
                    for (final s in items) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(1, 18, 0, 10),
                        child: Text(
                          s.vehicle,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ),
                      for (final st in s.ports)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: _PortCard(
                            stat: st,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => _PortDetail(
                                  summary: s,
                                  stat: st,
                                  day: _day,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PortCard extends StatelessWidget {
  const _PortCard({required this.stat, required this.onTap});

  final PortStat stat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget side(String label, Color c, int count, Duration d) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(LucideIcons.circle_dot, size: 13, color: p.textSecondary),
            const SizedBox(width: 9),
            Text('$count', style: TextStyle(fontSize: 12, color: p.text)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(LucideIcons.timer, size: 13, color: p.textSecondary),
            const SizedBox(width: 9),
            Text(hms(d), style: TextStyle(fontSize: 12, color: p.text)),
          ],
        ),
      ],
    );
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 7,
                color: p.isDark
                    ? const Color(0xFF4A4A52)
                    : const Color(0xFFD5D8DE),
              ),
              Container(
                width: 82,
                color: p.surface2,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.isDark
                            ? const Color(0xFF2E2E34)
                            : const Color(0xFFE2E5EB),
                      ),
                      child: Icon(
                        _portIcon(stat.port),
                        size: 24,
                        color: _portColor(stat.port),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      stat.port,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                  child: Row(
                    children: [
                      side(
                        'Open',
                        AppPalette.running,
                        stat.openCount,
                        stat.openFor,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFBDBDBD),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1.5,
                                  color: const Color(0xFFBDBDBD),
                                ),
                              ),
                              Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFFBDBDBD),
                                    width: 1.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      side(
                        'Close',
                        AppPalette.stop,
                        stat.closeCount,
                        stat.closeFor,
                      ),
                      Icon(
                        LucideIcons.chevron_right,
                        size: 22,
                        color: p.textSecondary,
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

class _PortDetail extends StatelessWidget {
  const _PortDetail({
    required this.summary,
    required this.stat,
    required this.day,
  });

  final PortSummary summary;
  final PortStat stat;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final total = stat.openCount + stat.closeCount;
    return Scaffold(
      appBar: ShellBar(
        back: true,
        title: summary.vehicle,
        subtitle: '${dMonY(day)}-${dMonY(day)} ( ${stat.port} - $total )',
      ),
      body: FutureBuilder<List<PortEvent>>(
        future: reports.portEvents(summary.id, stat.port, day),
        builder: (context, snap) {
          final events = snap.data ?? const <PortEvent>[];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${day.day}\n${monthShort(day)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: p.divider),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Open - ${stat.openCount}   Close - ${stat.closeCount}',
                    style: TextStyle(fontSize: 14, color: p.textSecondary),
                  ),
                ),
              ),
              Expanded(
                child: snap.connectionState != ConnectionState.done
                    ? const Center(child: CircularProgressIndicator())
                    : events.isEmpty
                    ? const NoDataView()
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(13, 0, 13, 20),
                        itemCount: events.length,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _EventCard(e: events[i]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.e});

  final PortEvent e;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    String stamp(DateTime t) =>
        '${dmy(t)} ${hm(t)}:${t.second.toString().padLeft(2, '0')}';
    Widget place(String loc, DateTime t) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          loc,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12.5, height: 1.35, color: p.text),
        ),
        const SizedBox(height: 4),
        Text(stamp(t), style: TextStyle(fontSize: 12, color: p.textSecondary)),
      ],
    );
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 7,
              color: p.isDark
                  ? const Color(0xFF4A4A52)
                  : const Color(0xFFD5D8DE),
            ),
            Container(
              width: 82,
              color: p.surface2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.isDark
                          ? const Color(0xFF2E2E34)
                          : const Color(0xFFE2E5EB),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: e.on ? AppPalette.running : AppPalette.stop,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    hms(e.duration),
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Column(
                        children: [
                          const SizedBox(height: 4),
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: Color(0xFF9A9AA0),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Container(width: 1, color: p.textTertiary),
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: p.text, width: 1.8),
                            ),
                          ),
                          const SizedBox(height: 22),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            place(e.fromLocation, e.from),
                            const SizedBox(height: 14),
                            place(e.toLocation, e.to),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
