import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'ask_screen.dart';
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

    return RefreshIndicator(
      onRefresh: state.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Row(
            children: [
              const Logo(),
              const Spacer(),
              if (ink.theme != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(border: Border.all(color: p.primary, width: 1.5)),
                  child: Text(
                    'TEMA ${ink.theme!.name.toUpperCase()}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.primary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (state.updateAvailable && state.latestRelease != null) ...[
            InkWell(
              onTap: () => openApkDownload(context, state.latestRelease!.apkUrl),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                color: p.primary,
                child: Row(
                  children: [
                    Icon(Icons.system_update, color: p.onPrimary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Nuova versione ${state.latestRelease!.name}: tocca per scaricarla',
                          style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          InkWell(
            onTap: () => openAsk(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(color: p.surface, border: Border.all(color: p.border, width: 2)),
              child: Row(children: [
                Icon(Icons.forum_outlined, color: p.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Chiedi a Excelsior… (es. "Cos\'è il Battleworld?")',
                      style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                ),
                Icon(Icons.arrow_forward, color: p.primary),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (state.loading && state.works.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (state.error != null) ...[
            Panel(child: Text(state.error!, style: TextStyle(color: p.text))),
            const SizedBox(height: 16),
          ],
          if (featured != null) ...[
            _Hero(work: featured, caption: ink.theme?.caption ?? ''),
            const SizedBox(height: 16),
          ],
          if (countdown != null && countdown.date.isAfter(today())) ...[
            _CountdownBox(countdown: countdown),
            const SizedBox(height: 20),
          ],
          if (upcoming.isNotEmpty) ...[
            Text('IN ARRIVO', style: headline(20, p.text)),
            const SizedBox(height: 8),
            for (final u in upcoming) _UpcomingRow(item: u),
          ],
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.work, required this.caption});

  final Work work;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final seen = state.isSeen(work.id);
    final released = work.date != null && !work.date!.isAfter(today());

    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                NetImage(work.backdropUrl(), label: 'Immagine da TMDB'),
                if (caption.isNotEmpty)
                  Positioned(left: 12, top: 12, child: Caption(caption)),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.primary, width: 3))),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(work.title.toUpperCase(), style: headline(28, p.text)),
                const SizedBox(height: 4),
                Text(
                  work.date == null
                      ? work.kindLabel
                      : '${released ? 'Uscito il' : 'In arrivo il'} ${shortDate(work.date!)}'
                          '${state.isSpoilerProtected(work) ? ' · spoiler protetti' : ''}',
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (released)
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            shape: const RoundedRectangleBorder(),
                          ),
                          onPressed: () => state.toggleSeen(work.id),
                          child: Text(seen ? 'Visto ✓' : 'L\'ho visto: sblocca',
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    if (released) const SizedBox(width: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(96, 46),
                        shape: const RoundedRectangleBorder(),
                        side: BorderSide(color: p.border, width: 1.5),
                        foregroundColor: p.text,
                      ),
                      onPressed: () => openWork(context, work.id),
                      child: const Text('Scheda', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
    final light = Theme.of(context).brightness == Brightness.light;
    final bg = light ? p.accent : Color.alphaBlend(p.primary.withValues(alpha: 0.35), p.surface);
    final fg = light ? p.onAccent : p.text;
    return Container(
      height: 92,
      decoration: BoxDecoration(
        color: bg,
        border: light ? Border.all(color: p.border, width: 2.5) : null,
      ),
      child: CustomPaint(
        painter: KracklePainter(Colors.black.withValues(alpha: light ? 0.85 : 0.6)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(countdown.label,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: fg)),
                    Text(shortDate(countdown.date), style: TextStyle(fontSize: 12, color: fg)),
                  ],
                ),
              ),
              Text(
                '$days',
                style: headline(44, Colors.white).copyWith(
                  shadows: const [Shadow(color: Colors.black, offset: Offset(3, 3))],
                ),
              ),
              const SizedBox(width: 4),
              Text('GIORNI', style: headline(18, Colors.white).copyWith(
                shadows: const [Shadow(color: Colors.black, offset: Offset(2, 2))],
              )),
            ],
          ),
        ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => openWork(context, item.workId),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(left: BorderSide(color: p.accent, width: 4)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                child: Column(
                  children: [
                    Text('${item.date.day}', style: headline(22, p.text)),
                    Text(monthShort(item.date),
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    Text(item.label, style: TextStyle(fontSize: 12, color: p.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
