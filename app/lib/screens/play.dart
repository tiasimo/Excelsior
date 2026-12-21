import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'character_screen.dart';
import 'comics_screen.dart';
import 'work_screen.dart';

// ---------------------------------------------------------------------------
// Ordine di lettura

void openReadingOrder(BuildContext context, String characterId, String name) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ReadingOrderScreen(characterId: characterId, name: name)));
}

/// Gli albi di un personaggio in ordine di uscita, da spuntare man mano che li leggi.
class ReadingOrderScreen extends StatefulWidget {
  const ReadingOrderScreen({super.key, required this.characterId, required this.name});

  final String characterId;
  final String name;

  @override
  State<ReadingOrderScreen> createState() => _ReadingOrderScreenState();
}

class _ReadingOrderScreenState extends State<ReadingOrderScreen> {
  Future<List<ComicAppearance>>? _future;
  bool _hideRead = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).comicsOf(widget.characterId);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final read = state.readIssues;
    return Scaffold(
      appBar: AppBar(title: Text('DA LEGGERE · ${widget.name.toUpperCase()}', overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<List<ComicAppearance>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data ?? const <ComicAppearance>[];
          if (all.isEmpty) {
            return Center(child: Text('Nessun albo per questo personaggio.', style: TextStyle(color: p.muted)));
          }
          final done = all.where((a) => read.contains(a.issueId)).length;
          final next = all.where((a) => !read.contains(a.issueId)).firstOrNull;
          final shown = _hideRead ? all.where((a) => !read.contains(a.issueId)).toList() : all;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
            itemCount: shown.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('$done SU ${all.length} LETTI', style: headline(20, p.text)),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(value: done / all.length, minHeight: 8, color: p.primary),
                      if (next != null) ...[
                        const SizedBox(height: 10),
                        Text('Prossimo: ${next.label}${next.date.isEmpty ? '' : ' (${next.date})'}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                      Row(children: [
                        Switch(value: _hideRead, onChanged: (v) => setState(() => _hideRead = v)),
                        const Text('Nascondi quelli già letti'),
                      ]),
                    ]),
                  ),
                );
              }
              final a = shown[i - 1];
              final isRead = read.contains(a.issueId);
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(value: isRead, onChanged: (v) => state.setRead(a.issueId, v ?? false)),
                title: Text(a.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: isRead ? TextDecoration.lineThrough : null,
                      color: isRead ? p.muted : p.text,
                    )),
                subtitle: a.date.isEmpty ? null : Text(a.date, style: TextStyle(color: p.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openIssue(context, a.issueId),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Linea del tempo

void openTimeline(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TimelineScreen()));
}

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({super.key});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  Future<List<SeriesSummary>>? _series;
  int _year = 1961;
  CharacterSummary? _filter;
  Future<List<ComicAppearance>>? _filterComics;
  final _years = ScrollController();

  static const _milestones = {
    1939: 'Nasce Timely Comics: Marvel Comics #1',
    1941: 'Esordio di Captain America',
    1961: 'The Fantastic Four #1: inizia la Marvel Age',
    1962: 'Arrivano Spider-Man, Hulk e Thor',
    1963: 'Nascono Avengers e X-Men',
    1975: 'Giant-Size X-Men #1: i nuovi X-Men',
    1984: 'Secret Wars, il primo grande crossover',
    2000: 'Nasce l\'universo Ultimate (Terra-1610)',
    2008: 'Iron Man apre il Marvel Cinematic Universe',
    2012: 'The Avengers al cinema',
    2015: 'Secret Wars e il Battleworld',
    2019: 'Avengers: Endgame chiude la Saga dell\'Infinito',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _series ??= AppScope.of(context).seriesList();
  }

  @override
  void dispose() {
    _years.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final lastYear = DateTime.now().year + 2;
    return Scaffold(
      appBar: AppBar(
        title: const Text('LINEA DEL TEMPO'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final c = await Navigator.of(context).push<CharacterSummary>(MaterialPageRoute(
                builder: (_) => _CharacterPicker(characters: state.characters),
              ));
              if (c != null) {
                setState(() {
                  _filter = c;
                  _filterComics = state.comicsOf(c.id);
                });
              }
            },
            icon: const Icon(Icons.person_search, size: 18),
            label: Text(_filter == null ? 'Filtra' : _filter!.displayName),
          ),
        ],
      ),
      body: Column(children: [
        SizedBox(
          height: 64,
          child: ListView.builder(
            controller: _years,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: lastYear - 1939 + 1,
            itemBuilder: (context, i) {
              final y = 1939 + i;
              final selected = y == _year;
              return GestureDetector(
                onTap: () => setState(() => _year = y),
                child: Container(
                  width: 64,
                  margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? p.primary : p.surface,
                    border: Border.all(color: _milestones.containsKey(y) ? p.accent : p.border, width: 2),
                  ),
                  child: Text('$y', style: headline(17, selected ? p.onPrimary : p.text)),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<SeriesSummary>>(
            future: _series,
            builder: (context, snap) {
              final y = '$_year';
              final works = state.works.where((w) => w.date?.year == _year).toList()
                ..sort((a, b) => a.date!.compareTo(b.date!));
              final started = (snap.data ?? const <SeriesSummary>[]).where((s) => s.from == y).toList()
                ..sort((a, b) => b.score.compareTo(a.score));
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Text('$_year', style: headline(44, p.text)),
                  if (_milestones[_year] != null) Caption(_milestones[_year]!),
                  if (_filter != null)
                    FutureBuilder<List<ComicAppearance>>(
                      future: _filterComics,
                      builder: (context, s) {
                        final mine = (s.data ?? const <ComicAppearance>[]).where((a) => a.date.startsWith(y)).toList();
                        return _block(
                          context,
                          '${_filter!.displayName.toUpperCase()} QUEST\'ANNO · ${mine.length} ALBI',
                          mine.isEmpty
                              ? [Text('Nessun albo in quest\'anno.', style: TextStyle(color: p.muted))]
                              : [
                                  for (final a in mine.take(40))
                                    _row(context, Icons.menu_book, a.label, a.date, () => openIssue(context, a.issueId)),
                                ],
                        );
                      },
                    ),
                  if (works.isNotEmpty)
                    _block(context, 'AL CINEMA E IN TV', [
                      for (final w in works)
                        _row(context, w.isMovie ? Icons.movie_outlined : Icons.tv, w.title, w.kindLabel,
                            () => openWork(context, w.id)),
                    ]),
                  _block(
                    context,
                    'NUOVE TESTATE · ${started.length}',
                    started.isEmpty
                        ? [Text('Nessuna testata iniziata in quest\'anno.', style: TextStyle(color: p.muted))]
                        : [
                            for (final s in started.take(30))
                              _row(context, Icons.auto_stories_outlined, s.label, '${s.count} numeri · ${s.years}',
                                  () => openSeries(context, s.id)),
                          ],
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (_year > 1939)
                      OutlinedButton(onPressed: () => setState(() => _year--), child: Text('← ${_year - 1}')),
                    const Spacer(),
                    if (_year < lastYear)
                      OutlinedButton(onPressed: () => setState(() => _year++), child: Text('${_year + 1} →')),
                  ]),
                ],
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _block(BuildContext context, String title, List<Widget> children) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: headline(17, p.text)),
        const SizedBox(height: 4),
        ...children,
      ]),
    );
  }

  Widget _row(BuildContext context, IconData icon, String title, String sub, VoidCallback onTap) {
    final p = Ink616.of(context).palette;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: p.primary),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: sub.isEmpty ? null : Text(sub, style: TextStyle(fontSize: 12, color: p.muted)),
      onTap: onTap,
    );
  }
}

