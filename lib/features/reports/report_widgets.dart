import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/date_range_picker.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

/// Frame shared by the summary screens: bar (menu or back) with search and
/// filter, the date-range bar, an optional search field, then the list.
class ReportFrame<T> extends StatefulWidget {
  const ReportFrame({
    super.key,
    required this.title,
    required this.load,
    required this.itemBuilder,
    this.back = false,
    this.filter = true,
    this.searchable = true,
    this.matches,
    this.rangeTap = true,
  });

  final String title;
  final Future<List<T>> Function(DateTimeRange2 range) load;
  final Widget Function(BuildContext, T, DateTimeRange2) itemBuilder;
  final bool back;
  final bool filter;
  final bool searchable;
  final bool rangeTap;
  final bool Function(T item, String query)? matches;

  @override
  State<ReportFrame<T>> createState() => _ReportFrameState<T>();
}

class _ReportFrameState<T> extends State<ReportFrame<T>> {
  DateTimeRange2 _range = DateTimeRange2.today();
  late Future<List<T>> _future = widget.load(_range);
  bool _searching = false;
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await pickDateRange(context, _range);
    if (r != null) {
      setState(() {
        _range = r;
        _future = widget.load(r);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellBar(
        title: widget.title,
        back: widget.back,
        actions: [
          if (widget.searchable)
            BarAction(
              icon: LucideIcons.search,
              tooltip: 'Search',
              onTap: () => setState(() {
                _searching = !_searching;
                if (!_searching) _q.clear();
              }),
            ),
          if (widget.filter)
            BarAction(
              icon: LucideIcons.funnel,
              tooltip: 'Filter',
              onTap: () => showReportFilter(context),
            ),
        ],
      ),
      body: Column(
        children: [
          DateRangeBar(
            text: rangeLabel(_range),
            onTap: widget.rangeTap ? _pick : () {},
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
            child: FutureBuilder<List<T>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final q = _q.text.trim().toLowerCase();
                final items = [
                  for (final x in snap.data ?? <T>[])
                    if (q.isEmpty || (widget.matches?.call(x, q) ?? true)) x,
                ];
                if (items.isEmpty) return const NoDataView();
                return RefreshIndicator(
                  onRefresh: () async {
                    final f = widget.load(_range);
                    setState(() => _future = f);
                    await f;
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(13, 20, 13, 20),
                    itemCount: items.length,
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: widget.itemBuilder(context, items[i], _range),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Company · Branch · Group By filter (illustrated white dialog).
Future<void> showReportFilter(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => IllustratedDialog(
    icon: LucideIcons.funnel,
    title: 'Filter',
    onApply: () => Navigator.pop(ctx),
    children: [
      for (final l in ['Company', 'Branch', 'Group By'])
        DropdownRow(
          label: l,
          onTap: () => showModalBottomSheet<void>(
            context: ctx,
            builder: (c) => SafeArea(
              child: ListTile(
                title: const Text('All'),
                trailing: Icon(LucideIcons.check, color: c.pal.accent),
                onTap: () => Navigator.pop(c),
              ),
            ),
          ),
        ),
    ],
  ),
);

/// Rounded card with a grey left stripe and an optional chevron.
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(20, 14, 14, 14),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      elevation: p.isDark ? 0 : 1,
      shadowColor: Colors.black26,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 7,
              child: ColoredBox(
                color: p.isDark
                    ? const Color(0xFF4A4A52)
                    : const Color(0xFFD5D8DE),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// Plate + subtitle on the left, big value + unit on the right, chevron.
class CardHeader extends StatelessWidget {
  const CardHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.value,
    this.valueColor,
    this.unit,
    this.chevron = true,
    this.titlePrefix,
  });

  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final String? value;
  final Color? valueColor;
  final String? unit;
  final bool chevron;
  final String? titlePrefix;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    if (titlePrefix != null)
                      TextSpan(
                        text: titlePrefix,
                        style: const TextStyle(color: AppPalette.link),
                      ),
                    TextSpan(text: title),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 10,
                    color: subtitleColor ?? p.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (value != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? p.text,
                ),
              ),
              if (unit != null) ...[
                const SizedBox(height: 3),
                Text(
                  unit!,
                  style: TextStyle(fontSize: 10, color: p.textSecondary),
                ),
              ],
            ],
          ),
        if (chevron)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Icon(
              LucideIcons.chevron_right,
              size: 22,
              color: p.textSecondary,
            ),
          ),
      ],
    );
  }
}

/// Small rounded tile: value over a coloured label.
class StatBox extends StatelessWidget {
  const StatBox({
    super.key,
    required this.value,
    required this.label,
    required this.color,
    this.center = true,
  });

  final String value;
  final String label;
  final Color color;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: center
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(fontSize: 9.5, height: 1.3, color: color),
          ),
        ],
      ),
    );
  }
}

