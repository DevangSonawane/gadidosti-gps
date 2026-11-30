import 'package:flutter/material.dart';

import '../../core/theme/palette.dart';
import '../../core/widgets/shell_widgets.dart';
import '../../data/reports/reports.dart';

/// Announcement: list of notices, or "No Data" under the bar.
class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: const ShellBar(title: 'Announcement'),
      body: FutureBuilder<List<Announcement>>(
        future: reports.announcements(),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data ?? const <Announcement>[];
          if (items.isEmpty) return const NoDataView(top: true);
          return ListView.separated(
            padding: const EdgeInsets.all(13),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final a = items[i];
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dmy(a.at),
                      style: TextStyle(fontSize: 12, color: p.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    Text(a.body, style: TextStyle(fontSize: 14, color: p.text)),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
