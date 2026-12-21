import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'ask_screen.dart';
import 'character_screen.dart';
import 'entry_screen.dart';
import 'links.dart';

const deepFolderLabels = {
  'eventi': 'Eventi',
  'luoghi': 'Luoghi',
  'team': 'Team',
  'realta': 'Realtà',
  'personaggi': 'Personaggi',
  'oggetti': 'Oggetti',
  'specie': 'Specie',
  'veicoli': 'Veicoli',
};

void openDeep(BuildContext context, String folder, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudyScreen(folder: folder, id: id)));
}

void openLinked(BuildContext context, String folder, String id) {
  if (folder == 'personaggi') {
    openCharacter(context, id);
  } else {
    openEntry(context, folder, id);
  }
}

/// Pulsante "Approfondisci" da mettere nelle schede che hanno la storia completa.
class DeepButton extends StatelessWidget {
  const DeepButton({super.key, required this.folder, required this.id});

  final String folder;
  final String id;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (!state.hasDeep(folder, id)) return const SizedBox.shrink();
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: InkWell(
        onTap: () => openDeep(context, folder, id),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.accent,
            border: Border.all(color: p.border, width: 2),
            boxShadow: [BoxShadow(color: p.border, offset: const Offset(3, 3))],
          ),
          child: Row(children: [
            Icon(Icons.auto_stories, color: p.onAccent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('APPROFONDISCI', style: headline(17, p.onAccent)),
                Text('La storia completa, capitolo per capitolo, con tutti i collegamenti',
                    style: TextStyle(fontSize: 11.5, color: p.onAccent)),
              ]),
            ),
            Icon(Icons.chevron_right, color: p.onAccent),
          ]),
        ),
      ),
    );
  }
}

/// Lettura "da libro di studio": indice dei capitoli, testo con nomi toccabili, schede collegate.
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.folder, required this.id});

  final String folder;
  final String id;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  Future<DeepArticle?>? _future;
  bool _english = false;
  final List<GlobalKey> _keys = [];
  final List<TapGestureRecognizer> _taps = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).deep(widget.folder, widget.id);
  }

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(
        title: const Text('APPROFONDIMENTO'),
        actions: [
          TextButton(
            onPressed: () => setState(() => _english = !_english),
            child: Text(_english ? 'ITA' : 'ENG'),
          ),
        ],
      ),
      body: FutureBuilder<DeepArticle?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final a = snap.data;
          if (a == null) {
            return Center(child: Text('Approfondimento non disponibile.', style: TextStyle(color: p.muted)));
          }
          for (final t in _taps) {
            t.dispose();
          }
          _taps.clear();
          while (_keys.length < a.chapters.length) {
            _keys.add(GlobalKey());
          }
          final targets = <String, VoidCallback>{
            for (final l in a.links)
              if (l.label.length >= 3) l.label: () => openLinked(context, l.folder, l.id),
          };
          final seen = <String>{};
          final style = TextStyle(fontSize: 15, height: 1.6, color: p.text);
          final percent = a.translatedPercent;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Caption(deepFolderLabels[widget.folder] ?? 'Scheda'),
                const SizedBox(height: 10),
                Text(a.title.toUpperCase(), style: headline(32, p.text)),
                const SizedBox(height: 4),
                Text(
                  '${a.chapters.length} capitoli · ${a.links.length} schede collegate'
                  '${percent < 100 ? ' · tradotto al $percent%' : ''}',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
                if (a.chapters.length > 2) ...[
                  const SizedBox(height: 14),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('INDICE', style: headline(16, p.text)),
                        const SizedBox(height: 4),
                        for (var i = 0; i < a.chapters.length; i++)
                          InkWell(
                            onTap: () {
                              final ctx = _keys[i].currentContext;
                              if (ctx != null) {
                                Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350));
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(children: [
                                Text('${i + 1}. ', style: TextStyle(color: p.primary, fontWeight: FontWeight.w700)),
                                Expanded(
                                  child: Text(
                                    _chapterTitle(a.chapters[i], i),
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                for (var i = 0; i < a.chapters.length; i++) ...[
                  const SizedBox(height: 20),
                  Container(
                    key: _keys[i],
                    padding: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.primary, width: 3))),
                    child: Text(_chapterTitle(a.chapters[i], i).toUpperCase(), style: headline(20, p.text)),
                  ),
                  const SizedBox(height: 8),
                  for (final para in a.chapters[i].paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _paragraph(para, targets, seen, style, p),
                    ),
                ],
                if (a.links.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('COLLEGATI IN QUESTA STORIA', style: headline(18, p.text)),
                  const SizedBox(height: 8),
                  for (final group in _grouped(a.links).entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      child: Text((deepFolderLabels[group.key] ?? group.key).toUpperCase(),
                          style: TextStyle(fontSize: 11.5, letterSpacing: 1, color: p.muted)),
                    ),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final l in group.value)
                        ActionChip(
                          label: Text(l.label, style: const TextStyle(fontSize: 12)),
                          onPressed: () => openLinked(context, l.folder, l.id),
                        ),
                    ]),
                  ],
                ],
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => openAsk(context, question: 'Spiegami ${a.title} in modo semplice: cosa devo sapere?'),
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Non è chiaro? Chiedi a Excelsior'),
                ),
                const SizedBox(height: 24),
                Text('Testo: Marvel Database (Fandom), CC BY-SA. Traduzione automatica.',
                    style: TextStyle(fontSize: 11, color: p.muted)),
              ],
            ),
          );
        },
      ),
    );
  }

  String _chapterTitle(DeepChapter c, int i) {
    final t = _english ? c.titleEn : c.title;
    return t.isNotEmpty ? t : (i == 0 ? (_english ? 'Overview' : 'Introduzione') : 'Capitolo ${i + 1}');
  }

  Widget _paragraph((String, String) para, Map<String, VoidCallback> targets, Set<String> seen, TextStyle style,
      Palette p) {
    final useIt = !_english && para.$2.isNotEmpty;
    final text = useIt ? para.$2 : para.$1;
    final spans = linkSpans(text, targets, p, _taps, seen: seen);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text.rich(TextSpan(style: style, children: spans)),
      if (!_english && para.$2.isEmpty)
        Text('in inglese: traduzione in arrivo', style: TextStyle(fontSize: 10.5, color: p.muted)),
    ]);
  }

  Map<String, List<DeepLink>> _grouped(List<DeepLink> links) {
    final out = <String, List<DeepLink>>{};
    for (final l in links) {
      out.putIfAbsent(l.folder, () => []).add(l);
    }
    return out;
  }
}

