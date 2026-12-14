import '../models/song.dart';
import 'track_matcher_service.dart';
import 'ytmusic_catalog_service.dart';

/// What the search shows while a query is typed: the songs, artists and
/// releases it is most likely to be, then the searches to complete it into.
class SearchPredictions {
  final List<SearchEntity> entities;

  /// Completed searches: (text, true when the user searched it before).
  final List<(String, bool)> queries;

  const SearchPredictions({this.entities = const [], this.queries = const []});

  bool get isEmpty => entities.isEmpty && queries.isEmpty;
}

/// Turns a half-typed query into predictions, Spotify style: what the user
/// already listens to first, then what the catalog recognizes, each judged
/// against every word typed so far (the last one may be half a word).
///
/// Only pure functions: the screen hands in the library and the catalog's
/// answer, so the ranking runs at every keystroke and is tested without
/// network.
class SearchPredictor {
  SearchPredictor._();

  static const int maxEntities = 7;
  static const int maxQueries = 6;
  static const int maxFromLibrary = 3;

  static const Map<String, String> _folded = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
    'ñ': 'n', 'ç': 'c', 'ß': 'ss', '\$': 's',
  };

  /// Lowercase words of [text] without accents: "Tutto ciò" and "tutto
  /// cio" are the same search. A "$" counts as an "s" (A$AP, Ke$ha).
  static List<String> words(String text) {
    final buffer = StringBuffer();
    for (final rune in text.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_folded[char] ?? char);
    }
    final clean = YTMusicCatalogService.normalize(buffer.toString());
    return clean.isEmpty ? const [] : clean.split(' ');
  }

  /// How many of the [query] words [text] holds: each must begin one of its
  /// words, the last one may be half typed.
  static int _matched(List<String> query, List<String> text) =>
      query.where((word) => text.any((w) => w.startsWith(word))).length;

  /// How well [text] answers [query], from 0 to 1: the share of the query
  /// words it holds, with a bonus when it begins with what was typed.
  static double relevance(String query, String text) =>
      _relevance(words(query), words(text));

  static double _relevance(List<String> q, List<String> t) {
    if (q.isEmpty) return 0;
    var score = _matched(q, t) / q.length;
    final typed = q.join(' ');
    final whole = t.join(' ');
    if (whole.startsWith(typed)) score += 0.35;
    if (whole == typed) score += 0.15;
    return score;
  }

  /// True when [text] holds every word of [query] (the last one may be
  /// half typed).
  static bool holdsAll(String query, String text) {
    final q = words(query);
    return q.isNotEmpty && _matched(q, words(text)) == q.length;
  }

  // Between the names of a credit: "A, B", "A & B", "A feat. B", "A x B".
  static final RegExp _artistSeparator =
      RegExp(r',|&| feat\.? | ft\.? | x ', caseSensitive: false);

  /// How much the user listens to each artist, by their history and the
  /// songs they saved: a saved song counts more than a play.
  static Map<String, int> artistAffinity(List<Song> history, List<Song> favorites) {
    final affinity = <String, int>{};
    void add(Song song, int weight) {
      for (final name in song.artist.split(_artistSeparator)) {
        final key = words(name).join(' ');
        if (key.isNotEmpty) affinity[key] = (affinity[key] ?? 0) + weight;
      }
    }

    for (final song in history) {
      add(song, 1);
    }
    for (final song in favorites) {
      add(song, 2);
    }
    return affinity;
  }

  static int _affinityOf(String artist, Map<String, int> affinity) {
    var best = 0;
    for (final name in artist.split(_artistSeparator)) {
      final value = affinity[words(name).join(' ')] ?? 0;
      if (value > best) best = value;
    }
    return best;
  }

  /// The artists the user listens to most, most first.
  static List<String> topArtists(
    List<Song> history,
    List<Song> favorites, {
    int limit = 8,
  }) {
    final shown = <String, String>{};
    for (final song in [...favorites, ...history]) {
      final name = song.artist.split(',').first.trim();
      final key = words(name).join(' ');
      if (key.isNotEmpty && name != 'Artista sconosciuto') shown.putIfAbsent(key, () => name);
    }
    final affinity = artistAffinity(history, favorites);
    final keys = shown.keys.toList()
      ..sort((a, b) => (affinity[b] ?? 0).compareTo(affinity[a] ?? 0));
    return [for (final key in keys.take(limit)) shown[key]!];
  }

  /// Songs of the library that [query] may mean: saved and recently played
  /// ones holding every word typed, the best answer first.
  static List<SongEntity> fromLibrary(
    String query, {
    required List<Song> history,
    required List<Song> favorites,
    List<Song> playlists = const [],
    int limit = maxFromLibrary,
  }) =>
      LibraryIndex.of(history: history, favorites: favorites, playlists: playlists)
          .match(query, limit: limit);

  // Versions nobody looks for unless they name them.
  static final RegExp _otherVersion = RegExp(
    r'\b(live|remix|acoustic|acustica|unplugged|cover|karaoke|instrumental|acapella|'
    r'a cappella|strumentale|sped up|slowed|reverb|nightcore|8d|lyrics?|testo|mashup)\b',
    caseSensitive: false,
  );

  /// The words a thing is found by: its name and who made it.
  static String textOf(SearchEntity entity) => switch (entity) {
        SongEntity(:final song) => '${song.title} ${song.artist} ${song.album ?? ''}',
        ArtistEntity(:final artist) => artist.name,
        AlbumEntity(:final album) => '${album.title} ${album.artist}',
      };

  static String _nameOf(SearchEntity entity) => switch (entity) {
        SongEntity(:final song) => song.title,
        ArtistEntity(:final artist) => artist.name,
        AlbumEntity(:final album) => album.title,
      };

  /// The [library] songs and the catalog's [catalog] things in the order
  /// the user most likely wants them. The catalog's own order (it knows
  /// what is popular) is the starting point; each is then judged on how
  /// much of the query it holds, whether it is a version not asked for, and
  /// how much the user listens to it.
  static List<SearchEntity> rank(
    String query,
    List<SearchEntity> catalog, {
    List<SongEntity> library = const [],
    Map<String, int> affinity = const {},
    Set<String> knownSongIds = const {},
  }) {
    final q = words(query);
    if (q.isEmpty) return const [];
    final asksVersion = _otherVersion.hasMatch(q.join(' '));

    // A video that is the same song as a track in the list is left out:
    // the track plays the same, with the album's sound.
    final tracks = [
      for (final entity in catalog)
        if (entity is SongEntity && !entity.isVideo) entity.song,
    ];
    final matcher = TrackMatcherService.instance;
    bool isCopy(SearchEntity entity) =>
        entity is SongEntity &&
        entity.isVideo &&
        tracks.any((track) => matcher.isVideoOf(entity.song, track));

    final scored = <String, (SearchEntity, double)>{};
    void consider(SearchEntity entity, double base) {
      final text = textOf(entity);
      final name = _nameOf(entity);
      final matched = _matched(q, words(text));
      var score = base;
      score += 3.0 * matched / q.length;
      if (matched == q.length) score += 2.0;
      score += 1.5 * relevance(query, name);

      switch (entity) {
        case SongEntity(:final song, :final isVideo, :final fromLibrary):
          if (isVideo) score -= 0.6;
          if (fromLibrary || knownSongIds.contains(song.id)) score += 1.2;
          if (!asksVersion && _otherVersion.hasMatch(song.title)) score -= 1.8;
          if (!asksVersion && YTMusicCatalogService.isAlteredVersion(song.title)) score -= 1.5;
          score += (_affinityOf(song.artist, affinity).clamp(0, 12)) * 0.08;
        case ArtistEntity(:final artist):
          // An artist whose whole name was typed is the answer.
          final whole = words(artist.name).join(' ');
          if (whole == q.join(' ')) score += 1.5;
          score += (_affinityOf(artist.name, affinity).clamp(0, 12)) * 0.08;
        case AlbumEntity(:final album):
          score += (_affinityOf(album.artist, affinity).clamp(0, 12)) * 0.05;
      }
      final key = entity.key;
      final previous = scored[key];
      if (previous == null || previous.$2 < score) scored[key] = (entity, score);
    }

    for (var i = 0; i < catalog.length; i++) {
      final entity = catalog[i];
      if (isCopy(entity)) continue;
      // The first places of the catalog weigh a little: it knows what is
      // popular, the query alone does not.
      consider(entity, 0.9 * (1 - i / (catalog.length + 1)));
    }
    for (final entity in library) {
      consider(entity, 0.4);
    }

    final ranked = scored.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
    // The same song under two ids (the one the user played, the catalog's
    // own) is shown once, the higher one: the library's, when it is there.
    final shownSongs = <String>{};
    bool firstTime(SearchEntity entity) {
      if (entity is! SongEntity) return true;
      final artist = entity.song.artist.split(_artistSeparator).first;
      return shownSongs.add('${words(entity.song.title).join(' ')}|${words(artist).join(' ')}');
    }

    // Things that hold none of the words (a song found by its lyrics, a
    // neighbour of the artist) stay, but after every real match.
    return [
      for (final (entity, _) in ranked)
        if (firstTime(entity)) entity,
    ].take(maxEntities).toList();
  }

  /// The searches to complete [query] into: the user's own past searches
  /// that begin like it first, then the catalog's, each said once.
  static List<(String, bool)> completions(
    String query,
    List<String> catalog, {
    List<String> recent = const [],
  }) {
    final typed = words(query).join(' ');
    if (typed.isEmpty) return const [];
    final seen = <String>{};
    final out = <(String, bool)>[];
    void add(String text, bool mine) {
      final key = words(text).join(' ');
      if (key.isEmpty || !seen.add(key)) return;
      out.add((text, mine));
    }

    for (final past in recent) {
      final key = words(past).join(' ');
      if (key != typed && key.startsWith(typed)) add(past, true);
      if (out.length >= 2) break;
    }
    for (final text in catalog) {
      add(text, false);
    }
    return out.take(maxQueries).toList();
  }

  /// Everything shown while [query] is typed.
  static SearchPredictions predict(
    String query, {
    CatalogSuggestions catalog = const CatalogSuggestions(),
    LibraryIndex? library,
    List<String> recent = const [],
  }) {
    final index = library ?? LibraryIndex.empty;
    return SearchPredictions(
      entities: rank(
        query,
        catalog.entities,
        library: index.match(query),
        affinity: index.affinity,
        knownSongIds: index.knownIds,
      ),
      queries: completions(query, catalog.queries, recent: recent),
    );
  }
}

