import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// OpenStreetMap tiles, desaturated and lifted so the map reads as a calm
/// light-grey canvas and the green trucks/routes stand out.
///
/// Swap for Google Maps (with the SSK map style) when wiring the backend.
TileLayer mutedTileLayer() => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.gadidost.gps',
  tileBuilder: (context, tile, _) =>
      ColorFiltered(colorFilter: _muted, child: tile),
);

// Saturation ≈ 0.18, then compress toward white for a "positron" feel.
const _muted = ColorFilter.matrix(<double>[
  0.316, 0.497, 0.050, 0, 34, //
  0.145, 0.668, 0.050, 0, 34, //
  0.145, 0.497, 0.221, 0, 34, //
  0, 0, 0, 1, 0,
]);
