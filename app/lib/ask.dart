import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_state.dart';
import 'models.dart';

/// Una scheda dell'enciclopedia trovata nella domanda.
class AskSource {
  const AskSource(this.folder, this.id, this.label, {this.image});

  final String folder; // "personaggi", "team", "eventi", "luoghi", "realta"
  final String id;
  final String label;
  final String? image;
}

class AskAnswer {
  const AskAnswer({required this.text, required this.sources, this.usedAi = true, this.error});

  final String text;
  final List<AskSource> sources;
  final bool usedAi;
  final String? error;
}

class AskTurn {
  const AskTurn(this.fromUser, this.text);

  final bool fromUser;
  final String text;
}

const _sectionsToSearch = ['team', 'eventi', 'luoghi', 'realta', 'oggetti', 'specie'];
const _models = ['gemini-flash-latest', 'gemini-flash-lite-latest'];

const _rules = '''
Sei Excelsior, un'enciclopedia Marvel personale. Rispondi in italiano, in modo chiaro e completo ma senza
allungare: come un buon libro di studio. Usa prima di tutto le SCHEDE qui sotto; se servono, aggiungi quello che
sai dell'universo Marvel, ma non inventare e, se non sei sicuro, dillo.
Regole: i nomi di personaggi, città, team e luoghi restano in originale; i titoli di fumetti, film e serie come
sono usciti in Italia (di solito originali); quando citi un potere puoi metterne la traduzione tra parentesi.
Indica la realtà (es. Terra-616, MCU) quando la differenza conta. Niente intestazioni lunghe: paragrafi brevi ed
elenchi puntati con "•" se aiutano.
''';

/// Motore di "Chiedi a Excelsior": cerca le schede nominate nella domanda e le passa a Gemini.
class AskEngine {
  AskEngine(this.state);

  final AppState state;

