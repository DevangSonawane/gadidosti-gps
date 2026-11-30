import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../fleet.dart' show VehicleStatus;
import 'tracked_vehicle.dart';

/// The five buckets of the dashboard ring, plus "all" and "alerts".
///
/// Running / Idle / Stop come straight from the device's status; a device
/// that is offline but still has a last known position is *Inactive*, and
/// one that has never reported a position is *No Data*.
enum FleetFilter {
  all('Total', AppColors.text),
  running('Running', AppColors.moving),
  idle('Idle', AppColors.idle),
  stop('Stop', AppColors.stopped),
  inactive('Inactive', AppColors.inactive),
  noData('No Data', AppColors.offline),
  alerts('Alerts', AppColors.danger);

  const FleetFilter(this.label, this.color);

  final String label;
  final Color color;

  static FleetFilter of(TrackedVehicle v) => switch (v.status) {
    VehicleStatus.moving => running,
    VehicleStatus.idle => idle,
    VehicleStatus.stopped => stop,
    VehicleStatus.offline => v.position == null ? noData : inactive,
  };

  bool matches(TrackedVehicle v) => switch (this) {
    all => true,
    alerts => v.alarm != null,
    _ => of(v) == this,
  };

  int count(Iterable<TrackedVehicle> list) => list.where(matches).length;

  /// Filters a vehicle can be put into (all of them except the two groups).
  static const buckets = [running, idle, stop, inactive, noData];
}
