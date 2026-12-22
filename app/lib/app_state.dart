import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, rootBundle;
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'models.dart';

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// Rende lo stato disponibile a tutte le schermate: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope mancante');
    return scope!.notifier!;
  }
}

/// Stato dell'app: dati scaricati, temi e preferenze personali.
class AppState extends ChangeNotifier {
  AppState(this._prefs);

  final SharedPreferences _prefs;

  List<EventTheme> themes = const [];
  String baseThemeId = 'classico616';
  List<Work> works = const [];
  List<UpcomingItem> _upcoming = const [];
  List<CharacterSummary> characters = const [];
  Map<String, CharacterSummary> _charById = const {};
  Map<String, List<String>> _charsByWork = const {};
  final Map<String, CharacterDetail> _characterCache = {};
  Directory? _cacheDir;
  List<SectionInfo> sections = const [];
  final Map<String, List<EntrySummary>> _sectionIndex = {};
  List<SeriesSummary>? _series;
  ProgressInfo? progress;

  // ---------- Ordini di lettura e quiz ----------

  Set<String> get readIssues => (_prefs.getStringList('albi_letti') ?? const []).toSet();

  bool isRead(String issueId) => readIssues.contains(issueId);

  Future<void> setRead(String issueId, bool read) async {
    final all = readIssues;
    read ? all.add(issueId) : all.remove(issueId);
    await _prefs.setStringList('albi_letti', all.toList());
    notifyListeners();
  }

  int get quizRecord => _prefs.getInt('quiz_record') ?? 0;

  Future<void> saveQuizRecord(int streak) async {
    if (streak > quizRecord) {
      await _prefs.setInt('quiz_record', streak);
      notifyListeners();
    }
  }

  // ---------- Chiedi a Excelsior ----------

  /// Chiave personale di Gemini, salvata solo su questo telefono.
  String get geminiKey => _prefs.getString('gemini_key') ?? '';

  Future<void> setGeminiKey(String key) async {
    await _prefs.setString('gemini_key', key.trim());
    notifyListeners();
  }

  // ---------- Aggiornamenti dell'app ----------

  String installedVersion = '';
  int installedBuild = 0;
  AppRelease? latestRelease;
  bool checkingUpdate = false;
  String? updateError;

  bool get updateAvailable => latestRelease != null && latestRelease!.build > installedBuild;