class _CharacterPicker extends StatefulWidget {
  const _CharacterPicker({required this.characters});

  final List<CharacterSummary> characters;

  @override
  State<_CharacterPicker> createState() => _CharacterPickerState();
}

class _CharacterPickerState extends State<_CharacterPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final items = (q.isEmpty
            ? widget.characters.take(200)
            : widget.characters
                .where((c) => c.display.toLowerCase().contains(q) || c.name.toLowerCase().contains(q))
                .take(200))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Cerca un personaggio…', border: InputBorder.none),
          onChanged: (v) => setState(() => _q = v),
        ),
      ),
      body: ListView.builder(
        itemCount: items.length,
        itemBuilder: (context, i) => ListTile(
          leading: SizedBox(width: 40, height: 40, child: NetImage(items[i].image, label: items[i].displayName)),
          title: Text(items[i].displayName),
          subtitle: Text(items[i].name),
          onTap: () => Navigator.of(context).pop(items[i]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Quiz "Chi è?"

void openQuiz(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const QuizScreen()));
}

class _Question {
  _Question(this.answer, this.options, this.hints);

  final CharacterSummary answer;
  final List<CharacterSummary> options;
  final List<String> hints;
}

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final _rnd = math.Random();
  _Question? _q;
  int _shownHints = 1;
  String? _picked;
  int _streak = 0;
  int _points = 0;
  bool _loading = false;
  String _level = 'famosi';

  List<CharacterSummary> get _pool {
    final all = AppScope.of(context).characters.where((c) => c.image != null).toList()
      ..sort((a, b) => b.score.compareTo(a.score));
    final size = switch (_level) { 'famosi' => 150, 'esperto' => 1500, _ => 600 };
    return all.take(size).toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_q == null && !_loading) {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _next());
    }
  }

  Future<void> _next() async {
    final state = AppScope.of(context);
    final pool = _pool;
    if (pool.length < 4) return;
    setState(() => _loading = true);
    for (var attempt = 0; attempt < 6; attempt++) {
      final answer = pool[_rnd.nextInt(pool.length)];
      final detail = await state.character(answer.id);
      if (detail == null || detail.versions.isEmpty) continue;
      final v = detail.versions.first;
      final hints = <String>[
        if (v.affiliation.isNotEmpty) 'Fa (o ha fatto) parte di: ${v.affiliation.take(2).join(', ')}',
        if (v.first.isNotEmpty) 'Prima apparizione: ${v.first}',
        if (v.creators.isNotEmpty) 'Creato da: ${v.creators}',
        if (v.powersIt.isNotEmpty) 'Un potere: ${v.powersIt.first}',
        ..._bioHints(v.bioIt.isNotEmpty ? v.bioIt : v.bioEn, [detail.name, detail.alias, answer.display, v.realName]),
      ];
      if (hints.length < 2) continue;
      final others = (pool.where((c) => c.id != answer.id).toList()..shuffle(_rnd)).take(3);
      if (!mounted) return;
      setState(() {
        _q = _Question(answer, [answer, ...others]..shuffle(_rnd), hints.take(5).toList());
        _shownHints = 1;
        _picked = null;
        _loading = false;
      });
      return;
    }
    if (mounted) setState(() => _loading = false);
  }

  List<String> _bioHints(String bio, List<String> names) {
    final words = <String>{
      for (final n in names)
        for (final w in n.split(RegExp(r'[\s\-]+')))
          if (w.length > 2) w,
    };
    final sentences = bio.split(RegExp(r'(?<=[.!?])\s+')).where((s) => s.length > 40 && s.length < 260).take(2);
    return [
      for (final s in sentences)
        'Dalla biografia: "${words.fold<String>(s, (acc, w) => acc.replaceAll(RegExp(RegExp.escape(w), caseSensitive: false), '███'))}"',
    ];
  }

  void _pick(CharacterSummary c) {
    final q = _q;
    if (q == null || _picked != null) return;
    final right = c.id == q.answer.id;
    setState(() {
      _picked = c.id;
      if (right) {
        _streak++;
        _points += math.max(1, 6 - _shownHints);
      } else {
        _streak = 0;
      }
    });
    if (right) AppScope.of(context).saveQuizRecord(_streak);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final q = _q;
    final blur = _picked != null ? 0.0 : math.max(0, 22 - (_shownHints - 1) * 6).toDouble();
    return Scaffold(
      appBar: AppBar(title: const Text('CHI È?')),
      body: q == null
          ? Center(child: _loading ? const CircularProgressIndicator() : const Text('Dati non ancora pronti.'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
              children: [
                Row(children: [
                  Text('PUNTI $_points', style: headline(18, p.text)),
                  const Spacer(),
                  Text('SERIE $_streak · RECORD ${state.quizRecord}', style: TextStyle(color: p.muted, fontSize: 12)),
                ]),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'famosi', label: Text('Famosi')),
                    ButtonSegment(value: 'medio', label: Text('Fan')),
                    ButtonSegment(value: 'esperto', label: Text('Esperto')),
                  ],
                  selected: {_level},
                  onSelectionChanged: (s) {
                    setState(() => _level = s.first);
                    _next();
                  },
                ),
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 200,
                    height: 240,
                    decoration: BoxDecoration(
                      border: Border.all(color: p.border, width: 3),
                      boxShadow: [BoxShadow(color: p.primary, offset: const Offset(5, 5))],
                    ),
                    child: ClipRect(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                        child: NetImage(q.answer.image, label: ''),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < _shownHints && i < q.hints.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${i + 1}. ', style: TextStyle(color: p.primary, fontWeight: FontWeight.w800)),
                      Expanded(child: Text(q.hints[i], style: const TextStyle(fontSize: 13.5))),
                    ]),
                  ),
                if (_picked == null && _shownHints < q.hints.length)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _shownHints++),
                      icon: const Icon(Icons.lightbulb_outline),
                      label: const Text('Un altro indizio (meno punti, immagine più nitida)'),
                    ),
                  ),
                const SizedBox(height: 8),
                for (final o in q.options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _option(context, o, q),
                  ),
                if (_picked != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _picked == q.answer.id ? 'Esatto! È ${q.answer.displayName}.' : 'No: era ${q.answer.displayName}.',
                    style: headline(20, _picked == q.answer.id ? p.primary : p.text),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    OutlinedButton(
                      onPressed: () => openCharacter(context, q.answer.id),
                      child: const Text('Leggi la scheda'),
                    ),
                    const Spacer(),
                    FilledButton.icon(onPressed: _next, icon: const Icon(Icons.arrow_forward), label: const Text('Avanti')),
                  ]),
                ],
              ],
            ),
    );
  }

  Widget _option(BuildContext context, CharacterSummary o, _Question q) {
    final p = Ink616.of(context).palette;
    Color? bg;
    if (_picked != null) {
      if (o.id == q.answer.id) {
        bg = Colors.green.withValues(alpha: 0.25);
      } else if (o.id == _picked) {
        bg = Colors.red.withValues(alpha: 0.25);
      }
    }
    return InkWell(
      onTap: () => _pick(o),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: bg ?? p.surface, border: Border.all(color: p.border, width: 2)),
        child: Text(o.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }
}
