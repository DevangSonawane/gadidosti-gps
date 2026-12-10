import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/prefs.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/app_widgets.dart' show openLink;
import '../../core/widgets/gmap.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../core/widgets/truck_svg.dart';
import '../../data/fleet.dart' show fleetNow;
import '../../data/parking.dart';
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/geo_address.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../profile/profile_screen.dart';

const kAppVersion = '1.0.0';

/// Settings: two groups of coloured-tile rows and the version.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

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
                NavTile(
                  icon: LucideIcons.list_ordered,
                  color: const Color(0xFF9B3FD4),
                  title: 'Start Up Screen',
                  onTap: () => _push(context, const _StartUpPage()),
                ),
                NavTile(
                  icon: LucideIcons.triangle_exclamation_point,
                  color: const Color(0xFFEC3A3A),
                  title: 'Alert',
                  onTap: () => _push(context, const _AlertPage()),
                ),
                NavTile(
                  icon: LucideIcons.plug,
                  color: const Color(0xFFD0A718),
                  title: 'Port',
                  onTap: () => _push(context, const _PortPage()),
                ),
                NavTile(
                  icon: LucideIcons.map,
                  color: const Color(0xFF22A85A),
                  title: 'Map Setting',
                  onTap: () => _push(context, const _MapPage()),
                ),
                NavTile(
                  icon: LucideIcons.parking_meter,
                  color: const Color(0xFF7744E8),
                  title: 'Parking',
                  onTap: () => _push(context, const ParkingPage()),
                ),
                NavTile(
                  icon: p.isDark ? LucideIcons.moon : LucideIcons.sun,
                  color: const Color(0xFF3A4A5E),
                  title: 'Theme',
                  value: switch (prefs.themeMode) {
                    ThemeMode.dark => 'Dark',
                    ThemeMode.light => 'Light',
                    ThemeMode.system => 'System',
                  },
                  onTap: () => _pickTheme(context),
                ),
              ],
            ),
            const SizedBox(height: 26),
            SettingsGroup(
              children: [
                NavTile(
                  icon: LucideIcons.user_round,
                  color: const Color(0xFF1E9BD7),
                  title: 'Profile',
                  onTap: () => _push(context, const ProfilePage()),
                ),
                NavTile(
                  icon: LucideIcons.shield_check,
                  color: const Color(0xFF10BEAC),
                  title: 'Permission',
                  onTap: () => _push(context, const _PermissionPage()),
                ),
                NavTile(
                  icon: LucideIcons.file_text,
                  color: const Color(0xFF0084CE),
                  title: 'Privacy Policy',
                  onTap: () => openLink(
                    context,
                    Uri.parse('https://gadidost.com/terms-and-conditions'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),
            Center(
              child: Text(
                'V $kAppVersion',
                style: TextStyle(fontSize: 16, color: p.text),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTheme(BuildContext context) async {
    var pick = prefs.themeMode;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ChoiceDialog(
          title: 'Theme',
          children: [
            for (final (m, l) in [
              (ThemeMode.dark, 'Dark'),
              (ThemeMode.light, 'Light'),
              (ThemeMode.system, 'System default'),
            ])
              CheckRow(
                label: l,
                checked: pick == m,
                onTap: () => set(() => pick = m),
              ),
          ],
        ),
      ),
    );
    if (ok == true) prefs.themeMode = pick;
  }
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      color: p.group,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 70, color: p.divider),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// 56dp row: coloured rounded icon tile · title · value · chevron.
class NavTile extends StatelessWidget {
  const NavTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.value,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 19),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 19),
            Expanded(
              child: Text(title, style: TextStyle(fontSize: 16, color: p.text)),
            ),
            if (value != null)
              Text(
                value!,
                style: TextStyle(fontSize: 14, color: p.textSecondary),
              ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevron_right, size: 22, color: p.text),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}

/// 52dp row with a switch on the right.
class SwitchTile extends StatelessWidget {
  const SwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 15.5, color: p.text),
              ),
            ),
            Switch(value: value, onChanged: onChanged),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _StartUpPage extends StatefulWidget {
  const _StartUpPage();

  @override
  State<_StartUpPage> createState() => _StartUpPageState();
}

