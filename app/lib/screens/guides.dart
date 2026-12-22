import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../ui.dart';
import 'character_screen.dart';
import 'links.dart';
import 'study.dart';

void openGuides(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GuidesScreen()));

const _zoneColors = [
  Color(0xFF3E8E55), Color(0xFF7A2E6A), Color(0xFFC9B23E), Color(0xFF9A6230), Color(0xFFD24F86),
  Color(0xFFD98232), Color(0xFFC73C3C), Color(0xFF5F5F68), Color(0xFF9B4585), Color(0xFF5DA85A),
  Color(0xFF7464B8), Color(0xFF4F86C6), Color(0xFFC2A27A), Color(0xFF2E8B57), Color(0xFFB5512E),
];

Color zoneColor(int n) => _zoneColors[n % _zoneColors.length];

// ---------------------------------------------------------------------------
// Elenco delle guide

class GuidesScreen extends StatelessWidget {
  const GuidesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<List<GuideSummary>>(
        future: state.guides(),
        builder: (context, snap) {
          final items = snap.data ?? const <GuideSummary>[];
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              const PageHeader(title: 'Guide', subtitle: 'Luoghi ed eventi, zona per zona'),
              const SizedBox(height: 12),
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text('Le guide arrivano con il prossimo aggiornamento dei dati.', style: TextStyle(color: p.muted)),
                ),
              for (final g in items)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Material(
                    color: glass(p, context),
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => GuideScreen(guideId: g.id))),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: SizedBox(width: 84, height: 84, child: NetImage(g.image, label: g.title)),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(g.title, style: display(18, p.text)),
                              const SizedBox(height: 3),
                              Text(g.subtitle, style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35)),
                              const SizedBox(height: 6),
                              Text('${g.zones} zone${g.globe ? ' · globo' : ''}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primary)),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Una guida: globo che gira + carosello delle zone

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key, required this.guideId});

  final String guideId;

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> with SingleTickerProviderStateMixin {
  Future<Guide?>? _future;
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  double _lon = 0, _lat = 15;
  double _fromLon = 0, _fromLat = 15, _toLon = 0, _toLat = 15;
  int _selected = 0;
  PageController? _pages;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = Curves.easeInOutCubic.transform(_anim.value);
      setState(() {
        _lon = _fromLon + _wrap(_toLon - _fromLon) * t;
        _lat = _fromLat + (_toLat - _fromLat) * t;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).guide(widget.guideId);
  }

  @override
  void dispose() {
    _anim.dispose();
    _pages?.dispose();
    super.dispose();
  }

  static double _wrap(double d) {
    var x = d % 360;
    if (x > 180) x -= 360;
    if (x < -180) x += 360;
    return x;
  }

  void _focus(GuideZone z) {
    if (!z.onGlobe) return;
    _fromLon = _lon;
    _fromLat = _lat;
    _toLon = z.lon!;
    _toLat = z.lat!.clamp(-55, 55).toDouble();
    _anim.forward(from: 0);
  }

  void _select(Guide g, int i, {bool fromGlobe = false}) {
    setState(() => _selected = i);
    _focus(g.zones[i]);
    if (fromGlobe) _pages?.animateToPage(i, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<Guide?>(
        future: _future,
        builder: (context, snap) {
          final g = snap.data;
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (g == null) return Center(child: Text('Guida non disponibile.', style: TextStyle(color: p.muted)));
          _pages ??= PageController(viewportFraction: 0.46);
          final zone = g.zones[_selected];
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Guida · ${g.zones.length} zone', style: TextStyle(color: p.primary, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(g.title, style: display(34, p.text)),
                  const SizedBox(height: 6),
                  Text(g.subtitle, style: TextStyle(color: p.muted, fontSize: 14)),
                  if (g.main != null) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => state.hasDeep(g.main!.$1, g.main!.$2)
                          ? openDeep(context, g.main!.$1, g.main!.$2)
                          : openLinked(context, g.main!.$1, g.main!.$2),
                      icon: const Icon(Icons.auto_stories, size: 18),
                      label: Text('La storia completa di ${g.title}'),
                    ),
                  ],
                ]),
              ),
              if (g.globe)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Center(
                    child: _Globe(
                      size: math.min(MediaQuery.sizeOf(context).width - 40, 320.0),
                      zones: g.zones,
                      lon: _lon,
                      lat: _lat,
                      selected: _selected,
                      onDrag: (dx, dy) {
                        _anim.stop();
                        setState(() {
                          _lon = _wrap(_lon - dx * 0.45);
                          _lat = (_lat + dy * 0.45).clamp(-60, 60).toDouble();
                        });
                      },
                      onTapZone: (i) => _select(g, i, fromGlobe: true),
                    ),
                  ),
                ),
              if (g.globe)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Trascina per girare il globo · tocca un numero',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.muted)),
                ),
              SectionTitle(g.globe ? 'Zona ${zone.n} di ${g.zones.length}' : 'Le zone'),
              SizedBox(
                height: 240,
                child: PageView.builder(
                  controller: _pages,
                  padEnds: false,
                  itemCount: g.zones.length,
                  onPageChanged: (i) => _select(g, i),
                  itemBuilder: (context, i) => Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 20 : 6, right: 6),
                    child: _ZoneCard(
                      zone: g.zones[i],
                      selected: i == _selected,
                      onTap: () => _openZone(context, g, i),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FilledButton.icon(
                  onPressed: () => _openZone(context, g, _selected),
                  icon: const Icon(Icons.article_outlined),
                  label: Text('Apri ${zone.name}'),
                ),
              ),
              const SectionTitle('Tutte le zone'),
              for (var i = 0; i < g.zones.length; i++)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: zoneColor(g.zones[i].n),
                    child: Text('${g.zones[i].n}',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                  title: Text(g.zones[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: g.zones[i].linked ? null : Text('Scheda non trovata', style: TextStyle(color: p.muted)),
                  onTap: () => _openZone(context, g, i),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openZone(BuildContext context, Guide g, int i) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ZoneScreen(guide: g, index: i)));
  }
}

