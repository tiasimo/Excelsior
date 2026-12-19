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
