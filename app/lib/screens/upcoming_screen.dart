import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'work_screen.dart';

class UpcomingScreen extends StatelessWidget {
  const UpcomingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final items = state.upcoming;
    final now = today();

    return RefreshIndicator(
      onRefresh: state.refresh,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        itemCount: items.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('USCITE', style: headline(32, p.text)),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text('Nessuna uscita in calendario.', style: TextStyle(color: p.muted)),
                    ),
                ],
              ),
            );
          }
          final u = items[i - 1];
          final days = u.date.difference(now).inDays;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => openWork(context, u.workId),
              child: Panel(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Column(
                        children: [
                          Text('${u.date.day}', style: headline(24, p.primary)),
                          Text('${monthShort(u.date)} ${u.date.year % 100}',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(u.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                          Text(u.label, style: TextStyle(fontSize: 12, color: p.muted)),
                        ],
                      ),
                    ),
                    Text(
                      days == 0 ? 'OGGI' : days == 1 ? 'DOMANI' : 'tra $days g',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: p.primary),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
