import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../data/fleet.dart' show VehicleStatus;
import '../prefs.dart';
import '../theme/palette.dart';
import 'truck_svg.dart';

export 'package:google_maps_flutter/google_maps_flutter.dart'
    show
        BitmapDescriptor,
        CameraPosition,
        CameraUpdate,
        Cap,
        Circle,
        CircleId,
        InfoWindow,
        GoogleMapController,
        JointType,
        Marker,
        MarkerId,
        Polyline,
        PolylineId;

/// The app keeps latlong2 [LatLng] in its data layer; Google Maps wants its
/// own type at the widget boundary.
extension ToGoogle on LatLng {
  gm.LatLng get g => gm.LatLng(latitude, longitude);
}

extension FromGoogle on gm.LatLng {
  LatLng get ll => LatLng(latitude, longitude);
}

gm.MapType googleMapType([MapType? t]) => switch (t ?? prefs.mapType) {
  MapType.roadmap => gm.MapType.normal,
  MapType.satellite => gm.MapType.satellite,
  MapType.hybrid => gm.MapType.hybrid,
  MapType.terrain => gm.MapType.terrain,
};

/// Google Map with the app's defaults: theme-aware style, the map type from
/// prefs, no rotation/tilt and no built-in buttons (the screens draw their
/// own FABs).
class AppGoogleMap extends StatelessWidget {
  const AppGoogleMap({
    super.key,
    required this.initialCamera,
    this.markers = const {},
    this.polylines = const {},
    this.circles = const {},
    this.padding = EdgeInsets.zero,
    this.onMapCreated,
    this.onCameraMove,
    this.onCameraIdle,
    this.onUserGesture,
    this.minZoom = 3,
    this.maxZoom = 19,
  });

  final gm.CameraPosition initialCamera;
  final Set<gm.Marker> markers;
  final Set<gm.Polyline> polylines;
  final Set<gm.Circle> circles;
  final EdgeInsets padding;
  final ValueChanged<gm.GoogleMapController>? onMapCreated;
  final ValueChanged<gm.CameraPosition>? onCameraMove;
  final VoidCallback? onCameraIdle;

  /// The user touched / dragged the map (camera moves we start don't count).
  final VoidCallback? onUserGesture;
  final double minZoom, maxZoom;

  @override
  Widget build(BuildContext context) {
    final dark = context.pal.isDark;
    final map = gm.GoogleMap(
      initialCameraPosition: initialCamera,
      mapType: googleMapType(),
      style: dark && prefs.mapType == MapType.roadmap ? _nightStyle : null,
      markers: markers,
      polylines: polylines,
      circles: circles,
      padding: padding,
      minMaxZoomPreference: gm.MinMaxZoomPreference(minZoom, maxZoom),
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      myLocationButtonEnabled: false,
      buildingsEnabled: false,
      indoorViewEnabled: false,
      onMapCreated: onMapCreated,
      onCameraMove: onCameraMove,
      onCameraIdle: onCameraIdle,
    );
    final g = onUserGesture;
    if (g == null) return map;
    return Listener(onPointerMove: (_) => g(), child: map);
  }
}

// ---------------------------------------------------------------------------
// Web-Mercator math (256px tiles), for clustering, fitting and the scale bar.

