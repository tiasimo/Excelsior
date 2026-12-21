import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'ask_screen.dart';
import 'work_screen.dart';

/// Mappa dei collegamenti MCU: linea del tempo dei titoli, frecce spiegate, domande che si sbloccano.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  Future<List<MapNode>>? _future;
  int _filter = 0; // 0 tutto, 1 infinito, 2 multiverso, 3 solo visti
  bool _selecting = false;
  final Set<String> _selected = {};

  void _toggle(String id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).mapNodes();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final seen = state.seen;
    return FutureBuilder<List<MapNode>>(
      future: _future,
      builder: (context, snap) {
        final all = snap.data ?? const <MapNode>[];
        final released = all.where((n) => n.released).toList();
        final seenCount = released.where((n) => seen.contains(n.id)).length;
        final byId = {for (final n in all) n.id: n};
        final shown = all.where((n) {
          return switch (_filter) {
            1 => n.saga == 'infinito',
            2 => n.saga == 'multiverso',
            3 => seen.contains(n.id),
            _ => true,
          };
        }).toList();
        final list = RefreshIndicator(
          onRefresh: () async {
            await state.refresh();
            if (mounted) setState(() => _future = state.mapNodes());
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              PageHeader(
                title: 'Mappa',
                subtitle: all.isEmpty
                    ? 'Come si collegano film e serie'
                    : 'MCU · $seenCount su ${released.length} visti',
                trailing: GlassButton(
                  icon: _selecting ? Icons.close : Icons.checklist,
                  label: _selecting ? null : 'Seleziona',
                  onTap: () => _selecting ? _close() : setState(() => _selecting = true),
                  size: 56,
                ),
              ),
              PillChips(
                labels: const ['Tutto', 'Saga dell\'Infinito', 'Saga del Multiverso', 'Solo visti'],
                selected: _filter,
                onTap: (i) => setState(() => _filter = i),
              ),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (all.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('La mappa arriva con il prossimo aggiornamento dei dati.', style: TextStyle(color: p.muted)),
                )
              else ...[
                if (released.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: seenCount / released.length,
                        minHeight: 6,
                        color: p.primary,
                        backgroundColor: glass(p, context),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                for (var i = 0; i < shown.length; i++) ...[
                  if (i == 0 || shown[i - 1].saga != shown[i].saga)
                    SectionTitle(shown[i].saga == 'infinito' ? 'Saga dell\'Infinito' : 'Saga del Multiverso'),
                  _TimelineNode(
                    node: shown[i],
                    byId: byId,
                    seen: seen,
                    last: i == shown.length - 1,
                    selecting: _selecting,
                    selected: _selected.contains(shown[i].id),
                    onSelect: () {
                      if (!_selecting) setState(() => _selecting = true);
                      _toggle(shown[i].id);
                    },
                  ),
                ],
                if (_selecting) const SizedBox(height: 130),
              ],
            ],
          ),
        );
        return Stack(children: [
          list,
          if (_selecting)
            Positioned(
              left: 14,
              right: 14,
              bottom: 104,
              child: SelectionBar(
                count: _selected.length,
                onClose: _close,
                onSeen: () => _apply(state, true),
                onUnseen: () => _apply(state, false),
                extraLabel: 'Anche i precedenti',
                onExtra: () {
                  // tutto cio' che e' uscito prima dell'ultimo titolo scelto
                  final dates = [for (final n in all) if (_selected.contains(n.id) && n.date != null) n.date!];
                  if (dates.isEmpty) return;
                  final last = dates.reduce((a, b) => a.isAfter(b) ? a : b);
                  setState(() {
                    for (final n in all) {
                      if (n.released && n.date != null && !n.date!.isAfter(last)) _selected.add(n.id);
                    }
                  });
                },
              ),
            ),
        ]);
      },
    );
  }
}

class _TimelineNode extends StatelessWidget {
  const _TimelineNode({
    required this.node,
    required this.byId,
    required this.seen,
    required this.last,
    required this.selecting,
    required this.selected,
    required this.onSelect,
  });