  Future<List<AskSource>> findSources(String question) async {
    final q = ' ${_fold(question)} ';
    final hits = <(AskSource, int, int)>[]; // sorgente, lunghezza del nome, importanza
    void check(String name, AskSource src, int score) {
      final n = _fold(name).trim();
      if (n.length < 3) return;
      final i = q.indexOf(n);
      if (i < 0) return;
      final before = q[i - 1], after = i + n.length < q.length ? q[i + n.length] : ' ';
      if (_isWordChar(before) || _isWordChar(after)) return;
      hits.add((src, n.length, score));
    }

    for (final c in state.characters) {
      final src = AskSource('personaggi', c.id, c.displayName, image: c.image);
      check(c.display, src, c.score);
      if (c.name != c.display) check(c.name, src, c.score);
    }
    for (final folder in _sectionsToSearch) {
      for (final e in await state.sectionIndex(folder)) {
        check(e.title, AskSource(folder, e.id, e.title, image: e.image), e.score);
      }
    }
    // nomi piu' lunghi prima ("Iron Man" batte "Iron"), poi i piu' importanti
    hits.sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : b.$3.compareTo(a.$3));
    final chosen = <AskSource>[];
    final usedNames = <String>{};
    for (final h in hits) {
      final n = _fold(h.$1.label).trim();
      if (usedNames.any((u) => u.contains(n))) continue;
      usedNames.add(n);
      chosen.add(h.$1);
      if (chosen.length >= 5) break;
    }
    return chosen;
  }

  Future<String> _context(List<AskSource> sources, String question) async {
    final out = StringBuffer();
    for (final s in sources) {
      out.writeln('### ${s.label} (${s.folder})');
      if (s.folder == 'personaggi') {
        final d = await state.character(s.id);
        if (d != null) {
          out.writeln('Nome: ${d.name}${d.alias.isNotEmpty ? ' · alias: ${d.alias}' : ''}');
          for (final v in d.versions.take(2)) {
            out.writeln('[${v.reality}] nome reale: ${v.realName}; team: ${v.affiliation.join(', ')}; '
                'base: ${v.base}; prima apparizione: ${v.first}; creato da: ${v.creators}');
            out.writeln(_cut(v.bioIt.isNotEmpty ? v.bioIt : v.bioEn, 1400));
            final powers = v.powersIt.isNotEmpty ? v.powersIt.join('; ') : v.powersEn;
            if (powers.isNotEmpty) out.writeln('Poteri: ${_cut(powers, 500)}');
          }
          if (d.screen.isNotEmpty) {
            out.writeln('Al cinema/TV: ${d.screen.take(8).map((a) => '${a.title} (${a.actor})').join(', ')}');
          }
        }
        final rel = await state.relations(s.id);
        if (!rel.isEmpty) {
          out.writeln('Compare spesso con: ${rel.often.take(8).map((x) => '${x.label} (${x.count} albi)').join(', ')}');
        }
      } else {
        final e = await state.entry(s.folder, s.id);
        if (e != null) {
          out.writeln(e.facts.take(8).map((f) => '${f.$1}: ${f.$2}').join('; '));
          out.writeln(_cut(e.textIt.isNotEmpty ? e.textIt : e.textEn, 1400));
        }
      }
      if (state.hasDeep(s.folder, s.id)) {
        final deep = await state.deep(s.folder, s.id);
        if (deep != null) {
          final buf = StringBuffer();
          for (final c in deep.chapters) {
            buf.writeln(c.title.isEmpty ? '' : '— ${c.title}');
            for (final p in c.paragraphs) {
              buf.writeln(p.$2.isNotEmpty ? p.$2 : p.$1);
            }
          }
          out.writeln('Approfondimento: ${_cut(buf.toString(), sources.length <= 2 ? 9000 : 3500)}');
        }
      }
      out.writeln();
    }
    // Due personaggi: catena di collegamenti dal grafo
    final chars = sources.where((s) => s.folder == 'personaggi').toList();
    if (chars.length >= 2) {
      final g = await state.graph();
      final path = g?.path(chars[0].id, chars[1].id);
      if (g != null && path != null && path.length > 1) {
        out.writeln('Catena di collegamenti trovata: ${path.map((i) => g.labels[i]).join(' → ')} '
            '(i team sono nodi intermedi; tra due personaggi vuol dire che compaiono insieme negli albi)');
      }
    }
    return out.toString();
  }

  Future<AskAnswer> ask(String question, List<AskTurn> history) async {
    final sources = await findSources(question);
    final key = state.geminiKey;
    if (key.isEmpty) {
      return AskAnswer(
        text: sources.isEmpty
            ? 'Non ho trovato schede che corrispondono alla domanda. Per risposte libere aggiungi la chiave Gemini '
                '(icona della chiave in alto).'
            : 'Ecco le schede che riguardano la tua domanda. Per avere una risposta scritta aggiungi la chiave '
                'Gemini (icona della chiave in alto).',
        sources: sources,
        usedAi: false,
      );
    }
    final context = await _context(sources, question);
    final contents = [
      for (final t in history.length > 6 ? history.sublist(history.length - 6) : history)
        {
          'role': t.fromUser ? 'user' : 'model',
          'parts': [
            {'text': t.text},
          ],
        },
      {
        'role': 'user',
        'parts': [
          {'text': 'SCHEDE DELL\'ENCICLOPEDIA:\n${context.isEmpty ? '(nessuna scheda trovata)' : context}\n\nDOMANDA: $question'},
        ],
      },
    ];
    String? lastError;
    for (final model in _models) {
      try {
        final res = await http
            .post(
              Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
              headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
              body: jsonEncode({
                'systemInstruction': {
                  'parts': [
                    {'text': _rules},
                  ],
                },
                'contents': contents,
                'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 1400},
              }),
            )
            .timeout(const Duration(seconds: 60));
        if (res.statusCode == 200) {
          final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          final parts = ((json['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List?) ?? const [];
          final text = parts.map((p) => (p as Map)['text'] ?? '').join().trim();
          if (text.isNotEmpty) return AskAnswer(text: text, sources: sources);
          lastError = 'risposta vuota';
        } else if (res.statusCode == 400 || res.statusCode == 403) {
          return AskAnswer(
            text: 'La chiave Gemini non funziona (errore ${res.statusCode}). Controllala con l\'icona della chiave.',
            sources: sources,
            usedAi: false,
            error: 'chiave',
          );
        } else {
          lastError = res.statusCode == 429
              ? 'hai finito le domande gratuite per ora: riprova più tardi'
              : 'Gemini ha risposto ${res.statusCode}';
        }
      } catch (e) {
        lastError = 'rete assente o lenta';
      }
    }
    return AskAnswer(
      text: 'Non sono riuscito a rispondere ($lastError). Intanto ecco le schede collegate alla domanda.',
      sources: sources,
      usedAi: false,
      error: lastError,
    );
  }

  static String _cut(String text, int max) =>
      text.length <= max ? text : '${text.substring(0, max).replaceAll(RegExp(r'\s+\S*$'), '')}…';

  static bool _isWordChar(String c) => RegExp(r'[a-z0-9]').hasMatch(c);

  static String _fold(String s) {
    const from = 'àáâäèéêëìíîïòóôöùúûüç';
    const to = 'aaaaeeeeiiiioooouuuuc';
    final buf = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      buf.write(i >= 0 ? to[i] : ch);
    }
    return buf.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  }
}
