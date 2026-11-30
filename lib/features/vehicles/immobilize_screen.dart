import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Immobilize: current status, the turn-on button and a history button.
///
/// No immobilize command exists on our backend yet, so the button asks for
/// confirmation and then explains that it isn't available. Nothing is sent.
class ImmobilizeScreen extends StatelessWidget {
  const ImmobilizeScreen({super.key, required this.vehicle});

  final TrackedVehicle vehicle;

  Future<void> _turnOn(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ChoiceDialog(
        title: 'Turn On Immobilize',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'This cuts the engine of ${vehicle.title}. Make sure the '
              'vehicle is stationary.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, color: context.pal.text),
            ),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      toast(context, 'Immobilize isn’t available for this device yet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      backgroundColor: p.isDark ? const Color(0xFF2E2E33) : p.bg,
      appBar: ShellBar(title: vehicle.title, back: true),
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
                  Padding(
                    padding: const EdgeInsets.only(left: 0),
                    child: Text.rich(
                      TextSpan(
                        text: 'Current Status  ',
                        style: TextStyle(color: p.action),
                        children: [
                          TextSpan(
                            text: 'Immobilize Off',
                            style: TextStyle(color: p.textSecondary),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: () => _turnOn(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: p.action,
                              shape: const RoundedRectangleBorder(),
                            ),
                            child: const Text(
                              'Turn On Immobilize',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 60,
                        child: IconButton(
                          tooltip: 'History',
                          onPressed: () =>
                              toast(context, 'No immobilize history'),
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
