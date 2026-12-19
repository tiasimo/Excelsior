import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'character_screen.dart';

void openWork(BuildContext context, String workId) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkScreen(workId: workId)));
}

const _sourceLabels = {
  'marvel_studios': 'Marvel Studios',
  'fox': '20th Century Fox',
  'sony': 'Sony Pictures',
  'netflix': 'Netflix',
  'tv': 'Marvel Television',
  'animazione': 'Animazione',
  'altro': 'Altro',
};

class WorkScreen extends StatelessWidget {
  const WorkScreen({super.key, required this.workId});

  final String workId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final work = state.workById(workId);
    if (work == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Opera non trovata')));
    }
    final seen = state.isSeen(work.id);
    final protected = state.isSpoilerProtected(work);
    final next = work.nextEpisode;

    final facts = <(String, String)>[
      ('Tipo', work.kindLabel),
      if (work.date != null) (work.isMovie ? 'Uscita' : 'Prima puntata', shortDate(work.date!)),
      if (work.runtime != null && work.runtime! > 0) ('Durata', '${work.runtime} min'),
      if (work.seasons != null) ('Stagioni', '${work.seasons}'),
      if (work.episodes != null) ('Episodi', '${work.episodes}'),
      ('Produzione', _sourceLabels[work.source] ?? work.source),
      if (work.mcu) ('Universo', 'MCU (Terra-199999)'),
    ];

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 220,
            backgroundColor: p.background,
            foregroundColor: p.text,
            actions: [
              IconButton(
                tooltip: seen ? 'Segna come non visto' : 'Segna come visto',
                onPressed: () => state.toggleSeen(work.id),
                icon: Icon(seen ? Icons.visibility : Icons.visibility_outlined),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: NetImage(work.backdropUrl('w1280'), label: 'Immagine da TMDB'),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
            sliver: SliverList.list(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 100,
                      height: 150,
                      decoration: BoxDecoration(
                        border: Border.all(color: p.border, width: 2),
                        boxShadow: [BoxShadow(color: p.primary, offset: const Offset(4, 4))],
                      ),
                      child: NetImage(work.posterUrl(), label: 'Poster'),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(work.title.toUpperCase(), style: headline(28, p.text)),
                          if (work.originalTitle.isNotEmpty && work.originalTitle != work.title)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(work.originalTitle, style: TextStyle(color: p.muted, fontSize: 13)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: const RoundedRectangleBorder(),
                  ),
                  onPressed: () => state.toggleSeen(work.id),
                  icon: Icon(seen ? Icons.check : Icons.visibility_outlined),
                  label: Text(seen ? 'Visto' : 'Segna come visto',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (protected) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: p.primary, width: 1.5),
                      color: p.primary.withValues(alpha: 0.08),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.shield_outlined, color: p.primary),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Uscita recente: gli spoiler collegati restano nascosti finché non la segni come vista.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.6,
                  children: [
                    for (final f in facts)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: p.surface,
                          border: Border(top: BorderSide(color: p.accent, width: 3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(f.$1, style: TextStyle(fontSize: 11, color: p.muted)),
                            Text(f.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                ),
                if (next != null && next.date != null) ...[
                  const SizedBox(height: 16),
                  Panel(
                    child: Text(
                      'Prossimo episodio: stagione ${next.season}, episodio ${next.episode}'
                      ' · ${shortDate(next.date!)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                if (state.charactersIn(work.id).isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('PERSONAGGI', style: headline(18, p.text)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in state.charactersIn(work.id))
                        ActionChip(
                          label: Text(c.displayName),
                          onPressed: () => openCharacter(context, c.id),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Text('TRAMA', style: headline(18, p.text)),
                const SizedBox(height: 6),
                Text(
                  work.overview.isEmpty ? 'Trama non ancora disponibile.' : work.overview,
                  style: TextStyle(fontSize: 14, height: 1.55, color: p.text),
                ),
                const SizedBox(height: 24),
                Text(
                  'Dati e immagini: TMDB. Questo prodotto usa l\'API di TMDB ma non è approvato o certificato da TMDB.',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
