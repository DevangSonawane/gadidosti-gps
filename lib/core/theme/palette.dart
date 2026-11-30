import 'package:flutter/material.dart';

/// Every colour the app screens use, for one theme.
///
/// The dark palette is sampled pixel-for-pixel from the reference app;
/// the light palette keeps the same accents on light surfaces. Screens read
/// it with `context.pal` and never hard-code a surface or text colour.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.bg,
    required this.bar,
    required this.surface,
    required this.surface2,
    required this.group,
    required this.band,
    required this.divider,
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.action,
    required this.actionDeep,
    required this.dialog,
    required this.dialogText,
    required this.dialogCancel,
    required this.mapBg,
    required this.scrim,
  });

  final Brightness brightness;

  /// Page background and top bar.
  final Color bg;
  final Color bar;

  /// Cards / search fields, and the inner panels on cards.
  final Color surface;
  final Color surface2;

  /// Settings groups.
  final Color group;

  /// Darker strip inside sheets (ports band, licence row).
  final Color band;
  final Color divider;

  final Color text;
  final Color textSecondary;
  final Color textTertiary;

  /// Blue used for bar icons, the menu glyph and links.
  final Color accent;

  /// Cyan used for map buttons and primary dialog buttons.
  final Color action;

  /// Deeper blue of the playback panel.
  final Color actionDeep;

  /// Illustrated dialogs (filter, change password) are light in both themes.
  final Color dialog;
  final Color dialogText;
  final Color dialogCancel;

  final Color mapBg;
  final Color scrim;

  bool get isDark => brightness == Brightness.dark;

  // Status colours — identical in both themes.
  static const running = Color(0xFF40B40D);
  static const idle = Color(0xFFE7BC0F);
  static const stop = Color(0xFFF34747);
  static const stopStripe = Color(0xFFFF3636);
  static const inactive = Color(0xFF2890EA);
  static const noData = Color(0xFF8C8C8C);
  static const portOn = Color(0xFF20A54A);
  static const portOff = Color(0xFFFF3636);
  static const odometer = Color(0xFFB858E4);
  static const link = Color(0xFF1E9BD7);

  static const dark = AppPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF202026),
    bar: Color(0xFF202026),
    surface: Color(0xFF33333A),
    surface2: Color(0xFF3E3E45),
    group: Color(0xFF29292D),
    band: Color(0xFF202026),
    divider: Color(0xFF4A4A52),
    text: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFB4B4BB),
    textTertiary: Color(0xFF8C8C93),
    accent: Color(0xFF4986F7),
    action: Color(0xFF00AFF0),
    actionDeep: Color(0xFF0093F0),
    dialog: Color(0xFFFFFFFF),
    dialogText: Color(0xFF202026),
    dialogCancel: Color(0xFF202026),
    mapBg: Color(0xFF212121),
    scrim: Color(0xCC000000),
  );

  static const light = AppPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF2F3F7),
    bar: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEDEFF3),
    group: Color(0xFFFFFFFF),
    band: Color(0xFFF2F3F7),
    divider: Color(0xFFDDE0E6),
    text: Color(0xFF1B1B21),
    textSecondary: Color(0xFF5E6170),
    textTertiary: Color(0xFF8E919C),
    accent: Color(0xFF3A78EE),
    action: Color(0xFF00A3E0),
    actionDeep: Color(0xFF0088DE),
    dialog: Color(0xFFFFFFFF),
    dialogText: Color(0xFF202026),
    dialogCancel: Color(0xFF202026),
    mapBg: Color(0xFFF2F3F5),
    scrim: Color(0x80000000),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) =>
      (other == null || t < 0.5) ? this : other;
}

extension PaletteContext on BuildContext {
  AppPalette get pal =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
