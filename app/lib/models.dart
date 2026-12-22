import 'package:flutter/material.dart';

import 'config.dart';

DateTime? _parseDate(Object? value) =>
    value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

class NextEpisode {
  const NextEpisode({this.date, this.season, this.episode, this.name = ''});

  final DateTime? date;
  final int? season;
  final int? episode;
  final String name;

  factory NextEpisode.fromJson(Map<String, dynamic> json) => NextEpisode(
        date: _parseDate(json['date']),
        season: json['season'] as int?,
        episode: json['episode'] as int?,
        name: (json['name'] as String?) ?? '',
      );
}

class Work {
  const Work({
    required this.id,
    required this.tmdbId,
    required this.type,
    required this.title,
    required this.originalTitle,
    required this.overview,
    required this.mcu,
    required this.animated,
    required this.source,
    this.date,
    this.poster,
    this.backdrop,
    this.status,
    this.runtime,
    this.seasons,
    this.episodes,
    this.nextEpisode,
  });

  final String id;
  final int tmdbId;
  final String type;
  final String title;
  final String originalTitle;
  final String overview;
  final bool mcu;
  final bool animated;
  final String source;
  final DateTime? date;
  final String? poster;
  final String? backdrop;
  final String? status;
  final int? runtime;
  final int? seasons;
  final int? episodes;
  final NextEpisode? nextEpisode;

  bool get isMovie => type == 'movie';

  String get kindLabel {
    if (animated) return isMovie ? 'Film d\'animazione' : 'Serie animata';
    return isMovie ? 'Film' : 'Serie';
  }

  String? get year => date?.year.toString();

  String? posterUrl([String size = 'w342']) =>
      poster == null ? null : '$tmdbImageBase/$size$poster';

  String? backdropUrl([String size = 'w780']) =>
      backdrop == null ? null : '$tmdbImageBase/$size$backdrop';

  factory Work.fromJson(Map<String, dynamic> json) {
    final next = json['next_episode'];
    return Work(
      id: json['id'] as String,
      tmdbId: json['tmdb_id'] as int,
      type: json['type'] as String,
      title: (json['title'] as String?) ?? '',
      originalTitle: (json['original_title'] as String?) ?? '',
      overview: (json['overview'] as String?) ?? '',
      mcu: (json['mcu'] as bool?) ?? false,
      animated: (json['animated'] as bool?) ?? false,
      source: (json['source'] as String?) ?? '',
      date: _parseDate(json['date']),
      poster: json['poster'] as String?,
      backdrop: json['backdrop'] as String?,
      status: json['status'] as String?,
      runtime: json['runtime'] as int?,
      seasons: json['seasons'] as int?,
      episodes: json['episodes'] as int?,
      nextEpisode: next is Map<String, dynamic> ? NextEpisode.fromJson(next) : null,
    );
  }
}

class UpcomingItem {
  const UpcomingItem({
    required this.workId,
    required this.title,
    required this.date,
    required this.label,
    required this.type,
  });

  final String workId;
  final String title;
  final DateTime date;
  final String label;
  final String type;

