import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'character_screen.dart';
import 'ask_screen.dart';
import 'links.dart';
import 'guides.dart';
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

/// Indice dell'enciclopedia: carosello in evidenza, filtri e strumenti.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;

    final featured = (state.characters.where((c) => c.image != null).toList()
          ..sort((a, b) => b.score.compareTo(a.score)))
        .take(8)
        .toList();

    final shortcuts = <(String, VoidCallback)>[
      ('Tutto', () {}),
      ('Personaggi', () => openCharacters(context)),
      ('Film e serie', () => openWorks(context)),
      ('Albi', () => openSeriesList(context)),
      for (final SectionInfo s in state.sections) (s.label, () => openSection(context, s)),
    ];

    final tools = <_Tile>[
      _Tile('Guide', 'Battleworld, Nove Regni…', Icons.public, () => openGuides(context)),
      _Tile('Chiedi a Excelsior', 'Fai una domanda', Icons.forum_outlined, () => openAsk(context)),
      _Tile('Approfondimenti', 'Storie da studiare', Icons.auto_stories,
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyIndexScreen()))),
      _Tile('Linea del tempo', 'Anno per anno', Icons.timeline, () => openTimeline(context)),
      _Tile('Chi è?', 'Quiz sui personaggi', Icons.quiz_outlined, () => openQuiz(context)),
      _Tile('Come sono collegati?', 'Il legame tra due', Icons.hub_outlined, () => openConnect(context)),
      _Tile('Film e serie', '${state.works.length} titoli', Icons.movie_outlined, () => openWorks(context)),
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        PageHeader(
          title: 'Esplora',
          subtitle: '${_n(state.characters.length)} personaggi · tutta l\'enciclopedia',
          trailing: GlassButton(icon: Icons.forum_outlined, label: 'Chiedi', onTap: () => openAsk(context), size: 60),
        ),
        PillSearch(hint: 'Cerca personaggi', onTap: () => openCharacters(context)),
        PillChips(
          labels: [for (final s in shortcuts) s.$1],
          selected: 0,
          onTap: (i) => shortcuts[i].$2(),
        ),
        StackedCarousel(items: [
          for (var i = 0; i < featured.length; i++)
            CarouselItem(
              kicker: 'In evidenza · ${i + 1}',
              title: featured[i].displayName,
              meta: featured[i].name,
              image: featured[i].image,
              action: 'Apri',
              onOpen: () => openCharacter(context, featured[i].id),
            ),
        ]),
        const SectionTitle('Strumenti'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [for (final t in tools) _tile(context, t, p)],
          ),
        ),
        const SectionTitle('Sezioni'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.45,
            children: [
              _tile(context, _Tile('Personaggi', '${_n(state.characters.length)} schede', Icons.person,
                  () => openCharacters(context)), p),
              _tile(context, _Tile('Albi', 'Testate e numeri', Icons.menu_book, () => openSeriesList(context)), p),
              for (final SectionInfo s in state.sections)
                _tile(
                    context,
                    _Tile(s.label, '${_n(s.count)} schede', _sectionIcons[s.key] ?? Icons.article_outlined,
                        () => openSection(context, s)),
                    p),
            ],
          ),
        ),
      ],
    );
  }

  static String _n(int n) {
    final s = '$n';
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

  Widget _tile(BuildContext context, _Tile t, Palette p) {
    return Material(
      color: glass(p, context),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: t.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.18), shape: BoxShape.circle),
              child: Icon(t.icon, color: p.primary, size: 21),
            ),
            const Spacer(),
            Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: p.text)),
            Text(t.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.muted)),
          ]),
        ),
      ),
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
