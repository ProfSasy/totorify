import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import 'deezer_service.dart';
import 'listening_stats.dart';

/// When the Wrapped of a year comes out, and the days it counts.
class WrappedCalendar {
  WrappedCalendar._();

  /// The day Spotify publishes its own: the first Wednesday of December, as
  /// in 2024, 2025 and 2026.
  static DateTime release(int year) {
    final first = DateTime(year, 12);
    return DateTime(year, 12, 1 + (DateTime.wednesday - first.weekday) % 7);
  }

  /// The last Wrapped that is out.
  static int latest(DateTime now) => now.isBefore(release(now.year)) ? now.year - 1 : now.year;

  /// Whether the Home announces it: from the day it is out to the end of
  /// January.
  static bool inSeason(DateTime now) => !now.isBefore(release(now.year)) || now.month == 1;

  /// Spotify counts from 1 January to 15 November. The listens may begin
  /// late in the year (the app was new): with less than three months of
  /// them by then, the rest of the year counts too. The end is excluded.
  static (DateTime, DateTime) window(int year, Iterable<PlayEvent> events) {
    final start = DateTime(year);
    final end = DateTime(year, 11, 16);
    DateTime? first;
    for (final event in events) {
      if (event.at.isBefore(start)) continue;
      if (first == null || event.at.isBefore(first)) first = event.at;
    }
    final late = first == null || first.isAfter(DateTime(year, 8, 15));
    return (start, late ? DateTime(year + 1) : end);
  }
}

/// Something ranked in the Wrapped, with its plays month by month.
@immutable
class WrappedEntry {
  const WrappedEntry({
    required this.name,
    this.detail = '',
    this.cover = '',
    this.song,
    required this.plays,
    required this.time,
    required this.months,
    required this.first,
  });

  final String name;
  final String detail;
  final String cover;

  /// The song itself, or one that stands for the entry.
  final Song? song;
  final int plays;
  final Duration time;

  /// Plays in each of the twelve months.
  final List<int> months;

  /// The first listen ever noted, also of a year before.
  final DateTime first;
}

/// The card of one of the artists played most.
@immutable
class ArtistCard {
  const ArtistCard({
    required this.artist,
    required this.topSong,
    required this.songs,
    required this.days,
    required this.power,
  });

  final WrappedEntry artist;
  final Song topSong;

  /// Different songs heard, and different days with the artist.
  final int songs;
  final int days;

  /// From 1 to 1000: how much, how often and how widely the artist was heard.
  final int power;
}

/// A year before this one, for the time machine.
typedef PastYear = ({int year, Duration time, String artist, Song song});

/// A name and a line about it: the sound status, the listening place.
typedef Portrait = ({String title, String text});

/// Everything the Wrapped of a year tells, counted from the listens and from
/// what the catalogs know of the songs, by [songKey]: their album ([facts])
/// and the year they first came out ([years]). No network and no storage in
/// here.
class WrappedReport {
  WrappedReport._(this.year, this.from, this.until);

  final int year;

  /// The days counted: the first one with a listen, and the last included.
  final DateTime from;
  final DateTime until;

  Duration time = Duration.zero;
  int plays = 0;
  int activeDays = 0;
  int songCount = 0;
  int artistCount = 0;
  int genreCount = 0;

  /// Whether the listens begin well into the year: the app was new then.
  bool get partial => from.month > 2;

  /// The first song heard in the year.
  PlayEvent? intro;
  DateTime? busiestDay;
  Duration busiestTime = Duration.zero;

  List<WrappedEntry> songs = const [];
  List<WrappedEntry> artists = const [];
  List<WrappedEntry> albums = const [];
  List<WrappedEntry> genres = const [];
  List<WrappedEntry> playlists = const [];
  List<ArtistCard> cards = const [];
  List<PastYear> past = const [];

  /// The listening age with the five years of music it comes from.
  ({int age, int from, int to})? age;
  Portrait? status;
  Portrait? place;

  /// What Spotify asks for a Wrapped.
  static const int minSongs = 30;
  static const int minArtists = 5;

  bool get enough => songCount >= minSongs && artistCount >= minArtists;

