import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../data/reports/reports.dart';
import '../theme/palette.dart';

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mons = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// FROM / TO tabs over a day · hour · minute wheel, and APPLY.
Future<DateTimeRange2?> pickDateRange(
  BuildContext context,
  DateTimeRange2 initial,
) => showDialog<DateTimeRange2>(
  context: context,
  builder: (_) => _RangeDialog(initial: initial),
);

/// Single-day version (Alerts, Digital Port Summary): day wheel only.
Future<DateTime?> pickDay(BuildContext context, DateTime initial) async {
  final r = await showDialog<DateTimeRange2>(
    context: context,
    builder: (_) =>
        _RangeDialog(initial: DateTimeRange2(initial, initial), single: true),
  );
  return r?.from;
}

class _RangeDialog extends StatefulWidget {
  const _RangeDialog({required this.initial, this.single = false});

  final DateTimeRange2 initial;
  final bool single;

  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  late DateTime _from = widget.initial.from;
  late DateTime _to = widget.initial.to;
  bool _onTo = false;
  String? _error;

  /// Wheel covers the last 90 days through today.
  static const _span = 90;
  final _today = DateUtils.dateOnly(DateTime.now());

  DateTime get _cur => _onTo ? _to : _from;
  set _cur(DateTime v) => _onTo ? _to = v : _from = v;

  int _dayIndex(DateTime t) =>
      _span - _today.difference(DateUtils.dateOnly(t)).inDays;

  String _dayLabel(int i) {
    final d = _today.subtract(Duration(days: _span - i));
    if (i == _span) return 'Today';
    return '${_days[d.weekday - 1]} ${d.day} ${_mons[d.month - 1]}';
  }

  void _set({int? day, int? hour, int? minute}) {
    final c = _cur;
    final d = day == null
        ? DateUtils.dateOnly(c)
        : _today.subtract(Duration(days: _span - day));
    setState(() {
      _cur = DateTime(
        d.year,
        d.month,
        d.day,
        hour ?? c.hour,
        minute ?? c.minute,
      );
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final textStyle = TextStyle(fontSize: 21, color: p.text);
    Widget wheel({
      required int count,
      required int selected,
      required String Function(int) label,
      required ValueChanged<int> onChanged,
      required double width,
    }) => SizedBox(
      width: width,
      child: CupertinoPicker.builder(
        key: ValueKey('$_onTo$width'),
        itemExtent: 36,
        scrollController: FixedExtentScrollController(initialItem: selected),
        selectionOverlay: const SizedBox.shrink(),
        diameterRatio: 1.3,
        squeeze: 1,
        onSelectedItemChanged: onChanged,
        childCount: count,
        itemBuilder: (_, i) => Center(child: Text(label(i), style: textStyle)),
      ),
    );

    return Dialog(
      backgroundColor: p.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.single)
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  for (final to in [false, true])
                    Expanded(
                      child: Material(
                        color: _onTo == to ? p.accent : Colors.transparent,
                        child: InkWell(
                          onTap: () => setState(() => _onTo = to),
                          child: Center(
                            child: Text(
                              to ? 'TO' : 'FROM',
                              style: TextStyle(
                                fontSize: 16,
                                color: _onTo == to ? Colors.white : p.text,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(
                'Select Date',
                style: TextStyle(fontSize: 16, color: p.text),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: SizedBox(
              height: 190,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 36,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        horizontal: BorderSide(color: p.divider),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      wheel(
                        count: _span + 1,
                        selected: _dayIndex(_cur).clamp(0, _span),
                        label: _dayLabel,
                        onChanged: (i) => _set(day: i),
                        width: 150,
                      ),
                      if (!widget.single) ...[
                        wheel(
                          count: 24,
                          selected: _cur.hour,
                          label: (i) => i.toString().padLeft(2, '0'),
                          onChanged: (i) => _set(hour: i),
                          width: 60,
                        ),
                        wheel(
                          count: 60,
                          selected: _cur.minute,
                          label: (i) => i.toString().padLeft(2, '0'),
                          onChanged: (i) => _set(minute: i),
                          width: 60,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: AppPalette.stop),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  if (widget.single) {
                    Navigator.pop(context, DateTimeRange2(_from, _from));
                    return;
                  }
                  if (_to.isBefore(_from)) {
                    setState(() => _error = 'TO must be after FROM');
                    return;
                  }
                  Navigator.pop(context, DateTimeRange2(_from, _to));
                },
                child: const Text(
                  'APPLY',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grey bar with the range centred and a calendar button on the right.
class DateRangeBar extends StatelessWidget {
  const DateRangeBar({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(5, 4, 5, 0),
      child: Material(
        color: p.surface,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 41,
            child: Row(
              children: [
                const SizedBox(width: 34),
                Expanded(
                  child: Center(
                    child: Text(
                      text,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12.5, color: p.text),
                    ),
                  ),
                ),
                Icon(LucideIcons.calendar_clock, size: 26, color: p.accent),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
