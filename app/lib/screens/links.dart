import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'character_screen.dart';
import 'entry_screen.dart';
import 'lists.dart';

/// Divide [text] in pezzi, rendendo toccabili (solo la prima volta) i nomi presenti in [targets].
List<InlineSpan> linkSpans(String text, Map<String, VoidCallback> targets, Palette p,
    List<TapGestureRecognizer> recognizers,
    {Set<String>? seen}) {
  if (targets.isEmpty) return [TextSpan(text: text)];
  final names = targets.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  final re = RegExp(names.map(RegExp.escape).map((n) => '(?<![\\w])$n(?![\\w])').join('|'));
  final used = seen ?? <String>{};
  final spans = <InlineSpan>[];
  var last = 0;
  for (final m in re.allMatches(text)) {
    final name = m.group(0)!;
    if (used.contains(name)) continue; // solo la prima volta, come su una wiki
    used.add(name);
    spans.add(TextSpan(text: text.substring(last, m.start)));
    final tap = TapGestureRecognizer()..onTap = targets[name];
    recognizers.add(tap);
    spans.add(TextSpan(
      text: name,
      recognizer: tap,
      style: TextStyle(
        color: p.primary,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
        decorationColor: p.primary.withValues(alpha: 0.5),
      ),
    ));
    last = m.end;
  }
  spans.add(TextSpan(text: text.substring(last)));
  return spans;
}

/// Testo con i nomi collegati toccabili (personaggi, team, luoghi citati nella scheda).
class LinkedText extends StatefulWidget {
  const LinkedText({super.key, required this.text, required this.characterId, this.style});

  final String text;
  final String characterId;
  final TextStyle? style;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  Future<Relations>? _future;
  final List<TapGestureRecognizer> _taps = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).relations(widget.characterId);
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
    return FutureBuilder<Relations>(
      future: _future,
      builder: (context, snap) {
        final rel = snap.data ?? Relations.empty;
        final targets = <String, VoidCallback>{};
        void add(String label, VoidCallback onTap) {
          final l = label.trim();
          if (l.length >= 3) targets.putIfAbsent(l, () => onTap);
        }

        for (final x in [...rel.often, ...rel.mates]) {
          add(x.label, () => openCharacter(context, x.id));
        }
        for (final x in rel.teams) {
          add(x.label, () => openEntry(context, 'team', x.id));
        }
        for (final x in rel.places) {
          add(x.label, () => openEntry(context, 'luoghi', x.id));
        }
        if (targets.isEmpty) return Text(widget.text, style: widget.style);

        for (final t in _taps) {
          t.dispose();
        }
        _taps.clear();
        final spans = linkSpans(widget.text, targets, p, _taps);
        return Text.rich(TextSpan(style: widget.style, children: spans));
      },
    );
  }
}

/// Sezione "Collegamenti" della scheda di un personaggio.
class LinksSection extends StatefulWidget {
  const LinksSection({super.key, required this.characterId, required this.name});

  final String characterId;
  final String name;

  @override
  State<LinksSection> createState() => _LinksSectionState();
}

class _LinksSectionState extends State<LinksSection> {
  Future<Relations>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).relations(widget.characterId);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return FutureBuilder<Relations>(
      future: _future,
      builder: (context, snap) {
        final rel = snap.data ?? Relations.empty;
        if (rel.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(child: Text('COLLEGAMENTI', style: headline(18, p.text))),
                TextButton.icon(
                  onPressed: () => openRelationMap(context, widget.characterId, widget.name),
                  icon: const Icon(Icons.hub_outlined, size: 18),
                  label: const Text('Mappa'),
                ),
              ],
            ),
            if (rel.teams.isNotEmpty) ...[
              _label(context, 'Team'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in rel.teams)
                  ActionChip(
                    avatar: Icon(Icons.groups, size: 16, color: p.primary),
                    label: Text(t.label, style: const TextStyle(fontSize: 12)),
                    onPressed: () => openEntry(context, 'team', t.id),
                  ),
              ]),
            ],
            if (rel.places.isNotEmpty) ...[
              _label(context, 'Luoghi'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final l in rel.places)
                  ActionChip(
                    avatar: Icon(Icons.place_outlined, size: 16, color: p.primary),
                    label: Text(l.label, style: const TextStyle(fontSize: 12)),
                    onPressed: () => openEntry(context, 'luoghi', l.id),
                  ),
              ]),
            ],
            if (rel.often.isNotEmpty) ...[
              _label(context, 'Compare spesso con'),
              _PeopleRow(items: rel.often, showCount: true),
            ],
            if (rel.mates.isNotEmpty) ...[
              _label(context, 'Compagni di squadra'),
              _PeopleRow(items: rel.mates),
            ],
          ],
        );
      },
    );
  }

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(text.toUpperCase(),
            style: TextStyle(fontSize: 11.5, letterSpacing: 1, color: Ink616.of(context).palette.muted)),
      );
}

