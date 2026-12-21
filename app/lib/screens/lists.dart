import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'character_screen.dart';
import 'comics_screen.dart';
import 'entry_screen.dart';
import 'work_screen.dart';

/// Elenco con ricerca, pensato per decine di migliaia di voci (griglia pigra).
class SearchListScreen<T> extends StatefulWidget {
  const SearchListScreen({
    super.key,
    required this.title,
    required this.load,
    required this.matches,
    required this.tile,
    this.columns = 3,
    this.aspect = 0.62,
    this.hint = 'Cerca…',
  });

  final String title;
  final Future<List<T>> Function() load;
  final bool Function(T item, String query) matches;
  final Widget Function(BuildContext context, T item) tile;
  final int columns;
  final double aspect;
  final String hint;

  @override
  State<SearchListScreen<T>> createState() => _SearchListScreenState<T>();
}

class _SearchListScreenState<T> extends State<SearchListScreen<T>> {
  late Future<List<T>> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = widget.load();
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title.toUpperCase())),
      body: FutureBuilder<List<T>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data ?? const [];
          final q = _query.toLowerCase();
          final items = q.isEmpty ? all : all.where((x) => widget.matches(x, q)).toList();
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: widget.hint),
                      onChanged: (v) => setState(() => _query = v.trim()),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      all.isEmpty ? 'Nessun dato ancora: avvia "Aggiorna dati" su GitHub.' : '${items.length} voci',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: widget.columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 10,
                    childAspectRatio: widget.aspect,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) => widget.tile(context, items[i]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Widget _imageTile(BuildContext context, {
  required String? image,
  required String title,
  required String subtitle,
  required VoidCallback onTap,
  double aspect = 1,
}) {
  final p = Ink616.of(context).palette;
  return InkWell(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: aspect,
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: p.border, width: 1.5)),
            child: NetImage(image, label: title),
          ),
        ),
        const SizedBox(height: 6),
        Text(title.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: headline(14.5, p.text)),
        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.muted)),
      ],
    ),
  );
}

void openCharacters(BuildContext context) {
  final state = AppScope.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => SearchListScreen<CharacterSummary>(
      title: 'Personaggi',
      hint: 'Cerca per nome o alias…',
      load: () async => state.characters,
      matches: (c, q) => c.display.toLowerCase().contains(q) || c.name.toLowerCase().contains(q),
      tile: (context, c) => _imageTile(
        context,
        image: c.image,
        title: c.displayName,
        subtitle: c.name,
        onTap: () => openCharacter(context, c.id),
      ),
    ),
  ));
}

void openSection(BuildContext context, SectionInfo section) {
  final state = AppScope.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => SearchListScreen<EntrySummary>(
      title: section.label,
      hint: 'Cerca in ${section.label.toLowerCase()}…',
      load: () => state.sectionIndex(section.folder),
      matches: (e, q) => e.title.toLowerCase().contains(q),
      tile: (context, e) => _imageTile(
        context,
        image: e.image,
        title: e.title,
        subtitle: e.reality,
        onTap: () => openEntry(context, section.folder, e.id),
      ),
    ),
  ));
}

void openSeriesList(BuildContext context) {
  final state = AppScope.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => SearchListScreen<SeriesSummary>(
      title: 'Albi',
      hint: 'Cerca una testata…',
      load: state.seriesList,
      matches: (s, q) => s.title.toLowerCase().contains(q),
      aspect: 0.5,
      tile: (context, s) => _imageTile(
        context,
        image: s.image,
        title: s.label,
        subtitle: '${s.years} · ${s.count} numeri',
        aspect: 2 / 3,
        onTap: () => openSeries(context, s.id),
      ),
    ),
  ));
}

enum _Filter { tutti, film, serie, animazione }

const _filterLabels = {
  _Filter.tutti: 'Tutti',
  _Filter.film: 'Film',
  _Filter.serie: 'Serie',
  _Filter.animazione: 'Animazione',
};