class _ZoneCard extends StatelessWidget {
  const _ZoneCard({required this.zone, required this.selected, required this.onTap});

  final GuideZone zone;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return AnimatedScale(
      scale: selected ? 1 : 0.92,
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: glass(p, context),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: selected ? p.primary : Colors.transparent, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: SizedBox(width: double.infinity, child: NetImage(zone.image, label: zone.name))),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${zone.n}', style: TextStyle(color: p.primary, fontWeight: FontWeight.w800, fontSize: 12)),
                  Text(zone.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.15)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Il globo (proiezione ortografica disegnata a mano)

class _Globe extends StatelessWidget {
  const _Globe({
    required this.size,
    required this.zones,
    required this.lon,
    required this.lat,
    required this.selected,
    required this.onDrag,
    required this.onTapZone,
  });

  final double size;
  final List<GuideZone> zones;
  final double lon, lat;
  final int selected;
  final void Function(double dx, double dy) onDrag;
  final ValueChanged<int> onTapZone;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    final painter = _GlobePainter(zones: zones, lon0: lon, lat0: lat, selected: selected, accent: p.primary);
    return GestureDetector(
      onPanUpdate: (d) => onDrag(d.delta.dx, d.delta.dy),
      onTapUp: (d) {
        final i = painter.hit(d.localPosition, Size.square(size));
        if (i != null) onTapZone(i);
      },
      child: Semantics(
        label: 'Globo con ${zones.length} zone numerate',
        child: CustomPaint(size: Size.square(size), painter: painter),
      ),
    );
  }
}

class _GlobePainter extends CustomPainter {
  _GlobePainter({required this.zones, required this.lon0, required this.lat0, required this.selected, required this.accent});

