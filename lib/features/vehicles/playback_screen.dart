import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:latlong2/latlong.dart';

import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/date_range_picker.dart';
import '../../core/widgets/gmap.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../settings/settings_screen.dart' show SettingsGroup, SwitchTile;

const _route = Color(0xFF1E2FFF);

/// Route replay for one vehicle over a date range: blue route with numbered
/// stops, a play/pause control with speed (1X–8X) and a scrubber, and the
/// trips · km · hrs · alerts bar.
class PlaybackScreen extends StatefulWidget {
  const PlaybackScreen({super.key, required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<PlaybackScreen> createState() => _PlaybackScreenState();
}

class _PlaybackScreenState extends State<PlaybackScreen>
    with SingleTickerProviderStateMixin {
  GoogleMapController? _map;
  late final Ticker _ticker = createTicker(_tick);
  Size _size = Size.zero;
  Duration _lastCam = Duration.zero;

  /// Truck position as last sent to the map while playing (null: use the
  /// live playhead).
  PlaybackPoint? _shown;
  bool _ready = false;
  DateTimeRange2 _range = DateTimeRange2.today();
  PlaybackData? _data;
  bool _playing = false;
  bool _started = false;
  double _pos = 0; // index into points (fractional)
  int _speed = 4;
  Duration _last = Duration.zero;
  double _zoom = 12;

  @override
  void initState() {
    super.initState();
    _load();
    prefs.addListener(_onPrefs);
    markerIcons.addListener(_onPrefs);
  }

  @override
  void dispose() {
    prefs.removeListener(_onPrefs);
    markerIcons.removeListener(_onPrefs);
    _ticker.dispose();
    super.dispose();
  }

  void _onPrefs() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _playing = false;
      _started = false;
      _pos = 0;
    });
    final d = await reports.playback(widget.vehicle.id, _range);
    if (!mounted) return;
    setState(() => _data = d);
    if (d.points.length > 1 && _ready) _fit(d);
  }

  void _fit(PlaybackData d) {
    final fit = fitCamera(
      [for (final x in d.points) x.pos],
      _size,
      const EdgeInsets.fromLTRB(40, 70, 60, 40),
    );
    _map?.moveCamera(CameraUpdate.newCameraPosition(fit));
  }

  void _moveTo(LatLng p, [double? zoom]) => _map?.moveCamera(
    zoom == null
        ? CameraUpdate.newLatLng(p.g)
        : CameraUpdate.newLatLngZoom(p.g, zoom),
  );

  void _tick(Duration elapsed) {
    final d = _data;
    if (d == null || d.points.length < 2) return;
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    setState(() {
      _pos = math.min(_pos + dt * _speed * 2.5, d.points.length - 1.0);
      if (_pos >= d.points.length - 1) {
        _playing = false;
        _ticker.stop();
      }
    });
    // Follow the truck ~8×/s; the native map can't take a move per frame.
    if (elapsed - _lastCam >= const Duration(milliseconds: 120) || !_playing) {
      _lastCam = elapsed;
      _shown = _point(d);
      _map?.animateCamera(
        CameraUpdate.newLatLng(_shown!.pos.g),
        duration: const Duration(milliseconds: 120),
      );
    }
  }

  PlaybackPoint _point(PlaybackData d) {
    final i = _pos.floor().clamp(0, d.points.length - 1);
    final j = math.min(i + 1, d.points.length - 1);
    final t = _pos - i;
    final a = d.points[i], b = d.points[j];
    return PlaybackPoint(
      LatLng(
        a.pos.latitude + (b.pos.latitude - a.pos.latitude) * t,
        a.pos.longitude + (b.pos.longitude - a.pos.longitude) * t,
      ),
      a.at.add(
        Duration(
          milliseconds: (b.at.difference(a.at).inMilliseconds * t).round(),
        ),
      ),
      a.speed,
      a.heading,
      a.km + (b.km - a.km) * t,
    );
  }

  void _toggle() {
    final d = _data;
    if (d == null || d.points.length < 2) {
      toast(context, 'No Data');
      return;
    }
    setState(() {
      if (_pos >= d.points.length - 1) _pos = 0;
      _playing = !_playing;
      _started = true;
    });
    if (_playing) {
      _last = Duration.zero;
      _lastCam = Duration.zero;
      _ticker.stop();
      _ticker.start();
      _moveTo(_point(d).pos, math.max(_zoom, 14));
    } else {
      _ticker.stop();
    }
  }

  Future<void> _pickRange() async {
    final r = await pickDateRange(context, _range);
    if (r != null) {
      _range = r;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = _data;
    final pts = d?.points ?? const <PlaybackPoint>[];
    final cur = d != null && pts.length > 1 ? _point(d) : null;

    return Scaffold(
      appBar: ShellBar(
        back: true,
        title: widget.vehicle.title,
        actions: [
          BarAction(
            icon: LucideIcons.settings,
            tooltip: 'Settings',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PlaybackSettings()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      _size = c.biggest;
                      return ColoredBox(
                        color: p.mapBg,
                        child: AppGoogleMap(
                          initialCamera: CameraPosition(
                            target:
                                (widget.vehicle.position ??
                                        const LatLng(19.1, 72.9))
                                    .g,
                            zoom: _zoom,
                          ),
                          polylines: {
                            if (pts.length > 1 && prefs.playbackShowRoute)
                              Polyline(
                                polylineId: const PolylineId('route'),
                                points: [for (final x in pts) x.pos.g],
                                width: 3,
                                color: _route,
                              ),
                          },
                          markers: _markers(d, _playing ? _shown ?? cur : cur),
                          onMapCreated: (m) {
                            _map = m;
                            _ready = true;
                            if (d != null && d.points.length > 1) _fit(d);
                          },
                          onCameraMove: (cam) => _zoom = cam.zoom,
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 10,
                  child: ScaleBar(
                    metersPerPixel:
                        156543.03392 *
                        math.cos((cur?.pos.latitude ?? 19) * math.pi / 180) /
                        math.pow(2, _zoom),
                  ),
                ),
                if (_started && cur != null)
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 10,
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: p.action,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${dmy(cur.at)} ${formatStamp(cur.at).split(' ').last}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            '${prefs.playbackApplySpeed ? cur.speed : 0} km/h',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 26),
                          Text(
                            '${cur.km.toStringAsFixed(2)} km',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  top: _started ? 54 : 20,
                  right: 10,
                  child: MapFab(
                    icon: LucideIcons.layers,
                    tooltip: 'Map type',
                    onTap: () => showMapTypeDialog(context),
                  ),
                ),
                if (d == null) const Center(child: CircularProgressIndicator()),
                if (d != null && pts.length < 2)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: p.scrim,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'No Data',
                        style: TextStyle(fontSize: 16, color: Colors.white),
                      ),
                    ),
                  ),
                if (_started)
                  Positioned(
                    right: 10,
                    bottom: 8,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _speed = _speed >= 8 ? 1 : _speed * 2),
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: Color(0xFF3D8BFF),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${_speed}X',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _Controls(
            range: _range,
            started: _started,
            playing: _playing,
            progress: pts.length > 1 ? _pos / (pts.length - 1) : 0,
            onSeek: (v) => setState(() {
              _pos = v * (pts.length - 1);
              if (d != null && _ready && pts.length > 1) {
                _moveTo(_point(d).pos);
              }
            }),
            onToggle: _toggle,
            onPickRange: _pickRange,
          ),
          _Stats(data: d, range: _range),
        ],
      ),
    );
  }

  Set<Marker> _markers(PlaybackData? d, PlaybackPoint? cur) {
    if (d == null || d.points.length < 2) return const {};
    final flag = markerIcons.flag();
    final truck = markerIcons.truck(widget.vehicle.status, 20);
    return {
      if (flag != null)
        Marker(
          markerId: const MarkerId('end'),
          position: d.points.last.pos.g,
          icon: flag,
          anchor: const Offset(0.15, 0.95),
        ),
      if (prefs.playbackShowStop)
        for (var i = 0; i < d.stops.length; i++)
          if (d.stops[i].$2.inMinutes >= prefs.playbackStopMin)
            if (markerIcons.stopPin(i + 1) case final pin?)
              Marker(
                markerId: MarkerId('stop$i'),
                position: d.stops[i].$1.g,
                icon: pin,
                anchor: const Offset(0.5, 1),
                zIndexInt: 1,
              ),
      if (cur != null && truck != null)
        Marker(
          markerId: const MarkerId('truck'),
          position: cur.pos.g,
          icon: truck,
          anchor: const Offset(0.5, 0.5),
          rotation: cur.heading,
          flat: true,
          zIndexInt: 2,
        ),
    };
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.range,
    required this.started,
    required this.playing,
    required this.progress,
    required this.onSeek,
    required this.onToggle,
    required this.onPickRange,
  });

  final DateTimeRange2 range;
  final bool started, playing;
  final double progress;
  final ValueChanged<double> onSeek;
  final VoidCallback onToggle, onPickRange;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget dateBox(DateTime t, bool icon) => GestureDetector(
      onTap: onPickRange,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF0080DD),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon) ...[
              const Icon(
                LucideIcons.calendar_clock,
                size: 22,
                color: Colors.white,
              ),
              const SizedBox(width: 10),
            ],
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  dmy(t),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                Text(
                  hm(t),
                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    Widget dots() => Expanded(
      child: LayoutBuilder(
        builder: (context, c) => Row(
          children: [
            for (var i = 0; i < (c.maxWidth / 4).floor(); i++)
              Container(
                width: 2,
                height: 1.2,
                margin: const EdgeInsets.only(right: 2),
                color: Colors.white70,
              ),
          ],
        ),
      ),
    );
    return Container(
      color: p.actionDeep,
      padding: const EdgeInsets.fromLTRB(5, 8, 5, 14),
      child: Column(
        children: [
          if (started)
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.45),
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
                child: Slider(value: progress.clamp(0, 1), onChanged: onSeek),
              ),
            )
          else
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          Row(
            children: [
              dateBox(range.from, !started),
              dots(),
              GestureDetector(
                onTap: onToggle,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                    size: 30,
                    color: Colors.white,
                  ),
                ),
              ),
              dots(),
              dateBox(range.to, !started),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.data, required this.range});

  final PlaybackData? data;
  final DateTimeRange2 range;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = data;
    final span = range.span;
    final hrs =
        '${span.inHours.toString().padLeft(2, '0')}:${(span.inMinutes % 60).toString().padLeft(2, '0')}';
    Widget cell(String v, String l) => Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            v,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: p.text,
            ),
          ),
          Text(l, style: TextStyle(fontSize: 12.5, color: p.text)),
        ],
      ),
    );
    Widget sep() => Container(width: 1, height: 30, color: p.divider);
    return Material(
      color: p.bar,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              cell('${d?.trips ?? 0}', 'Trip(s)'),
              sep(),
              cell((d?.km ?? 0).round().toString(), 'km'),
              sep(),
              cell(hrs, 'hrs'),
              sep(),
              cell('${d?.alerts ?? 0}', 'Alert(s)'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Playback → Settings: Show Stoppage, Stoppage ≥ N min, Apply Speed,
/// Show Route.
class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({super.key});

  Future<void> _pickMinutes(BuildContext context) async {
    const opts = [0, 5, 10, 15, 30, 60];
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: ctx.pal.surface2,
        title: Text('Stoppage', style: TextStyle(color: ctx.pal.text)),
        children: [
          for (final m in opts)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text(
                '>= $m min',
                style: TextStyle(fontSize: 15, color: ctx.pal.text),
              ),
            ),
        ],
      ),
    );
    if (v != null) prefs.playbackStopMin = v;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: const ShellBar(title: 'Settings', back: true),
      body: ListenableBuilder(
        listenable: prefs,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(top: 22),
          children: [
            SettingsGroup(
              children: [
                SwitchTile(
                  title: 'Show Stoppage',
                  value: prefs.playbackShowStop,
                  onChanged: (v) => prefs.playbackShowStop = v,
                ),
                InkWell(
                  onTap: () => _pickMinutes(context),
                  child: SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        const SizedBox(width: 18),
                        SizedBox(
                          width: 88,
                          child: Text(
                            'Stoppage',
                            style: TextStyle(fontSize: 15.5, color: p.text),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '>= ${prefs.playbackStopMin} min',
                            style: TextStyle(fontSize: 15.5, color: p.action),
                          ),
                        ),
                        Icon(LucideIcons.chevron_right, color: p.textSecondary),
                        const SizedBox(width: 14),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SettingsGroup(
              children: [
                SwitchTile(
                  title: 'Apply Speed',
                  value: prefs.playbackApplySpeed,
                  onChanged: (v) => prefs.playbackApplySpeed = v,
                ),
              ],
            ),
            const SizedBox(height: 10),
            SettingsGroup(
              children: [
                SwitchTile(
                  title: 'Show Route',
                  value: prefs.playbackShowRoute,
                  onChanged: (v) => prefs.playbackShowRoute = v,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