  factory UpcomingItem.fromJson(Map<String, dynamic> json) => UpcomingItem(
        workId: json['work_id'] as String,
        title: (json['title'] as String?) ?? '',
        date: DateTime.parse(json['date'] as String),
        label: (json['label'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'movie',
      );
}

Color _hex(Object? value, Color fallback) {
  if (value is! String) return fallback;
  final clean = value.replaceFirst('#', '');
  final parsed = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

class Palette {
  const Palette({
    required this.background,
    required this.surface,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.text,
    required this.muted,
    required this.border,
  });

  final Color background;
  final Color surface;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color text;
  final Color muted;
  final Color border;

  /// Colore leggibile sopra l'accento (testo delle didascalie).
  Color get onAccent =>
      accent.computeLuminance() > 0.4 ? const Color(0xFF111111) : Colors.white;

  factory Palette.fromJson(Map<String, dynamic> json, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return Palette(
      background: _hex(json['background'], dark ? const Color(0xFF111114) : const Color(0xFFF7F2E6)),
      surface: _hex(json['surface'], dark ? const Color(0xFF1C1C22) : Colors.white),
      primary: _hex(json['primary'], const Color(0xFFC8102E)),
      onPrimary: _hex(json['on_primary'], Colors.white),
      accent: _hex(json['accent'], const Color(0xFFFFD23F)),
      text: _hex(json['text'], dark ? Colors.white : const Color(0xFF15151A)),
      muted: _hex(json['muted'], dark ? Colors.white70 : Colors.black54),
      border: _hex(json['border'], dark ? Colors.white24 : Colors.black),
    );
  }
}

class Countdown {
  const Countdown({required this.label, required this.date});

  final String label;
  final DateTime date;
}

class EventTheme {
  const EventTheme({
    required this.id,
    required this.name,
    required this.description,
    required this.caption,
    required this.dark,
    required this.light,
    this.start,
    this.days,
    this.countdown,
  });

  final String id;
  final String name;
  final String description;
  final String caption;
  final Palette dark;
  final Palette light;
  final DateTime? start;
  final int? days;
  final Countdown? countdown;

  bool isActiveOn(DateTime day) {
    final s = start;
    final d = days;
    if (s == null || d == null) return false;
    return !day.isBefore(s) && day.isBefore(s.add(Duration(days: d)));
  }

  bool isLockedOn(DateTime day) {
    final s = start;
    return s != null && day.isBefore(s);
  }

  factory EventTheme.fromJson(Map<String, dynamic> json) {
    final countdown = json['countdown'];
    Countdown? parsedCountdown;
    if (countdown is Map<String, dynamic>) {
      final date = _parseDate(countdown['date']);
      if (date != null) {
        parsedCountdown = Countdown(label: (countdown['label'] as String?) ?? '', date: date);
      }
    }
    return EventTheme(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      caption: (json['caption'] as String?) ?? '',
      dark: Palette.fromJson((json['dark'] as Map<String, dynamic>?) ?? const {}, Brightness.dark),
      light: Palette.fromJson((json['light'] as Map<String, dynamic>?) ?? const {}, Brightness.light),
      start: _parseDate(json['start']),
      days: json['days'] as int?,
      countdown: parsedCountdown,
    );
  }
}

List<String> _strings(Object? value) =>
    value is List ? [for (final v in value) if (v is String && v.isNotEmpty) v] : const [];

String? fandomImage(String base, String path, {int width = 400}) =>
    path.isEmpty ? null : '$base$path/revision/latest/scale-to-width-down/$width';

class CharacterSummary {
  const CharacterSummary({
    required this.id,
    required this.display,
    required this.name,
    required this.realities,
    required this.score,
    this.image,
  });

  final String id;
  final String display;
  final String name;
  final List<String> realities;
  final int score;
  final String? image;

  String get displayName => display.isNotEmpty ? display : name;

  /// Riga dell'indice compatto: [id, display, name, realities, image, score].
  factory CharacterSummary.fromRow(List<dynamic> row, String imageBase) => CharacterSummary(
        id: row[0] as String,
        display: (row[1] as String?) ?? '',
        name: (row[2] as String?) ?? '',
        realities: ((row[3] as String?) ?? '').split(',').where((r) => r.isNotEmpty).toList(),
        image: fandomImage(imageBase, (row[4] as String?) ?? '', width: 200),
        score: (row[5] as num?)?.toInt() ?? 0,
      );
}

class CharacterVersion {
  const CharacterVersion({
    required this.key,
    required this.reality,
    required this.realName,
    required this.currentAlias,
    required this.aliases,
    required this.affiliation,
    required this.base,
    required this.creators,
    required this.first,
    required this.occupation,
    required this.bioIt,
    required this.bioEn,
    required this.powersIt,
    required this.powersEn,
    required this.page,
  });

  final String key;
  final String reality;
  final String realName;
  final String currentAlias;
  final List<String> aliases;
  final List<String> affiliation;
  final String base;
  final String creators;
  final String first;
  final String occupation;
  final String bioIt;
  final String bioEn;
  final List<String> powersIt;
  final String powersEn;
  final String page;

  bool get isMcu => key == 'mcu';

  String get shortLabel => switch (key) {
        '616' => 'Terra-616',
        'mcu' => 'MCU',
        '1610' => 'Ultimate',
        _ => reality,
      };

  factory CharacterVersion.fromJson(String key, Map<String, dynamic> json) => CharacterVersion(
        key: key,
        reality: (json['reality'] as String?) ?? key,
        realName: (json['real_name'] as String?) ?? '',
        currentAlias: (json['current_alias'] as String?) ?? '',
        aliases: _strings(json['aliases']),
        affiliation: _strings(json['affiliation']),
        base: (json['base'] as String?) ?? '',
        creators: (json['creators'] as String?) ?? '',
        first: (json['first'] as String?) ?? '',
        occupation: (json['occupation'] as String?) ?? '',
        bioIt: (json['bio_it'] as String?) ?? '',
        bioEn: (json['bio_en'] as String?) ?? '',
        powersIt: _strings(json['powers_it']),
        powersEn: (json['powers_en'] as String?) ?? '',
        page: (json['page'] as String?) ?? '',
      );
}

class ScreenAppearance {
  const ScreenAppearance({
    required this.workId,
    required this.title,
    required this.actor,
    required this.asCharacter,
    required this.mcu,
    this.date,
  });

  final String workId;
  final String title;
  final String actor;
  final String asCharacter;
  final bool mcu;
  final DateTime? date;

  factory ScreenAppearance.fromJson(Map<String, dynamic> json) => ScreenAppearance(
        workId: json['work_id'] as String,
        title: (json['title'] as String?) ?? '',
        actor: (json['actor'] as String?) ?? '',
        asCharacter: (json['as'] as String?) ?? '',
        mcu: (json['mcu'] as bool?) ?? false,
        date: _parseDate(json['date']),
      );
}

class CharacterDetail {
  const CharacterDetail({
    required this.id,
    required this.name,
    required this.alias,
    required this.versions,
    required this.screen,
    this.image,
    this.comicvineUrl,
  });

  final String id;
  final String name;
  final String alias;
  final List<CharacterVersion> versions;
  final List<ScreenAppearance> screen;
  final String? image;
  final String? comicvineUrl;

  factory CharacterDetail.fromJson(Map<String, dynamic> json) {
    final raw = (json['versions'] as Map<String, dynamic>?) ?? const {};
    return CharacterDetail(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      alias: (json['alias'] as String?) ?? '',
      image: fandomImage((json['image_base'] as String?) ?? '', (json['image'] as String?) ?? ''),
      comicvineUrl: json['comicvine_url'] as String?,
      versions: [
        for (final entry in raw.entries)
          if (entry.value is Map<String, dynamic>)
            CharacterVersion.fromJson(entry.key, entry.value as Map<String, dynamic>),
      ],
      screen: [
        for (final s in (json['screen'] as List<dynamic>? ?? const []))
          ScreenAppearance.fromJson(s as Map<String, dynamic>),
      ],
    );
  }
}

class SectionInfo {
  const SectionInfo({required this.key, required this.folder, required this.label, required this.count});

  final String key;
  final String folder;
  final String label;
  final int count;

  factory SectionInfo.fromJson(Map<String, dynamic> json) => SectionInfo(
        key: (json['key'] as String?) ?? '',
        folder: (json['folder'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
}

class EntrySummary {
  const EntrySummary({required this.id, required this.title, required this.reality, required this.score, this.image});

  final String id;
  final String title;
  final String reality;
  final int score;
  final String? image;

  /// Riga dell'indice: [id, title, reality, image, score].
  factory EntrySummary.fromRow(List<dynamic> row, String imageBase) => EntrySummary(
        id: row[0] as String,
        title: (row[1] as String?) ?? '',
        reality: (row[2] as String?) ?? '',
        image: fandomImage(imageBase, (row[3] as String?) ?? '', width: 200),
        score: (row[4] as num?)?.toInt() ?? 0,
      );
}

class EntryDetail {
  const EntryDetail({
    required this.id,
    required this.section,
    required this.title,
    required this.reality,
    required this.facts,
    required this.textEn,
    required this.textIt,
    required this.powersEn,
    required this.powersIt,
    required this.page,
    this.image,
  });

  final String id;
  final String section;
  final String title;
  final String reality;
  final List<(String, String)> facts;
  final String textEn;
  final String textIt;
  final String powersEn;
  final List<String> powersIt;
  final String page;
  final String? image;

  factory EntryDetail.fromJson(Map<String, dynamic> json) => EntryDetail(
        id: json['id'] as String,
        section: (json['section'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        reality: (json['reality'] as String?) ?? '',
        facts: [
          for (final f in (json['facts'] as List<dynamic>? ?? const []))
            if (f is List && f.length >= 2) ('${f[0]}', '${f[1]}'),
        ],
        textEn: (json['text_en'] as String?) ?? '',
        textIt: (json['text_it'] as String?) ?? '',
        powersEn: (json['powers_en'] as String?) ?? '',
        powersIt: _strings(json['powers_it']),
        page: (json['page'] as String?) ?? '',
        image: fandomImage((json['image_base'] as String?) ?? '', (json['image'] as String?) ?? ''),
      );
}

class SeriesSummary {
  const SeriesSummary({
    required this.id,
    required this.title,
    required this.volume,
    required this.from,
    required this.to,
    required this.count,
    required this.score,
    this.image,
  });

  final String id;
  final String title;
  final String volume;
  final String from;
  final String to;
  final int count;
  final int score;
  final String? image;

  String get label => '$title Vol. $volume';

  String get years => from.isEmpty ? '' : (from == to || to.isEmpty ? from : '$from–$to');

  /// Riga: [id, title, volume, from, to, count, image, score].
  factory SeriesSummary.fromRow(List<dynamic> row, String imageBase) => SeriesSummary(
        id: row[0] as String,
        title: (row[1] as String?) ?? '',
        volume: '${row[2] ?? ''}',
        from: '${row[3] ?? ''}',
        to: '${row[4] ?? ''}',
        count: (row[5] as num?)?.toInt() ?? 0,
        image: fandomImage(imageBase, (row[6] as String?) ?? '', width: 200),
        score: (row[7] as num?)?.toInt() ?? 0,
      );
}

class IssueRef {
  const IssueRef({required this.id, required this.number, required this.date, this.image});

  final String id;
  final String number;
  final String date;
  final String? image;
}

class SeriesDetail {
  const SeriesDetail({required this.id, required this.title, required this.volume, required this.issues});

  final String id;
  final String title;
  final String volume;
  final List<IssueRef> issues;

  factory SeriesDetail.fromJson(Map<String, dynamic> json) {
    final base = (json['image_base'] as String?) ?? '';
    return SeriesDetail(
      id: json['id'] as String,
      title: (json['title'] as String?) ?? '',
      volume: '${json['volume'] ?? ''}',
      issues: [
        for (final i in (json['issues'] as List<dynamic>? ?? const []))
          if (i is List && i.length >= 4)
            IssueRef(
              id: i[0] as String,
              number: '${i[1]}',
              date: '${i[2] ?? ''}',
              image: fandomImage(base, (i[3] as String?) ?? '', width: 200),
            ),
      ],
    );
  }
}

class IssueDetail {
  const IssueDetail({
    required this.id,
    required this.seriesId,
    required this.series,
    required this.volume,
    required this.number,
    required this.date,
    required this.story,
    required this.synopsisEn,
    required this.synopsisIt,
    required this.credits,
    required this.featured,
    required this.page,
    this.image,
  });

  final String id;
  final String seriesId;
  final String series;
  final String volume;
  final String number;
  final String date;
  final String story;
  final String synopsisEn;
  final String synopsisIt;
  final List<(String, String)> credits;
  final List<String> featured;
  final String page;
  final String? image;

  String get label => '$series Vol. $volume #$number';

  factory IssueDetail.fromJson(Map<String, dynamic> json) => IssueDetail(
        id: json['id'] as String,
        seriesId: (json['series_id'] as String?) ?? '',
        series: (json['series'] as String?) ?? '',
        volume: '${json['volume'] ?? ''}',
        number: '${json['number'] ?? ''}',
        date: (json['date'] as String?) ?? '',
        story: (json['story'] as String?) ?? '',
        synopsisEn: (json['synopsis_en'] as String?) ?? '',
        synopsisIt: (json['synopsis_it'] as String?) ?? '',
        credits: [
          for (final c in (json['credits'] as List<dynamic>? ?? const []))
            if (c is List && c.length >= 2) ('${c[0]}', '${c[1]}'),
        ],
        featured: _strings(json['featured']),
        page: (json['page'] as String?) ?? '',
        image: fandomImage((json['image_base'] as String?) ?? '', (json['image'] as String?) ?? '', width: 500),
      );
}

class ComicAppearance {
  const ComicAppearance({required this.issueId, required this.label, required this.date});

  final String issueId;
  final String label;
  final String date;
}

const progressLabels = {
  'personaggio': 'Personaggi',
  'albo': 'Albi',
  'approfondimento': 'Approfondimenti',
  'team': 'Team',
  'luogo': 'Luoghi',
  'oggetto': 'Oggetti',
  'veicolo': 'Veicoli',
  'specie': 'Specie',
  'evento': 'Eventi',
  'realta': 'Realtà',
  'autore': 'Autori',
  'personaggi': 'Personaggi',
  'albi': 'Albi',
  'luoghi': 'Luoghi',
  'oggetti': 'Oggetti',
  'veicoli': 'Veicoli',
  'eventi': 'Eventi',
  'autori': 'Autori',
};

class ProgressRow {
  const ProgressRow(this.label, this.done, this.total);

  final String label;
  final int done;
  final int total;

  double get ratio => total == 0 ? 0 : done / total;
}

/// Avanzamento di traduzione e importazione, da traduzioni/index.json.
class ProgressInfo {
  const ProgressInfo({
    required this.translated,
    required this.total,
    required this.percent,
    required this.byType,
    required this.imports,
    this.updated,
  });

  final int translated;
  final int total;
  final double percent;
  final List<ProgressRow> byType;
  final List<ProgressRow> imports;
  final DateTime? updated;

  static List<ProgressRow> _rows(Object? raw, {required bool imports}) {
    if (raw is! Map<String, dynamic>) return const [];
    final rows = <ProgressRow>[];
    for (final e in raw.entries) {
      final label = progressLabels[e.key] ?? e.key;
      final v = e.value;
      if (!imports && v is List && v.length >= 2) {
        rows.add(ProgressRow(label, (v[0] as num).toInt(), (v[1] as num).toInt()));
      } else if (imports && v is Map<String, dynamic>) {
        rows.add(ProgressRow(label, (v['importate'] as num?)?.toInt() ?? 0, (v['totale'] as num?)?.toInt() ?? 0));
      }
    }
    rows.sort((a, b) => b.total.compareTo(a.total));
    return rows;
  }

  factory ProgressInfo.fromJson(Map<String, dynamic> json) => ProgressInfo(
        translated: (json['tradotte'] as num?)?.toInt() ?? 0,
        total: (json['totale'] as num?)?.toInt() ?? 0,
        percent: (json['percentuale'] as num?)?.toDouble() ?? 0,
        byType: _rows(json['per_tipo'], imports: false),
        imports: _rows(json['importazione'], imports: true),
        updated: _parseDate(json['generated'])?.toLocal(),
      );
}

/// Una versione dell'app pubblicata come release su GitHub.
class AppRelease {
  const AppRelease({required this.name, required this.build, required this.apkUrl, required this.notes});

  final String name;
  final int build;
  final String apkUrl;
  final String notes;

  /// Tag del tipo "v0.4.0-1057".
  static AppRelease? fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?) ?? '';
    final match = RegExp(r'^v(.+)-(\d+)$').firstMatch(tag);
    if (match == null) return null;
    String? url;
    for (final a in (json['assets'] as List<dynamic>? ?? const [])) {
      final name = (a as Map<String, dynamic>)['name'] as String? ?? '';
      if (name.endsWith('.apk')) url = a['browser_download_url'] as String?;
    }
    if (url == null) return null;
    return AppRelease(
      name: match.group(1)!,
      build: int.parse(match.group(2)!),
      apkUrl: url,
      notes: (json['body'] as String?) ?? '',
    );
  }
}

/// Un collegamento verso un'altra scheda (personaggio, team o luogo).
class RelLink {
  const RelLink({required this.id, required this.label, this.image, this.count = 0});

  final String id;
  final String label;
  final String? image;
  final int count;
}

/// Collegamenti di un personaggio, calcolati dall'importatore.
class Relations {
  const Relations({
    this.teams = const [],
    this.places = const [],
    this.often = const [],
    this.mates = const [],
  });

  final List<RelLink> teams;
  final List<RelLink> places;
  final List<RelLink> often;
  final List<RelLink> mates;

  static const empty = Relations();

  bool get isEmpty => teams.isEmpty && places.isEmpty && often.isEmpty && mates.isEmpty;

  factory Relations.fromJson(Map<String, dynamic> json) {
    final base = (json['image_base'] as String?) ?? '';
    List<RelLink> read(String key, {int image = -1, int count = -1}) => [
          for (final x in (json[key] as List<dynamic>? ?? const []))
            if (x is List && x.length >= 2)
              RelLink(
                id: '${x[0]}',
                label: '${x[1]}',
                image: image >= 0 && x.length > image ? fandomImage(base, '${x[image] ?? ''}', width: 200) : null,
                count: count >= 0 && x.length > count ? (x[count] as num?)?.toInt() ?? 0 : 0,
              ),
        ];
    return Relations(
      teams: read('team', image: 2),
      places: read('luoghi'),
      often: read('spesso', image: 2, count: 3),
      mates: read('squadra', image: 2),
    );
  }
}

/// Grafo compatto personaggi + team usato da "Come sono collegati?".
class LinkGraph {
  LinkGraph(this.ids, this.labels, this.kinds, this.adj) : _pos = {for (var i = 0; i < ids.length; i++) ids[i]: i};

  final List<String> ids;
  final List<String> labels;
  final List<int> kinds; // 0 personaggio, 1 team
  final List<List<int>> adj;
  final Map<String, int> _pos;

  bool contains(String id) => _pos.containsKey(id);

  factory LinkGraph.fromJson(Map<String, dynamic> json) {
    final nodes = json['nodes'] as List<dynamic>? ?? const [];
    final adj = json['adj'] as List<dynamic>? ?? const [];
    return LinkGraph(
      [for (final n in nodes) '${(n as List)[0]}'],
      [for (final n in nodes) '${(n as List)[1]}'],
      [for (final n in nodes) ((n as List)[2] as num).toInt()],
      [for (final a in adj) [for (final x in a as List) (x as num).toInt()]],
    );
  }

  /// Percorso piu' breve tra due nodi (ricerca in ampiezza); null se non c'e'.
  List<int>? path(String from, String to) {
    final a = _pos[from], b = _pos[to];
    if (a == null || b == null) return null;
    if (a == b) return [a];
    final prev = List<int>.filled(ids.length, -1);
    prev[a] = a;
    var frontier = [a];
    while (frontier.isNotEmpty) {
      final next = <int>[];
      for (final n in frontier) {
        for (final m in adj[n]) {
          if (prev[m] != -1) continue;
          prev[m] = n;
          if (m == b) {
            final out = [b];
            var cur = b;
            while (cur != a) {
              cur = prev[cur];
              out.add(cur);
            }
            return out.reversed.toList();
          }
          next.add(m);
        }
      }
      frontier = next;
    }
    return null;
  }
}

/// Storia completa di una scheda, divisa in capitoli (sezione Approfondimenti).
class DeepArticle {
  const DeepArticle({required this.title, required this.chapters, required this.links});

  final String title;
  final List<DeepChapter> chapters;
  final List<DeepLink> links;

  factory DeepArticle.fromJson(Map<String, dynamic> json) => DeepArticle(
        title: (json['title'] as String?) ?? '',
        chapters: [
          for (final c in (json['chapters'] as List<dynamic>? ?? const []))
            DeepChapter.fromJson(c as Map<String, dynamic>),
        ],
        links: [
          for (final l in (json['links'] as List<dynamic>? ?? const []))
            if (l is List && l.length >= 3) DeepLink('${l[0]}', '${l[1]}', '${l[2]}'),
        ],
      );

  int get translatedPercent {
    var all = 0, done = 0;
    for (final c in chapters) {
      for (final p in c.paragraphs) {
        all++;
        if (p.$2.isNotEmpty) done++;
      }
    }
    return all == 0 ? 100 : (done * 100 / all).round();
  }
}

class DeepChapter {
  const DeepChapter({required this.titleEn, required this.titleIt, required this.paragraphs});

  final String titleEn;
  final String titleIt;
  final List<(String, String)> paragraphs; // (inglese, italiano)

  String get title => titleIt.isNotEmpty ? titleIt : titleEn;

  factory DeepChapter.fromJson(Map<String, dynamic> json) {
    final t = json['t'] as Map<String, dynamic>? ?? const {};
    return DeepChapter(
      titleEn: (t['en'] as String?) ?? '',
      titleIt: (t['it'] as String?) ?? '',
      paragraphs: [
        for (final p in (json['p'] as List<dynamic>? ?? const []))
          ('${(p as Map)['en'] ?? ''}', '${p['it'] ?? ''}'),
      ],
    );
  }
}

/// Scheda citata in un approfondimento: cartella ("personaggi", "team", "luoghi"…), id, nome.
class DeepLink {
  const DeepLink(this.folder, this.id, this.label);

  final String folder;
  final String id;
  final String label;
}

/// Un collegamento in ingresso nella Mappa: da quale titolo arriva e perché.
class MapLink {
  const MapLink(this.from, this.word, this.why);

  final String from;
  final String word;
  final String why;
}

/// Una domanda chiave: la risposta si legge solo se hai visto tutti i titoli in [needs].
class MapQuestion {
  const MapQuestion(this.question, this.answer, this.needs);

  final String question;
  final String answer;
  final List<String> needs;
}

/// Un titolo nella Mappa dei collegamenti dell'MCU.
class MapNode {
  const MapNode({
    required this.id,
    required this.title,
    required this.date,
    required this.isMovie,
    required this.poster,
    required this.saga,
    required this.released,
    required this.premise,
    required this.summary,
    required this.links,
    required this.questions,
    required this.explained,
  });

  final String id;
  final String title;
  final DateTime? date;
  final bool isMovie;
  final String? poster;
  final String saga;
  final bool released;
  final String premise;
  final String summary;
  final List<MapLink> links;
  final List<MapQuestion> questions;
  final bool explained;

  String? posterUrl([String size = 'w342']) => poster == null ? null : '$tmdbImageBase/$size$poster';

  factory MapNode.fromJson(Map<String, dynamic> j) => MapNode(
        id: '${j['id']}',
        title: '${j['title'] ?? ''}',
        date: DateTime.tryParse('${j['date'] ?? ''}'),
        isMovie: j['type'] == 'movie',
        poster: j['poster'] as String?,
        saga: '${j['saga'] ?? ''}',
        released: (j['uscito'] as bool?) ?? true,
        premise: '${j['premessa'] ?? ''}',
        summary: '${j['riassunto'] ?? ''}',
        links: [
          for (final l in (j['collegamenti'] as List<dynamic>? ?? const []))
            MapLink('${(l as Map)['da']}', '${l['parola'] ?? ''}', '${l['perche'] ?? ''}'),
        ],
        questions: [
          for (final q in (j['domande'] as List<dynamic>? ?? const []))
            MapQuestion('${(q as Map)['d']}', '${q['r']}', [for (final s in (q['serve'] as List? ?? const [])) '$s']),
        ],
        explained: (j['spiegato'] as bool?) ?? false,
      );
}

/// Una guida illustrata nell'elenco.
class GuideSummary {
  const GuideSummary(this.id, this.title, this.subtitle, this.zones, this.image, this.globe);

  final String id;
  final String title;
  final String subtitle;
  final int zones;
  final String? image;
  final bool globe;

  factory GuideSummary.fromJson(Map<String, dynamic> j) => GuideSummary(
        '${j['id']}',
        '${j['title'] ?? ''}',
        '${j['subtitle'] ?? ''}',
        (j['zones'] as num?)?.toInt() ?? 0,
        fandomImage('${j['image_base'] ?? ''}', '${j['image'] ?? ''}', width: 500),
        (j['globe'] as bool?) ?? false,
      );
}

/// Una zona di una guida, con la posizione sul globo (se la guida ne ha uno).
class GuideZone {
  const GuideZone({
    required this.n,
    required this.name,
    this.folder,
    this.id,
    this.reality = '',
    this.image,
    this.lon,
    this.lat,
  });

  final int n;
  final String name;
  final String? folder;
  final String? id;
  final String reality;
  final String? image;
  final double? lon;
  final double? lat;

  bool get linked => folder != null && id != null;
  bool get onGlobe => lon != null && lat != null;
}

class Guide {
  const Guide({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.globe,
    required this.main,
    required this.zones,
  });

  final String id;
  final String title;
  final String subtitle;
  final bool globe;
  final (String, String)? main;
  final List<GuideZone> zones;

  factory Guide.fromJson(Map<String, dynamic> j) {
    final base = '${j['image_base'] ?? ''}';
    final m = j['main'];
    return Guide(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      subtitle: '${j['subtitle'] ?? ''}',
      globe: (j['globe'] as bool?) ?? false,
      main: m is List && m.length == 2 && m[0] != null ? ('${m[0]}', '${m[1]}') : null,
      zones: [
        for (final z in (j['zones'] as List<dynamic>? ?? const []))
          GuideZone(
            n: ((z as Map)['n'] as num).toInt(),
            name: '${z['name']}',
            folder: z['folder'] as String?,
            id: z['id'] as String?,
            reality: '${z['reality'] ?? ''}',
            image: fandomImage(base, '${z['image'] ?? ''}', width: 600),
            lon: (z['lon'] as num?)?.toDouble(),
            lat: (z['lat'] as num?)?.toDouble(),
          ),
      ],
    );
  }
}
