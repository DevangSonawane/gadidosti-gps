import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/reports/reports.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Immobilize: current status, the turn-on/off button, the latest command's
/// progress and the command history.
///
/// Commands go through the backend to Roadcast's immobilize API. A command
/// the vendor accepted is `sent` until the device confirms it; the backend
/// reconciles that against the vendor's own history whenever the history is
/// read, so pulling to refresh is how a pending command turns `confirmed`.
/// While the command is switched off server-side the backend answers 501 and
/// the engine is untouched; the app shows the backend's message.
class ImmobilizeScreen extends StatefulWidget {
  const ImmobilizeScreen({super.key, required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<ImmobilizeScreen> createState() => _ImmobilizeScreenState();
}

class _ImmobilizeScreenState extends State<ImmobilizeScreen> {
  bool _busy = false;
  late Future<List<ImmobilizeCommand>> _history = _loadHistory();
  List<ImmobilizeCommand> _items = const [];

  TrackedVehicle get v => widget.vehicle;

  /// Only admin/staff may send commands (the backend enforces it too).
  bool get _canCommand =>
      fleetSource.isDemo || (auth.user?.canLinkTrucks ?? false);

  ImmobilizeCommand? get _latest => _items.isEmpty ? null : _items.first;
  bool get _immobilized => immobilizedNow(v.immobilized, _latest);

  Future<List<ImmobilizeCommand>> _loadHistory() async {
    final list = await reports.immobilizeHistory(v.id);
    if (mounted) setState(() => _items = list);
    return list;
  }

  Future<void> _refresh() async {
    final f = _loadHistory();
    setState(() => _history = f);
    try {
      await f;
    } catch (_) {
      // Shown by the FutureBuilder.
    }
  }

  Future<void> _toggle() async {
    final on = !_immobilized;
    final speed = v.speed ?? 0;
    final p = context.pal;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ChoiceDialog(
        title: on ? 'Immobilize ${v.title}?' : 'Release ${v.title}?',
        applyLabel: on ? 'Immobilize' : 'Release',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              on
                  ? 'This cuts the engine through the GPS device. The '
                        'vehicle won’t start again until it is released.'
                  : 'This restores the engine so the vehicle can start.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: p.text),
            ),
          ),
          if (on && speed > 0)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppPalette.stop.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.triangle_exclamation_point,
                    size: 20,
                    color: AppPalette.stop,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'The vehicle is moving at ${speed.round()} km/h. '
                      'Cutting the engine while driving is dangerous.',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppPalette.stop,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await reports.immobilize(v.id, on: on);
      if (!mounted) return;
      final confirmed = r.status == 'confirmed';
      await _explain(
        confirmed ? (on ? 'Engine cut' : 'Engine released') : 'Command sent',
        r.message ??
            (confirmed
                ? 'The device confirmed the command.'
                : 'The GPS vendor accepted the command. It takes effect '
                      'once the device confirms it; pull down to refresh.'),
      );
      await _refresh();
    } on ApiException catch (e) {
      if (!mounted) return;
      final msg = e.isForbidden
          ? 'Only an admin or staff account can immobilize a vehicle.'
          : e.message;
      await _explain(
        e.isNotImplemented ? 'Immobilize not available' : 'Command not sent',
        msg,
      );
      await _refresh();
    } on UnsupportedError catch (e) {
      if (mounted) toast(context, e.message ?? 'Not available');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _explain(String title, String msg) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(msg),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final latest = _latest;
    final immobilized = _immobilized;
    return Scaffold(
      backgroundColor: p.isDark ? const Color(0xFF2E2E33) : p.bg,
      appBar: ShellBar(
        title: v.title,
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.refresh_cw,
            tooltip: 'Refresh',
            onTap: _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(3, 10, 3, 20),
          children: [
            Text('Immobilize', style: TextStyle(fontSize: 19, color: p.action)),
            const SizedBox(height: 6),
            Container(
              color: p.surface2,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        immobilized ? LucideIcons.lock : LucideIcons.lock_open,
                        color: immobilized
                            ? AppPalette.stop
                            : AppPalette.running,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: 'Current Status  ',
                            style: TextStyle(color: p.action),
                            children: [
                              TextSpan(
                                text: immobilized
                                    ? 'Engine Cut'
                                    : 'Engine Free',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: immobilized
                                      ? AppPalette.stop
                                      : AppPalette.running,
                                ),
                              ),
                            ],
                          ),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                  if (latest != null && latest.isPending) ...[
                    const SizedBox(height: 10),
                    _PendingBanner(command: latest),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _busy || !_canCommand ? null : _toggle,
                      style: FilledButton.styleFrom(
                        backgroundColor: immobilized
                            ? AppPalette.running
                            : AppPalette.stop,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              immobilized
                                  ? LucideIcons.lock_open
                                  : LucideIcons.lock,
                              size: 20,
                            ),
                      label: Text(
                        immobilized ? 'Release Engine' : 'Immobilize Engine',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                  if (!_canCommand) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Only an admin or staff account can immobilize a '
                      'vehicle.',
                      style: TextStyle(fontSize: 13, color: p.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Text(
                'History',
                style: TextStyle(fontSize: 17, color: p.action),
              ),
            ),
            FutureBuilder<List<ImmobilizeCommand>>(
              future: _history,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  final e = snap.error;
                  return _Note(
                    e is ApiException ? e.message : 'Couldn’t load history',
                  );
                }
                final items = snap.data ?? const <ImmobilizeCommand>[];
                if (items.isEmpty) {
                  return const _Note('No commands sent yet');
                }
                return Container(
                  color: p.surface2,
                  child: Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: p.divider),
                        _HistoryTile(command: items[i]),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.command});

  final ImmobilizeCommand command;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppPalette.idle.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppPalette.idle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${command.on ? 'Immobilize' : 'Release'} sent'
              '${command.at == null ? '' : ' at ${formatStamp(command.at)}'}'
              ' — waiting for the device to confirm.',
              style: TextStyle(fontSize: 13.5, color: context.pal.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.command});

  final ImmobilizeCommand command;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = command;
    final color = switch (c.status) {
      'confirmed' => AppPalette.running,
      'failed' => AppPalette.stop,
      _ => AppPalette.idle,
    };
    return ListTile(
      leading: Icon(
        c.on ? LucideIcons.lock : LucideIcons.lock_open,
        color: p.text,
      ),
      title: Text(
        c.on ? 'Immobilize' : 'Release',
        style: TextStyle(color: p.text),
      ),
      subtitle: Text(
        [formatStamp(c.at), if (c.note != null) c.note!].join('\n'),
        style: TextStyle(color: p.textSecondary),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          c.status.isEmpty
              ? 'Unknown'
              : c.status[0].toUpperCase() + c.status.substring(1),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 30),
    child: Center(
      child: Text(text, style: TextStyle(color: context.pal.textSecondary)),
    ),
  );
}