  Future<void> checkForUpdate() async {
    checkingUpdate = true;
    updateError = null;
    notifyListeners();
    try {
      if (installedBuild == 0) {
        final info = await PackageInfo.fromPlatform();
        installedVersion = info.version;
        installedBuild = int.tryParse(info.buildNumber) ?? 0;
      }
      final res = await http.get(
        Uri.parse(releasesApi),
        headers: const {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        latestRelease = AppRelease.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
      } else {
        updateError = 'GitHub ha risposto ${res.statusCode}';
      }
    } catch (e) {
      updateError = 'Controllo non riuscito: controlla la connessione';
    } finally {
      checkingUpdate = false;
      notifyListeners();
    }
  }
  Map<String, Work> _byId = const {};
  bool loading = true;
  String? error;

  // ---------- Preferenze ----------

  ThemeMode get themeMode {
    switch (_prefs.getString('theme_mode')) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString('theme_mode', mode.name);
    notifyListeners();
  }

  bool get autoEvent => _prefs.getBool('auto_event') ?? true;

  Future<void> setAutoEvent(bool value) async {
    await _prefs.setBool('auto_event', value);
    if (value) await _prefs.remove('manual_theme');
    notifyListeners();
    applyIcon();
  }

  // ---------- Icona dell'app (cambia con l'evento) ----------

  static const _iconChannel = MethodChannel('excelsior/icona');
  static const iconChoices = {'auto': 'Segue l\'evento', 'classico': 'Classica', 'doomsday': 'Doomsday', 'brandnewday': 'Brand New Day'};

  String get iconChoice => _prefs.getString('icona_scelta') ?? 'auto';

  Future<void> setIconChoice(String value) async {
    await _prefs.setString('icona_scelta', value);
    notifyListeners();
    await applyIcon();
  }

  String get _iconWanted {
    if (iconChoice != 'auto') return iconChoice;
    return switch (currentTheme?.id) {
      'doomsday' => 'doomsday',
      'brand_new_day' => 'brandnewday',
      _ => 'classico',
    };
  }

  /// Cambia l'icona sul telefono solo se serve (Android la aggiorna in qualche secondo).
  Future<void> applyIcon() async {
    if (!Platform.isAndroid) return;
    final wanted = _iconWanted;
    if ((_prefs.getString('icona_attiva') ?? 'classico') == wanted) return;
    try {
      await _iconChannel.invokeMethod('imposta', wanted);
      await _prefs.setString('icona_attiva', wanted);
    } catch (_) {
      // versione senza cambio icona: si resta su quella attuale
    }
  }

  String? get manualThemeId => _prefs.getString('manual_theme');

  Future<void> useTheme(String id) async {
    await _prefs.setString('manual_theme', id);
    await _prefs.setBool('auto_event', false);
    notifyListeners();
    applyIcon();
  }

  Set<String> get seen => (_prefs.getStringList('seen') ?? const <String>[]).toSet();

  bool isSeen(String workId) => seen.contains(workId);

  /// Segna (o toglie) come visti piu' titoli insieme.
  Future<void> setSeenMany(Iterable<String> ids, bool value) async {
    final current = seen;
    value ? current.addAll(ids) : current.removeAll(ids);
    await _prefs.setStringList('seen', current.toList());
    notifyListeners();
  }

  Future<void> toggleSeen(String workId) async {
    final current = seen;
    if (!current.remove(workId)) current.add(workId);
    await _prefs.setStringList('seen', current.toList());
    notifyListeners();
  }

  /// Vero se l'opera e' uscita da poco e non e' ancora segnata come vista.
  bool isSpoilerProtected(Work work) {
    final date = work.date;
    if (date == null || isSeen(work.id)) return false;
    final now = today();
    return !date.isAfter(now) && now.difference(date).inDays < spoilerWindowDays;
  }

  // ---------- Temi ----------

  EventTheme? get _base {
    for (final t in themes) {
      if (t.id == baseThemeId) return t;
    }
    return themes.isEmpty ? null : themes.first;
  }

  EventTheme? get activeEvent {
    final day = today();
    for (final t in themes) {
      if (t.isActiveOn(day)) return t;
    }
    return null;
  }

  EventTheme? get currentTheme {
    final manual = manualThemeId;
    if (!autoEvent && manual != null) {
      for (final t in themes) {
        if (t.id == manual) return t;
      }
    }
    if (autoEvent) return activeEvent ?? _base;
    return _base;
  }

  void _applyThemes(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    baseThemeId = (json['base'] as String?) ?? 'classico616';
    themes = [
      for (final t in (json['themes'] as List<dynamic>? ?? const []))
        EventTheme.fromJson(t as Map<String, dynamic>),
    ];
  }

  // ---------- Dati ----------

  List<UpcomingItem> get upcoming {
    final day = today();
    return _upcoming.where((u) => !u.date.isBefore(day)).toList();
  }

  Work? workById(String id) => _byId[id];

  List<CharacterSummary> charactersIn(String workId) => [
        for (final id in _charsByWork[workId] ?? const <String>[])
          if (_charById[id] != null) _charById[id]!,
      ];

  static String shardOf(String id) {
    final first = id.isEmpty ? '_' : id[0];
    return RegExp(r'[a-z0-9]').hasMatch(first) ? first : '_';
  }

  Future<Map<String, dynamic>?> _json(String path) async {
    final raw = await _fetch(path);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<List<EntrySummary>> sectionIndex(String folder) async {
    final cached = _sectionIndex[folder];
    if (cached != null) return cached;
    final json = await _json('wiki/$folder/index.json');
    if (json == null) return const [];
    final base = (json['image_base'] as String?) ?? '';
    final list = [
      for (final row in (json['rows'] as List<dynamic>? ?? const [])) EntrySummary.fromRow(row as List<dynamic>, base),
    ];
    _sectionIndex[folder] = list;
    return list;
  }

  Future<EntryDetail?> entry(String folder, String id) async {
    final json = await _json('wiki/$folder/${shardOf(id)}/$id.json');
    return json == null ? null : EntryDetail.fromJson(json);
  }

  Future<List<SeriesSummary>> seriesList() async {
    final cached = _series;
    if (cached != null) return cached;
    final json = await _json('albi/serie.json');
    if (json == null) return const [];
    final base = (json['image_base'] as String?) ?? '';
    final list = [
      for (final row in (json['rows'] as List<dynamic>? ?? const [])) SeriesSummary.fromRow(row as List<dynamic>, base),
    ];
    _series = list;
    return list;
  }

  Future<SeriesDetail?> series(String id) async {
    final json = await _json('albi/serie/${shardOf(id)}/$id.json');
    return json == null ? null : SeriesDetail.fromJson(json);
  }

  Future<IssueDetail?> issue(String id) async {
    final json = await _json('albi/numeri/${shardOf(id)}/$id.json');
    return json == null ? null : IssueDetail.fromJson(json);
  }

  Future<List<ComicAppearance>> comicsOf(String characterId) async {
    final raw = await _fetch('characters/albi/${shardOf(characterId)}/$characterId.json');
    if (raw == null) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final x in decoded)
        if (x is List && x.length >= 3) ComicAppearance(issueId: '${x[0]}', label: '${x[1]}', date: '${x[2] ?? ''}'),
    ];
  }