  final MapNode node;
  final Map<String, MapNode> byId;
  final Set<String> seen;
  final bool last;
  final bool selecting;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final isSeen = seen.contains(node.id);
    final future = !node.released;
    final dotColor = isSeen ? p.primary : Colors.transparent;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: 20),
          SizedBox(
            width: 22,
            child: Column(children: [
              const SizedBox(height: 18),
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: isSeen ? p.primary : p.muted, width: 2),
                ),
              ),
              if (!last) Expanded(child: Container(width: 2, color: p.muted.withValues(alpha: 0.25))),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 20, bottom: 12),
              child: Material(
                color: selected
                    ? p.primary.withValues(alpha: 0.18)
                    : (isSeen ? glass(p, context) : Colors.transparent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: selected
                      ? BorderSide(color: p.primary, width: 2)
                      : (isSeen ? BorderSide.none : BorderSide(color: p.muted.withValues(alpha: 0.35), width: 1.2)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onLongPress: node.released ? onSelect : null,
                  onTap: selecting
                      ? (node.released ? onSelect : null)
                      : () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => MapNodeScreen(nodeId: node.id))),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 46,
                          height: 66,
                          child: Opacity(
                            opacity: isSeen || future ? 1 : 0.55,
                            child: NetImage(node.posterUrl('w185'), label: ''),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(
                              '${node.date?.year ?? ''} · ${node.isMovie ? 'film' : 'serie'}',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: isSeen ? p.primary : p.muted),
                            ),
                            const Spacer(),
                            if (selecting && node.released)
                              Icon(selected ? Icons.check_box : Icons.check_box_outline_blank,
                                  size: 20, color: selected ? p.primary : p.muted)
                            else
                              Icon(
                                future ? Icons.schedule : (isSeen ? Icons.check_circle : Icons.lock_outline),
                                size: 16,
                                color: isSeen ? p.primary : p.muted,
                              ),
                          ]),
                          const SizedBox(height: 2),
                          Text(node.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                          if (node.links.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 4, children: [
                              for (final l in node.links.take(3))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: p.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '← ${byId[l.from]?.title ?? ''}${l.word.isNotEmpty ? ' · ${l.word}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: p.text),
                                  ),
                                ),
                            ]),
                          ],
                          if (node.questions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '${node.questions.length} domande chiave · '
                                '${node.questions.where((q) => q.needs.every(seen.contains)).length} sbloccate',
                                style: TextStyle(fontSize: 11.5, color: p.muted),
                              ),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spiegazione di un titolo: completa se l'hai visto, senza spoiler se no.
class MapNodeScreen extends StatefulWidget {
  const MapNodeScreen({super.key, required this.nodeId});

  final String nodeId;

  @override
  State<MapNodeScreen> createState() => _MapNodeScreenState();
}