class _PeopleRow extends StatelessWidget {
  const _PeopleRow({required this.items, this.showCount = false});

  final List<RelLink> items;
  final bool showCount;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return SizedBox(
      height: 128,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (context, i) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final x = items[i];
          return InkWell(
            onTap: () => openCharacter(context, x.id),
            child: SizedBox(
              width: 78,
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(border: Border.all(color: p.border.withValues(alpha: 0.5), width: 1)),
                    child: NetImage(x.image, label: x.label),
                  ),
                  const SizedBox(height: 4),
                  Text(x.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  if (showCount && x.count > 0)
                    Text('${x.count} albi', style: TextStyle(fontSize: 10.5, color: p.muted)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Membri di un team (dalla scheda del team).
class TeamMembersSection extends StatefulWidget {
  const TeamMembersSection({super.key, required this.teamId});

  final String teamId;

  @override
  State<TeamMembersSection> createState() => _TeamMembersSectionState();
}

class _TeamMembersSectionState extends State<TeamMembersSection> {
  Future<List<RelLink>>? _future;
  bool _all = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).teamMembers(widget.teamId);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return FutureBuilder<List<RelLink>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const <RelLink>[];
        if (items.isEmpty) return const SizedBox.shrink();
        final shown = _all ? items : items.take(24).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Text('MEMBRI · ${items.length}', style: headline(18, p.text)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.62,
              children: [
                for (final x in shown)
                  InkWell(
                    onTap: () => openCharacter(context, x.id),
                    child: Column(
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: BoxDecoration(border: Border.all(color: p.border, width: 1.5)),
                            child: NetImage(x.image, label: x.label),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(x.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
              ],
            ),
            if (!_all && items.length > shown.length)
              TextButton(onPressed: () => setState(() => _all = true), child: Text('Mostra tutti (${items.length})')),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Mappa delle relazioni

void openRelationMap(BuildContext context, String id, String name) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RelationMapScreen(characterId: id, name: name)));
}

class RelationMapScreen extends StatefulWidget {
  const RelationMapScreen({super.key, required this.characterId, required this.name});

  final String characterId;
  final String name;

  @override
  State<RelationMapScreen> createState() => _RelationMapScreenState();
}

class _MapNode {
  _MapNode(this.id, this.label, this.image, this.kind, this.weight);

  final String id;
  final String label;
  final String? image;
  final int kind; // 0 personaggio, 1 team, 2 luogo
  final double weight;
}

class _RelationMapScreenState extends State<RelationMapScreen> {
  late String _center = widget.characterId;
  late String _centerName = widget.name;
  final List<(String, String)> _history = [];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final centerSummary = state.characterById(_center);
    return Scaffold(
      appBar: AppBar(
        title: Text('MAPPA · ${_centerName.toUpperCase()}', overflow: TextOverflow.ellipsis),
        leading: _history.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  final prev = _history.removeLast();
                  _center = prev.$1;
                  _centerName = prev.$2;
                }),
              ),
      ),
      body: FutureBuilder<Relations>(
        key: ValueKey(_center),
        future: state.relations(_center),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final rel = snap.data ?? Relations.empty;
          final nodes = <_MapNode>[
            for (final t in rel.teams.take(5)) _MapNode(t.id, t.label, t.image, 1, 1),
            for (final l in rel.places.take(2)) _MapNode(l.id, l.label, null, 2, 0.6),
            for (final c in rel.often.take(9)) _MapNode(c.id, c.label, c.image, 0, 0.5 + math.min(c.count, 40) / 40),
            for (final c in rel.mates.take(math.max(0, 14 - rel.often.take(9).length))) _MapNode(c.id, c.label, c.image, 0, 0.4),
          ];
          if (nodes.isEmpty) {
            return Center(child: Text('Nessun collegamento per questo personaggio.', style: TextStyle(color: p.muted)));
          }
          return Column(
            children: [
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final size = Size(box.maxWidth, box.maxHeight);
                  final c = Offset(size.width / 2, size.height / 2);
                  final r = math.min(size.width, size.height) / 2 - 52;
                  final positions = <Offset>[
                    for (var i = 0; i < nodes.length; i++)
                      c +
                          Offset.fromDirection(
                            -math.pi / 2 + 2 * math.pi * i / nodes.length,
                            r * (i.isEven ? 1.0 : 0.78),
                          ),
                  ];
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _MapPainter(c, positions, nodes, p)),
                      ),
                      for (var i = 0; i < nodes.length; i++)
                        Positioned(
                          left: positions[i].dx - 40,
                          top: positions[i].dy - 30,
                          width: 80,
                          child: _MapBubble(node: nodes[i], onTap: () => _tap(nodes[i])),
                        ),
                      Positioned(
                        left: c.dx - 46,
                        top: c.dy - 46,
                        width: 92,
                        child: GestureDetector(
                          onTap: () => openCharacter(context, _center),
                          child: Column(children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: p.primary, width: 4),
                                boxShadow: [BoxShadow(color: p.accent, blurRadius: 14)],
                              ),
                              child: ClipOval(child: NetImage(centerSummary?.image, label: _centerName)),
                            ),
                            const SizedBox(height: 2),
                            Text(_centerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: headline(14, p.text)),
                          ]),
                        ),
                      ),
                    ],
                  );
                }),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'Tocca un personaggio per spostare la mappa su di lui, un team o un luogo per aprirne la scheda. '
                  'Le linee più spesse indicano più albi insieme.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _tap(_MapNode n) {
    if (n.kind != 0) {
      openEntry(context, n.kind == 1 ? 'team' : 'luoghi', n.id);
      return;
    }
    setState(() {
      _history.add((_center, _centerName));
      _center = n.id;
      _centerName = n.label;
    });
  }
}