  final Map<String, Future<Relations>> _relations = {};
  Future<LinkGraph?>? _graph;

  Future<Relations> relations(String characterId) => _relations[characterId] ??= () async {
        final json = await _json('characters/rel/${shardOf(characterId)}/$characterId.json');
        return json == null ? Relations.empty : Relations.fromJson(json);
      }();

  Future<List<RelLink>> teamMembers(String teamId) async {
    final json = await _json('wiki/team-membri/${shardOf(teamId)}/$teamId.json');
    if (json == null) return const [];
    final base = (json['image_base'] as String?) ?? '';
    return [
      for (final x in (json['membri'] as List<dynamic>? ?? const []))
        if (x is List && x.length >= 3)
          RelLink(id: '${x[0]}', label: '${x[1]}', image: fandomImage(base, '${x[2] ?? ''}', width: 200)),
    ];
  }

  /// Grafo dei collegamenti (qualche MB): scaricato solo quando serve, poi resta sul telefono.
  Future<LinkGraph?> graph() => _graph ??= () async {
        final json = await _json('characters/grafo.json');
        final g = json == null ? null : LinkGraph.fromJson(json);
        if (g == null) _graph = null;
        return g;
      }();

  /// Schede che hanno un approfondimento: cartella -> id.
  Map<String, Set<String>> deepIndex = const {};

  bool hasDeep(String folder, String id) => deepIndex[folder]?.contains(id) ?? false;

  Future<DeepArticle?> deep(String folder, String id) async {
    final json = await _json('approfondimenti/$folder/${shardOf(id)}/$id.json');
    return json == null ? null : DeepArticle.fromJson(json);
  }

  Future<List<MapNode>>? _map;

  /// Mappa dei collegamenti MCU (film e serie in ordine di uscita).
  Future<List<MapNode>> mapNodes() => _map ??= () async {
        final json = await _json('mappa/mcu.json');
        final nodes = [
          for (final n in (json?['nodes'] as List<dynamic>? ?? const [])) MapNode.fromJson(n as Map<String, dynamic>),
        ];
        if (nodes.isEmpty) _map = null;
        return nodes;
      }();

  Future<List<GuideSummary>> guides() async {
    final json = await _json('guide/index.json');
    return [
      for (final g in (json?['guides'] as List<dynamic>? ?? const [])) GuideSummary.fromJson(g as Map<String, dynamic>),
    ];
  }

  Future<Guide?> guide(String id) async {
    final json = await _json('guide/$id.json');
    return json == null ? null : Guide.fromJson(json);
  }

  /// Chi vive in un luogo (o fa parte di un team), per "Chi c'è" nelle guide.
  Future<List<RelLink>> residents(String folder, String id) async {
    if (folder == 'team') return teamMembers(id);
    final json = await _json('wiki/luoghi-abitanti/${shardOf(id)}/$id.json');
    if (json == null) return const [];
    final base = (json['image_base'] as String?) ?? '';
    return [
      for (final x in (json['membri'] as List<dynamic>? ?? const []))
        if (x is List && x.length >= 3)
          RelLink(id: '${x[0]}', label: '${x[1]}', image: fandomImage(base, '${x[2] ?? ''}', width: 200)),
    ];
  }

