import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'ask_screen.dart';
import 'lists.dart';
import 'profile_screen.dart';
import 'work_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Uscita in evidenza: l'ultimo film arrivato negli ultimi 60 giorni,
  /// altrimenti il prossimo in arrivo.
  Work? _featured(AppState state) {
    final now = today();
    Work? best;
    for (final w in state.works) {
      final d = w.date;
      if (!w.isMovie || d == null || d.isAfter(now)) continue;
      if (now.difference(d).inDays > 60) continue;
      if (best == null || d.isAfter(best.date!) || (d == best.date && w.mcu)) best = w;
    }
    if (best != null) return best;
    for (final u in state.upcoming) {
      final w = state.workById(u.workId);
      if (w != null && w.isMovie) return w;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ink = Ink616.of(context);
    final p = ink.palette;
    final featured = _featured(state);
    final countdown = ink.theme?.countdown;
    final upcoming = state.upcoming.take(5).toList();

    final carousel = <CarouselItem>[];
    final seen = <String>{};
    void addWork(Work w, String kicker) {
      if (!seen.add(w.id)) return;
      carousel.add(CarouselItem(
        kicker: kicker,
        title: w.title,
        meta: [w.kindLabel, if (w.date != null) shortDate(w.date!), if (w.mcu) 'MCU'].join(' · '),
        description: w.overview,
        image: w.posterUrl('w500'),
        action: 'Scheda',
        onOpen: () => openWork(context, w.id),
      ));
    }

    if (featured != null) addWork(featured, ink.theme?.caption.isNotEmpty == true ? ink.theme!.caption : 'In evidenza');
    for (final u in state.upcoming.take(8)) {
      final w = state.workById(u.workId);
      if (w != null) addWork(w, 'In arrivo · ${shortDate(u.date)}');
    }

    return RefreshIndicator(
      onRefresh: state.refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          PageHeader(
            title: 'Excelsior',
            subtitle: ink.theme != null ? 'Tema ${ink.theme!.name}' : 'L\'universo Marvel, una scheda alla volta',
            trailing: GlassButton(icon: Icons.search, onTap: () => openCharacters(context), size: 60),
          ),
          if (state.updateAvailable && state.latestRelease != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Material(
                color: p.primary,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => openApkDownload(context, state.latestRelease!.apkUrl),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    child: Row(children: [
                      Icon(Icons.system_update, color: p.onPrimary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text('Nuova versione ${state.latestRelease!.name}: tocca per scaricarla',
                            style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          PillSearch(hint: 'Chiedi a Excelsior…', onTap: () => openAsk(context)),
          if (state.loading && state.works.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Panel(child: Text(state.error!, style: TextStyle(color: p.text))),
            ),
          StackedCarousel(items: carousel),
          if (countdown != null && countdown.date.isAfter(today()))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: _CountdownBox(countdown: countdown),
            ),
          if (upcoming.isNotEmpty) ...[
            const SectionTitle('In arrivo'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [for (final u in upcoming) _UpcomingRow(item: u)]),
            ),
          ],
        ],
      ),
    );
  }
}

class _CountdownBox extends StatelessWidget {
  const _CountdownBox({required this.countdown});

  final Countdown countdown;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final days = countdown.date.difference(today()).inDays;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          colors: [p.primary.withValues(alpha: 0.85), p.primary.withValues(alpha: 0.35)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(countdown.label,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.onPrimary)),
                const SizedBox(height: 2),
                Text(shortDate(countdown.date), style: TextStyle(fontSize: 13, color: p.onPrimary.withValues(alpha: 0.8))),
              ],
            ),
          ),
          Text('$days', style: display(44, p.onPrimary)),
          const SizedBox(width: 6),
          Text('giorni', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.onPrimary)),
        ],
      ),
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  const _UpcomingRow({required this.item});

  final UpcomingItem item;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final w = AppScope.of(context).workById(item.workId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openWork(context, item.workId),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 62, height: 88, child: NetImage(w?.posterUrl('w185'), label: item.title)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${item.date.day} ${monthShort(item.date)} ${item.date.year}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.primary)),
                  const SizedBox(height: 3),
                  Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text(item.label, style: TextStyle(fontSize: 13, color: p.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: p.muted),
          ],
        ),
      ),
    );
  }
}