/// World pixel position of [p] at [zoom].
Offset worldPx(LatLng p, double zoom) {
  final s = 256 * math.pow(2, zoom).toDouble();
  final x = (p.longitude + 180) / 360 * s;
  final sinLat = math.sin(p.latitude.clamp(-85.0, 85.0) * math.pi / 180);
  final y = (0.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * s;
  return Offset(x, y);
}

LatLng _unproject(Offset w, double zoom) {
  final s = 256 * math.pow(2, zoom).toDouble();
  final lng = w.dx / s * 360 - 180;
  final n = math.pi - 2 * math.pi * w.dy / s;
  final lat = 180 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
  return LatLng(lat, lng);
}

/// [p] shifted by [px] screen pixels at [zoom].
LatLng shiftByPx(LatLng p, double zoom, Offset px) =>
    _unproject(worldPx(p, zoom) + px, zoom);

double metersPerPixel(double lat, double zoom) =>
    156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

/// Centre and zoom that show all [pts] inside a map of [size] with [pad]
/// kept clear on each side.
gm.CameraPosition fitCamera(
  List<LatLng> pts,
  Size size,
  EdgeInsets pad, {
  double maxZoom = 18,
}) {
  var minX = double.infinity, minY = double.infinity;
  var maxX = -double.infinity, maxY = -double.infinity;
  for (final p in pts) {
    final w = worldPx(p, 0);
    minX = math.min(minX, w.dx);
    maxX = math.max(maxX, w.dx);
    minY = math.min(minY, w.dy);
    maxY = math.max(maxY, w.dy);
  }
  final availW = math.max(size.width - pad.horizontal, 1.0);
  final availH = math.max(size.height - pad.vertical, 1.0);
  final spanX = math.max(maxX - minX, 1e-9);
  final spanY = math.max(maxY - minY, 1e-9);
  final zoom = math
      .min(
        math.log(availW / spanX) / math.ln2,
        math.log(availH / spanY) / math.ln2,
      )
      .clamp(3.0, maxZoom);
  final scale = math.pow(2, zoom).toDouble();
  // Centre of the box, then shift by half the padding imbalance so the box
  // lands in the padded area.
  final cx = (minX + maxX) / 2 * scale - (pad.left - pad.right) / 2;
  final cy = (minY + maxY) / 2 * scale - (pad.top - pad.bottom) / 2;
  return gm.CameraPosition(
    target: _unproject(Offset(cx, cy), zoom).g,
    zoom: zoom,
  );
}

// ---------------------------------------------------------------------------
// Marker icons, rasterised once per look and cached. Getters return null
// until the bitmap is ready, then notify listeners so the map rebuilds.

final markerIcons = MarkerIcons._();

class MarkerIcons extends ChangeNotifier {
  MarkerIcons._();

  final _ready = <String, gm.BitmapDescriptor>{};
  final _pending = <String>{};

  double get _dpr =>
      ui.PlatformDispatcher.instance.views.first.devicePixelRatio;

  gm.BitmapDescriptor? _get(
    String key,
    Size size,
    Future<void> Function(Canvas c, Size s) paint,
  ) {
    final hit = _ready[key];
    if (hit != null || _pending.contains(key)) return hit;
    _pending.add(key);
    () async {
      final dpr = _dpr;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec)..scale(dpr);
      await paint(canvas, size);
      final img = await rec.endRecording().toImage(
        (size.width * dpr).ceil(),
        (size.height * dpr).ceil(),
      );
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      _pending.remove(key);
      if (png == null) return;
      _ready[key] = gm.BitmapDescriptor.bytes(
        png.buffer.asUint8List(),
        imagePixelRatio: dpr,
      );
      notifyListeners();
    }();
    return null;
  }

  /// Top-down truck pointing north, [width] logical px wide; rotate with
  /// `Marker.rotation` and anchor at the centre.
  gm.BitmapDescriptor? truck(VehicleStatus status, double width) {
    final size = Size(width, width * 2);
    return _get('truck:${status.name}:$width', size, (c, s) async {
      final info = await vg.loadPicture(
        SvgStringLoader(truckSvg(status.color)),
        null,
      );
      final k = s.height / info.size.height;
      c.save();
      c.translate((s.width - info.size.width * k) / 2, 0);
      c.scale(k);
      c.drawPicture(info.picture);
      c.restore();
      info.picture.dispose();
    });
  }

  /// White plate label drawn [gap] px below its anchor; use anchor (0.5, 0).
  gm.BitmapDescriptor? plate(String text, double gap) {
    final tp = _text(text, 10, FontWeight.w600, const Color(0xFF202026));
    final w = tp.width + 10, h = tp.height + 2;
    return _get('plate:$text:$gap', Size(w, gap + h), (c, s) async {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, gap, w, h),
          const Radius.circular(3),
        ),
        Paint()..color = Colors.white,
      );
      tp.paint(c, Offset(5, gap + 1));
    });
  }

  /// Grey cluster bubble with a count; anchor at the centre.
  gm.BitmapDescriptor? cluster(int count, double size) {
    return _get('cluster:$count:$size', Size.square(size), (c, s) async {
      final o = s.center(Offset.zero);
      c.drawCircle(
        o,
        size / 2,
        Paint()..color = AppPalette.inactive.withValues(alpha: 0.25),
      );
      c.drawCircle(o, size / 2 - 4, Paint()..color = AppPalette.inactive);
      final tp = _text('$count', 13, FontWeight.w700, Colors.white);
      tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
    });
  }

  /// Red numbered stop pin; anchor (0.5, 1).
  gm.BitmapDescriptor? stopPin(int n) {
    return _get('stop:$n', const Size(30, 30), (c, s) async {
      _icon(
        Icons.location_on,
        30,
        const Color(0xFFE53935),
      ).paint(c, Offset.zero);
      final tp = _text('$n', 10.5, FontWeight.w700, Colors.white);
      tp.paint(c, Offset((30 - tp.width) / 2, 5));
    });
  }

  /// Green finish flag; anchor (0.1, 0.95) puts the pole on the point.
  gm.BitmapDescriptor? flag() {
    return _get('flag', const Size(28, 28), (c, s) async {
      _icon(Icons.flag, 28, const Color(0xFF2EA84A)).paint(c, Offset.zero);
    });
  }

  static TextPainter _text(String t, double size, FontWeight w, Color color) =>
      TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: size,
            fontWeight: w,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  static TextPainter _icon(IconData i, double size, Color color) => TextPainter(
    text: TextSpan(
      text: String.fromCharCode(i.codePoint),
      style: TextStyle(
        fontFamily: i.fontFamily,
        package: i.fontPackage,
        fontSize: size,
        height: 1,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

// Google's "Night" map style, used for Roadmap in the dark theme.
const _nightStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#242f3e"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#242f3e"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#746855"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"poi","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#263c3f"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#6b9a76"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#38414e"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#212a37"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#9ca5b3"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#746855"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#1f2835"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#f3d19c"}]},
  {"featureType":"transit","elementType":"geometry","stylers":[{"color":"#2f3948"}]},
  {"featureType":"transit.station","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#17263c"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#515c6d"}]},
  {"featureType":"water","elementType":"labels.text.stroke","stylers":[{"color":"#17263c"}]}
]
''';