/// Row of equal [StatBox]es with 9dp gaps.
class StatRow extends StatelessWidget {
  const StatRow({super.key, required this.boxes});

  final List<StatBox> boxes;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < boxes.length; i++) ...[
        if (i > 0) const SizedBox(width: 9),
        Expanded(child: boxes[i]),
      ],
    ],
  );
}

/// Seven spaced odometer digits in a rounded box.
class OdoBox extends StatelessWidget {
  const OdoBox({super.key, required this.km, required this.color});

  final int km;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: 104,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        odoDigits(km).split('').join(' '),
        style: TextStyle(fontSize: 13, letterSpacing: 1.1, color: color),
      ),
    );
  }
}

/// Grey dot → dotted line → ringed dot, with start / end text beside.
class RouteLines extends StatelessWidget {
  const RouteLines({
    super.key,
    required this.start,
    required this.end,
    this.startTime,
    this.endTime,
    this.maxLines = 1,
  });

  final String start, end;
  final String? startTime, endTime;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget text(String? time, String place) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (time != null)
          Text(
            time,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
        Text(
          place,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, height: 1.3, color: p.text),
        ),
      ],
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 12,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Color(0xFF9A9AA0),
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: CustomPaint(
                    size: const Size(2, double.infinity),
                    painter: DashedLine(color: p.textTertiary),
                  ),
                ),
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: p.text, width: 2),
                  ),
                ),
                const SizedBox(height: 5),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                text(startTime, start),
                const SizedBox(height: 12),
                text(endTime, end),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Odometer boxes on the left, route lines on the right.
class OdoRoute extends StatelessWidget {
  const OdoRoute({
    super.key,
    required this.startOdo,
    required this.endOdo,
    required this.start,
    required this.end,
    this.startTime,
    this.endTime,
    this.maxLines = 1,
  });

  final int startOdo, endOdo;
  final String start, end;
  final String? startTime, endTime;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Column(
          children: [
            OdoBox(km: startOdo, color: AppPalette.portOn),
            const SizedBox(height: 14),
            OdoBox(km: endOdo, color: AppPalette.portOff),
          ],
        ),
        const SizedBox(width: 18),
        Expanded(
          child: RouteLines(
            start: start,
            end: end,
            startTime: startTime,
            endTime: endTime,
            maxLines: maxLines,
          ),
        ),
      ],
    );
  }
}

/// Label/value pairs in a compact two-column table.
class KvTable extends StatelessWidget {
  const KvTable({
    super.key,
    required this.rows,
    this.labelWidth = 92,
    this.valueAlign = TextAlign.right,
  });

  final List<(String, String, Color?)> rows;
  final double labelWidth;
  final TextAlign valueAlign;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3.5),
            child: Row(
              children: [
                SizedBox(
                  width: labelWidth,
                  child: Text(
                    r.$1,
                    style: TextStyle(
                      fontSize: 10,
                      color: r.$3 ?? p.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    r.$2,
                    textAlign: valueAlign,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: p.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Two [KvTable]s split by a vertical divider.
class SplitTable extends StatelessWidget {
  const SplitTable({
    super.key,
    required this.left,
    required this.right,
    this.leftLabelWidth = 92,
    this.rightLabelWidth = 92,
  });

  final List<(String, String, Color?)> left, right;
  final double leftLabelWidth, rightLabelWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: KvTable(rows: left, labelWidth: leftLabelWidth),
          ),
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: p.divider,
          ),
          Expanded(
            child: KvTable(rows: right, labelWidth: rightLabelWidth),
          ),
        ],
      ),
    );
  }
}

/// Thin card divider.
class CardDivider extends StatelessWidget {
  const CardDivider({super.key, this.vertical = 12});

  final double vertical;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: vertical),
    child: Divider(height: 1, color: context.pal.textTertiary),
  );
}

/// Detail screens: back bar with the plate, the (read-only) range bar,
/// then a list.
class DetailFrame<T> extends StatelessWidget {
  const DetailFrame({
    super.key,
    required this.title,
    required this.range,
    required this.future,
    required this.itemBuilder,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final DateTimeRange2 range;
  final Future<List<T>> future;
  final Widget Function(BuildContext, T) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: ShellBar(title: title, subtitle: subtitle, back: true),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 4, 5, 0),
            child: Container(
              height: 41,
              color: p.surface,
              alignment: Alignment.center,
              child: Text(
                rangeLabel(range),
                style: TextStyle(fontSize: 12.5, color: p.text),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<T>>(
              future: future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data ?? <T>[];
                if (items.isEmpty) return const NoDataView();
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(13, 20, 13, 20),
                  itemCount: items.length,
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: itemBuilder(context, items[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Vertical dashed line filling its box.
class DashedLine extends CustomPainter {
  const DashedLine({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    final x = size.width / 2;
    for (var y = 2.0; y < size.height - 2; y += 4) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 2), paint);
    }
  }

  @override
  bool shouldRepaint(DashedLine old) => old.color != color;
}
