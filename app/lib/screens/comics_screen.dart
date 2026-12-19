import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'character_screen.dart';

void openSeries(BuildContext context, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SeriesScreen(id: id)));
}

void openIssue(BuildContext context, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => IssueScreen(id: id)));
}

String _dateLabel(String date) {
  if (date.length >= 7) {
    final d = DateTime.tryParse(date.length == 7 ? '$date-01' : date);
    if (d != null) return '${monthShort(d)} ${d.year}';
  }
  return date;
}

class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key, required this.id});

  final String id;

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  Future<SeriesDetail?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).series(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<SeriesDetail?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final s = snap.data;
          if (s == null) return Center(child: Text('Testata non disponibile.', style: TextStyle(color: p.muted)));
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                sliver: SliverList.list(
                  children: [
                    Text('${s.title} Vol. ${s.volume}'.toUpperCase(), style: headline(30, p.text)),
                    Text('${s.issues.length} numeri', style: TextStyle(color: p.muted, fontSize: 13)),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.52,
                  ),
                  itemCount: s.issues.length,
                  itemBuilder: (context, i) {
                    final issue = s.issues[i];
                    return InkWell(
                      onTap: () => openIssue(context, issue.id),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 2 / 3,
                            child: Container(
                              decoration: BoxDecoration(border: Border.all(color: p.border, width: 1.5)),
                              child: NetImage(issue.image, label: '#${issue.number}'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('#${issue.number}', style: headline(16, p.text)),
                          Text(_dateLabel(issue.date), style: TextStyle(fontSize: 11, color: p.muted)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class IssueScreen extends StatefulWidget {
  const IssueScreen({super.key, required this.id});

  final String id;

  @override
  State<IssueScreen> createState() => _IssueScreenState();
}

class _IssueScreenState extends State<IssueScreen> {
  Future<IssueDetail?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).issue(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<IssueDetail?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final issue = snap.data;
          if (issue == null) return Center(child: Text('Albo non disponibile.', style: TextStyle(color: p.muted)));
          final synopsis = issue.synopsisIt.isNotEmpty ? issue.synopsisIt : issue.synopsisEn;
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 130,
                    height: 195,
                    decoration: BoxDecoration(
                      border: Border.all(color: p.border, width: 2),
                      boxShadow: [BoxShadow(color: p.primary, offset: const Offset(4, 4))],
                    ),
                    child: NetImage(issue.image, label: 'Copertina'),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('#${issue.number}', style: headline(40, p.primary)),
                        Text(issue.series.toUpperCase(), style: headline(20, p.text)),
                        Text('Vol. ${issue.volume} · ${_dateLabel(issue.date)}',
                            style: TextStyle(fontSize: 12.5, color: p.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (issue.story.isNotEmpty) ...[
                Align(alignment: Alignment.centerLeft, child: Caption(issue.story)),
                const SizedBox(height: 14),
              ],
              for (final c in issue.credits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      SizedBox(width: 100, child: Text(c.$1, style: TextStyle(fontSize: 12, color: p.muted))),
                      Expanded(child: Text(c.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
                    ],
                  ),
                ),
              if (synopsis.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('TRAMA', style: headline(18, p.text)),
                const SizedBox(height: 6),
                Text(synopsis, style: TextStyle(fontSize: 14, height: 1.55, color: p.text)),
              ],
              if (issue.featured.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('PROTAGONISTI', style: headline(18, p.text)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in issue.featured)
                      ActionChip(
                        label: Text(state.characterById(id)?.displayName ?? id),
                        onPressed: () => openCharacter(context, id),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Text('Dati e copertina: Marvel Database (Fandom) · ${issue.page}',
                  style: TextStyle(fontSize: 11, color: p.muted)),
            ],
          );
        },
      ),
    );
  }
}
