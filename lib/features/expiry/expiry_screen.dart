import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

/// Vehicle Expiry: subscription expiry per vehicle with a status filter
/// (All / Expired / Inactive license / Soon Expired / Active).
class ExpiryScreen extends StatefulWidget {
  const ExpiryScreen({super.key});

  @override
  State<ExpiryScreen> createState() => _ExpiryScreenState();
}

class _ExpiryScreenState extends State<ExpiryScreen> {
  final _future = reports.expiry();
  final _q = TextEditingController();
  ExpiryStatus? _filter;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _pickFilter() async {
    ExpiryStatus? pick = _filter;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ChoiceDialog(
          title: 'Filter',
          children: [
            CheckRow(
              label: 'All',
              checked: pick == null,
              onTap: () => set(() => pick = null),
            ),
            for (final s in [
              ExpiryStatus.expired,
              ExpiryStatus.inactive,
              ExpiryStatus.soon,
              ExpiryStatus.active,
            ])
              CheckRow(
                label: s.label,
                checked: pick == s,
                onTap: () => set(() => pick = s),
              ),
          ],
        ),
      ),
    );
    if (ok == true) setState(() => _filter = pick);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellBar(
        title: 'Vehicle Expiry',
        actions: [
          BarAction(
            icon: LucideIcons.funnel,
            tooltip: 'Filter',
            badge: _filter != null,
            onTap: _pickFilter,
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 4),
          SearchField(controller: _q, onChanged: (_) => setState(() {})),
          Expanded(
            child: FutureBuilder<List<ExpiryRow>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _q.text.trim().toLowerCase();
                final rows = [
                  for (final r in snap.data ?? const <ExpiryRow>[])
                    if ((_filter == null || r.status == _filter) &&
                        (q.isEmpty || r.vehicle.toLowerCase().contains(q)))
                      r,
                ];
                if (rows.isEmpty) return const NoDataView();
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(13, 22, 13, 20),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _Card(row: rows[i]),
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

class _Card extends StatelessWidget {
  const _Card({required this.row});

  final ExpiryRow row;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (color, icon) = switch (row.status) {
      ExpiryStatus.active => (const Color(0xFF7CC22B), LucideIcons.check),
      ExpiryStatus.soon => (AppPalette.idle, LucideIcons.clock_3),
      ExpiryStatus.expired => (AppPalette.stop, LucideIcons.x),
      ExpiryStatus.inactive => (AppPalette.noData, LucideIcons.minus),
    };
    final dot = switch (row.status) {
      ExpiryStatus.active => const Color(0xFF14A10E),
      _ => color,
    };
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 80,
        child: Row(
          children: [
            Container(
              width: 84,
              color: p.surface2,
              alignment: Alignment.center,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.isDark
                      ? const Color(0xFF2E2E34)
                      : const Color(0xFFE2E5EB),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: const Color(0xFF202026)),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.vehicle,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Divider(height: 1, color: p.divider),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(LucideIcons.clock_3, size: 15, color: p.text),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            row.expires == null ? '--' : dmy(row.expires!),
                            style: TextStyle(fontSize: 12.5, color: p.text),
                          ),
                        ),
                        Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: dot,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          row.status.label,
                          maxLines: 1,
                          style: TextStyle(fontSize: 12.5, color: p.text),
                        ),
                      ],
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
