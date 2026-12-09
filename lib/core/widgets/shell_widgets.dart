import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../prefs.dart';
import '../theme/palette.dart';

/// Opens the side menu. Set by the shell; screens call [openMenu].
VoidCallback? _menuOpener;
void registerMenuOpener(VoidCallback? f) => _menuOpener = f;
void openMenu() => _menuOpener?.call();

/// 56dp top bar: menu glyph (or back chevron) · title (+ subtitle) · icon
/// actions — the anatomy every reference screen shares.
class ShellBar extends StatelessWidget implements PreferredSizeWidget {
  const ShellBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.back = false,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// Back chevron instead of the menu glyph.
  final bool back;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: p.bar,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: InkResponse(
                    radius: 24,
                    onTap: back
                        ? (onBack ?? () => Navigator.of(context).maybePop())
                        : openMenu,
                    child: Center(
                      child: back
                          ? Icon(
                              LucideIcons.chevron_left,
                              size: 30,
                              color: p.accent,
                            )
                          : MenuGlyph(color: p.accent),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: subtitle == null ? 20 : 19,
                          height: 1.15,
                          fontWeight: FontWeight.w400,
                          color: p.text,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.2,
                            color: p.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The reference menu glyph: a long bar, a short bar, then a dash + bar.
class MenuGlyph extends StatelessWidget {
  const MenuGlyph({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(
      width: w,
      height: 2.6,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return SizedBox(
      width: 24,
      height: 19,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(24),
          bar(15.5),
          Row(children: [bar(7), const SizedBox(width: 4.5), bar(12.5)]),
        ],
      ),
    );
  }
}

/// 48dp icon action for [ShellBar].
class BarAction extends StatelessWidget {
  const BarAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badge = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// Small dot when a filter is active.
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(icon, size: 26, color: p.accent),
            if (badge)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppPalette.stop,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.bar, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 44dp rounded search field with a magnifier, 14dp side margins.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Search',
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
      child: SizedBox(
        height: 44,
        child: TextField(
          expands: true,
          maxLines: null,
          textAlignVertical: TextAlignVertical.center,
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: TextStyle(fontSize: 15, color: p.text),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontSize: 14, color: p.textTertiary),
            fillColor: p.surface,
            contentPadding: EdgeInsets.zero,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 12, right: 8),
              child: Icon(LucideIcons.search, size: 22, color: p.textSecondary),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 44),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    color: p.textSecondary,
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: p.accent, width: 1),
            ),
          ),
        ),
      ),
    );
  }
}

/// 34dp cyan circle stacked down the right edge of a map, 39dp apart.
class MapFab extends StatelessWidget {
  const MapFab({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: p.action,
          shape: const CircleBorder(),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(icon, size: 18, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Map scale bar in the reference's top-left corner (metric over imperial).
class ScaleBar extends StatelessWidget {
  const ScaleBar({super.key, required this.metersPerPixel});

  final double metersPerPixel;

  static const _steps = [
    5,
    10,
    20,
    50,
    100,
    200,
    500,
    1000,
    2000,
    5000,
    10000,
    20000,
    50000,
    100000,
    200000,
    500000,
    1000000,
    2000000,
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    const maxPx = 70.0;
    var m = _steps.first;
    for (final s in _steps) {
      if (s / metersPerPixel <= maxPx) m = s;
    }
    final w = (m / metersPerPixel).clamp(12.0, maxPx);
    final label = m >= 1000 ? '${m ~/ 1000} km' : '$m m';
    final ft = m * 3.28084;
    final ftLabel = ft >= 5280
        ? '${(ft / 5280).round()} mi'
        : '${ft.round()} ft';
    final style = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: p.isDark ? Colors.white : const Color(0xFF202026),
      shadows: [
        Shadow(color: p.isDark ? Colors.black : Colors.white, blurRadius: 2),
      ],
    );
    final line = p.isDark ? Colors.white : const Color(0xFF202026);
    return IgnorePointer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: style),
          Container(
            width: w + 8,
            height: 5,
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: line, width: 1.2),
                right: BorderSide(color: line, width: 1.2),
                bottom: BorderSide(color: line, width: 1.2),
              ),
            ),
          ),
          Text(ftLabel, style: style),
        ],
      ),
    );
  }
}

// ─── Dialogs ─────────────────────────────────────────────────────────────

/// Dark rounded dialog with a centred title, rows and Cancel · Apply —
/// used for Map Setting, map Settings and simple pickers. Pops true on
/// Apply.
class ChoiceDialog extends StatelessWidget {
  const ChoiceDialog({
    super.key,
    required this.title,
    required this.children,
    this.header,
    this.applyLabel = 'Apply',
  });