  final List<GuideZone> zones;
  final double lon0, lat0;
  final int selected;
  final Color accent;

  static const _d = math.pi / 180;

  /// (x, y, visibile) nel cerchio unitario.
  (double, double, bool) _project(double lon, double lat) {
    final l = lon * _d, f = lat * _d, l0 = lon0 * _d, f0 = lat0 * _d;
    final cosc = math.sin(f0) * math.sin(f) + math.cos(f0) * math.cos(f) * math.cos(l - l0);
    final x = math.cos(f) * math.sin(l - l0);
    final y = math.cos(f0) * math.sin(f) - math.sin(f0) * math.cos(f) * math.cos(l - l0);
    return (x, y, cosc > 0);
  }

  Offset _toScreen(double x, double y, Size s) => Offset(s.width / 2 + x * (s.width / 2 - 4), s.height / 2 - y * (s.height / 2 - 4));

  int? hit(Offset pos, Size s) {
    int? best;
    var bestD = 26.0;
    for (var i = 0; i < zones.length; i++) {
      final z = zones[i];
      if (!z.onGlobe) continue;
      final (x, y, vis) = _project(z.lon!, z.lat!);
      if (!vis) continue;
      final d = (_toScreen(x, y, s) - pos).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = s.width / 2 - 4;
    canvas.drawCircle(c.translate(0, 6), r, Paint()..color = Colors.black.withValues(alpha: 0.35));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.35),
          colors: [Color(0xFF2B6D96), Color(0xFF123A57)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));

