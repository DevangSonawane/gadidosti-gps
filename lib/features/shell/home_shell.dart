import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/app_colors.dart';
import '../../data/tracking/tracked_vehicle.dart';
import '../map/map_screen.dart';
import '../profile/profile_screen.dart';
import '../vehicles/vehicles_screen.dart';

/// App shell: Vehicles · Live map · Profile, with the same floating glass
/// pill nav and sliding green indicator as the SSK client app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _mapKey = GlobalKey<MapScreenState>();

  void _go(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  void _trackOnMap(TrackedVehicle v) {
    _go(1);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mapKey.currentState?.focus(v),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          VehiclesScreen(onTrack: _trackOnMap),
          MapScreen(key: _mapKey, active: _index == 1),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: _PillNav(index: _index, onTap: _go),
    );
  }
}

class _PillNav extends StatelessWidget {
  const _PillNav({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (LucideIcons.truck, 'Vehicles'),
    (LucideIcons.map, 'Live map'),
    (LucideIcons.user, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(64, 0, 64, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.9),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: SizedBox(
                height: 58,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth / _items.length;
                    const ind = 50.0;
                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 360),
                          curve: Curves.easeOutCubic,
                          left: w * index + (w - ind) / 2,
                          top: 4,
                          width: ind,
                          height: ind,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.brand,
                              shape: BoxShape.circle,
                              boxShadow: AppShadows.brand,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < _items.length; i++)
                              Expanded(
                                child: Semantics(
                                  label: _items[i].$2,
                                  selected: i == index,
                                  button: true,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => onTap(i),
                                    child: Center(
                                      child: AnimatedScale(
                                        scale: i == index ? 1.12 : 1,
                                        duration: const Duration(
                                          milliseconds: 260,
                                        ),
                                        curve: Curves.easeOutBack,
                                        child: Icon(
                                          _items[i].$1,
                                          size: 22,
                                          color: i == index
                                              ? Colors.white
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
