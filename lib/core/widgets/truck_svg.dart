import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/fleet.dart';

/// Top-down truck illustration (cab + box body), drawn as SVG so it stays
/// crisp at any zoom and can later be rasterised into a Google Maps
/// BitmapDescriptor. Points north at heading 0°.
///
/// The cab takes the status colour; everything else stays neutral so a map
/// full of trucks still looks calm.
String truckSvg(Color cab) {
  final c = _hex(cab);
  final d = _hex(Color.lerp(cab, Colors.black, 0.35)!);
  return '''
<svg viewBox="0 0 48 96" xmlns="http://www.w3.org/2000/svg">
  <rect x="6" y="5" width="38" height="90" rx="12" fill="#101828" fill-opacity="0.07"/>
  <rect x="8" y="7" width="34" height="87" rx="10" fill="#101828" fill-opacity="0.10"/>
  <rect x="5" y="15" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="38" y="15" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="5" y="61" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="38" y="61" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="5" y="75" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="38" y="75" width="5" height="11" rx="2" fill="#1D2939"/>
  <rect x="19" y="27" width="10" height="7" rx="1.5" fill="#344054"/>
  <rect x="8" y="32" width="32" height="59" rx="5" fill="#FFFFFF" stroke="#D0D5DD" stroke-width="1.2"/>
  <rect x="11" y="35" width="26" height="53" rx="3" fill="#F7F8FA"/>
  <path d="M11 47.5H37M11 60H37M11 72.5H37" stroke="#E4E7EC" stroke-width="1.2"/>
  <rect x="8.6" y="84.5" width="30.8" height="3" fill="$c"/>
  <path d="M10 14C10 7.4 15.4 2.6 24 2.6C32.6 2.6 38 7.4 38 14V26.5C38 28.4 36.4 30 34.5 30H13.5C11.6 30 10 28.4 10 26.5V14Z" fill="$c"/>
  <path d="M13.4 10.6C15.4 7.9 19 6.6 24 6.6C29 6.6 32.6 7.9 34.6 10.6L33 15.2H15L13.4 10.6Z" fill="#0B1220" fill-opacity="0.82"/>
  <path d="M16 8.6C18 7.6 20.6 7.2 23 7.2L21.6 14H16.4Z" fill="#FFFFFF" fill-opacity="0.18"/>
  <rect x="15" y="18" width="18" height="8.5" rx="2.5" fill="#FFFFFF" fill-opacity="0.16"/>
  <rect x="5.6" y="11" width="4.4" height="3.2" rx="1.2" fill="$d"/>
  <rect x="38" y="11" width="4.4" height="3.2" rx="1.2" fill="$d"/>
  <rect x="13" y="3.4" width="5" height="2" rx="1" fill="#FEF0C7"/>
  <rect x="30" y="3.4" width="5" height="2" rx="1" fill="#FEF0C7"/>
</svg>''';
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

final _cache = <VehicleStatus, String>{};

class TruckSvg extends StatelessWidget {
  const TruckSvg({
    super.key,
    required this.status,
    this.width = 22,
    this.heading = 0,
  });

  final VehicleStatus status;
  final double width;

  /// Degrees clockwise from north.
  final double heading;

  @override
  Widget build(BuildContext context) {
    final svg = _cache.putIfAbsent(status, () => truckSvg(status.color));
    final pic = SvgPicture.string(
      svg,
      width: width,
      height: width * 2,
      fit: BoxFit.contain,
    );
    if (heading == 0) return pic;
    return Transform.rotate(angle: heading * math.pi / 180, child: pic);
  }
}
