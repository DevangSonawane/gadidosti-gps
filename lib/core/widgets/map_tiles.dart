import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../prefs.dart';
import '../theme/palette.dart';

const _ua = 'com.gadidost.gps';

/// Base map layers for [type] in the current theme:
/// - Roadmap: OSM through a dark filter (dark) / muted OSM (light)
/// - Satellite: Esri World Imagery
/// - Hybrid: imagery + Esri place labels
/// - Terrain: OpenTopoMap
List<Widget> mapLayers(BuildContext context, [MapType? type]) {
  final dark = context.pal.isDark;
  switch (type ?? prefs.mapType) {
    case MapType.roadmap:
      return [dark ? _osm('roadmap-dark', _night) : mutedTileLayer()];
    case MapType.satellite:
      return [_imagery()];
    case MapType.hybrid:
      return [
        _imagery(),
        TileLayer(
          key: const ValueKey('labels'),
          urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: _ua,
          maxNativeZoom: 18,
        ),
      ];
    case MapType.terrain:
      return [
        TileLayer(
          key: const ValueKey('terrain'),
          urlTemplate: 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
          userAgentPackageName: _ua,
          maxNativeZoom: 17,
        ),
      ];
  }
}

TileLayer _imagery() => TileLayer(
  key: const ValueKey('satellite'),
  urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
  userAgentPackageName: _ua,
  maxNativeZoom: 18,
);

/// OpenStreetMap tiles, desaturated and lifted into a calm light canvas.
TileLayer mutedTileLayer() => _osm('roadmap', _muted);

TileLayer _osm(String key, ColorFilter filter) => TileLayer(
  key: ValueKey(key),
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: _ua,
  tileBuilder: (context, tile, _) =>
      ColorFiltered(colorFilter: filter, child: tile),
);

// Inverted luminance squeezed into #1E–#BB with a faint cool tint: land
// lands near #2A2A2E, roads a shade darker, labels light grey.
const _night = ColorFilter.matrix(<double>[
  -0.159, -0.536, -0.054, 0, 221, //
  -0.159, -0.536, -0.054, 0, 221, //
  -0.159, -0.536, -0.054, 0, 228, //
  0, 0, 0, 1, 0,
]);

// Saturation ≈ 0.18, then compress toward white for a "positron" feel.
const _muted = ColorFilter.matrix(<double>[
  0.316, 0.497, 0.050, 0, 34, //
  0.145, 0.668, 0.050, 0, 34, //
  0.145, 0.497, 0.221, 0, 34, //
  0, 0, 0, 1, 0,
]);

/// Small map-data credit, bottom-left like Google's logo.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.pal.isDark;
    return IgnorePointer(
      child: Text(
        switch (prefs.mapType) {
          MapType.roadmap => '© OpenStreetMap',
          MapType.terrain => '© OpenTopoMap',
          _ => '© Esri',
        },
        style: TextStyle(
          fontSize: 9.5,
          color: dark ? Colors.white70 : Colors.black54,
        ),
      ),
    );
  }
}
