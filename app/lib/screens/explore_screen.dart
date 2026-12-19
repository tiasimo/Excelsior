import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'character_screen.dart';
import 'work_screen.dart';

enum _Filter { tutti, film, serie, animazione }

const _filterLabels = {
  _Filter.tutti: 'Tutti',
  _Filter.film: 'Film',
  _Filter.serie: 'Serie',
  _Filter.animazione: 'Animazione',
};

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  _Filter _filter = _Filter.tutti;
  bool _onlyMcu = false;
  String _query = '';
  bool _people = false;

  bool _matchesCharacter(CharacterSummary c) {
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return c.name.toLowerCase().contains(q) || c.alias.toLowerCase().contains(q);
  }

  bool _matches(Work w) {
    if (_onlyMcu && !w.mcu) return false;
    switch (_filter) {
      case _Filter.film:
        if (!w.isMovie || w.animated) return false;
      case _Filter.serie:
        if (w.isMovie || w.animated) return false;
      case _Filter.animazione:
        if (!w.animated) return false;
      case _Filter.tutti:
        break;
    }
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return w.title.toLowerCase().contains(q) || w.originalTitle.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final results = state.works.where(_matches).toList().reversed.toList();
    final people = state.characters.where(_matchesCharacter).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          sliver: SliverList.list(
            children: [
              Text('ESPLORA', style: headline(32, p.text)),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Film e serie')),
                  ButtonSegment(value: true, label: Text('Personaggi')),
                ],
                selected: {_people},
                onSelectionChanged: (s) => setState(() => _people = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: _people ? 'Cerca personaggi…' : 'Cerca film e serie…',
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 12),
              if (!_people) Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _Filter.values)
                    ChoiceChip(
                      label: Text(_filterLabels[f]!),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  FilterChip(
                    label: const Text('Solo MCU'),
                    selected: _onlyMcu,
                    onSelected: (v) => setState(() => _onlyMcu = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('${_people ? people.length : results.length} risultati',
                  style: TextStyle(fontSize: 12, color: p.muted)),
            ],
          ),
        ),
        if (_people)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                childAspectRatio: 0.62,
              ),
              itemCount: people.length,
              itemBuilder: (context, i) {
                final c = people[i];
                return InkWell(
                  onTap: () => openCharacter(context, c.id),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: 1,
                        child: Container(
                          decoration: BoxDecoration(border: Border.all(color: p.border, width: 1.5)),
                          child: NetImage(c.image, label: c.displayName),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(c.displayName.toUpperCase(),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: headline(15, p.text)),
                      Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: p.muted)),
                    ],
                  ),
                );
              },
            ),
          )
        else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 10,
              childAspectRatio: 0.52,
            ),
            itemCount: results.length,
            itemBuilder: (context, i) {
              final w = results[i];
              return InkWell(
                onTap: () => openWork(context, w.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 2 / 3,
                      child: Container(
                        decoration: BoxDecoration(border: Border.all(color: p.border, width: 1.5)),
                        child: NetImage(w.posterUrl('w185'), label: w.title),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(w.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2)),
                    Text(w.year ?? '', style: TextStyle(fontSize: 11, color: p.muted)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
