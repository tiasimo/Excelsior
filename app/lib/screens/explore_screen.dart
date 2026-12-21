import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'ask_screen.dart';
import 'links.dart';
import 'lists.dart';
import 'play.dart';
import 'study.dart';

const _sectionIcons = {
  'team': Icons.groups,
  'luogo': Icons.public,
  'oggetto': Icons.diamond_outlined,
  'veicolo': Icons.rocket_launch_outlined,
  'specie': Icons.pets,
  'evento': Icons.bolt,
  'realta': Icons.blur_circular,
  'autore': Icons.edit,
};

/// Indice dell'enciclopedia: una vignetta per sezione.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final light = Theme.of(context).brightness == Brightness.light;

    final tiles = <_Tile>[
      _Tile('PERSONAGGI', '${state.characters.length} schede', Icons.person, () => openCharacters(context), big: true),
      _Tile('FILM E SERIE', '${state.works.length} titoli', Icons.movie_outlined, () => openWorks(context)),
      _Tile('ALBI', 'Testate e numeri', Icons.menu_book, () => openSeriesList(context)),
      _Tile('CHIEDI A EXCELSIOR', 'Fai una domanda sull\'enciclopedia', Icons.forum_outlined, () => openAsk(context)),
      _Tile('APPROFONDIMENTI', 'Storie complete da studiare', Icons.auto_stories,
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyIndexScreen()))),
      _Tile('LINEA DEL TEMPO', 'Anno per anno: albi, film, serie', Icons.timeline, () => openTimeline(context)),
      _Tile('QUIZ: CHI È?', 'Indovina il personaggio dagli indizi', Icons.quiz_outlined, () => openQuiz(context)),
      _Tile('COME SONO COLLEGATI?', 'Trova il legame tra due personaggi', Icons.hub_outlined, () => openConnect(context)),
      for (final SectionInfo s in state.sections)
        _Tile(s.label.toUpperCase(), '${s.count} schede', _sectionIcons[s.key] ?? Icons.article_outlined,
            () => openSection(context, s)),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        Text('ESPLORA', style: headline(32, p.text)),
        const SizedBox(height: 4),
        Text('Tutta l\'enciclopedia, sezione per sezione', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [
            for (var i = 0; i < tiles.length; i++)
              InkWell(
                onTap: tiles[i].onTap,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tiles[i].big ? p.accent : (i.isOdd ? p.surface : p.background),
                    border: Border.all(color: p.border, width: light ? 2.5 : 1.5),
                    boxShadow: light ? [BoxShadow(color: p.border, offset: const Offset(4, 4))] : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(tiles[i].icon, color: tiles[i].big ? p.onAccent : p.primary),
                      const Spacer(),
                      Text(tiles[i].title, style: headline(19, tiles[i].big ? p.onAccent : p.text)),
                      Text(tiles[i].subtitle,
                          style: TextStyle(fontSize: 11.5, color: tiles[i].big ? p.onAccent : p.muted)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Tile {
  const _Tile(this.title, this.subtitle, this.icon, this.onTap, {this.big = false});

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool big;
}