/// Elenco di tutti gli approfondimenti, per sezione (il "libro di studio").
class StudyIndexScreen extends StatelessWidget {
  const StudyIndexScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final folders = deepFolderLabels.keys.where((f) => (state.deepIndex[f]?.isNotEmpty ?? false)).toList();
    return DefaultTabController(
      length: folders.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('APPROFONDIMENTI'),
          bottom: folders.isEmpty
              ? null
              : TabBar(isScrollable: true, tabs: [for (final f in folders) Tab(text: deepFolderLabels[f])]),
        ),
        body: folders.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Gli approfondimenti arrivano con il prossimo aggiornamento dei dati.',
                      textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                ),
              )
            : TabBarView(children: [for (final f in folders) _DeepList(folder: f)]),
      ),
    );
  }
}

class _DeepList extends StatefulWidget {
  const _DeepList({required this.folder});

  final String folder;

  @override
  State<_DeepList> createState() => _DeepListState();
}

class _DeepListState extends State<_DeepList> {
  Future<List<(String, String, String?)>>? _future;
  String _query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<List<(String, String, String?)>> _load() async {
    final state = AppScope.of(context);
    final ids = state.deepIndex[widget.folder] ?? const <String>{};
    if (widget.folder == 'personaggi') {
      return [
        for (final id in ids)
          if (state.characterById(id) != null)
            (id, state.characterById(id)!.displayName, state.characterById(id)!.image),
      ];
    }
    final index = await state.sectionIndex(widget.folder);
    return [
      for (final e in index)
        if (ids.contains(e.id)) (e.id, e.title, e.image),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return FutureBuilder<List<(String, String, String?)>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final q = _query.toLowerCase();
        final items = (snap.data ?? const []).where((x) => q.isEmpty || x.$2.toLowerCase().contains(q)).toList();
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          itemCount: items.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cerca…'),
                  onChanged: (v) => setState(() => _query = v),
                ),
              );
            }
            final x = items[i - 1];
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: SizedBox(width: 44, height: 44, child: NetImage(x.$3, label: x.$2)),
              title: Text(x.$2, style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: Icon(Icons.auto_stories, color: p.primary, size: 20),
              onTap: () => openDeep(context, widget.folder, x.$1),
            );
          },
        );
      },
    );
  }
}