  final String title;
  final List<Widget> children;
  final Widget? header;
  final String applyLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Dialog(
      backgroundColor: p.surface2,
      insetPadding: const EdgeInsets.symmetric(horizontal: 44),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 6),
                ...children,
                const SizedBox(height: 18),
                DialogButtons(
                  onCancel: () => Navigator.pop(context, false),
                  onApply: () => Navigator.pop(context, true),
                  applyLabel: applyLabel,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cancel (dark) · Apply (cyan), 40dp tall, 8dp apart.
class DialogButtons extends StatelessWidget {
  const DialogButtons({
    super.key,
    required this.onCancel,
    required this.onApply,
    this.applyLabel = 'Apply',
    this.busy = false,
  });

  final VoidCallback onCancel;
  final VoidCallback onApply;
  final String applyLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget btn(
      String label,
      Color bg,
      VoidCallback onTap, {
      bool spin = false,
    }) => Expanded(
      child: SizedBox(
        height: 40,
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: spin
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(label),
        ),
      ),
    );
    return Row(
      children: [
        btn(
          'Cancel',
          p.isDark ? const Color(0xFF26262C) : p.dialogCancel,
          onCancel,
        ),
        const SizedBox(width: 8),
        btn(applyLabel, p.action, onApply, spin: busy),
      ],
    );
  }
}

/// Row with a trailing check mark, for [ChoiceDialog].
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: p.text,
                ),
              ),
            ),
            Icon(
              LucideIcons.check,
              size: 22,
              color: checked
                  ? p.accent
                  : (p.isDark ? Colors.white : const Color(0xFFC9CCD3)),
            ),
          ],
        ),
      ),
    );
  }
}

/// White dialog with an illustration on a pale disc and Cancel · Apply —
/// the reference Filter and Change Password dialogs.
class IllustratedDialog extends StatelessWidget {
  const IllustratedDialog({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    required this.onApply,
    this.busy = false,
    this.grey = false,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final VoidCallback onApply;
  final bool busy;

  /// Grey header band (Change Password) instead of plain white (Filter).
  final bool grey;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Theme(
      data: Theme.of(context).copyWith(
        inputDecorationTheme: const InputDecorationTheme(
          filled: false,
          isDense: true,
          border: UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFFBDBDBD)),
          ),
          enabledBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFFBDBDBD)),
          ),
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF00AFF0), width: 1.5),
          ),
          hintStyle: TextStyle(color: Color(0xFF8C8C8C), fontSize: 15),
        ),
      ),
      child: Dialog(
        backgroundColor: p.dialog,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: grey ? const Color(0xFFF2F2F2) : p.dialog,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
                child: Column(
                  children: [
                    _Illustration(icon: icon),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        color: p.dialogText,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: p.dialogText),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...children,
                      const SizedBox(height: 22),
                      Theme(
                        data: Theme.of(context).copyWith(
                          extensions: [p.isDark ? p : AppPalette.dark],
                        ),
                        child: DialogButtons(
                          onCancel: () => Navigator.pop(context),
                          onApply: onApply,
                          busy: busy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF5F6670);
    Widget deco(double x, double y, Widget w) =>
        Positioned(left: x, top: y, child: w);
    Widget diamond(double s) => Transform.rotate(
      angle: 0.785,
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFD0D3D8), width: 1.4),
        ),
      ),
    );
    Widget dot(double s) => Container(
      width: s,
      height: s,
      decoration: const BoxDecoration(
        color: Color(0xFFDADDE1),
        shape: BoxShape.circle,
      ),
    );
    return SizedBox(
      width: 160,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 46,
            child: Container(
              width: 58,
              height: 58,
              decoration: const BoxDecoration(
                color: Color(0xFFD6EAF3),
                shape: BoxShape.circle,
              ),
            ),
          ),
          deco(8, 34, diamond(11)),
          deco(124, 20, diamond(9)),
          deco(130, 62, diamond(11)),
          deco(4, 66, dot(9)),
          deco(56, 6, dot(6)),
          deco(112, 46, dot(5)),
          Icon(icon, size: 74, color: ink),
        ],
      ),
    );
  }
}

/// Dropdown-style row for [IllustratedDialog] filters (label + chevron +
/// underline).
class DropdownRow extends StatelessWidget {
  const DropdownRow({
    super.key,
    required this.label,
    this.value,
    required this.onTap,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFBDBDBD))),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value ?? label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF202026),
                ),
              ),
            ),
            const Icon(
              LucideIcons.chevron_down,
              size: 24,
              color: Color(0xFF8C8C8C),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Map Setting" dialog: map preview on top, Roadmap / Satellite / Hybrid /
/// Terrain with check marks, Cancel · Apply.
Future<void> showMapTypeDialog(BuildContext context) async {
  var pick = prefs.mapType;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => ChoiceDialog(
        title: 'Map Setting',
        children: [
          for (final t in MapType.values)
            CheckRow(
              label: t.label,
              checked: pick == t,
              onTap: () => set(() => pick = t),
            ),
        ],
      ),
    ),
  );
  if (ok == true) prefs.mapType = pick;
}

/// Grey "No Data" text centred in the remaining space.
class NoDataView extends StatelessWidget {
  const NoDataView({super.key, this.top = false, this.text = 'No Data'});

  /// Reference Announcement puts it under the bar instead of centred.
  final bool top;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, color: p.text.withValues(alpha: 0.9)),
    );
    return top
        ? Align(
            alignment: Alignment.topCenter,
            child: Padding(padding: const EdgeInsets.only(top: 22), child: t),
          )
        : Center(child: t);
  }
}

void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg)));