/// The library made ready to be searched at every key: the words of every
/// song worked out once, and how much the user listens to each artist.
/// Built again only when the history, the saved songs or the playlists
/// change.
class LibraryIndex {
  LibraryIndex._(this._entries, this.affinity, this.knownIds, this.topArtists);

  static final LibraryIndex empty = LibraryIndex._(const [], const {}, const {}, const []);

  /// (song, words of its title, words of title and artist, head start).
  final List<(Song, List<String>, List<String>, double)> _entries;

  /// How much the user listens to each artist (`SearchPredictor.artistAffinity`).
  final Map<String, int> affinity;

  /// Songs played or saved.
  final Set<String> knownIds;

  /// The artists the user listens to most, most first.
  final List<String> topArtists;

  factory LibraryIndex.of({
    required List<Song> history,
    required List<Song> favorites,
    List<Song> playlists = const [],
  }) {
    final best = <String, (Song, double)>{};
    void add(Song song, double bonus) {
      final previous = best[song.id];
      if (previous == null || previous.$2 < bonus) best[song.id] = (song, bonus);
    }

    for (var i = 0; i < history.length; i++) {
      // The latest plays a little ahead of the older ones.
      add(history[i], 0.6 * (1 - i / history.length));
    }
    for (final song in favorites) {
      add(song, 0.8);
    }
    for (final song in playlists) {
      add(song, 0.3);
    }
    return LibraryIndex._(
      [
        for (final (song, bonus) in best.values)
          (
            song,
            SearchPredictor.words(song.title),
            SearchPredictor.words('${song.title} ${song.artist}'),
            bonus,
          ),
      ],
      SearchPredictor.artistAffinity(history, favorites),
      {for (final s in favorites) s.id, for (final s in history) s.id},
      SearchPredictor.topArtists(history, favorites),
    );
  }

  /// Songs holding every word of [query], the best answer first.
  List<SongEntity> match(String query, {int limit = SearchPredictor.maxFromLibrary}) {
    final q = SearchPredictor.words(query);
    if (q.isEmpty || _entries.isEmpty) return const [];
    final scored = <(Song, double)>[];
    for (final (song, title, all, bonus) in _entries) {
      if (SearchPredictor._matched(q, all) != q.length) continue;
      final score =
          SearchPredictor._relevance(q, title) * 2 + SearchPredictor._relevance(q, all) + bonus;
      scored.add((song, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (song, _) in scored.take(limit)) SongEntity(song, fromLibrary: true)];
  }
}
