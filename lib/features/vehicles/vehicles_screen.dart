import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/truck_svg.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/fleet.dart' show VehicleStatus, fleetNow;
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';
import 'vehicle_detail_screen.dart';

enum _Sort {
  status('Status'),
  attention('Needs attention'),
  name('Vehicle number'),
  speed('Speed');

  const _Sort(this.label);
  final String label;
}

/// Fleet list built for scale: sticky search + status filter, lazily built
/// compact rows, sorting and pull-to-refresh — same for 10 or 1,000 devices.
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key, required this.onTrack});

  final ValueChanged<TrackedVehicle> onTrack;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  final _search = TextEditingController();
  VehicleStatus? _filter;
  _Sort _sort = _Sort.status;
  Timer? _tick;

  FleetSource get _src => fleetSource;

  @override
  void initState() {
    super.initState();
    // Keep "x min ago" labels and demo speeds fresh between polls.
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _search.dispose();
    super.dispose();
  }

  List<(TrackedVehicle, LiveFix)> _rows() {
    final now = fleetNow;
    final q = _search.text.trim().toLowerCase().replaceAll(' ', '');
    bool hit(String? s) =>
        s != null && s.toLowerCase().replaceAll(' ', '').contains(q);

    final out = <(TrackedVehicle, LiveFix)>[];
    for (final v in _src.vehicles) {
      if (_filter != null && v.status != _filter) continue;
      final f = _src.fix(v, now);
      if (q.isNotEmpty &&
          !hit(v.title) &&
          !hit(v.deviceName) &&
          !hit(v.imei) &&
          !hit(v.demo?.driver) &&
          !hit(f.area)) {
        continue;
      }
      out.add((v, f));
    }

    DateTime last(TrackedVehicle v) => v.lastActivity ?? DateTime(2000);
    switch (_sort) {
      case _Sort.status:
        out.sort((a, b) {
          final r = a.$1.status.index.compareTo(b.$1.status.index);
          return r != 0 ? r : last(b.$1).compareTo(last(a.$1));
        });
      case _Sort.attention:
        int rank(VehicleStatus s) => switch (s) {
          VehicleStatus.offline => 0,
          VehicleStatus.stopped => 1,
          VehicleStatus.idle => 2,
          VehicleStatus.moving => 3,
        };
        out.sort((a, b) {
          final r = rank(a.$1.status).compareTo(rank(b.$1.status));
          return r != 0 ? r : last(a.$1).compareTo(last(b.$1));
        });
      case _Sort.name:
        out.sort((a, b) => a.$1.title.compareTo(b.$1.title));
      case _Sort.speed:
        out.sort((a, b) => b.$2.speed.compareTo(a.$2.speed));
    }
    return out;
  }

  void _open(TrackedVehicle v) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => VehicleDetailScreen(id: v.id, onTrack: widget.onTrack),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: Colors.white,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: _src,
            builder: (context, _) => _body(context),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final src = _src;
    final rows = _rows();
    final total = src.vehicles.length;
    final moving = src.count(VehicleStatus.moving);
    final err = src.error;
    final hasData = total > 0;

    return RefreshIndicator(
      color: AppColors.brand,
      onRefresh: src.refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Vehicles',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      if (src.isDemo) const _DemoTag(),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (err == null) ...[
                        const _LiveDot(),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          src.loading
                              ? 'Connecting to GPS…'
                              : err != null && hasData
                              ? 'Offline · last synced ${timeAgo(src.lastSync).toLowerCase()}'
                              : (auth.user?.isGpsOwner ?? false)
                              ? '$total assigned to you · $moving moving'
                              : '$moving of $total on the move',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasData && src.anyCached && err == null) ...[
                    const SizedBox(height: 12),
                    const NoticeBar(
                      text: 'Live tracking is unavailable for some trackers — showing their last known position.',
                    ),
                  ],
                  if (hasData && err != null) ...[
                    const SizedBox(height: 12),
                    NoticeBar(
                      text: err.message,
                      color: AppColors.stopped,
                      icon: LucideIcons.wifi_off,
                      action: 'Retry',
                      onAction: src.refresh,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (src.loading && !hasData)
            const SliverToBoxAdapter(child: _Skeleton())
          else if (!hasData)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _FullState(
                error: err,
                onRetry: src.refresh,
                isOwner: auth.user?.isGpsOwner ?? false,
              ),
            )
          else ...[
            SliverPersistentHeader(
              pinned: true,
              delegate: _StickyHeader(
                child: _SearchAndFilters(
                  controller: _search,
                  filter: _filter,
                  counts: {
                    null: total,
                    for (final s in VehicleStatus.values) s: src.count(s),
                  },
                  onChanged: () => setState(() {}),
                  onFilter: (f) {
                    HapticFeedback.selectionClick();
                    setState(() => _filter = f);
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 6, 0),
                child: Row(
                  children: [
                    Text(
                      '${rows.length} ${rows.length == 1 ? 'vehicle' : 'vehicles'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    _SortMenu(
                      value: _sort,
                      onSelected: (s) => setState(() => _sort = s),
                    ),
                  ],
                ),
              ),
            ),
            if (rows.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _NoMatches(),
              )
            else
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) => _VehicleRow(
                  vehicle: rows[i].$1,
                  fix: rows[i].$2,
                  showDivider: i != rows.length - 1,
                  onTap: () => _open(rows[i].$1),
                ),
              ),
          ],
          // extendBody adds the floating nav's height to this padding.
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
          ),
        ],
      ),
    );
  }
}

