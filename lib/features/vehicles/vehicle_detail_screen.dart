import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/map_tiles.dart';
import '../../core/widgets/truck_svg.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/fleet.dart' show VehicleStatus, fleetNow;
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Everything the tracking API knows about one device, plus truck linking.
class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({
    super.key,
    required this.id,
    required this.onTrack,
  });

  final String id;
  final ValueChanged<TrackedVehicle> onTrack;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final Ticker _ticker;
  bool _mapReady = false;
  late TrackedVehicle _last = fleetSource.byId(widget.id)!;

  FleetSource get _src => fleetSource;
  TrackedVehicle get _v => _last = _src.byId(widget.id) ?? _last;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      if (_src.byId(widget.id) == null) {
        // Device was un-assigned (backend now answers 404 for it).
        _ticker.stop();
        setState(() {});
        return;
      }
      final f = _src.fix(_v, fleetNow);
      if (_mapReady && f.pos != null) _map.move(f.pos!, _map.camera.zoom);
      setState(() {});
    })..start();
    // Pull the freshest copy of this device straight away.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh(quiet: true));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool quiet = false}) async {
    try {
      await _src.refreshOne(_v);
    } on ApiException catch (e) {
      if (!quiet && mounted) _toast(e.message);
    }
  }

  void _toast(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _editLink() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LinkSheet(vehicle: _v),
    );
    if (result != null && mounted) _toast(result);
  }

  Future<void> _unlink() async {
    final v = _v;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => _ConfirmSheet(
        title: 'Unlink ${v.title}?',
        body:
            'Tracker ${v.deviceName} will stop showing as this truck. You can link it again any time.',
        action: 'Unlink',
      ),
    );
    if (ok != true) return;
    try {
      await _src.linkTruck(v, '');
      _toast('Tracker unlinked');
    } on ApiException catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_src.byId(widget.id) == null) return const _Unassigned();
    final v = _v;
    final f = _src.fix(v, fleetNow);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final demo = v.demo;
    final pos = f.pos;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: RefreshIndicator(
          color: AppColors.brand,
          edgeOffset: top,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 280 + top,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: pos == null
                            ? const _NoPosition()
                            : FlutterMap(
                                mapController: _map,
                                options: MapOptions(
                                  initialCenter: pos,
                                  initialZoom: 15,
                                  backgroundColor: const Color(0xFFF2F3F5),
                                  interactionOptions: const InteractionOptions(
                                    flags: InteractiveFlag.none,
                                  ),
                                  onMapReady: () => _mapReady = true,
                                ),
                                children: [
                                  mutedTileLayer(),
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: pos,
                                        width: 96,
                                        height: 96,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Container(
                                              width: 88,
                                              height: 88,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: v.status.color
                                                    .withValues(alpha: 0.12),
                                              ),
                                            ),
                                            TruckSvg(
                                              status: v.status,
                                              width: 26,
                                              heading: f.heading,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -1,
                        height: 24,
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(24),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: top + 8,
                        left: 16,
                        child: RoundIconButton(
                          icon: LucideIcons.arrow_left,
                          shadow: true,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      Positioned(
                        top: top + 8,
                        right: 16,
                        child: RoundIconButton(
                          icon: LucideIcons.refresh_cw,
                          shadow: true,
                          onTap: _refresh,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.list(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            v.title,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: _StatusPill(vehicle: v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (demo != null) '${demo.model} · ${demo.type}',
                        v.isLinked
                            ? 'Tracker ${v.deviceName}'
                            : 'Tracker not linked to a truck',
                      ].join('  ·  '),
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (v.cached) ...[
                      const SizedBox(height: 14),
                      NoticeBar(
                        text:
                            'Live tracking is unavailable — showing last known position'
                            '${v.lastSeenAt != null ? ' from ${formatDateTime(v.lastSeenAt)}' : ''}.',
                      ),
                    ],
                    if (v.alarm != null) ...[
                      const SizedBox(height: 10),
                      NoticeBar(
                        text: 'Alarm: ${v.alarm}',
                        color: AppColors.stopped,
                        icon: LucideIcons.bell_ring,
                      ),
                    ],
                    const SizedBox(height: 22),
                    IntrinsicHeight(
                      child: Row(
                        children: [
                          _Stat(
                            label: 'Speed',
                            value: '${f.speed}',
                            unit: 'km/h',
                          ),
                          const VerticalDivider(width: 1),
                          _Stat(
                            label: 'Ignition',
                            value: switch (v.ignition) {
                              true => 'On',
                              false => 'Off',
                              null => '—',
                            },
                          ),
                          const VerticalDivider(width: 1),
                          _Stat(
                            label: 'Heading',
                            value: compass(f.heading),
                            unit: '${f.heading.round()}°',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const _SectionLabel('Linked truck'),
                    _LinkedTruck(
                      vehicle: v,
                      editable: auth.user?.canLinkTrucks ?? false,
                      onEdit: _editLink,
                      onUnlink: _unlink,
                    ),
                    if (demo != null) ...[
                      const SizedBox(height: 20),
                      const Divider(),
                      const _SectionLabel('Driver'),
                      _DriverRow(
                        name: demo.driver,
                        initials: demo.initials,
                        phone: demo.phone,
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Divider(),
                    const _SectionLabel('Location'),
                    _Info(
                      icon: LucideIcons.map_pin,
                      label: f.area != null ? 'Area' : 'Coordinates',
                      value: f.area != null
                          ? '${f.area} · ${demo?.route.name ?? ''}'
                          : pos == null
                          ? 'No position reported yet'
                          : '${pos.latitude.toStringAsFixed(5)}, '
                                '${pos.longitude.toStringAsFixed(5)}',
                      action: pos == null ? null : 'Open',
                      onAction: pos == null
                          ? null
                          : () => openLink(
                              context,
                              mapsUri(pos.latitude, pos.longitude),
                            ),
                    ),
                    _Info(
                      icon: LucideIcons.satellite,
                      label: 'Last GPS fix',
                      value: v.fixTime == null
                          ? '—'
                          : '${formatDateTime(v.fixTime)} · ${timeAgo(v.fixTime)}',
                    ),
                    _Info(
                      icon: LucideIcons.refresh_cw,
                      label: 'Last update',
                      value: v.lastUpdate == null
                          ? '—'
                          : '${formatDateTime(v.lastUpdate)} · ${timeAgo(v.lastUpdate)}',
                    ),
                    _Info(
                      icon: LucideIcons.activity,
                      label: 'Data source',
                      value: v.cached
                          ? 'Cached (vendor unavailable)'
                          : _src.isDemo
                          ? 'Demo simulation'
                          : 'Live · Roadcast GPS',
                      last: true,
                    ),
                    const SizedBox(height: 20),
                    const Divider(),
                    const _SectionLabel('Device'),
                    _Info(
                      icon: LucideIcons.cpu,
                      label: 'Tracker name',
                      value: v.deviceName.isEmpty ? '—' : v.deviceName,
                    ),
                    _Info(
                      icon: LucideIcons.hash,
                      label: 'IMEI',
                      value: v.imei.isEmpty ? '—' : v.imei,
                      action: v.imei.isEmpty ? null : 'Copy',
                      onAction: () {
                        Clipboard.setData(ClipboardData(text: v.imei));
                        _toast('IMEI copied');
                      },
                    ),
                    if (v.deviceType != null)
                      _Info(
                        icon: LucideIcons.tag,
                        label: 'Device type',
                        value: v.deviceType!,
                      ),
                    if (v.simPhone != null)
                      _Info(
                        icon: LucideIcons.smartphone,
                        label: 'SIM number',
                        value: v.simPhone!,
                        action: 'Call',
                        onAction: () => openLink(
                          context,
                          Uri(scheme: 'tel', path: v.simPhone),
                        ),
                      ),
                    _Info(
                      icon: LucideIcons.signal,
                      label: 'Connection',
                      value: switch (v.rawStatus?.toLowerCase()) {
                        'online' => 'Online',
                        'offline' => 'Offline',
                        null || '' => 'Unknown',
                        final s => s[0].toUpperCase() + s.substring(1),
                      },
                      last: true,
                    ),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, bottom + 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Maps',
                  icon: LucideIcons.external_link,
                  onPressed: pos == null
                      ? () => _toast('No position reported yet')
                      : () => openLink(
                          context,
                          mapsUri(pos.latitude, pos.longitude),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: 'Track live',
                  icon: LucideIcons.navigation,
                  onPressed: pos == null
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          widget.onTrack(v);
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown when the device stops being granted to this account mid-view.
class _Unassigned extends StatelessWidget {
  const _Unassigned();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: RoundIconButton(
                  icon: LucideIcons.arrow_left,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              const Spacer(),
              const Icon(
                LucideIcons.eye_off,
                size: 32,
                color: AppColors.textTertiary,
              ),
              const SizedBox(height: 16),
              const Text(
                'No longer assigned to you',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your Gadidost admin has removed your access to this tracker.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(flex: 2),
              SecondaryButton(
                label: 'Back to vehicles',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoPosition extends StatelessWidget {
  const _NoPosition();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AppColors.canvas,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.map_pin_off,
            size: 28,
            color: AppColors.textTertiary,
          ),
          SizedBox(height: 8),
          Text(
            'No position reported yet',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

class _LinkedTruck extends StatelessWidget {
  const _LinkedTruck({
    required this.vehicle,
    required this.editable,
    required this.onEdit,
    required this.onUnlink,
  });

  final TrackedVehicle vehicle;

  /// Only admin/staff may call link-truck; gps_owner sees it read-only.
  final bool editable;
  final VoidCallback onEdit;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: v.isLinked ? AppColors.brandTint : AppColors.fill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            v.isLinked ? LucideIcons.truck : LucideIcons.unlink,
            size: 19,
            color: v.isLinked ? AppColors.brandInk : AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                v.registration != null
                    ? prettyPlate(v.registration!)
                    : 'Not linked',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                switch ((v.isLinked, editable)) {
                  (true, true) => 'This tracker reports as this truck',
                  (true, false) => 'Recorded by your Gadidost admin',
                  (false, true) => 'Link it by the truck’s registration',
                  (false, false) => 'Your admin hasn’t recorded a truck yet',
                },
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (!editable)
          const SizedBox.shrink()
        else if (v.isLinked)
          PopupMenuButton<String>(
            position: PopupMenuPosition.under,
            onSelected: (s) => s == 'change' ? onEdit() : onUnlink(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'change', child: Text('Change truck')),
              PopupMenuItem(
                value: 'unlink',
                child: Text(
                  'Unlink',
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
            icon: const Icon(
              LucideIcons.ellipsis,
              size: 20,
              color: AppColors.textSecondary,
            ),
          )
        else
          SizedBox(
            height: 38,
            child: FilledButton.icon(
              onPressed: onEdit,
              icon: const Icon(LucideIcons.link, size: 15),
              label: const Text('Link'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brand,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _ctrl = TextEditingController(
    text: widget.vehicle.registration ?? '',
  );
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final reg = _ctrl.text.trim().toUpperCase().replaceAll(' ', '');
    if (reg.length < 6) {
      setState(() => _error = 'Enter a valid registration, e.g. MH12AB1234');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fleetSource.linkTruck(widget.vehicle, reg);
      if (mounted) Navigator.of(context).pop('Linked to ${prettyPlate(reg)}');
    } on ApiException catch (e) {
      setState(() {
        _busy = false;
        _error = e.isNotFound
            ? 'No truck with registration $reg on Gadidost.'
            : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            v.isLinked ? 'Change linked truck' : 'Link to a truck',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tracker ${v.deviceName} · IMEI ${v.imei}. If this truck already has a tracker, it moves to this one.',
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
            ],
            onSubmitted: (_) => _save(),
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: AppColors.text,
            ),
            decoration: InputDecoration(
              hintText: 'MH12AB1234',
              errorText: _error,
              errorMaxLines: 2,
              prefixIcon: const Icon(
                LucideIcons.truck,
                size: 18,
                color: AppColors.textTertiary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: v.isLinked ? 'Save' : 'Link truck',
            loading: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.body,
    required this.action,
  });

  final String title;
  final String body;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(action),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'Cancel',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverRow extends StatelessWidget {
  const _DriverRow({
    required this.name,
    required this.initials,
    required this.phone,
  });

  final String name;
  final String initials;
  final String phone;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: AppColors.brandTint,
          child: Text(
            initials,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.brandInk,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                phone,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        RoundIconButton(
          icon: LucideIcons.phone,
          filled: true,
          color: AppColors.brand,
          onTap: () => openLink(context, Uri(scheme: 'tel', path: phone)),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.vehicle});

  final TrackedVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final c = vehicle.status.color;
    final offline = vehicle.status == VehicleStatus.offline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Dot(c, size: 7),
          const SizedBox(width: 6),
          Text(
            vehicle.cached ? 'Last known' : vehicle.status.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: offline
                  ? AppColors.textSecondary
                  : Color.lerp(c, Colors.black, 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.unit});

  final String label;
  final String value;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text.rich(
            TextSpan(
              text: value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              children: [
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 18, 0, 12),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: AppColors.textTertiary,
      ),
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info({
    required this.icon,
    required this.label,
    required this.value,
    this.action,
    this.onAction,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? action;
  final VoidCallback? onAction;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 16),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textTertiary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brandInk,
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}