  static final RegExp _noise = RegExp(
    r'[\(\[][^\)\]]*\b(?:feat|ft|featuring|with|prod|official|ufficiale|video|audio|lyrics?|testo|visualizer|remaster(?:ed)?)\b[^\)\]]*[\)\]]',
    caseSensitive: false,
  );
  static final RegExp _brackets = RegExp(r'[\(\)\[\]]');

  /// The same song from Deezer, Spotify and YouTube has three ids: it is one
  /// by title and first artist. A live or a remix stays a song of its own.
  static String songKey(Song song) {
    // Asked for every listen of the year: read once for every song.
    if (_keys.length > 20000) _keys.clear();
    return _keys[(song.title, song.artist)] ??= _songKey(song);
  }

  static final Map<(String, String), String> _keys = {};

  static String _songKey(Song song) {
    final title = DeezerService.normalize(
      song.title.replaceAll(_noise, ' ').replaceAll(_brackets, ' '),
    );
    // Nothing but signs in the title: taken as it is written.
    return '${title.isEmpty ? song.title : title}|${ListeningStats.mainArtist(song.artist).toLowerCase()}';
  }

  static final RegExp _separators = RegExp(r',|&| feat\.? | ft\.? | x ', caseSensitive: false);

  factory WrappedReport.build(
    int year,
    List<PlayEvent> events, {
    Map<String, DeezerAlbum> facts = const {},
    Map<String, int> years = const {},
  }) {
    final (start, end) = WrappedCalendar.window(year, events);
    final counted = [
      for (final event in events)
        if (!event.at.isBefore(start) && event.at.isBefore(end)) event,
    ]..sort((a, b) => a.at.compareTo(b.at));
    final report = WrappedReport._(
      year,
      counted.isEmpty ? start : counted.first.at,
      counted.isEmpty ? end.subtract(const Duration(hours: 1)) : counted.last.at,
    );
    if (counted.isEmpty) return report;

    // First listens, looking at every year.
    final firstSong = <String, DateTime>{};
    final firstArtist = <String, DateTime>{};
    void earliest(Map<String, DateTime> map, String key, DateTime at) {
      final known = map[key];
      if (known == null || at.isBefore(known)) map[key] = at;
    }

    for (final event in events) {
      earliest(firstSong, songKey(event.song), event.at);
      earliest(firstArtist, _artistKey(event.song), event.at);
    }

    final songs = <String, _Tally>{};
    final artists = <String, _Tally>{};
    final albums = <String, _Tally>{};
    final genres = <String, _Tally>{};
    final playlists = <String, _Tally>{};
    final albumFacts = <String, DeezerAlbum>{};
    final days = <DateTime, Duration>{};
    final mainArtists = {for (final event in counted) _artistKey(event.song)};

    for (final event in counted) {
      final song = event.song;
      final key = songKey(song);
      report.time += event.listened;
      final day = DateTime(event.at.year, event.at.month, event.at.day);
      days[day] = (days[day] ?? Duration.zero) + event.listened;

      songs.putIfAbsent(key, () => _Tally(song.title, song.artist)).add(event, key);

      final names = song.artist.split(_separators);
      final main = ListeningStats.mainArtist(song.artist);
      if (main.isNotEmpty) {
        artists.putIfAbsent(main.toLowerCase(), () => _Tally(main, '')).add(event, key);
      }
      // Who is featured gets half a play, when it is an artist of the year in
      // its own right: "Tyler, The Creator" must not make two.
      for (final name in names.skip(1)) {
        final other = name.trim().toLowerCase();
        if (other == main.toLowerCase() || !mainArtists.contains(other)) continue;
        artists.putIfAbsent(other, () => _Tally(name.trim(), '')).bonus += 0.5;
      }

      final album = facts[key];
      if (album != null) {
        // The catalog spreads the songs of an album over its editions
        // (deluxe, explicit, anniversary): they are one, the shortest.
        final title = DeezerService.normalize(album.title);
        final edition = '${title.isEmpty ? album.title : title}|${album.artist.toLowerCase()}';
        final known = albumFacts[edition];
        if (known == null || _fuller(album, known)) albumFacts[edition] = album;
        albums.putIfAbsent(edition, () => _Tally(album.title, album.artist)).add(event, key);
        for (final genre in album.genres) {
          genres.putIfAbsent(genre, () => _Tally(genre, '')).add(event, key);
        }
      }

      final origin = event.from;
      if (origin != null) {
        playlists.putIfAbsent(origin.id, () => _Tally(origin.title, '')).add(event, key);
      }
    }
    // Only what was played, not only featured in something.
    artists.removeWhere((_, tally) => tally.plays == 0);

    report
      ..intro = counted.first
      ..plays = counted.length
      ..activeDays = days.length
      ..songCount = songs.length
      ..artistCount = artists.length
      ..genreCount = genres.length;
    for (final MapEntry(key: day, value: time) in days.entries) {
      if (time > report.busiestTime) {
        report
          ..busiestDay = day
          ..busiestTime = time;
      }
    }

    List<_Tally> ranked(Iterable<_Tally> all, num Function(_Tally) score) => all.toList()
      ..sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        return byScore != 0 ? byScore : b.time.compareTo(a.time);
      });

    report.songs = [
      for (final MapEntry(:key, :value) in (songs.entries.toList()
        ..sort((a, b) => b.value.plays != a.value.plays
            ? b.value.plays.compareTo(a.value.plays)
            : b.value.time.compareTo(a.value.time))))
        value.entry(firstSong[key]!, cover: value.song.thumbnailUrl),
    ];

    final topArtists = ranked(artists.values, (t) => t.plays + t.bonus);
    report.artists = [
      for (final tally in topArtists) tally.entry(firstArtist[tally.name.toLowerCase()]!),
    ];
    report.cards = [
      for (final (index, tally) in topArtists.take(5).indexed)
        ArtistCard(
          artist: report.artists[index],
          topSong: tally.song,
          songs: tally.keys.length,
          days: tally.days.length,
          power: _power(tally),
        ),
    ];

    // An album: 70% of its songs heard, or 15 of them; no singles, EPs or
    // compilations. Often and evenly beats one song on repeat.
    final heard = <_Tally, DeezerAlbum>{
      for (final MapEntry(:key, :value) in albums.entries)
        if (albumFacts[key]! case final album
            when album.type == 'album' &&
                album.tracks > 0 &&
                (value.keys.length >= 15 || value.keys.length / album.tracks >= 0.7))
          value: album,
    };
    report.albums = [
      for (final tally in ranked(
        heard.keys,
        (t) => t.plays * math.min(1, t.keys.length / heard[t]!.tracks),
      ))
        tally.entry(tally.firstAt!, name: heard[tally]!.title, cover: heard[tally]!.coverUrl),
    ];

    if (genres.length >= 3) {
      report.genres = [
        for (final tally in ranked(genres.values, (t) => t.plays)) tally.entry(tally.firstAt!),
      ];
    }
    report.playlists = [
      for (final tally in ranked(playlists.values, (t) => t.plays))
        if (tally.plays >= 5) tally.entry(tally.firstAt!, detail: '${tally.keys.length} brani diversi'),
    ];

    report
      ..age = _ageOf(year, songs, years)
      ..past = _pastOf(year, events);
    if (report.enough) {
      report
        ..status = _statusOf(report, topArtists)
        ..place = _placeOf(counted, facts);
    }
    return report;
  }

  /// Whether [album] stands for its editions better than [other]: an album
  /// before a single of the same name, then the one with fewer extras.
  static bool _fuller(DeezerAlbum album, DeezerAlbum other) {
    final full = album.type == 'album';
    if (full != (other.type == 'album')) return full;
    if (album.tracks != other.tracks) return album.tracks > 0 && album.tracks < other.tracks;
    return album.title.length < other.title.length;
  }

  static String _artistKey(Song song) => ListeningStats.mainArtist(song.artist).toLowerCase();

  /// Spotify does not say how its score is made: this one is ours, half for
  /// the time, the rest for the days and for the different songs.
  static int _power(_Tally tally) {
    double fill(num value, num full) => 1 - math.exp(-2 * value / full);
    final score = 0.5 * fill(tally.time.inMinutes, 900) +
        0.3 * fill(tally.days.length, 90) +
        0.2 * fill(tally.keys.length, 30);
    return (score * 1000).round().clamp(1, 1000);
  }

  /// The five years of music played most were, in theory, those between 16
  /// and 21. Spotify compares with people of the same age; there is nobody
  /// to compare with here, so it is an estimate.
  static ({int age, int from, int to})? _ageOf(
    int year,
    Map<String, _Tally> songs,
    Map<String, int> years,
  ) {
    final plays = <int, int>{};
    final tracks = <int, int>{};
    for (final MapEntry(:key, :value) in songs.entries) {
      final released = years[key];
      if (released == null || released < 1900 || released > year) continue;
      plays[released] = (plays[released] ?? 0) + value.plays;
      tracks[released] = (tracks[released] ?? 0) + 1;
    }
    int sum(Map<int, int> map, int from) =>
        [for (var y = from; y < from + 5; y++) map[y] ?? 0].fold(0, (a, b) => a + b);
    int? best;
    for (final from in {for (final y in plays.keys) for (var s = y - 4; s <= y; s++) s}) {
      if (from + 4 > year || sum(tracks, from) < 5) continue;
      final better = best == null ? 1 : sum(plays, from).compareTo(sum(plays, best));
      if (better > 0 || (better == 0 && from > best!)) best = from;
    }
    if (best == null) return null;
    // 18 or 19 in the middle year of the five.
    return (age: math.max(16, year - (best + 2) + 18), from: best, to: best + 4);
  }

  static List<PastYear> _pastOf(int year, List<PlayEvent> events) {
    final years = <int, List<PlayEvent>>{};
    for (final event in events) {
      if (event.at.year < year) (years[event.at.year] ??= []).add(event);
    }
    final found = <PastYear>[];
    for (final MapEntry(key: past, value: heard) in years.entries) {
      final songs = <String, _Tally>{};
      final artists = <String, _Tally>{};
      for (final event in heard) {
        final key = songKey(event.song);
        final main = ListeningStats.mainArtist(event.song.artist);
        songs.putIfAbsent(key, () => _Tally(event.song.title, '')).add(event, key);
        artists.putIfAbsent(main.toLowerCase(), () => _Tally(main, '')).add(event, key);
      }
      if (songs.length < minArtists) continue;
      _Tally top(Map<String, _Tally> all) =>
          all.values.reduce((a, b) => b.plays > a.plays ? b : a);
      found.add((
        year: past,
        time: heard.fold(Duration.zero, (sum, event) => sum + event.listened),
        artist: top(artists).name,
        song: top(songs).song,
      ));
    }
    return found..sort((a, b) => b.year.compareTo(a.year));
  }

  /// One of six, as Spotify's: it publishes the idea and not the rules, so
  /// names and thresholds are ours.
  static Portrait _statusOf(WrappedReport report, List<_Tally> artists) {
    final first = artists[0];
    final second = artists[1];
    final share = first.plays / report.plays;
    if (share >= 0.3) {
      return (
        title: 'Storia seria',
        text: '${first.name} si prende il ${(share * 100).round()}% dei tuoi ascolti. '
            'Qui c\'è del tenero.',
      );
    }
    if (second.plays >= first.plays * 0.8 && (first.plays + second.plays) / report.plays >= 0.25) {
      return (
        title: 'Triangolo amoroso',
        text: '${first.name} o ${second.name}? Quest\'anno non hai saputo scegliere.',
      );
    }
    if (report.artistCount / report.plays >= 0.4) {
      return (
        title: 'Single',
        text: '${report.artistCount} artisti diversi: conosci tutti e non ti leghi a nessuno.',
      );
    }
    if (report.plays / report.songCount >= 5) {
      return (
        title: 'Ritorno di fiamma',
        text: 'Ogni brano l\'hai ascoltato in media '
            '${(report.plays / report.songCount).round()} volte. Torni sempre da chi ami.',
      );
    }
    if (report.genreCount >= 8) {
      return (
        title: 'Relazione aperta',
        text: '${report.genreCount} generi diversi, e nessuno si è offeso.',
      );
    }
    return (
      title: 'È complicato',
      text: 'Un po\' di vecchie fiamme, un po\' di incontri nuovi: non ti si può definire.',
    );
  }

  /// Where the year sounds like it was spent, by the hours and the genres.
  /// Null when nothing stands out: Spotify too leaves it out then.
  static Portrait? _placeOf(List<PlayEvent> events, Map<String, DeezerAlbum> facts) {
    double share(bool Function(PlayEvent) test) => events.where(test).length / events.length;
    bool hours(PlayEvent event, int from, int to) => event.at.hour >= from && event.at.hour < to;
    bool genre(PlayEvent event, RegExp names) =>
        facts[songKey(event.song)]?.genres.any(names.hasMatch) ?? false;
    RegExp any(String names) => RegExp(names, caseSensitive: false);
    final weekend = events.where((e) => e.at.weekday >= DateTime.saturday).length / events.length;

    // How far each goes over what an ordinary year would have.
    final places = <(double, Portrait)>[
      (
        share((e) => hours(e, 0, 5)) / 0.18,
        (title: 'Una stazione della metro a mezzanotte', text: 'Quando gli altri dormono, tu premi play.'),
      ),
      (
        share((e) => hours(e, 5, 9)) / 0.28,
        (title: 'Il primo treno del mattino', text: 'La tua musica comincia prima del sole.'),
      ),
      (
        share((e) => hours(e, 9, 13)) / 0.42,
        (title: 'Un bar con i tavolini al sole', text: 'Le tue mattine hanno sempre un sottofondo.'),
      ),
      (
        share((e) => hours(e, 14, 18)) / 0.45,
        (title: 'Una biblioteca nel pomeriggio', text: 'Cuffie in testa, e il pomeriggio vola.'),
      ),
      (
        share((e) => hours(e, 18, 21)) / 0.36,
        (title: 'La strada verso casa al tramonto', text: 'Il meglio arriva quando la giornata finisce.'),
      ),
      (
        share((e) => hours(e, 21, 24)) / 0.34,
        (title: 'Un tetto con le luci della città', text: 'La sera è tua, e si sente.'),
      ),
      (weekend / 0.46, (title: 'Un viaggio nel fine settimana', text: 'Sabato e domenica alzi il volume.')),
      (
        share((e) => genre(e, any('dance|electro|techno|house'))) / 0.4,
        (title: 'Una pista da ballo alle tre', text: 'I bassi hanno deciso per te.'),
      ),
      (
        share((e) => genre(e, any('rock|metal|alternativ'))) / 0.45,
        (title: 'La prima fila di un concerto', text: 'Chitarre alte e niente voce il giorno dopo.'),
      ),
      (
        share((e) => genre(e, any('jazz|class|soul|blues'))) / 0.35,
        (title: 'Un locale con le luci basse', text: 'Un tavolo d\'angolo e un disco che gira.'),
      ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return places.first.$1 >= 1 ? places.first.$2 : null;
  }
}

/// Counts one song, artist, album, genre or playlist.
class _Tally {
  _Tally(this.name, this.detail);

  final String name;
  final String detail;
  int plays = 0;
  double bonus = 0;
  Duration time = Duration.zero;
  final List<int> months = List.filled(12, 0);
  final Set<DateTime> days = {};
  final Map<String, (Song, int)> _songs = {};
  DateTime? firstAt;

  Iterable<String> get keys => _songs.keys;

  /// The song heard most, among those counted.
  Song get song => _songs.values.reduce((a, b) => b.$2 > a.$2 ? b : a).$1;

  void add(PlayEvent event, String key) {
    plays++;
    time += event.listened;
    months[event.at.month - 1]++;
    days.add(DateTime(event.at.year, event.at.month, event.at.day));
    // The latest reading of the song: its cover may have been upgraded.
    _songs[key] = (event.song, (_songs[key]?.$2 ?? 0) + 1);
    if (firstAt == null || event.at.isBefore(firstAt!)) firstAt = event.at;
  }

  WrappedEntry entry(DateTime first, {String? name, String? cover, String? detail}) => WrappedEntry(
    name: name ?? this.name,
    detail: detail ?? this.detail,
    cover: cover ?? song.thumbnailUrl,
    song: song,
    plays: plays,
    time: time,
    months: List.unmodifiable(months),
    first: first,
  );
}
