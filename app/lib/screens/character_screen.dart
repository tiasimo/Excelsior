import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'comics_screen.dart';
import 'links.dart';
import 'play.dart';
import 'study.dart';
import 'work_screen.dart';

void openCharacter(BuildContext context, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CharacterScreen(characterId: id)));
}

class CharacterScreen extends StatefulWidget {
  const CharacterScreen({super.key, required this.characterId});

  final String characterId;

  @override
  State<CharacterScreen> createState() => _CharacterScreenState();
}

class _CharacterScreenState extends State<CharacterScreen> {
  Future<CharacterDetail?>? _future;
  String? _versionKey;
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).character(widget.characterId);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<CharacterDetail?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final c = snap.data;
          if (c == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Scheda non disponibile. Controlla la connessione e riprova.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
              ),
            );
          }
          return _body(context, c);
        },
      ),
    );
  }

  Widget _body(BuildContext context, CharacterDetail c) {
    final state = AppScope.of(context);
    final ink = Ink616.of(context);
    final p = ink.palette;
    final versions = c.versions;
    final key = _versionKey ?? (versions.isEmpty ? null : versions.first.key);
    final matching = versions.where((x) => x.key == key);
    final CharacterVersion? v = matching.isEmpty ? null : matching.first;
    final hasMcu = versions.any((x) => x.isMcu);
    final appearances = c.screen.where((s) {
      if (v == null) return true;
      if (v.isMcu) return s.mcu;
      return !hasMcu || !s.mcu;
    }).toList();
    final spoilerRisk = v != null &&
        v.isMcu &&
        c.screen.any((s) {
          final w = state.workById(s.workId);
          return s.mcu && w != null && state.isSpoilerProtected(w);
        });
    final hidden = spoilerRisk && !_revealed;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 108,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: p.border, width: 2),
                boxShadow: [BoxShadow(color: p.primary, offset: const Offset(4, 4))],
              ),
              child: NetImage(c.image, label: 'Ritratto'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (v != null && v.affiliation.isNotEmpty) ...[
                    Caption(v.affiliation.first),
                    const SizedBox(height: 8),
                  ],
                  Text(c.displayNameUpper, style: headline(32, p.text)),
                  if (c.alias.isNotEmpty && c.alias != c.name)
                    Text(c.name, style: TextStyle(color: p.muted, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (versions.length > 1)
          SegmentedButton<String>(
            segments: [
              for (final item in versions)
                ButtonSegment(value: item.key, label: Text(item.shortLabel)),
            ],
            selected: {key ?? versions.first.key},
            onSelectionChanged: (s) => setState(() {
              _versionKey = s.first;
              _revealed = false;
            }),
          )
        else if (v != null)
          Text(v.reality.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: p.muted)),
        const SizedBox(height: 16),
        if (v != null) ..._version(context, v, hidden),
        if (versions.isEmpty)
          Text('Biografia non ancora disponibile.', style: TextStyle(color: p.muted)),
        if (appearances.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('SULLO SCHERMO', style: headline(18, p.text)),
          const SizedBox(height: 8),
          for (final a in appearances)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                [if (a.date != null) '${a.date!.year}', if (a.actor.isNotEmpty) a.actor, a.asCharacter]
                    .where((x) => x.isNotEmpty)
                    .join(' · '),
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openWork(context, a.workId),
            ),
        ],
        DeepButton(folder: 'personaggi', id: c.id),
        LinksSection(characterId: c.id, name: c.alias.isNotEmpty ? c.alias : c.name),
        _ComicsSection(characterId: c.id, name: c.alias.isNotEmpty ? c.alias : c.name),
        const SizedBox(height: 24),
        Text(
          [
            if (v != null && v.page.isNotEmpty) 'Testo e immagine: Marvel Database (Fandom), testi CC BY-SA · ${v.page}',
          ].join('\n'),
          style: TextStyle(fontSize: 11, color: p.muted),
        ),
      ],
    );
  }

  List<Widget> _version(BuildContext context, CharacterVersion v, bool hidden) {
    final p = Ink616.of(context).palette;
    final facts = <(String, String)>[
      if (v.realName.isNotEmpty) ('Nome reale', v.realName),
      if (v.first.isNotEmpty) ('Prima apparizione', v.first),
      if (v.creators.isNotEmpty) ('Creato da', v.creators),
      if (v.base.isNotEmpty) ('Base', v.base),
    ];
    final bio = v.bioIt.isNotEmpty ? v.bioIt : v.bioEn;
    final powers = v.powersIt.isNotEmpty ? v.powersIt : <String>[];

    return [
      for (final f in facts)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(color: p.surface, border: Border(left: BorderSide(color: p.accent, width: 4))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120, child: Text(f.$1, style: TextStyle(fontSize: 12, color: p.muted))),
              Expanded(child: Text(f.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
            ],
          ),
        ),
      if (v.affiliation.length > 1) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final a in v.affiliation) Chip(label: Text(a, style: const TextStyle(fontSize: 12)))],
        ),
      ],
      const SizedBox(height: 18),
      Text('BIOGRAFIA', style: headline(18, p.text)),
      const SizedBox(height: 6),
      if (hidden)
        InkWell(
          onTap: () => setState(() => _revealed = true),
          child: Container(
            padding: const EdgeInsets.all(14),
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
                    'Questa versione può contenere spoiler di un\'uscita recente che non hai segnato come vista. Tocca per leggere comunque.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        )
      else ...[
        if (bio.isEmpty)
          Text('Biografia non ancora disponibile.', style: TextStyle(fontSize: 14, color: p.muted))
        else
          LinkedText(
            text: bio,
            characterId: widget.characterId,
            style: TextStyle(fontSize: 14, height: 1.55, color: p.text),
          ),
        if (v.bioIt.isEmpty && v.bioEn.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Testo originale in inglese: la traduzione arriverà con il prossimo aggiornamento.',
                style: TextStyle(fontSize: 11.5, color: p.muted)),
          ),
        if (powers.isNotEmpty || v.powersEn.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('POTERI E ABILITÀ', style: headline(18, p.text)),
          const SizedBox(height: 6),
          if (powers.isNotEmpty)
            for (final power in powers)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('■ ', style: TextStyle(color: p.primary, fontSize: 12)),
                    Expanded(child: Text(power, style: const TextStyle(fontSize: 14))),
                  ],
                ),
              )
          else
            Text(v.powersEn, style: TextStyle(fontSize: 14, height: 1.5, color: p.text)),
        ],
      ],
    ];
  }
}