    // zone: calotte sferiche con bordo irregolare
    for (var i = 0; i < zones.length; i++) {
      final z = zones[i];
      if (!z.onGlobe) continue;
      final rnd = math.Random(z.n * 31);
      final path = Path();
      var started = false;
      var anyVisible = false;
      const steps = 14;
      for (var k = 0; k <= steps; k++) {
        final a = 2 * math.pi * (k % steps) / steps;
        final rad = 9.5 * (0.75 + 0.45 * rnd.nextDouble());
        final lat = (z.lat! + rad * math.sin(a)).clamp(-89.0, 89.0);
        final lon = z.lon! + rad * math.cos(a) / math.max(0.25, math.cos(z.lat! * _d));
        final (x, y, vis) = _project(lon, lat);
        if (vis) anyVisible = true;
        final o = _toScreen(x, y, s);
        if (!started) {
          path.moveTo(o.dx, o.dy);
          started = true;
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      final (_, _, centerVisible) = _project(z.lon!, z.lat!);
      if (!anyVisible || !centerVisible) continue;
      path.close();
      canvas.drawPath(path, Paint()..color = zoneColor(z.n).withValues(alpha: i == selected ? 1 : 0.88));
      canvas.drawPath(
        path,
        Paint()
          ..color = i == selected ? accent : const Color(0xFF0E0E11)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == selected ? 3 : 1.2,
      );
    }

    // reticolo: meridiani e paralleli
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var lon = -180; lon < 180; lon += 30) {
      _line(canvas, s, grid, [for (var lat = -90; lat <= 90; lat += 5) (lon.toDouble(), lat.toDouble())]);
    }
    for (var lat = -60; lat <= 60; lat += 30) {
      _line(canvas, s, grid, [for (var lon = -180; lon <= 180; lon += 5) (lon.toDouble(), lat.toDouble())]);
    }
    canvas.restore();

    // luce e ombra
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.05,
          colors: [Colors.white.withValues(alpha: 0.18), Colors.transparent, Colors.black.withValues(alpha: 0.45)],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    // numeri
    for (var i = 0; i < zones.length; i++) {
      final z = zones[i];
      if (!z.onGlobe) continue;
      final (x, y, vis) = _project(z.lon!, z.lat!);
      if (!vis) continue;
      final edge = math.sqrt(x * x + y * y);
      if (edge > 0.93) continue;
      final o = _toScreen(x, y, s);
      final on = i == selected;
      final rad = on ? 13.0 : 10.0;
      canvas.drawCircle(o, rad, Paint()..color = on ? accent : const Color(0xFF0E0E11));
      canvas.drawCircle(o, rad, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      final tp = TextPainter(
        text: TextSpan(
          text: '${z.n}',
          style: TextStyle(
            fontSize: on ? 11.5 : 9.5,
            fontWeight: FontWeight.w800,
            color: on ? Colors.black : Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _line(Canvas canvas, Size s, Paint paint, List<(double, double)> pts) {
    Path? path;
    for (final (lon, lat) in pts) {
      final (x, y, vis) = _project(lon, lat);
      if (!vis) {
        if (path != null) canvas.drawPath(path, paint);
        path = null;
        continue;
      }
      final o = _toScreen(x, y, s);
      if (path == null) {
        path = Path()..moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _GlobePainter old) =>
      old.lon0 != lon0 || old.lat0 != lat0 || old.selected != selected || old.accent != accent;
}

// ---------------------------------------------------------------------------
// Dossier di una zona: dati, storia completa, chi c'è

class ZoneScreen extends StatefulWidget {
  const ZoneScreen({super.key, required this.guide, required this.index});

  final Guide guide;
  final int index;

  @override
  State<ZoneScreen> createState() => _ZoneScreenState();
}

class _ZoneScreenState extends State<ZoneScreen> {
  late int _i = widget.index;
  bool _english = false;
  final List<TapGestureRecognizer> _taps = [];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  Future<(EntryDetail?, DeepArticle?, List<RelLink>)> _load(AppState state, GuideZone z) async {
    if (!z.linked) return (null, null, const <RelLink>[]);
    final results = await Future.wait([
      state.entry(z.folder!, z.id!),
      state.hasDeep(z.folder!, z.id!) ? state.deep(z.folder!, z.id!) : Future.value(null),
      state.residents(z.folder!, z.id!),
    ]);
    return (results[0] as EntryDetail?, results[1] as DeepArticle?, results[2] as List<RelLink>);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = Ink616.of(context).palette;
    final g = widget.guide;
    final z = g.zones[_i];
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    return Scaffold(
      appBar: AppBar(
        title: Text('${g.title} · ${z.n}/${g.zones.length}', style: TextStyle(fontSize: 15, color: p.muted)),
        actions: [
          TextButton(onPressed: () => setState(() => _english = !_english), child: Text(_english ? 'ITA' : 'ENG')),
        ],
      ),
      body: FutureBuilder<(EntryDetail?, DeepArticle?, List<RelLink>)>(
        key: ValueKey(_i),
        future: _load(state, z),
        builder: (context, snap) {
          final entry = snap.data?.$1;
          final deep = snap.data?.$2;
          final people = <String, RelLink>{for (final r in snap.data?.$3 ?? const <RelLink>[]) r.id: r};
          for (final l in deep?.links ?? const <DeepLink>[]) {
            if (l.folder == 'personaggi' && !people.containsKey(l.id)) {
              final c = state.characterById(l.id);
              people[l.id] = RelLink(id: l.id, label: c?.displayName ?? l.label, image: c?.image);
            }
          }
          final targets = <String, VoidCallback>{
            for (final l in deep?.links ?? const <DeepLink>[])
              if (l.label.length >= 3) l.label: () => openLinked(context, l.folder, l.id),
          };
          final seen = <String>{};
          final style = TextStyle(fontSize: 14.5, height: 1.6, color: p.text);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(width: 120, height: 150, child: NetImage(entry?.image ?? z.image, label: z.name)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Zona ${z.n}${z.reality.isNotEmpty ? ' · ${z.reality}' : ''}',
                        style: TextStyle(color: p.primary, fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(z.name, style: display(26, p.text)),
                    if (g.globe && z.onGlobe) ...[
                      const SizedBox(height: 8),
                      _Globe(
                        size: 92,
                        zones: g.zones,
                        lon: z.lon!,
                        lat: z.lat!.clamp(-55, 55).toDouble(),
                        selected: _i,
                        onDrag: (a, b) {},
                        onTapZone: (i) {},
                      ),
                    ],
                  ]),
                ),
              ]),
              if (!z.linked)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Text('Questa zona non ha ancora una scheda collegata.', style: TextStyle(color: p.muted)),
                ),
              if (entry != null && entry.facts.isNotEmpty) ...[
                const SizedBox(height: 18),
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    for (var k = 0; k < entry.facts.length && k < 10; k++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: k == math.min(entry.facts.length, 10) - 1
                              ? null
                              : Border(bottom: BorderSide(color: p.muted.withValues(alpha: 0.15))),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            width: 110,
                            child: Text(entry.facts[k].$1, style: TextStyle(color: p.muted, fontSize: 13)),
                          ),
                          Expanded(
                            child: Text(entry.facts[k].$2,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ],
              if (people.isNotEmpty) ...[
                SectionTitleInline(text: 'Chi c\'è · ${people.length}'),
                SizedBox(
                  height: 96,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final x in people.values.take(40))
                        InkWell(
                          onTap: () => openCharacter(context, x.id),
                          child: SizedBox(
                            width: 70,
                            child: Column(children: [
                              ClipOval(child: SizedBox(width: 54, height: 54, child: NetImage(x.image, label: x.label))),
                              const SizedBox(height: 4),
                              Text(x.label,
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, height: 1.15)),
                            ]),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (snap.connectionState != ConnectionState.done)
                const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
              else if (deep != null) ...[
                SectionTitleInline(
                  text: 'Storia completa',
                  trailing: deep.translatedPercent < 100 ? 'tradotta al ${deep.translatedPercent}%' : null,
                ),
                for (var ci = 0; ci < deep.chapters.length; ci++) ...[
                  if ((_english ? deep.chapters[ci].titleEn : deep.chapters[ci].title).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 6),
                      child: Text(_english ? deep.chapters[ci].titleEn : deep.chapters[ci].title,
                          style: display(18, p.text)),
                    ),
                  for (final para in deep.chapters[ci].paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text.rich(TextSpan(
                        style: style,
                        children: linkSpans(
                            !_english && para.$2.isNotEmpty ? para.$2 : para.$1, targets, p, _taps,
                            seen: seen),
                      )),
                    ),
                ],
              ] else if (entry != null &&
                  (_english ? entry.textEn : (entry.textIt.isNotEmpty ? entry.textIt : entry.textEn)).isNotEmpty) ...[
                const SectionTitleInline(text: 'Storia'),
                Text(_english ? entry.textEn : (entry.textIt.isNotEmpty ? entry.textIt : entry.textEn), style: style),
                const SizedBox(height: 8),
                Text('La storia completa arriva con il prossimo aggiornamento dei dati.',
                    style: TextStyle(fontSize: 12, color: p.muted)),
              ],
              if (z.linked) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => openLinked(context, z.folder!, z.id!),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Apri la scheda dell\'enciclopedia'),
                ),
              ],
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _i > 0 ? () => setState(() => _i--) : null,
                    child: Text(_i > 0 ? '← ${g.zones[_i - 1].n}. ${g.zones[_i - 1].name}' : '—',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _i < g.zones.length - 1 ? () => setState(() => _i++) : null,
                    child: Text(_i < g.zones.length - 1 ? '${g.zones[_i + 1].n}. ${g.zones[_i + 1].name} →' : '—',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ]),
            ],
          );
        },
      ),
    );
  }
}

/// Titolo di sezione dentro una pagina con margini già impostati.
class SectionTitleInline extends StatelessWidget {
  const SectionTitleInline({super.key, required this.text, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Ink616.of(context).palette;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(children: [
        Expanded(child: Text(text, style: display(21, p.text))),
        if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 12, color: p.muted)),
      ]),
    );
  }
}