class _MapNodeScreenState extends State<MapNodeScreen> {
  bool _reveal = false;
  final Set<int> _revealedQuestions = {};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<List<MapNode>>(
        future: state.mapNodes(),
        builder: (context, snap) {
          final nodes = snap.data ?? const <MapNode>[];
          final byId = {for (final n in nodes) n.id: n};
          final n = byId[widget.nodeId];
          if (n == null) return const Center(child: CircularProgressIndicator());
          final seen = state.seen;
          final isSeen = seen.contains(n.id);
          final open = isSeen || _reveal;
          final before = [for (final l in n.links) if (byId[l.from] != null) byId[l.from]!];
          final after = [
            for (final m in nodes)
              if (m.links.any((l) => l.from == n.id)) m,
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(width: 92, height: 132, child: NetImage(n.posterUrl(), label: n.title)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      '${n.isMovie ? 'Film' : 'Serie'} · ${n.date?.year ?? ''} · '
                      '${n.saga == 'infinito' ? 'Saga dell\'Infinito' : 'Saga del Multiverso'}',
                      style: TextStyle(color: p.primary, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(n.title, style: display(26, p.text)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              if (n.released)
                Row(children: [
                  Expanded(
                    child: isSeen
                        ? OutlinedButton.icon(
                            onPressed: () => state.toggleSeen(n.id),
                            icon: Icon(Icons.check_circle, color: p.primary),
                            label: const Text('Visto · conta nella mappa'),
                          )
                        : FilledButton.icon(
                            onPressed: () => state.toggleSeen(n.id),
                            icon: const Icon(Icons.check),
                            label: const Text('L\'ho visto'),
                          ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Scheda del titolo',
                    onPressed: () => openWork(context, n.id),
                    icon: const Icon(Icons.info_outline),
                  ),
                ])
              else
                Text('In arrivo il ${n.date == null ? '' : shortDate(n.date!)}',
                    style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
              _section(context, 'In breve', [
                Text(n.premise.isEmpty ? 'Premessa non ancora disponibile.' : n.premise,
                    style: TextStyle(fontSize: 14, height: 1.5, color: p.text)),
              ]),
              if (!open && n.released) ...[
                _section(context, 'Da vedere prima', [
                  if (before.isEmpty)
                    Text('Nessun titolo collegato indicato per ora.', style: TextStyle(color: p.muted, fontSize: 13)),
                  for (final b in before)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: seen.contains(b.id),
                      onChanged: (_) => state.toggleSeen(b.id),
                      title: Text(b.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${b.date?.year ?? ''}'),
                    ),
                ]),
                const SizedBox(height: 8),
                Panel(
                  child: Row(children: [
                    Icon(Icons.lock_outline, color: p.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Riassunto e domande sono nascosti finché non lo segni come visto.',
                          style: TextStyle(color: p.muted, fontSize: 13)),
                    ),
                  ]),
                ),
                TextButton(onPressed: () => setState(() => _reveal = true), child: const Text('Mostra comunque (spoiler)')),
              ],
              if (open) ...[
                if (n.summary.isNotEmpty)
                  _section(context, 'Cosa succede', [
                    Text(n.summary, style: TextStyle(fontSize: 14, height: 1.55, color: p.text)),
                  ]),
                if (n.questions.isNotEmpty)
                  _section(context, 'Domande chiave', [
                    for (var i = 0; i < n.questions.length; i++)
                      _question(context, n.questions[i], i, seen, byId, state),
                  ]),
                if (!n.explained)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'Le spiegazioni di questo titolo arrivano con il prossimo lotto per Gemini Pro. '
                      'Intanto puoi chiedere a Excelsior.',
                      style: TextStyle(color: p.muted, fontSize: 13),
                    ),
                  ),
              ],
              if (n.links.isNotEmpty)
                _section(context, 'Arriva da', [
                  for (final l in n.links)
                    if (byId[l.from] != null) _link(context, byId[l.from]!, l, open && seen.contains(l.from)),
                ]),
              if (after.isNotEmpty)
                _section(context, 'Porta a', [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final a in after)
                      ActionChip(
                        avatar: Icon(seen.contains(a.id) ? Icons.check_circle : Icons.arrow_forward,
                            size: 16, color: p.primary),
                        label: Text(a.title),
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute<void>(builder: (_) => MapNodeScreen(nodeId: a.id))),
                      ),
                  ]),
                ]),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => openAsk(context,
                    question: isSeen
                        ? 'Spiegami i collegamenti di ${n.title} con gli altri film e serie MCU'
                        : 'Cosa devo aver visto prima di ${n.title}? Niente spoiler.'),
                icon: const Icon(Icons.forum_outlined),
                label: const Text('Altre domande? Chiedi a Excelsior'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: display(20, p.text)),
        const SizedBox(height: 8),
        ...children,
      ]),
    );
  }

  Widget _question(BuildContext context, MapQuestion q, int i, Set<String> seen, Map<String, MapNode> byId,
      AppState state) {
    final p = Ink616.of(context).palette;
    final missing = q.needs.where((id) => !seen.contains(id)).toList();
    final unlocked = missing.isEmpty || _revealedQuestions.contains(i);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(q.question,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: unlocked ? p.text : p.muted)),
          const SizedBox(height: 8),
          if (unlocked)
            Text(q.answer, style: TextStyle(fontSize: 13.5, height: 1.5, color: p.text))
          else ...[
            Text('Si sblocca quando segni come visto: ${missing.map((m) => byId[m]?.title ?? m).join(', ')}.',
                style: TextStyle(fontSize: 13, color: p.muted)),
            TextButton(
              onPressed: () => setState(() => _revealedQuestions.add(i)),
              child: const Text('Mostra comunque'),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final id in q.needs)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: glass(p, context), borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(seen.contains(id) ? Icons.check : Icons.lock_outline,
                      size: 13, color: seen.contains(id) ? p.primary : p.muted),
                  const SizedBox(width: 4),
                  Text(byId[id]?.title ?? id, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _link(BuildContext context, MapNode from, MapLink l, bool canExplain) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MapNodeScreen(nodeId: from.id))),
        child: Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.subdirectory_arrow_right, color: p.primary, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(from.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5))),
              if (l.word.isNotEmpty)
                Text(l.word, style: TextStyle(color: p.primary, fontWeight: FontWeight.w700, fontSize: 12)),
            ]),
            if (l.why.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                canExplain ? l.why : 'La spiegazione si sblocca quando hai visto tutti e due i titoli.',
                style: TextStyle(fontSize: 13, height: 1.45, color: canExplain ? p.text : p.muted),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
