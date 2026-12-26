import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/song.dart';
import 'app_http.dart';
import 'deezer_service.dart';
import 'listening_stats.dart';
import 'playback_log_service.dart';
import 'wrapped_report.dart';

/// Totorify Wrapped: the year in music, counted on this device. Genres
/// and albums come from the public catalog of Deezer, the year a song first
/// came out from the one of iTunes (Deezer gives the year of the reissue).
/// Both are kept, so they are asked once.
class WrappedService {
  WrappedService._();
  static final WrappedService instance = WrappedService._();

  static const String _boxName = 'kreate_wrapped';

  /// Songs looked up in the catalog, those played most first.
  static const int _maxLookups = 200;

  /// The API allows 50 requests every 5 seconds, and the rest of the app asks
  /// too: two songs at a time, no faster than this each.
  static const Duration _pace = Duration(milliseconds: 500);

  /// iTunes answers some 20 requests a minute: fewer songs, one by one.
  static const int _maxYears = 50;
  static const Duration _yearPace = Duration(milliseconds: 3200);
  static const String _yearPrefix = 'anno:';

  Box? _box;
  final Map<String, DeezerAlbum> _albums = {};
  final Map<String, DeezerAlbum> _facts = {};

  /// Zero for a song iTunes does not have.
  final Map<String, int> _years = {};
  Future<void>? _running;

  /// Bumped when enough was read to tell the stories again.
  final ValueNotifier<int> updates = ValueNotifier<int>(0);

  /// How far the look up went, from 0 to 1; null when none is running.
  final ValueNotifier<double?> progress = ValueNotifier<double?>(null);

  /// The last Wrapped that is out, when there are listens for it.
  int? available([DateTime? now]) {
    final year = WrappedCalendar.latest(now ?? DateTime.now());
    return ListeningStats.instance.events.any((event) => event.at.year == year) ? year : null;
  }

  WrappedReport report(int year) =>
      WrappedReport.build(year, ListeningStats.instance.events, facts: _facts, years: _years);

  Future<Box?> _open() async {
    if (_box != null) return _box;
    try {
      _box = await Hive.openBox(_boxName);
    } catch (e) {
      PlaybackLogService.instance.error('WRAPPED', 'dati non leggibili, li rifaccio: $e');
      try {
        await Hive.deleteBoxFromDisk(_boxName);
        _box = await Hive.openBox(_boxName);
      } catch (_) {
        // Without a place to keep them the facts last until the app closes.
        return null;
      }
    }
    for (final raw in _box!.toMap().entries) {
      final key = '${raw.key}';
      if (raw.value case final int year) {
        if (key.startsWith(_yearPrefix)) _years[key.substring(_yearPrefix.length)] = year;
        continue;
      }
      final album = DeezerAlbum.fromMap(raw.value);
      if (album == null) continue;
      _facts[key] = album;
      _albums[album.id] = album;
    }
    return _box;
  }

  /// Reads genres and dates of the songs of [year]. Does nothing for those
  /// already known; what fails is asked again the next time.
  Future<void> prepare(int year) =>
      _running ??= _prepare(year).whenComplete(() {
        _running = null;
        progress.value = null;
        updates.value++;
      });

  Future<void> _prepare(int year) async {
    final box = await _open();
    final songs = report(year).songs;
    final undated = <(String, Song)>[
      for (final entry in songs.take(_maxYears))
        if (!_years.containsKey(WrappedReport.songKey(entry.song!)))
          (WrappedReport.songKey(entry.song!), entry.song!),
    ];
    await Future.wait([_readAlbums(box, songs), _readYears(box, undated)]);
  }

  Future<void> _readAlbums(Box? box, List<WrappedEntry> songs) async {
    final wanted = <(String, Song)>[
      for (final entry in songs.take(_maxLookups))
        if (!_facts.containsKey(WrappedReport.songKey(entry.song!)))
          (WrappedReport.songKey(entry.song!), entry.song!),
    ];
    if (wanted.isEmpty) return;
    progress.value = 0;
    var next = 0;
    var done = 0;
    var found = 0;
    Future<void> worker() async {
      while (next < wanted.length) {
        final (key, song) = wanted[next++];
        final pause = Future<void>.delayed(_pace);
        try {
          final album = await _albumOf(song);
          if (album != null) {
            _facts[key] = album;
            found++;
            await box?.put(key, album.toMap());
          }
        } catch (e) {
          debugPrint('WrappedService "${song.title}": $e');
        }
        progress.value = ++done / wanted.length;
        if (done % 25 == 0) updates.value++;
        // Offline: no reason to go through them all.
        if (done >= 12 && found == 0) next = wanted.length;
        await pause;
      }
    }

    await Future.wait([for (var i = 0; i < math.min(2, wanted.length); i++) worker()]);
    progress.value = null;
    updates.value++;
    PlaybackLogService.instance.log('WRAPPED', 'catalogo: $found brani su ${wanted.length}');
  }

  Future<void> _readYears(Box? box, List<(String, Song)> wanted) async {
    var read = 0;
    for (final (key, song) in wanted) {
      final pause = Future<void>.delayed(_yearPace);
      final year = await _yearOf(song);
      // Offline, or asked too much: the rest the next time.
      if (year == null) break;
      _years[key] = year;
      await box?.put('$_yearPrefix$key', year);
      if (++read % 10 == 0) updates.value++;
      await pause;
    }
    if (wanted.isNotEmpty) {
      PlaybackLogService.instance.log('WRAPPED', 'anni: $read brani su ${wanted.length}');
    }
  }

  /// The year [song] first came out: the earliest among the editions with its
  /// title and artist. Zero when there is none, null on failure.
  Future<int?> _yearOf(Song song) async {
    final artist = DeezerService.primaryArtist(song.artist);
    final query = Uri.encodeQueryComponent('$artist ${song.title}');
    try {
      final response = await appHttp
          .get(Uri.parse('https://itunes.apple.com/search?term=$query&entity=song&limit=50&country=IT'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return firstYear(song, data is Map ? data['results'] as List? ?? const [] : const []);
    } catch (e) {
      debugPrint('WrappedService anno di "${song.title}": $e');
      return null;
    }
  }

  @visibleForTesting
  static int firstYear(Song song, List<Object?> results) {
    // "Yesterday - Remastered 2009" and "Yesterday (Live)" are Yesterday too.
    String plain(String title) => DeezerService.normalize(title.split(' - ').first);
    final title = plain(song.title);
    final artist = DeezerService.normalize(DeezerService.primaryArtist(song.artist));
    var first = 0;
    for (final result in results) {
      if (result is! Map || title.isEmpty || artist.isEmpty) continue;
      if (plain('${result['trackName']}') != title) continue;
      if (!DeezerService.normalize('${result['artistName']}').contains(artist)) continue;
      final year = DateTime.tryParse('${result['releaseDate']}')?.year;
      if (year != null && (first == 0 || year < first)) first = year;
    }
    return first;
  }

  Future<DeezerAlbum?> _albumOf(Song song) async {
    final match = await DeezerService.instance.matchTrack(song);
    final id = match?.albumId;
    if (id == null) return null;
    final known = _albums[id];
    if (known != null) return known;
    final album = await DeezerService.instance.albumFacts(id);
    if (album != null) _albums[id] = album;
    return album;
  }
}
