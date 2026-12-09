import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Stripe / badge colour for a vehicle's status bucket.
Color statusColor(TrackedVehicle v) => switch (FleetFilter.of(v)) {
  FleetFilter.running => AppPalette.running,
  FleetFilter.idle => AppPalette.idle,
  FleetFilter.stop => AppPalette.stopStripe,
  FleetFilter.inactive => AppPalette.inactive,
  _ => AppPalette.noData,
};

/// One port indicator: icon over label, coloured by state.
class Port {
  const Port(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

const _grey = AppPalette.noData;

/// The ports chosen in Settings → Port, in order, coloured from what the
/// tracking feed reports. Inputs the feed doesn't carry (AC, Door,
/// Seatbelt…) stay grey, as unconnected ports do in the reference.
List<Port> portsOf(TrackedVehicle v, {List<String>? names}) {
  final online = !v.cached && v.rawStatus?.toLowerCase() != 'offline';
  Port of(String n) => switch (n) {
    'IGN' => Port('Ignition', Icons.vpn_key, switch (v.ignition) {
      true => AppPalette.portOn,
      false => AppPalette.portOff,
      null => _grey,
    }),
    'AC' => const Port('AC', Icons.ac_unit, _grey),
    'Power' => Port(
      'Power',
      Icons.battery_charging_full,
      switch (v.externalPower) {
        true => AppPalette.portOn,
        false => AppPalette.portOff,
        null => v.position != null && online ? AppPalette.portOn : _grey,
      },
    ),
    'GPS' => Port(
      'GPS',
      Icons.wifi,
      v.position == null
          ? _grey
          : (online ? AppPalette.portOn : AppPalette.portOff),
    ),
    'Door' => const Port('Door', Icons.sensor_door_outlined, _grey),
    _ => Port(n, LucideIcons.circle_dot, _grey),
  };
  return [for (final n in names ?? prefs.shownPorts) of(n)];
}

/// Row of ports, left-aligned with fixed gaps, plus optional voltage.
class PortStrip extends StatelessWidget {
  const PortStrip({
    super.key,
    required this.vehicle,
    this.iconSize = 18.5,
    this.voltage,
    this.gap = 11,
    this.spread = false,
  });

  final TrackedVehicle vehicle;
  final double iconSize;
  final double? voltage;
  final double gap;

  /// Spread across the full width (detail sheet) instead of left-aligned.
  final bool spread;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final p in portsOf(vehicle)) _item(p.icon, p.label, p.color),
      if (voltage != null)
        _item(
          Icons.battery_charging_full,
          '${voltage!.toStringAsFixed(2)}V',
          AppPalette.portOn,
        ),
    ];
    if (spread) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: items,
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            items[i],
          ],
        ],
      ),
    );
  }

  Widget _item(IconData icon, String label, Color color) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: iconSize, color: color),
      const SizedBox(height: 3),
      Text(
        label,
        maxLines: 1,
        style: TextStyle(fontSize: iconSize * 0.7, color: color),
      ),
    ],
  );
}

/// Dark disc with a side-view car in the status colour.
class VehicleBadge extends StatelessWidget {
  const VehicleBadge({super.key, required this.color, this.size = 50});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: p.isDark ? const Color(0xFF2E2E34) : const Color(0xFFE2E5EB),
      ),
      child: Icon(Icons.directions_car, size: size * 0.56, color: color),
    );
  }
}
