import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'links.dart';
import 'study.dart';

void openEntry(BuildContext context, String folder, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EntryScreen(folder: folder, id: id)));
}

/// Scheda generica: team, luoghi, oggetti, veicoli, specie, eventi, realtà, autori.
class EntryScreen extends StatefulWidget {
  const EntryScreen({super.key, required this.folder, required this.id});

  final String folder;
  final String id;

  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  Future<EntryDetail?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).entry(widget.folder, widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<EntryDetail?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final e = snap.data;
          if (e == null) {
            return Center(child: Text('Scheda non disponibile.', style: TextStyle(color: p.muted)));
          }
          final text = e.textIt.isNotEmpty ? e.textIt : e.textEn;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
            children: [
              if (e.image != null)
                Container(
                  height: 220,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    border: Border.all(color: p.border, width: 2),
                    boxShadow: [BoxShadow(color: p.primary, offset: const Offset(4, 4))],
                  ),
                  child: NetImage(e.image, fit: BoxFit.contain, label: e.title),
                ),
              Align(alignment: Alignment.centerLeft, child: Caption(e.section)),
              const SizedBox(height: 10),
              Text(e.title.toUpperCase(), style: headline(32, p.text)),
              if (e.reality.isNotEmpty) Text(e.reality, style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 16),
              for (final f in e.facts)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border(left: BorderSide(color: p.accent, width: 4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 120, child: Text(f.$1, style: TextStyle(fontSize: 12, color: p.muted))),
                      Expanded(child: Text(f.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                    ],
                  ),
                ),
              DeepButton(folder: widget.folder, id: widget.id),
              if (text.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('STORIA', style: headline(18, p.text)),
                const SizedBox(height: 6),
                Text(text, style: TextStyle(fontSize: 14, height: 1.55, color: p.text)),
                if (e.textIt.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Testo originale in inglese, in attesa di traduzione.',
                        style: TextStyle(fontSize: 11.5, color: p.muted)),
                  ),
              ],
              if (e.powersIt.isNotEmpty || e.powersEn.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('CAPACITÀ', style: headline(18, p.text)),
                const SizedBox(height: 6),
                if (e.powersIt.isNotEmpty)
                  for (final x in e.powersIt) Text('■ $x', style: const TextStyle(fontSize: 14, height: 1.5))
                else
                  Text(e.powersEn, style: TextStyle(fontSize: 14, height: 1.5, color: p.text)),
              ],
              if (widget.folder == 'team') TeamMembersSection(teamId: widget.id),
              const SizedBox(height: 24),
              Text('Testo e immagine: Marvel Database (Fandom), testi CC BY-SA · ${e.page}',
                  style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          );
        },
      ),
    );
  }
}