class _MapBubble extends StatelessWidget {
  const _MapBubble({required this.node, required this.onTap});

  final _MapNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final icon = node.kind == 1 ? Icons.groups : Icons.place_outlined;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: node.kind == 0 ? p.surface : p.accent,
              shape: node.kind == 0 ? BoxShape.circle : BoxShape.rectangle,
              border: Border.all(color: p.border.withValues(alpha: 0.5), width: 1),
            ),
            child: node.kind == 0
                ? ClipOval(child: NetImage(node.image, label: node.label))
                : Icon(icon, color: p.onAccent, size: 22),
          ),
          const SizedBox(height: 2),
          Text(node.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.text, height: 1.1)),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.center, this.positions, this.nodes, this.p);

  final Offset center;
  final List<Offset> positions;
  final List<_MapNode> nodes;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < nodes.length; i++) {
      final n = nodes[i];
      final paint = Paint()
        ..color = (n.kind == 0 ? p.primary : p.accent).withValues(alpha: 0.75)
        ..strokeWidth = 1.5 + n.weight * 3
        ..style = PaintingStyle.stroke;
      canvas.drawLine(center, positions[i], paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.positions != positions || old.p != p;
}

// ---------------------------------------------------------------------------
// Come sono collegati?

void openConnect(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ConnectScreen()));
}

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  CharacterSummary? _a;
  CharacterSummary? _b;
  bool _busy = false;
  String? _message;
  List<int>? _path;
  LinkGraph? _graph;

  Future<void> _search() async {
    final a = _a, b = _b;
    if (a == null || b == null) return;
    setState(() {
      _busy = true;
      _message = null;
      _path = null;
    });
    final g = await AppScope.of(context).graph();
    if (!mounted) return;
    if (g == null) {
      setState(() {
        _busy = false;
        _message = 'Mappa dei collegamenti non ancora disponibile: arriva con il prossimo aggiornamento dei dati.';
      });
      return;
    }
    final path = g.path(a.id, b.id);
    setState(() {
      _busy = false;
      _graph = g;
      _path = path;
      if (path == null) {
        _message = !g.contains(a.id) || !g.contains(b.id)
            ? 'Uno dei due personaggi non ha ancora collegamenti noti.'
            : 'Nessun collegamento trovato tra i due.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final path = _path, g = _graph;
    return Scaffold(
      appBar: AppBar(title: const Text('COME SONO COLLEGATI?')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        children: [
          Text('Scegli due personaggi: Excelsior trova la catena più corta di team e albi che li unisce.',
              style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 14),
          _Picker(label: 'Primo personaggio', value: _a, onPicked: (c) => setState(() => _a = c)),
          Center(child: Icon(Icons.swap_vert, color: p.primary)),
          _Picker(label: 'Secondo personaggio', value: _b, onPicked: (c) => setState(() => _b = c)),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _a != null && _b != null && !_busy ? _search : null,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.hub_outlined),
            label: Text(_busy ? 'Cerco… (la prima volta scarica la mappa)' : 'Trova il collegamento'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 16),
            Text(_message!, style: TextStyle(color: p.muted)),
          ],
          if (path != null && g != null) ...[
            const SizedBox(height: 20),
            Text(
              path.length <= 1 ? 'È lo stesso personaggio!' : '${(path.length - 1)} ${path.length == 2 ? 'PASSAGGIO' : 'PASSAGGI'}',
              style: headline(20, p.text),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < path.length; i++) ...[
              _StepCard(graph: g, node: path[i]),
              if (i < path.length - 1)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    const SizedBox(width: 22),
                    Icon(Icons.arrow_downward, color: p.primary, size: 18),
                    const SizedBox(width: 8),
                    Text(_edgeLabel(g, path[i], path[i + 1]),
                        style: TextStyle(fontSize: 12, color: p.muted, fontStyle: FontStyle.italic)),
                  ]),
                ),
            ],
          ],
        ],
      ),
    );
  }

  String _edgeLabel(LinkGraph g, int a, int b) {
    if (g.kinds[b] == 1) return 'fa parte di';
    if (g.kinds[a] == 1) return 'tra i membri c\'è';
    return 'compaiono insieme negli albi';
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.graph, required this.node});

  final LinkGraph graph;
  final int node;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final id = graph.ids[node];
    final team = graph.kinds[node] == 1;
    final summary = team ? null : AppScope.of(context).characterById(id);
    return Panel(
      padding: const EdgeInsets.all(8),
      child: InkWell(
        onTap: () => team ? openEntry(context, 'team', id.substring(2)) : openCharacter(context, id),
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: team
                ? Container(color: p.accent, child: Icon(Icons.groups, color: p.onAccent))
                : NetImage(summary?.image, label: graph.labels[node]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(graph.labels[node], style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(team ? 'Team' : (summary?.name ?? ''), style: TextStyle(fontSize: 12, color: p.muted)),
            ]),
          ),
          const Icon(Icons.chevron_right),
        ]),
      ),
    );
  }
}

class _Picker extends StatelessWidget {
  const _Picker({required this.label, required this.value, required this.onPicked});

  final String label;
  final CharacterSummary? value;
  final ValueChanged<CharacterSummary> onPicked;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final v = value;
    return Panel(
      padding: const EdgeInsets.all(8),
      child: InkWell(
        onTap: () async {
          final c = await pickCharacter(context);
          if (c != null) onPicked(c);
        },
        child: Row(children: [
          SizedBox(
            width: 44,
            height: 44,
            child: v == null ? Icon(Icons.person_search, color: p.primary) : NetImage(v.image, label: v.displayName),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v?.displayName ?? label,
                style: TextStyle(fontWeight: FontWeight.w700, color: v == null ? p.muted : p.text)),
          ),
          const Icon(Icons.edit_outlined, size: 18),
        ]),
      ),
    );
  }
}