class _DemoTag extends StatelessWidget {
  const _DemoTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.fill,
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Text(
      'Demo data',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.value, required this.onSelected});

  final _Sort value;
  final ValueChanged<_Sort> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_Sort>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      itemBuilder: (_) => [
        for (final s in _Sort.values)
          PopupMenuItem(
            value: s,
            child: Row(
              children: [
                Expanded(child: Text(s.label)),
                if (s == value)
                  const Icon(
                    LucideIcons.check,
                    size: 16,
                    color: AppColors.brand,
                  ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(
              LucideIcons.arrow_down_up,
              size: 14,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              value.label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickyHeader extends SliverPersistentHeaderDelegate {
  _StickyHeader({required this.child});

  final Widget child;
  static const double _h = 114;

  @override
  double get minExtent => _h;
  @override
  double get maxExtent => _h;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: overlaps ? AppColors.line : Colors.transparent,
          ),
        ),
      ),
      child: child,
    );
  }

  @override
  bool shouldRebuild(_StickyHeader old) => true;
}

class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({
    required this.controller,
    required this.filter,
    required this.counts,
    required this.onChanged,
    required this.onFilter,
  });

  final TextEditingController controller;
  final VehicleStatus? filter;
  final Map<VehicleStatus?, int> counts;
  final VoidCallback onChanged;
  final ValueChanged<VehicleStatus?> onFilter;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SizedBox(
            height: 46,
            child: TextField(
              controller: controller,
              onChanged: (_) => onChanged(),
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 15, color: AppColors.text),
              decoration: InputDecoration(
                hintText: 'Search number, tracker or IMEI',
                fillColor: AppColors.fill,
                contentPadding: EdgeInsets.zero,
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
                suffixIcon: controller.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          controller.clear();
                          onChanged();
                        },
                        icon: const Icon(
                          LucideIcons.circle_x,
                          size: 18,
                          color: AppColors.textTertiary,
                        ),
                      ),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: const BorderSide(color: AppColors.brand),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _FilterChip(
                label: 'All',
                count: counts[null] ?? 0,
                selected: filter == null,
                onTap: () => onFilter(null),
              ),
              for (final s in VehicleStatus.values)
                _FilterChip(
                  label: s.label,
                  count: counts[s] ?? 0,
                  dot: s.color,
                  selected: filter == s,
                  onTap: () => onFilter(s),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: selected ? AppColors.brand : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.brand : AppColors.line,
            ),
          ),
          child: Row(
            children: [
              if (dot != null) ...[
                Dot(selected ? Colors.white : dot!, size: 7),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? Colors.white.withValues(alpha: 0.75)
                      : AppColors.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VehicleRow extends StatelessWidget {
  const _VehicleRow({
    required this.vehicle,
    required this.fix,
    required this.showDivider,
    required this.onTap,
  });

  final TrackedVehicle vehicle;
  final LiveFix fix;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final moving = v.status == VehicleStatus.moving;
    final demo = v.demo;
    final subtitle = demo != null
        ? '${demo.driver} · ${fix.area ?? ''}'
        : '${v.isLinked ? v.deviceName : 'Not linked to a truck'} · '
              '${timeAgo(v.lastActivity)}';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: TruckSvg(status: v.status, width: 16),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(0, 14, 16, 14),
                decoration: BoxDecoration(
                  border: showDivider
                      ? const Border(bottom: BorderSide(color: AppColors.line))
                      : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  v.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                              if (v.alarm != null) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  LucideIcons.triangle_exclamation_point,
                                  size: 14,
                                  color: AppColors.stopped,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          moving ? '${fix.speed} km/h' : since(v.lastActivity),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Dot(v.status.color, size: 6),
                            const SizedBox(width: 5),
                            Text(
                              v.cached ? 'Last known' : v.status.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: v.status == VehicleStatus.offline
                                    ? AppColors.textTertiary
                                    : v.status.color,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Dot(
              AppColors.brand.withValues(alpha: 0.35 * (1 - _c.value)),
              size: 6 + 8 * _c.value,
            ),
            const Dot(AppColors.brand, size: 7),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        children: [
          for (var i = 0; i < 7; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Row(
                children: [
                  bar(44, 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(120, 13),
                        const SizedBox(height: 8),
                        bar(190, 11),
                      ],
                    ),
                  ),
                  bar(48, 13),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FullState extends StatelessWidget {
  const _FullState({
    required this.error,
    required this.onRetry,
    required this.isOwner,
  });

  final ApiException? error;
  final Future<void> Function() onRetry;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final forbidden = e?.isForbidden ?? false;
    final (IconData icon, String title, String body) = e == null
        ? isOwner
              ? (
                  LucideIcons.truck,
                  'No vehicles assigned yet',
                  'Your Gadidost admin hasn’t given you any trackers yet. '
                      'They’ll show up here as soon as they do.',
                )
              : (
                  LucideIcons.satellite,
                  'No GPS devices yet',
                  'Trackers on your Gadidost account will appear here as soon as they report in.',
                )
        : forbidden
        ? (
            LucideIcons.shield_off,
            'No tracking access',
            'Ask your Gadidost admin to grant Live Tracking to this account.',
          )
        : (LucideIcons.wifi_off, "Couldn't load vehicles", e.message);
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 140),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: AppColors.fill,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: AppColors.textSecondary,
            ),
          ),
          if (!forbidden && (e != null || isOwner)) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: 170,
              child: SecondaryButton(
                label: e == null ? 'Check again' : 'Try again',
                icon: LucideIcons.refresh_cw,
                onPressed: onRetry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoMatches extends StatelessWidget {
  const _NoMatches();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(32, 48, 32, 120),
      child: Column(
        children: [
          Icon(LucideIcons.search_x, size: 30, color: AppColors.textTertiary),
          SizedBox(height: 12),
          Text(
            'No vehicles match',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Try another number, tracker name or IMEI.',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
