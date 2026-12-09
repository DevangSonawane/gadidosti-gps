import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/tracking/fleet_filter.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/reports/today_alerts.dart';
import '../alerts/alerts_screen.dart';

/// Dashboard: five-segment status ring around the total, and the alerts
/// gauge at the bottom. Tapping a segment opens Vehicle Status filtered.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpen});

  final ValueChanged<FleetFilter> onOpen;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ShellBar(title: 'Dashboard'),
      body: ListenableBuilder(
        listenable: fleetSource,
        builder: (context, _) {
          final list = fleetSource.vehicles;
          final loading = fleetSource.loading && list.isEmpty;
          return RefreshIndicator(
            onRefresh: fleetSource.refresh,
            child: LayoutBuilder(
              builder: (context, c) {
                final size = math.min(c.maxWidth - 36, 360.0);
                final tall = c.maxHeight > 640;
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: c.maxHeight,
                      minWidth: c.maxWidth,
                    ),
                    child: Column(
                      children: [
                        SizedBox(height: tall ? 74 : 30),
                        StatusRing(
                          size: size,
                          total: list.length,
                          counts: {
                            for (final f in FleetFilter.buckets)
                              f: f.count(list),
                          },
                          loading: loading,
                          onTap: onOpen,
                        ),
                        SizedBox(height: tall ? 76 : 30),
                        // Today's real alerts, not just vehicles whose live
                        // feed carries an alarm flag.
                        ListenableBuilder(
                          listenable: todayAlerts,
                          builder: (context, _) => AlertsGauge(
                            count: todayAlerts.count,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AlertsScreen(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Segments clockwise from 12 o'clock.
const ringOrder = [
  FleetFilter.running,
  FleetFilter.stop,
  FleetFilter.idle,
  FleetFilter.inactive,
  FleetFilter.noData,
];

Color ringColor(FleetFilter f) => switch (f) {
  FleetFilter.running => AppPalette.running,
  FleetFilter.stop => AppPalette.stop,
  FleetFilter.idle => AppPalette.idle,
  FleetFilter.inactive => AppPalette.inactive,
  _ => AppPalette.noData,
};

class StatusRing extends StatefulWidget {
  const StatusRing({
    super.key,
    required this.size,
    required this.total,
    required this.counts,
    required this.loading,
    required this.onTap,
  });

  final double size;
  final int total;
  final Map<FleetFilter, int> counts;
  final bool loading;
  final ValueChanged<FleetFilter> onTap;

  @override
  State<StatusRing> createState() => _StatusRingState();
}

class _StatusRingState extends State<StatusRing>
    with SingleTickerProviderStateMixin {
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();
  FleetFilter? _pressed;

  // Radii as a fraction of the diameter, measured from the reference.
  static const halo = 0.5;
  static const track = 0.458;
  static const outer = 0.432;
  static const inner = 0.205;
  static const core = 0.168;
  static const startDeg = -90 - 36.0;

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  FleetFilter? _hit(Offset pt) {
    final s = widget.size;
    final d = pt - Offset(s / 2, s / 2);
    final r = d.distance / s;
    if (r < inner || r > track) return null;
    var a = math.atan2(d.dy, d.dx) * 180 / math.pi - startDeg;
    a = (a % 360 + 360) % 360;
    return ringOrder[(a ~/ 72).clamp(0, 4)];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = widget.size;
    return GestureDetector(
      onTapDown: (d) => setState(() => _pressed = _hit(d.localPosition)),
      onTapCancel: () => setState(() => _pressed = null),
      onTapUp: (d) {
        final f = _hit(d.localPosition);
        setState(() => _pressed = null);
        if (f != null) {
          HapticFeedback.selectionClick();
          widget.onTap(f);
        }
      },
      child: AnimatedBuilder(
        animation: _intro,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(_intro.value);
          return SizedBox.square(
            dimension: s,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _RingPainter(
                      dark: p.isDark,
                      progress: t,
                      pressed: _pressed,
                    ),
                  ),
                ),
                for (var i = 0; i < 5; i++) _label(i, s, t),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.loading ? '-' : '${widget.total}',
                        style: TextStyle(
                          fontSize: s * 0.105,
                          height: 1.05,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                      Text(
                        'Total',
                        style: TextStyle(fontSize: 14, color: p.text),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _label(int i, double s, double t) {
    final f = ringOrder[i];
    final mid = (startDeg + 72 * i + 36) * math.pi / 180;
    final r = s * (outer + inner) / 2 + s * 0.008;
    final c = Offset(s / 2 + r * math.cos(mid), s / 2 + r * math.sin(mid));
    const w = 84.0, h = 52.0;
    return Positioned(
      left: c.dx - w / 2,
      top: c.dy - h / 2,
      width: w,
      height: h,
      child: IgnorePointer(
        child: Opacity(
          opacity: t,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.loading ? '-' : '${widget.counts[f] ?? 0}',
                style: const TextStyle(
                  fontSize: 20,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                f.label,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.dark,
    required this.progress,
    required this.pressed,
  });

  final bool dark;
  final double progress;
  final FleetFilter? pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    const st = _StatusRingState.startDeg;

    final haloC = dark ? const Color(0xFF29292F) : const Color(0xFFE6E8EE);
    final trackC = dark ? const Color(0xFF24242A) : const Color(0xFFF7F8FA);
    canvas.drawCircle(c, s * _StatusRingState.halo, Paint()..color = haloC);

    // Fine dot texture in the halo.
    final dot = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.05);
    for (var ring = 0; ring < 4; ring++) {
      final rr = s * (_StatusRingState.track + 0.008 + ring * 0.0085);
      final n = (2 * math.pi * rr / 4).round();
      for (var i = 0; i < n; i++) {
        final a = i * 2 * math.pi / n;
        canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * rr, 0.7, dot);
      }
    }
    canvas.drawCircle(c, s * _StatusRingState.track, Paint()..color = trackC);

    final ro = s * _StatusRingState.outer;
    final ri = s * _StatusRingState.inner;
    const gapPx = 5.0;
    for (var i = 0; i < 5; i++) {
      final f = ringOrder[i];
      final base = ringColor(f);
      final color = pressed == f ? Color.lerp(base, Colors.black, 0.15)! : base;
      // Same linear gap at both radii keeps the gutters parallel.
      final go = gapPx / ro, gi = gapPx / ri;
      final a0 = (st + 72 * i) * math.pi / 180;
      final sweep = 72 * math.pi / 180 * progress;
      final path = _segment(
        c,
        ro,
        ri,
        a0 + go / 2,
        a0 + sweep - go / 2,
        a0 + gi / 2,
        a0 + sweep - gi / 2,
        7,
      );
      canvas.drawShadow(path, Colors.black, 3, false);
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Color.lerp(color, Colors.black, 0.06)!,
              color,
              Color.lerp(color, Colors.white, 0.18)!,
            ],
            stops: const [0.45, 0.8, 1],
          ).createShader(Rect.fromCircle(center: c, radius: ro)),
      );
    }

    // Centre: ring then core disc.
    canvas.drawCircle(
      c,
      ri - 2,
      Paint()..color = dark ? const Color(0xFF2A2A30) : const Color(0xFFE6E8EE),
    );
    canvas.drawCircle(
      c,
      s * _StatusRingState.core,
      Paint()..color = dark ? const Color(0xFF202026) : Colors.white,
    );
  }

  /// Annular sector with rounded corners of radius [rad].
  Path _segment(
    Offset c,
    double ro,
    double ri,
    double o0,
    double o1,
    double i0,
    double i1,
    double rad,
  ) {
    if (o1 <= o0 || i1 <= i0) return Path();
    Offset pt(double r, double a) => c + Offset(math.cos(a), math.sin(a)) * r;
    final ao = rad / ro, ai = rad / ri;
    final path = Path();
    var q = pt(ro - rad, o0);
    path.moveTo(q.dx, q.dy);
    var k = pt(ro, o0);
    q = pt(ro, o0 + ao);
    path.quadraticBezierTo(k.dx, k.dy, q.dx, q.dy);
    path.arcTo(
      Rect.fromCircle(center: c, radius: ro),
      o0 + ao,
      (o1 - ao) - (o0 + ao),
      false,
    );
    k = pt(ro, o1);
    q = pt(ro - rad, o1);
    path.quadraticBezierTo(k.dx, k.dy, q.dx, q.dy);
    q = pt(ri + rad, i1);
    path.lineTo(q.dx, q.dy);
    k = pt(ri, i1);
    q = pt(ri, i1 - ai);
    path.quadraticBezierTo(k.dx, k.dy, q.dx, q.dy);
    path.arcTo(
      Rect.fromCircle(center: c, radius: ri),
      i1 - ai,
      (i0 + ai) - (i1 - ai),
      false,
    );
    k = pt(ri, i0);
    q = pt(ri + rad, i0);
    path.quadraticBezierTo(k.dx, k.dy, q.dx, q.dy);
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.pressed != pressed || old.dark != dark;
}

/// Half-gauge at the bottom: dashed arc, red dotted fan, warning glyph,
/// count and "Alerts".
class AlertsGauge extends StatelessWidget {
  const AlertsGauge({super.key, required this.count, required this.onTap});

  /// Null while loading (shows "--").
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 248,
        height: 134,
        child: CustomPaint(
          painter: _GaugePainter(dark: p.isDark),
          child: Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              children: [
                const Icon(
                  LucideIcons.triangle_exclamation_point,
                  size: 30,
                  color: Color(0xFFE53935),
                ),
                const SizedBox(height: 6),
                Text(
                  count == null ? '--' : '$count',
                  style: TextStyle(
                    fontSize: 32,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text('Alerts', style: TextStyle(fontSize: 14, color: p.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height + 4);
    final r = size.width / 2 - 2;
    final dash = Paint()
      ..color = dark ? const Color(0xFF6A6A72) : const Color(0xFFB8BBC3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    const n = 30;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        math.pi + i * math.pi / n,
        math.pi / n * 0.55,
        false,
        dash,
      );
    }
    final dot = Paint();
    for (var ring = 0; ring < 9; ring++) {
      final rr = r - 10 - ring * 5.5;
      final count = (rr / 2.6).round();
      dot.color = const Color(0xFFE53935)
          .withValues(alpha: 0.55 - ring * 0.055);
      for (var i = 0; i <= count; i++) {
        final a = math.pi + i * math.pi / count;
        canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * rr, 1.0, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.dark != dark;
}
