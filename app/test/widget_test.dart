import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:excelsior/models.dart';

void main() {
  test('un tema evento è attivo solo nei suoi giorni', () {
    final theme = EventTheme.fromJson({
      'id': 'doomsday',
      'name': 'Doomsday',
      'start': '2026-12-18',
      'days': 30,
      'dark': {'primary': '#4FBF7A'},
      'light': {'primary': '#1F5C38'},
    });
    expect(theme.isActiveOn(DateTime(2026, 12, 17)), isFalse);
    expect(theme.isActiveOn(DateTime(2026, 12, 19)), isTrue);
    expect(theme.isActiveOn(DateTime(2027, 1, 17)), isFalse);
    expect(theme.dark.primary, const Color(0xFF4FBF7A));
  });

  test('un\'opera si legge dal JSON', () {
    final work = Work.fromJson({
      'id': 'movie-1',
      'tmdb_id': 1,
      'type': 'movie',
      'title': 'Avengers: Doomsday',
      'date': '2026-12-18',
      'poster': '/a.jpg',
    });
    expect(work.isMovie, isTrue);
    expect(work.year, '2026');
    expect(work.posterUrl(), 'https://image.tmdb.org/t/p/w342/a.jpg');
  });
}
