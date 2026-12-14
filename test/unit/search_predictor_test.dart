import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kreate_ios/models/artist.dart';
import 'package:kreate_ios/models/song.dart';
import 'package:kreate_ios/services/search_predictor.dart';
import 'package:kreate_ios/services/ytmusic_catalog_service.dart';

Song track(String title, String artist, {String? id, String? album}) => Song(
      id: id ?? '$title|$artist',
      title: title,
      artist: artist,
      album: album,
      duration: Duration.zero,
      thumbnailUrl: '',
    );

SongEntity song(String title, String artist, {bool video = false, String? id}) =>
    SongEntity(track(title, artist, id: id), isVideo: video);

String nameOf(SearchEntity entity) => switch (entity) {
      SongEntity(:final song) => song.title,
      ArtistEntity(:final artist) => artist.name,
      AlbumEntity(:final album) => album.title,
    };

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  group('parsing the suggestions of YouTube Music', () {
    // The endpoint answers in two shapes: both carry the same rows.
    for (final name in ['yt_suggestions_sections.json', 'yt_suggestions_shelf.json']) {
      test('reads searches and things from $name', () {
        final found = YTMusicCatalogService.parseSuggestions(fixture(name));

        expect(found.queries, hasLength(6));
        expect(found.queries.first, 'geolier');
        expect(found.queries, contains('geolier achille lauro'));

        final artist = found.entities.whereType<ArtistEntity>().single.artist;
        expect(artist.name, 'Geolier');
        expect(artist.id, startsWith('UC'));
        expect(artist.audience, isNotEmpty);

        final songs = found.entities.whereType<SongEntity>().toList();
        final stelle = songs.firstWhere((s) => s.song.title == 'STELLE');
        expect(stelle.song.artist, 'Geolier');
        expect(stelle.song.album, 'TUTTO È POSSIBILE');
        expect(stelle.song.id, isNotEmpty);
        expect(stelle.isVideo, isFalse);

        final album = found.entities.whereType<AlbumEntity>().single.album;
        expect(album.artist, 'Geolier');
        expect(album.year, '2026');
      });
    }

    test('an answer with nothing in it is empty', () {
      expect(YTMusicCatalogService.parseSuggestions({'contents': []}).isEmpty, isTrue);
    });
  });

  group('words', () {
    test('accents and punctuation do not count', () {
      expect(SearchPredictor.words("Tutto ciò che c'è"), ['tutto', 'cio', 'che', 'c', 'e']);
      expect(SearchPredictor.words('A\$AP Rocky'), ['asap', 'rocky']);
    });

    test('a half typed last word matches', () {
      expect(SearchPredictor.holdsAll('blinding li', 'Blinding Lights The Weeknd'), isTrue);
      expect(SearchPredictor.holdsAll('blinding lx', 'Blinding Lights The Weeknd'), isFalse);
      expect(SearchPredictor.holdsAll('weeknd blind', 'Blinding Lights The Weeknd'), isTrue);
    });
  });

  group('ranking what is typed', () {
    // What the catalog answered for "blinding li", in its order.
    final blinding = <SearchEntity>[
      song('Blinding Lights', 'The Weeknd', id: 'J7p4bzqLvCw'),
      song('Blinding Lights (Official Audio)', 'The Weeknd', video: true, id: 'fHI8X4OXluQ'),
      song('Save Your Tears', 'The Weeknd'),
      song('Blinding Lights (Live)', 'The Weeknd'),
      song('Blinding Lights (slowed to perfection)', 'TommyMuzzic'),
    ];

    test('the studio song first, its video left out, a song of other words last', () {
      final ranked = SearchPredictor.rank('blinding li', blinding).map(nameOf).toList();
      expect(ranked.first, 'Blinding Lights');
      expect(ranked, isNot(contains('Blinding Lights (Official Audio)')));
      expect(ranked.last, 'Save Your Tears');
      expect(ranked.indexOf('Blinding Lights (Live)'),
          lessThan(ranked.indexOf('Save Your Tears')));
    });

    test('a version asked for is not pushed down', () {
      final ranked = SearchPredictor.rank('blinding lights live', blinding).map(nameOf).toList();
      expect(ranked.first, 'Blinding Lights (Live)');
    });

    test('an artist whose whole name was typed comes first', () {
      final ranked = SearchPredictor.rank('geolier', [
        song('PER NOI (feat. Achille Lauro)', 'Geolier'),
        const ArtistEntity(Artist(id: 'UC1', name: 'Geolier', imageUrl: '')),
        song('STELLE', 'Geolier'),
      ]);
      expect(ranked.first, isA<ArtistEntity>());
    });

    test('a song of the library beats a stranger that fits as well', () {
      final mine = SearchPredictor.fromLibrary(
        'stel',
        history: [track('STELLE', 'Geolier'), track('Altro', 'Nessuno')],
        favorites: const [],
      );
      expect(mine.map((e) => e.song.title), ['STELLE']);
      final ranked = SearchPredictor.rank(
        'stel',
        [song('Stella stellina', 'Ermal Meta')],
        library: mine,
      );
      expect(nameOf(ranked.first), 'STELLE');
      expect(ranked, hasLength(2));
    });

    test('the artists the user listens to lift their songs', () {
      final catalog = [song('Luna', 'Someone Else'), song('Luna', 'Geolier')];
      final plain = SearchPredictor.rank('luna', catalog);
      expect((plain.first as SongEntity).song.artist, 'Someone Else');
      final mine = SearchPredictor.rank(
        'luna',
        catalog,
        affinity: SearchPredictor.artistAffinity(
          [for (var i = 0; i < 10; i++) track('Song $i', 'Geolier')],
          const [],
        ),
      );
      expect((mine.first as SongEntity).song.artist, 'Geolier');
    });

    test('the same song from the library and the catalog is shown once', () {
      final mine = SearchPredictor.fromLibrary(
        'blind',
        history: [track('Blinding Lights', 'The Weeknd', id: 'J7p4bzqLvCw')],
        favorites: const [],
      );
      final ranked = SearchPredictor.rank('blind', blinding, library: mine);
      expect(ranked.where((e) => e is SongEntity && e.song.id == 'J7p4bzqLvCw'), hasLength(1));
    });

    test('the same song under another id is shown once, the library one', () {
      final mine = SearchPredictor.fromLibrary(
        'blind',
        history: [track('Blinding Lights', 'The Weeknd', id: 'spotify_abc')],
        favorites: const [],
      );
      final ranked = SearchPredictor.rank('blind', blinding, library: mine);
      final studio = ranked.whereType<SongEntity>().where((e) => e.song.title == 'Blinding Lights');
      expect(studio.map((e) => e.song.id), ['spotify_abc']);
    });
  });

  group('completions', () {
    test('said once, past searches that begin alike first', () {
      final out = SearchPredictor.completions(
        'blinding li',
        ['blinding lights the weeknd', 'blinding lights', 'blinding lights – the weeknd'],
        recent: ['blinding lights slowed', 'geolier', 'blinding li'],
      );
      expect(out.first, ('blinding lights slowed', true));
      expect(out.map((e) => e.$1),
          ['blinding lights slowed', 'blinding lights the weeknd', 'blinding lights']);
    });
  });

  test('predict: the library first, the catalog after, past searches as completions', () {
    final library = LibraryIndex.of(
      history: [track('STELLE', 'Geolier', id: 'mine')],
      favorites: const [],
    );
    final out = SearchPredictor.predict(
      'stel',
      catalog: CatalogSuggestions(
        queries: const ['stelle geolier', 'stella stellina'],
        entities: [song('Stella stellina', 'Ermal Meta')],
      ),
      library: library,
      recent: const ['stelle cadenti'],
    );
    expect(out.entities.map(nameOf), ['STELLE', 'Stella stellina']);
    expect(out.queries.first, ('stelle cadenti', true));
    expect(library.topArtists, ['Geolier']);
  });

  test('top artists: most listened first, saved songs weigh more', () {
    final top = SearchPredictor.topArtists(
      [track('a', 'Anna'), track('b', 'Anna'), track('f', 'Anna'), track('c', 'Lazza'), track('g', 'Lazza')],
      [track('d', 'Lazza'), track('e', 'Mina')],
    );
    expect(top.take(2), ['Lazza', 'Anna']);
    expect(top, contains('Mina'));
  });
}
