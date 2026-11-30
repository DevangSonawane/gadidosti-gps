import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

enum _Span { today, yesterday, week, month }

/// Distance Summary: Today / Yestrd. / Week / Month segments, the period,
/// and one row per vehicle with its distance.
class DistanceScreen extends StatefulWidget {
  const DistanceScreen({super.key});

  @override
  State<DistanceScreen> createState() => _DistanceScreenState();
}

class _DistanceScreenState extends State<DistanceScreen> {
  _Span _span = _Span.today;
  late Future<List<DistanceRow>> _future = reports.distance(_range);
  bool _searching = false;
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  DateTimeRange2 get _range {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_span) {
      _Span.today => DateTimeRange2(today, now),
      _Span.yesterday => DateTimeRange2(
        today.subtract(const Duration(days: 1)),
        today.subtract(const Duration(seconds: 1)),
      ),
      _Span.week => DateTimeRange2(
        today.subtract(Duration(days: today.weekday - 1)),
        now,
      ),
      _Span.month => DateTimeRange2(DateTime(now.year, now.month), now),
    };
  }

  String get _label {
    final r = _range;
    return _span == _Span.today || _span == _Span.yesterday
        ? dmy(r.from)
        : '${dmy(r.from)} - ${dmy(r.to)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(
        title: 'Distance Summary',
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.search,
            tooltip: 'Search',
            onTap: () => setState(() {
              _searching = !_searching;
              if (!_searching) _q.clear();
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          Divider(height: 1, color: p.divider),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Container(
              height: 36,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  for (final s in _Span.values)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _span = s;
                          _future = reports.distance(_range);
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _span == s
                                ? (p.isDark
                                      ? const Color(0xFF5A5A62)
                                      : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                            boxShadow: _span == s && !p.isDark
                                ? const [
                                    BoxShadow(
                                      color: Colors.black12,
                                      blurRadius: 3,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Text(switch (s) {
                            _Span.today => 'Today',
                            _Span.yesterday => 'Yestrd.',
                            _Span.week => 'Week',
                            _Span.month => 'Month',
                          }, style: TextStyle(fontSize: 14.5, color: p.text)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: Center(
              child: Text(
                _label,
                style: TextStyle(fontSize: 13, color: p.text),
              ),
            ),
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SearchField(
                controller: _q,
                onChanged: (_) => setState(() {}),
              ),
            ),
          Expanded(
            child: FutureBuilder<List<DistanceRow>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _q.text.trim().toLowerCase();
                final rows = [
                  for (final r in snap.data ?? const <DistanceRow>[])
                    if (q.isEmpty || r.vehicle.toLowerCase().contains(q)) r,
                ];
                if (rows.isEmpty) return const NoDataView();
                return ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: p.divider),
                  itemBuilder: (context, i) => _Row(row: rows[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row});

  final DistanceRow row;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      height: 72,
      color: p.surface,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: p.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              LucideIcons.car,
              size: 24,
              color: AppPalette.running,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              row.vehicle,
              style: TextStyle(fontSize: 15.5, color: p.text),
            ),
          ),
          Text.rich(
            TextSpan(
              text: row.km.toStringAsFixed(2),
              style: TextStyle(fontSize: 15.5, color: p.accent),
              children: [
                TextSpan(
                  text: 'km',
                  style: TextStyle(fontSize: 11, color: p.accent),
                ),
              ],
            ),
          ),
          const SizedBox(width: 9),
        ],
      ),
    );
  }
}
