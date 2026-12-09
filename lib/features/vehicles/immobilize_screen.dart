import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Immobilize: current status, the turn-on/off button and the command
/// history.
///
/// The backend records every request but answers 501 until a vendor relay
/// API is integrated, so the engine is never actually cut today; the app
/// shows the backend's own message saying so.
class ImmobilizeScreen extends StatefulWidget {
  const ImmobilizeScreen({super.key, required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<ImmobilizeScreen> createState() => _ImmobilizeScreenState();
}

class _ImmobilizeScreenState extends State<ImmobilizeScreen> {
  bool _busy = false;

  TrackedVehicle get v => widget.vehicle;

  Future<void> _toggle() async {
    final on = !v.immobilized;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ChoiceDialog(
        title: on ? 'Turn On Immobilize' : 'Turn Off Immobilize',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              on
                  ? 'This cuts the engine of ${v.title}. Make sure the '
                        'vehicle is stationary.'
                  : 'This restores the engine of ${v.title}.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: context.pal.text),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await reports.immobilize(v.id, on: on);
      if (mounted) toast(context, 'Command sent to ${v.title}');
    } on ApiException catch (e) {
      if (!mounted) return;
      final msg = e.isForbidden
          ? 'Only an admin or staff account can immobilize a vehicle.'
          : e.message;
      await _explain(msg);
    } on UnsupportedError catch (e) {
      if (mounted) toast(context, e.message ?? 'Not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _explain(String msg) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Immobilize not sent'),
      content: Text(msg),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  void _history() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.pal.surface,
    builder: (ctx) => _HistorySheet(vehicle: v),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.isDark ? const Color(0xFF2E2E33) : p.bg,
      appBar: ShellBar(title: v.title, back: true),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(3, 10, 3, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 0, bottom: 6),
              child: Text(
                'Immobilize',
                style: TextStyle(fontSize: 19, color: p.action),
              ),
            ),
            Container(
              color: p.surface2,
              padding: const EdgeInsets.fromLTRB(3, 8, 3, 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Current Status  ',
                      style: TextStyle(color: p.action),
                      children: [
                        TextSpan(
                          text: v.immobilized
                              ? 'Immobilize On'
                              : 'Immobilize Off',
                          style: TextStyle(
                            color: v.immobilized
                                ? AppPalette.stop
                                : p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: _busy ? null : _toggle,
                            style: FilledButton.styleFrom(
                              backgroundColor: p.action,
                              shape: const RoundedRectangleBorder(),
                            ),
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    v.immobilized
                                        ? 'Turn Off Immobilize'
                                        : 'Turn On Immobilize',
                                    style: const TextStyle(fontSize: 14.5),
                                  ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 60,
                        child: IconButton(
                          tooltip: 'History',
                          onPressed: _history,
                          icon: Icon(
                            LucideIcons.rotate_ccw,
                            size: 26,
                            color: p.text,
                          ),
                        ),
                      ),
                    ],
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

class _HistorySheet extends StatelessWidget {
  const _HistorySheet({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Text(
                'Immobilize History',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<ImmobilizeCommand>>(
                future: reports.immobilizeHistory(vehicle.id),
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    final e = snap.error;
                    return NoDataView(
                      text: e is ApiException
                          ? e.message
                          : 'Couldn’t load history',
                    );
                  }
                  final items = snap.data ?? const <ImmobilizeCommand>[];
                  if (items.isEmpty) {
                    return const NoDataView(text: 'No immobilize history');
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: p.divider),
                    itemBuilder: (context, i) {
                      final c = items[i];
                      final failed = c.status == 'failed';
                      return ListTile(
                        leading: Icon(
                          c.on ? LucideIcons.lock : LucideIcons.lock_open,
                          color: p.text,
                        ),
                        title: Text(
                          '${c.on ? 'Turn on' : 'Turn off'} · ${c.status}',
                          style: TextStyle(
                            color: failed ? AppPalette.stop : p.text,
                          ),
                        ),
                        subtitle: Text(
                          [
                            formatStamp(c.at),
                            if (c.note != null) c.note!,
                          ].join('\n'),
                          style: TextStyle(color: p.textSecondary),
                        ),
                      );
                    },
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
