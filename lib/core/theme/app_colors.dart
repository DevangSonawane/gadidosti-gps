import 'package:flutter/material.dart';

/// Design tokens — taken from the main Gadidost (SSK) app's client flow:
/// one green brand colour on white, a restrained neutral palette, hairline
/// borders and very soft shadows. No gradients.
abstract final class AppColors {
  // Brand
  static const Color brand = Color(0xFF2FA56E);
  static const Color brandDark = Color(0xFF15803D);
  static const Color brandInk = Color(0xFF136F3E);
  static const Color brandTint = Color(0xFFEAF8EF);
  static const Color brandFill = Color(0xFFF0F7F3);
  static const Color brandBorder = Color(0xFFD7EBDD);

  // Text
  static const Color text = Color(0xFF101828);
  static const Color textSecondary = Color(0xFF667085);
  static const Color textTertiary = Color(0xFF98A2B3);

  // Surfaces
  static const Color canvas = Color(0xFFF5F7FB);
  static const Color surface = Colors.white;
  static const Color fill = Color(0xFFF2F4F7);
  static const Color fieldFill = Color(0xFFF9FAFB);
  static const Color line = Color(0xFFEAECF0);
  static const Color lineStrong = Color(0xFFD0D5DD);

  // Vehicle status
  static const Color moving = brand;
  static const Color idle = Color(0xFFF79009);
  static const Color stopped = Color(0xFFF04438);
  static const Color offline = Color(0xFF98A2B3);
  static const Color inactive = Color(0xFF2E90FA);

  static const Color danger = Color(0xFFD92D20);
  static const Color dangerTint = Color(0xFFFEF3F2);
}

abstract final class AppShadows {
  /// Barely-there lift for floating surfaces over the map.
  static final List<BoxShadow> float = [
    BoxShadow(
      color: const Color(0xFF101828).withValues(alpha: 0.10),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  static final List<BoxShadow> soft = [
    BoxShadow(
      color: const Color(0xFF101828).withValues(alpha: 0.05),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static final List<BoxShadow> brand = [
    BoxShadow(
      color: AppColors.brand.withValues(alpha: 0.30),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];
}
