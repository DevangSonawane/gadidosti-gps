import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/auth/auth_controller.dart';
import '../../data/fleet.dart' show VehicleStatus;
import '../../data/tracking/fleet_source.dart';
import '../../data/tracking/tracked_vehicle.dart';

/// Profile pushed from the drawer / settings, with its own top bar.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.canvas,
    appBar: ShellBar(title: 'Profile', back: true),
    body: ProfileScreen(),
  );
}

/// Asks, then signs out; the app root returns to the login screen.
Future<void> confirmLogout(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.paddingOf(ctx).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Log out of Gadidost GPS?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Live tracking stops on this device until you sign in again.',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Log out'),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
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
    ),
  );
  // The app root listens to `auth` and returns to the login screen.
  if (ok == true) await auth.logout();
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) => confirmLogout(context);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: AppColors.canvas,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([auth, fleetSource]),
            builder: (context, _) => _body(context),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final user = auth.user;
    final src = fleetSource;
    final online = src.vehicles.length - src.count(VehicleStatus.offline);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      children: [
        _Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      color: AppColors.brandTint,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      user?.initials ?? '',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppColors.brandInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.displayName ?? '',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          user?.email ?? '',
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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      user?.roleLabel ?? '',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.brandInk,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            IntrinsicHeight(
              child: Row(
                children: [
                  _Stat(
                    value: '${src.vehicles.length}',
                    label: (user?.isGpsOwner ?? false)
                        ? 'Assigned'
                        : 'GPS devices',
                  ),
                  const VerticalDivider(width: 1),
                  _Stat(value: '${src.linkedCount}', label: 'Linked trucks'),
                  const VerticalDivider(width: 1),
                  _Stat(value: '$online', label: 'Online now'),
                ],
              ),
            ),
          ],
        ),
        const _Label('Tracking'),
        _Group(
          children: [
            _Row(
              icon: LucideIcons.satellite,
              title: 'Data source',
              trailing: src.isDemo ? 'Demo data' : 'Roadcast GPS',
            ),
            _Row(
              icon: LucideIcons.refresh_cw,
              title: 'Last synced',
              trailing: src.error != null
                  ? 'Failed · ${timeAgo(src.lastSync).toLowerCase()}'
                  : timeAgo(src.lastSync),
            ),
            _Row(
              icon: LucideIcons.timer,
              title: 'Refresh interval',
              trailing: 'Every ${src.pollInterval.inSeconds}s',
              last: true,
            ),
          ],
        ),
        const _Label('Account'),
        _Group(
          children: [
            _Row(
              icon: LucideIcons.user,
              title: 'Name',
              trailing: user?.displayName ?? '—',
            ),
            _Row(
              icon: LucideIcons.mail,
              title: 'Email',
              trailing: user?.email ?? '—',
            ),
            _Row(
              icon: LucideIcons.phone,
              title: 'Phone',
              trailing: (user?.phone.isNotEmpty ?? false) ? user!.phone : '—',
            ),
            _Row(
              icon: LucideIcons.shield_check,
              title: 'Page access',
              trailing: _pages(user),
              last: !(user?.isGpsOwner ?? false),
            ),
            if (user?.isGpsOwner ?? false)
              const _Row(
                icon: LucideIcons.cpu,
                title: 'Device access',
                trailing: 'Managed by admin',
                last: true,
              ),
          ],
        ),
        const _Label('Support'),
        _Group(
          children: [
            _Row(
              icon: LucideIcons.headset,
              title: 'Help & support',
              onTap: () => openLink(
                context,
                Uri(
                  scheme: 'mailto',
                  path: 'support@gadidost.com',
                  query: 'subject=Gadidost GPS support',
                ),
              ),
            ),
            _Row(
              icon: LucideIcons.file_text,
              title: 'Terms & privacy',
              onTap: () => openLink(
                context,
                Uri.parse('https://gadidost.com/terms-and-conditions'),
              ),
              last: true,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _Group(
          children: [
            InkWell(
              onTap: () => _logout(context),
              child: const SizedBox(
                height: 52,
                child: Center(
                  child: Text(
                    'Log out',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Center(child: GdLogo(height: 18)),
        const SizedBox(height: 6),
        const Center(
          child: Text(
            'GPS · Version 1.0.0',
            style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

String _pages(AppUser? u) {
  if (u == null) return '—';
  if (u.role == 'admin') return 'All pages';
  const names = {
    'tracking': 'Live Tracking',
    'trucks': 'Trucks',
    'users': 'Users',
    'bookings': 'Bookings',
  };
  final list = [for (final p in u.pagePermissions) names[p] ?? p];
  return list.isEmpty ? 'None' : list.join(', ');
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(children: children),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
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

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.onTap,
    this.trailing,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final String? trailing;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppColors.text),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                height: 52,
                padding: const EdgeInsets.only(right: 14),
                decoration: BoxDecoration(
                  border: last
                      ? null
                      : const Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        trailing ?? '',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.chevron_right,
                        size: 18,
                        color: AppColors.textTertiary,
                      ),
                    ],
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
