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