void openWorks(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WorksScreen()));
}

class WorksScreen extends StatefulWidget {
  const WorksScreen({super.key});

  @override
  State<WorksScreen> createState() => _WorksScreenState();
}

class _WorksScreenState extends State<WorksScreen> {
  _Filter _filter = _Filter.tutti;
  bool _onlyMcu = false;
  String _query = '';
  bool _selecting = false;
  final Set<String> _selected = {};

  void _close() => setState(() {
        _selecting = false;
        _selected.clear();
      });

  Future<void> _apply(AppState state, bool value) async {
    final n = _selected.length;
    await state.setSeenMany(_selected, value);
    if (!mounted) return;
    _close();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value ? '$n titoli segnati come visti' : '$n titoli tolti dai visti')),
    );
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
    final seen = state.seen;
    return Scaffold(
      appBar: AppBar(
        title: Text(_selecting ? 'SELEZIONA' : 'FILM E SERIE'),
        actions: [
          if (_selecting)
            TextButton(
              onPressed: () => setState(() => _selected.addAll(results.map((w) => w.id))),
              child: const Text('Tutti'),
            )
          else
            IconButton(
              tooltip: 'Seleziona più titoli',
              icon: const Icon(Icons.checklist),
              onPressed: () => setState(() => _selecting = true),
            ),
        ],
      ),
      body: Stack(children: [
        CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
            sliver: SliverList.list(
              children: [
                TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cerca film e serie…'),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
                const SizedBox(height: 12),
                Wrap(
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
                Text('${results.length} risultati', style: TextStyle(fontSize: 12, color: p.muted)),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(18, 4, 18, _selecting ? 150 : 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                childAspectRatio: 0.5,
              ),
              itemCount: results.length,
              itemBuilder: (context, i) {
                final w = results[i];
                final picked = _selected.contains(w.id);
                void toggle() => setState(() {
                      _selecting = true;
                      picked ? _selected.remove(w.id) : _selected.add(w.id);
                    });
                return GestureDetector(
                  onLongPress: toggle,
                  child: Stack(children: [
                    Positioned.fill(
                      child: _imageTile(
                        context,
                        image: w.posterUrl('w185'),
                        title: w.title,
                        subtitle: w.year ?? '',
                        aspect: 2 / 3,
                        onTap: _selecting ? toggle : () => openWork(context, w.id),
                      ),
                    ),
                    if (_selecting || seen.contains(w.id))
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IgnorePointer(
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: picked || (!_selecting && seen.contains(w.id))
                                  ? p.primary
                                  : Colors.black.withValues(alpha: 0.45),
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: picked || (!_selecting && seen.contains(w.id))
                                ? Icon(Icons.check, size: 15, color: p.onPrimary)
                                : null,
                          ),
                        ),
                      ),
                  ]),
                );
              },
            ),
          ),
        ],
      ),
        if (_selecting)
          Positioned(
            left: 14,
            right: 14,
            bottom: 16,
            child: SafeArea(
              top: false,
              child: SelectionBar(
                count: _selected.length,
                onClose: _close,
                onSeen: () => _apply(state, true),
                onUnseen: () => _apply(state, false),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Apre l'elenco dei personaggi e restituisce quello scelto.
Future<CharacterSummary?> pickCharacter(BuildContext context) {
  final state = AppScope.of(context);
  return Navigator.of(context).push<CharacterSummary>(MaterialPageRoute(
    builder: (_) => SearchListScreen<CharacterSummary>(
      title: 'Scegli un personaggio',
      hint: 'Cerca per nome o alias…',
      load: () async => state.characters,
      matches: (c, q) => c.display.toLowerCase().contains(q) || c.name.toLowerCase().contains(q),
      tile: (context, c) => _imageTile(
        context,
        image: c.image,
        title: c.displayName,
        subtitle: c.name,
        onTap: () => Navigator.of(context).pop(c),
      ),
    ),
  ));
}