  CharacterSummary? characterById(String id) => _charById[id];

  Future<CharacterDetail?> character(String id) async {
    final cached = _characterCache[id];
    if (cached != null) return cached;
    final raw = await _fetch('characters/${shardOf(id)}/$id.json');
    if (raw == null) return null;
    final detail = CharacterDetail.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _characterCache[id] = detail;
    return detail;
  }

  Future<void> load() async {
    _applyThemes(await rootBundle.loadString('assets/themes.json'));
    notifyListeners();
    applyIcon();
    checkForUpdate();
    await refresh();
  }

  Future<void> refresh() async {
    _map = null;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final remoteThemes = await _fetch('themes.json');
      if (remoteThemes != null) _applyThemes(remoteThemes);

      final worksRaw = await _fetch('screen/works.json');
      if (worksRaw == null) {
        error = 'Dati non ancora disponibili. Avvia il workflow "Aggiorna dati" su GitHub e riprova.';
      } else {
        final list = (jsonDecode(worksRaw) as Map<String, dynamic>)['works'] as List<dynamic>;
        works = [for (final w in list) Work.fromJson(w as Map<String, dynamic>)];
        _byId = {for (final w in works) w.id: w};
      }

      final charactersRaw = await _fetch('characters/index.json');
      if (charactersRaw != null) {
        final json = jsonDecode(charactersRaw) as Map<String, dynamic>;
        final base = (json['image_base'] as String?) ?? '';
        characters = [
          for (final row in (json['rows'] as List<dynamic>? ?? const []))
            CharacterSummary.fromRow(row as List<dynamic>, base),
        ];
        _charById = {for (final c in characters) c.id: c};
        _characterCache.clear();
      }
      final screenRaw = await _fetch('characters/screen.json');
      if (screenRaw != null) {
        final json = jsonDecode(screenRaw) as Map<String, dynamic>;
        _charsByWork = {
          for (final e in json.entries) e.key: [for (final id in e.value as List<dynamic>) id as String],
        };
      }

      final sectionsRaw = await _fetch('wiki/sezioni.json');
      if (sectionsRaw != null) {
        final list = (jsonDecode(sectionsRaw) as Map<String, dynamic>)['sections'] as List<dynamic>? ?? const [];
        sections = [for (final x in list) SectionInfo.fromJson(x as Map<String, dynamic>)];
        _sectionIndex.clear();
        _series = null;
      }

      final deepRaw = await _fetch('approfondimenti/index.json');
      if (deepRaw != null) {
        final json = jsonDecode(deepRaw) as Map<String, dynamic>;
        deepIndex = {
          for (final e in json.entries) e.key: {for (final x in e.value as List<dynamic>) '$x'},
        };
      }

      final progressRaw = await _fetch('traduzioni/index.json');
      if (progressRaw != null) {
        progress = ProgressInfo.fromJson(jsonDecode(progressRaw) as Map<String, dynamic>);
      }

      final upcomingRaw = await _fetch('screen/upcoming.json');
      if (upcomingRaw != null) {
        final list = (jsonDecode(upcomingRaw) as Map<String, dynamic>)['items'] as List<dynamic>;
        _upcoming = [for (final u in list) UpcomingItem.fromJson(u as Map<String, dynamic>)];
      }
    } catch (e) {
      error = 'Errore nel leggere i dati: $e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Scarica un file; se la rete non c'e' usa l'ultima copia salvata sul telefono.
  Future<String?> _fetch(String path) async {
    final file = await _cacheFile(path);
    try {
      final res = await http
          .get(Uri.parse('$dataBaseUrl/$path'))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode == 200) {
        final body = utf8.decode(res.bodyBytes);
        await file.parent.create(recursive: true);
        await file.writeAsString(body);
        return body;
      }
    } catch (_) {
      // Rete assente o lenta: si usa la copia salvata.
    }
    if (await file.exists()) return file.readAsString();
    return _prefs.getString('cache:$path'); // copie della versione 0.1
  }

  Future<File> _cacheFile(String path) async {
    _cacheDir ??= Directory('${(await getApplicationSupportDirectory()).path}/dati');
    return File('${_cacheDir!.path}/$path');
  }
}