extension on CharacterDetail {
  String get displayNameUpper => (alias.isNotEmpty ? alias : name).toUpperCase();
}

class _ComicsSection extends StatefulWidget {
  const _ComicsSection({required this.characterId, required this.name});

  final String characterId;
  final String name;

  @override
  State<_ComicsSection> createState() => _ComicsSectionState();
}

class _ComicsSectionState extends State<_ComicsSection> {
  Future<List<ComicAppearance>>? _future;
  bool _all = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).comicsOf(widget.characterId);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return FutureBuilder<List<ComicAppearance>>(
      future: _future,
      builder: (context, snap) {
        final items = snap.data ?? const <ComicAppearance>[];
        if (items.isEmpty) return const SizedBox.shrink();
        final shown = _all ? items : items.take(15).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: Text('NEGLI ALBI · ${items.length}', style: headline(18, p.text))),
              TextButton.icon(
                onPressed: () => openReadingOrder(context, widget.characterId, widget.name),
                icon: const Icon(Icons.checklist, size: 18),
                label: const Text('Da leggere'),
              ),
            ]),
            const SizedBox(height: 4),
            for (final a in shown)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: a.date.isEmpty ? null : Text(a.date, style: TextStyle(color: p.muted, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openIssue(context, a.issueId),
              ),
            if (!_all && items.length > shown.length)
              TextButton(onPressed: () => setState(() => _all = true), child: Text('Mostra tutti (${items.length})')),
          ],
        );
      },
    );
  }
}
