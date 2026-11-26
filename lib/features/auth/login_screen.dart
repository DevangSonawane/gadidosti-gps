import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/auth/auth_controller.dart';

/// Sign in with the Gadidost admin/staff/GPS-owner account. Navigation after
/// sign-in is handled by the app root listening to [auth].
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.notice});

  /// Shown above the form, e.g. "Your session expired".
  final String? notice;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await auth.login(_email.text, _password.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.isUnauthorized ? 'Incorrect email or password.' : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: IntrinsicHeight(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 16),
                        const Row(
                          children: [
                            GdLogo(height: 26),
                            SizedBox(width: 10),
                            SizedBox(
                              height: 16,
                              child: VerticalDivider(
                                width: 1,
                                color: AppColors.lineStrong,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text(
                              'GPS',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                                color: AppColors.brand,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 160,
                          child: Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              Positioned(
                                bottom: 10,
                                child: Container(
                                  width: 230,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(100),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.10,
                                        ),
                                        blurRadius: 18,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Image.asset(
                                'assets/images/truck_side.png',
                                height: 160,
                                fit: BoxFit.contain,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Every truck,\nlive on one map.',
                          style: TextStyle(
                            fontSize: 30,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Sign in with your Gadidost GPS account.',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (_error != null || widget.notice != null) ...[
                          NoticeBar(
                            text: _error ?? widget.notice!,
                            color: _error != null
                                ? AppColors.stopped
                                : AppColors.idle,
                            icon: _error != null
                                ? LucideIcons.circle_x
                                : LucideIcons.clock_3,
                          ),
                          const SizedBox(height: 16),
                        ],
                        AppTextField(
                          controller: _email,
                          label: 'Email',
                          hint: 'you@company.com',
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) {
                            final s = v?.trim() ?? '';
                            if (s.isEmpty) return 'Enter your email';
                            if (!s.contains('@')) return 'Enter a valid email';
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          controller: _password,
                          label: 'Password',
                          hint: 'Enter password',
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _signIn(),
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Enter your password'
                              : null,
                        ),
                        const SizedBox(height: 24),
                        PrimaryButton(
                          label: 'Sign in',
                          loading: _loading,
                          onPressed: _signIn,
                        ),
                        const Spacer(),
                        const SizedBox(height: 20),
                        Center(
                          child: TextButton(
                            onPressed: _loading ? null : auth.enterDemo,
                            child: const Text.rich(
                              TextSpan(
                                text: 'No account yet? ',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.textSecondary,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Preview with demo data',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.brandInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