class _StartUpPageState extends State<_StartUpPage> {
  late StartScreen _pick = prefs.startScreen;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(
        title: 'Start Up Screen',
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.check,
            tooltip: 'Save',
            onTap: () {
              prefs.startScreen = _pick;
              Navigator.pop(context);
              toast(context, 'Saved');
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 22),
        children: [
          SettingsGroup(
            children: [
              for (final s in StartScreen.values)
                InkWell(
                  onTap: () => setState(() => _pick = s),
                  child: SizedBox(
                    height: 50,
                    child: Row(
                      children: [
                        const SizedBox(width: 18),
                        Expanded(
                          child: Text(
                            s.label,
                            style: TextStyle(fontSize: 15.5, color: p.text),
                          ),
                        ),
                        Icon(
                          _pick == s
                              ? LucideIcons.circle_check
                              : LucideIcons.circle,
                          size: 22,
                          color: _pick == s ? p.accent : p.textSecondary,
                        ),
                        const SizedBox(width: 18),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlertPage extends StatelessWidget {
  const _AlertPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ShellBar(title: 'Alert', back: true),
      body: ListenableBuilder(
        listenable: prefs,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(top: 22),
          children: [
            SettingsGroup(
              children: [
                SwitchTile(
                  title: 'Notification',
                  value: prefs.alertNotify,
                  onChanged: (v) => prefs.alertNotify = v,
                ),
                SwitchTile(
                  title: 'Vibrate',
                  value: prefs.alertVibrate,
                  onChanged: (v) => prefs.alertVibrate = v,
                ),
                SwitchTile(
                  title: 'Sound',
                  value: prefs.alertSound,
                  onChanged: (v) => prefs.alertSound = v,
                ),
                SwitchTile(
                  title: 'Custom Notification Ringtone',
                  value: prefs.alertRingtone,
                  onChanged: (v) => prefs.alertRingtone = v,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PortPage extends StatefulWidget {
  const _PortPage();

  @override
  State<_PortPage> createState() => _PortPageState();
}

class _PortPageState extends State<_PortPage> {
  late final List<(String, bool)> _ports = [...prefs.ports];

  static const _names = {
    'IGN': 'IGN',
    'AC': 'AC',
    'Power': 'Power',
    'GPS': 'GPS',
    'Door': 'Door',
    'Seatbelt': 'Seatbelt',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(
        title: 'Port',
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.check,
            tooltip: 'Apply',
            onTap: () {
              prefs.ports = _ports;
              Navigator.pop(context);
              toast(context, 'Saved');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(19, 0, 19, 4),
            child: Text(
              'Note : Checked ports are shown on Vehicle Status, in this order. '
              'Drag to reorder.',
              style: TextStyle(fontSize: 12.5, color: p.text),
            ),
          ),
          Expanded(
            child: ReorderableListView(
              buildDefaultDragHandles: false,
              onReorderItem: (a, b) => setState(() {
                _ports.insert(b, _ports.removeAt(a));
              }),
              children: [
                for (var i = 0; i < _ports.length; i++)
                  Container(
                    key: ValueKey(_ports[i].$1),
                    height: 58,
                    decoration: BoxDecoration(
                      color: p.bg,
                      border: Border(bottom: BorderSide(color: p.divider)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => setState(
                            () => _ports[i] = (_ports[i].$1, !_ports[i].$2),
                          ),
                          icon: Icon(
                            _ports[i].$2
                                ? LucideIcons.circle_check
                                : LucideIcons.circle,
                            size: 26,
                            color: _ports[i].$2 ? p.accent : p.text,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _names[_ports[i].$1] ?? _ports[i].$1,
                            style: TextStyle(fontSize: 16.5, color: p.text),
                          ),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Icon(
                              Icons.drag_handle,
                              size: 26,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapPage extends StatelessWidget {
  const _MapPage();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: const ShellBar(title: 'Map Setting', back: true),
      body: ListenableBuilder(
        listenable: prefs,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(top: 22),
          children: [
            SettingsGroup(
              children: [
                InkWell(
                  onTap: () => showMapTypeDialog(context),
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        const SizedBox(width: 19),
                        Expanded(
                          child: Text(
                            prefs.mapType.label.toUpperCase(),
                            style: TextStyle(fontSize: 16, color: p.text),
                          ),
                        ),
                        Icon(LucideIcons.chevron_right, color: p.text),
                        const SizedBox(width: 14),
                      ],
                    ),
                  ),
                ),
                SwitchTile(
                  title: 'Vehicle number on map',
                  value: prefs.showLabels,
                  onChanged: (v) => prefs.showLabels = v,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Parking: map of the selected vehicle and a list with a parking-mode
/// switch per vehicle. While the app is open, a parked vehicle that moves
/// raises an alert.
class ParkingPage extends StatefulWidget {
  const ParkingPage({super.key});

  @override
  State<ParkingPage> createState() => _ParkingPageState();
}

class _ParkingPageState extends State<ParkingPage> {
  String? _sel;
  bool _searching = false;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    markerIcons.addListener(_onIcons);
  }

  @override
  void dispose() {
    markerIcons.removeListener(_onIcons);
    _q.dispose();
    super.dispose();
  }

  void _onIcons() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(
        title: 'Parking',
        back: true,
        actions: [
          BarAction(
            icon: LucideIcons.search,
            tooltip: 'Search',
            onTap: () => setState(() {
              _searching = !_searching;
              if (!_searching) _q.clear();
            }),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([fleetSource, parking]),
        builder: (context, _) {
          final q = _q.text.trim().toLowerCase();
          final list = [
            for (final v in fleetSource.vehicles)
              if (q.isEmpty || v.title.toLowerCase().contains(q)) v,
          ];
          final sel =
              fleetSource.byId(_sel ?? '') ??
              (list.isEmpty ? null : list.first);
          final pos = sel == null ? null : fleetSource.fix(sel, fleetNow).pos;
          return Column(
            children: [
              SizedBox(
                height: 330,
                child: pos == null
                    ? ColoredBox(color: p.mapBg)
                    : ColoredBox(
                        color: p.mapBg,
                        child: AppGoogleMap(
                          key: ValueKey(sel!.id),
                          initialCamera: CameraPosition(
                            target: pos.g,
                            zoom: 18,
                          ),
                          markers: {
                            if (markerIcons.truck(sel.status, 22)
                                case final icon?)
                              Marker(
                                markerId: MarkerId(sel.id),
                                position: pos.g,
                                icon: icon,
                                anchor: const Offset(0.5, 0.5),
                                flat: true,
                              ),
                          },
                        ),
                      ),
              ),
              if (_searching)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SearchField(
                    controller: _q,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              Expanded(
                child: list.isEmpty
                    ? const NoDataView()
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final v = list[i];
                          final f = fleetSource.fix(v, fleetNow);
                          return Material(
                            color: v.id == sel?.id ? p.surface : p.bg,
                            child: InkWell(
                              onTap: () => setState(() => _sel = v.id),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  7,
                                  12,
                                  8,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: p.isDark
                                            ? const Color(0xFF26262B)
                                            : p.surface2,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Center(
                                        child: TruckSvg(
                                          status: v.status,
                                          width: 10,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            v.title,
                                            style: TextStyle(
                                              fontSize: 16.5,
                                              color: p.text,
                                            ),
                                          ),
                                          ListenableBuilder(
                                            listenable: geoAddress,
                                            builder: (_, _) => Text(
                                              placeLabel(v, f.pos, f.area),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch(
                                      value: parking.isParked(v.id),
                                      onChanged: f.pos == null
                                          ? null
                                          : (on) => parking.set(v, on, f.pos!),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PermissionPage extends StatelessWidget {
  const _PermissionPage();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget item(String name, String desc, String status) => Container(
      color: p.group,
      padding: const EdgeInsets.fromLTRB(19, 14, 19, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontSize: 16, color: p.text)),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(status, style: TextStyle(fontSize: 13, color: p.textSecondary)),
        ],
      ),
    );
    return Scaffold(
      appBar: const ShellBar(title: 'Permission', back: true),
      body: ListView(
        padding: const EdgeInsets.only(top: 22),
        children: [
          item(
            'Location',
            'Used to show your current location on Live Tracking.',
            'Not used',
          ),
          const SizedBox(height: 1),
          item(
            'Notification',
            'Used to alert you when a parked vehicle moves.',
            'In app only',
          ),
          const SizedBox(height: 1),
          item('Internet', 'Used to fetch live vehicle positions.', 'Allowed'),
        ],
      ),
    );
  }
}
