import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../ask.dart';
import '../theme.dart';
import 'links.dart';
import 'study.dart';

void openAsk(BuildContext context, {String? question}) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AskScreen(initial: question)));
}

const _examples = [
  'Chi ha fondato gli X-Men?',
  'Cos\'è il Battleworld?',
  'Che legame c\'è tra Wolverine e Deadpool?',
  'Quali sono i poteri di Scarlet Witch?',
  'Raccontami Secret Wars come se dovessi studiarlo',
];

class _Message {
  _Message.user(this.text)
      : fromUser = true,
        sources = const [];
  _Message.bot(AskAnswer a)
      : fromUser = false,
        text = a.text,
        sources = a.sources;

  final bool fromUser;
  final String text;
  final List<AskSource> sources;
}

class AskScreen extends StatefulWidget {
  const AskScreen({super.key, this.initial});

  final String? initial;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _messages = <_Message>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<TapGestureRecognizer> _taps = [];
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      final q = widget.initial;
      if (q != null && q.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _send(q));
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _busy) return;
    final state = AppScope.of(context);
    final history = [for (final m in _messages) AskTurn(m.fromUser, m.text)];
    setState(() {
      _messages.add(_Message.user(q));
      _busy = true;
      _input.clear();
    });
    _toBottom();
    final answer = await AskEngine(state).ask(q, history);
    if (!mounted) return;
    setState(() {
      _messages.add(_Message.bot(answer));
      _busy = false;
    });
    _toBottom();
    if (answer.error == 'chiave') _askKey();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _askKey() async {
    final state = AppScope.of(context);
    final controller = TextEditingController(text: state.geminiKey);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chiave Gemini'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Per le risposte scritte Excelsior usa Gemini con la tua chiave gratuita. '
              'Resta salvata solo su questo telefono.',
              style: TextStyle(fontSize: 13),
            ),
            TextButton(
              onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'),
                  mode: LaunchMode.externalApplication),
              child: const Text('Crea o copia la chiave da Google AI Studio'),
            ),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Incolla qui la chiave'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Salva')),
        ],
      ),
    );
    controller.dispose();
    if (saved != null) await state.setGeminiKey(saved);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    return Scaffold(
      appBar: AppBar(
        title: const Text('CHIEDI A EXCELSIOR'),
        actions: [
          IconButton(
            tooltip: 'Chiave Gemini',
            icon: Icon(state.geminiKey.isEmpty ? Icons.key_off_outlined : Icons.key),
            onPressed: _askKey,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      Text('FAI UNA DOMANDA', style: headline(26, p.text)),
                      const SizedBox(height: 6),
                      Text(
                        'Excelsior cerca le schede che nomini (personaggi, team, eventi, luoghi) e risponde partendo '
                        'da quelle, con i collegamenti per andare a leggere.',
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                      if (state.geminiKey.isEmpty) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _askKey,
                          icon: const Icon(Icons.key),
                          label: const Text('Aggiungi la chiave Gemini per le risposte scritte'),
                        ),
                      ],
                      const SizedBox(height: 18),
                      for (final e in _examples)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ActionChip(
                            avatar: Icon(Icons.bolt, size: 16, color: p.primary),
                            label: Text(e),
                            onPressed: () => _send(e),
                          ),
                        ),
                    ],
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: _messages.length + (_busy ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == _messages.length) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: 10),
                            Text('Sfoglio l\'enciclopedia…', style: TextStyle(color: p.muted)),
                          ]),
                        );
                      }
                      return _bubble(context, _messages[i]);
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _send,
                    decoration: const InputDecoration(hintText: 'Chiedi qualcosa sull\'universo Marvel…'),
                  ),
                ),
                IconButton.filled(
                  onPressed: _busy ? null : () => _send(_input.text),
                  icon: const Icon(Icons.send),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(BuildContext context, _Message m) {
    final p = Ink616.of(context).palette;
    if (m.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(color: p.primary, border: Border.all(color: p.border, width: 1.5)),
          child: Text(m.text, style: TextStyle(color: p.onPrimary, fontWeight: FontWeight.w600)),
        ),
      );
    }
    final targets = <String, VoidCallback>{
      for (final s in m.sources) s.label: () => openLinked(context, s.folder, s.id),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 14, right: 24),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(TextSpan(
              style: TextStyle(fontSize: 14.5, height: 1.5, color: p.text),
              children: linkSpans(m.text.replaceAll('**', ''), targets, p, _taps),
            )),
            if (m.sources.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('SCHEDE', style: TextStyle(fontSize: 11, letterSpacing: 1, color: p.muted)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in m.sources)
                  ActionChip(
                    avatar: s.image == null
                        ? Icon(Icons.article_outlined, size: 16, color: p.primary)
                        : CircleAvatar(backgroundImage: NetworkImage(s.image!)),
                    label: Text(s.label, style: const TextStyle(fontSize: 12)),
                    onPressed: () => openLinked(context, s.folder, s.id),
                  ),
                for (final s in m.sources)
                  if (AppScope.of(context).hasDeep(s.folder, s.id))
                    ActionChip(
                      avatar: Icon(Icons.auto_stories, size: 16, color: p.primary),
                      label: Text('Studia ${s.label}', style: const TextStyle(fontSize: 12)),
                      onPressed: () => openDeep(context, s.folder, s.id),
                    ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
