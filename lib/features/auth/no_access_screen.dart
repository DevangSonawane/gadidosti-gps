import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/auth/auth_controller.dart';

/// Signed in, but an admin hasn't granted the Live Tracking page yet
/// (Users → Page Access → Live Tracking in the admin dashboard).
class NoAccessScreen extends StatefulWidget {
  const NoAccessScreen({super.key});

  @override
  State<NoAccessScreen> createState() => _NoAccessScreenState();
}

class _NoAccessScreenState extends State<NoAccessScreen> {
  bool _checking = false;
  bool _stillBlocked = false;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _stillBlocked = false;
    });
    final ok = await auth.checkTrackingAccess();
    // On success the app root swaps to the main app by itself.
    if (!ok && mounted) {
      setState(() {
        _checking = false;
        _stillBlocked = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = auth.user;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: GdLogo(height: 24),
                ),
                const Spacer(),
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      color: AppColors.fill,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.lock_keyhole,
                      size: 30,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Waiting for access',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'You’re signed in as ${user?.email ?? 'this account'}, but Live '
                  'Tracking hasn’t been turned on for you yet. Ask your Gadidost '
                  'admin to grant it from the admin dashboard.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 28),
                const _Steps(),
                if (_stillBlocked) ...[
                  const SizedBox(height: 20),
                  const NoticeBar(
                    text:
                        'Still no access. Try again once your admin confirms.',
                  ),
                ],
                const Spacer(flex: 2),
                PrimaryButton(
                  label: 'Check again',
                  icon: LucideIcons.refresh_cw,
                  loading: _checking,
                  onPressed: _check,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _checking ? null : auth.logout,
                  child: const Text(
                    'Sign out',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.brandTint,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$n',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.brandInk,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          step(1, 'Admin opens Users → your account → Page Access.'),
          step(
            2,
            'Ticks Live Tracking, then picks your trucks under Device Access.',
          ),
          step(3, 'Tap Check again here — your trucks appear right away.'),
        ],
      ),
    );
  }
}
