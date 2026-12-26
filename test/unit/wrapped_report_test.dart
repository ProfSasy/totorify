import 'package:flutter_test/flutter_test.dart';
import 'package:kreate_ios/models/song.dart';
import 'package:kreate_ios/services/deezer_service.dart';
import 'package:kreate_ios/services/listening_stats.dart';
import 'package:kreate_ios/services/wrapped_report.dart';
import 'package:kreate_ios/services/wrapped_service.dart';

Song song(String title, {String artist = 'Marea', String? id}) => Song(
  id: id ?? 'id_$title$artist',
  title: title,
  artist: artist,
  duration: const Duration(minutes: 3),
  thumbnailUrl: '',
);

PlayEvent play(Song song, DateTime at, {PlayOrigin? from, int minutes = 3}) =>
    PlayEvent(song, at, Duration(minutes: minutes), from: from);

DeezerAlbum album(
  String id, {
  String type = 'album',
  int tracks = 10,
  String? title,
  List<String> genres = const ['Pop'],
}) => DeezerAlbum(
  id: id,
  title: title ?? 'Album $id',
  artist: 'Marea',
  coverUrl: 'cover_$id',
  type: type,
  tracks: tracks,
  released: 2015,
  genres: genres,
);

void main() {
  final march = DateTime(2026, 3, 1, 12);

  group('calendar', () {
    test('it is out with the one of Spotify, the first Wednesday of December', () {
      expect(WrappedCalendar.release(2024), DateTime(2024, 12, 4));
      expect(WrappedCalendar.release(2025), DateTime(2025, 12, 3));
      expect(WrappedCalendar.release(2026), DateTime(2026, 12, 2));
      // A December that starts on the day itself.
      expect(WrappedCalendar.release(2027), DateTime(2027, 12));
    });

    test('until then the last one is of the year before', () {
      expect(WrappedCalendar.latest(DateTime(2026, 12, 1, 23, 59)), 2025);
      expect(WrappedCalendar.latest(DateTime(2026, 12, 2)), 2026);
      expect(WrappedCalendar.latest(DateTime(2027, 2)), 2026);
    });

    test('the Home announces it to the end of January', () {
      expect(WrappedCalendar.inSeason(DateTime(2026, 12)), isFalse);
      expect(WrappedCalendar.inSeason(DateTime(2026, 12, 26)), isTrue);
      expect(WrappedCalendar.inSeason(DateTime(2027, 1, 31)), isTrue);
      expect(WrappedCalendar.inSeason(DateTime(2027, 2)), isFalse);
    });

    test('it counts to 15 November, to the end of the year when it started late', () {
      final before = play(song('a'), DateTime(2026, 11, 15, 23));
      final after = play(song('b'), DateTime(2026, 11, 16));
      final usual = WrappedReport.build(2026, [play(song('c'), march), before, after]);
      expect(usual.plays, 2);
      expect(usual.until, before.at);

      final late = WrappedReport.build(2026, [
        play(song('c'), DateTime(2026, 10, 15)),
        before,
        after,
        play(song('d'), DateTime(2027)),
      ]);
      expect(late.plays, 3);
      expect(late.from, DateTime(2026, 10, 15));
    });
  });

  test('without listens there is nothing to tell', () {
    final report = WrappedReport.build(2026, const []);
    expect(report.enough, isFalse);
    expect(report.intro, isNull);
    expect(report.songs, isEmpty);
  });

  test('it takes 30 songs and 5 artists', () {
    List<PlayEvent> year(int songs, int artists) => [
      for (var i = 0; i < songs; i++) play(song('Brano $i', artist: 'Artista ${i % artists}'), march),
    ];
    expect(WrappedReport.build(2026, year(30, 5)).enough, isTrue);
    expect(WrappedReport.build(2026, year(29, 5)).enough, isFalse);
    expect(WrappedReport.build(2026, year(30, 4)).enough, isFalse);
  });

  test('a song is one wherever it came from; a live is another', () {
    final report = WrappedReport.build(2026, [
      play(song('Alba (feat. Lumen)', id: 'deezer_1'), march),
      play(song('Alba (Official Video)', id: 'yt', artist: 'Marea, Lumen'), march),
      play(song('Alba', id: 'spotify_1'), march),
      play(song('Alba (Live)'), march),
      play(song('???'), march),
      play(song('!!!'), march),
    ]);
    expect(report.songCount, 4);
    expect(report.songs.first.plays, 3);
  });

  test('the ranking counts plays, and the months add up to them', () {
    final report = WrappedReport.build(2026, [
      play(song('a'), DateTime(2026, 2, 3), minutes: 9),
      play(song('b'), DateTime(2026, 2, 4)),
      play(song('b'), DateTime(2026, 5, 4)),
      play(song('b'), DateTime(2025, 7, 4)),
    ]);
    expect(report.intro!.song.title, 'a');
    expect(report.time, const Duration(minutes: 15));
    expect(report.busiestDay, DateTime(2026, 2, 3));
    final first = report.songs.first;
    expect(first.name, 'b');
    expect(first.months, [0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]);
    // Discovered the year before.
    expect(first.first, DateTime(2025, 7, 4));
  });

  test('who is featured counts half, and a comma in a name makes no artist', () {
    final report = WrappedReport.build(2026, [
      play(song('a', artist: 'Marea'), march),
      play(song('b', artist: 'Lumen'), march),
      play(song('c', artist: 'Quiete feat. Lumen'), march),
      play(song('d', artist: 'Tyler, The Creator'), march),
    ]);
    expect(report.artists.first.name, 'Lumen');
    expect(report.artists.map((a) => a.name), isNot(contains('The Creator')));
    expect(report.artistCount, 4);
  });

  test('an album needs most of its songs; singles and compilations are out', () {
    final facts = <String, DeezerAlbum>{};
    final events = <PlayEvent>[];
    void hear(String id, int songs, DeezerAlbum album) {
      for (var i = 0; i < songs; i++) {
        final heard = song('$id $i');
        facts[WrappedReport.songKey(heard)] = album;
        events.add(play(heard, march));
      }
    }

    hear('intero', 7, album('intero'));
    hear('meta', 6, album('meta'));
    hear('lungo', 15, album('lungo', tracks: 40));
    hear('singolo', 1, album('singolo', type: 'single', tracks: 1));
    hear('raccolta', 10, album('raccolta', type: 'compile'));
    final report = WrappedReport.build(2026, events, facts: facts);
    expect(report.albums.map((a) => a.cover), unorderedEquals(['cover_intero', 'cover_lungo']));
    // One genre only: not a story.
    expect(report.genres, isEmpty);
  });

  test('the editions of an album are one', () {
    final facts = <String, DeezerAlbum>{};
    final events = <PlayEvent>[];
    for (var i = 0; i < 8; i++) {
      final heard = song('$i');
      facts[WrappedReport.songKey(heard)] = i.isEven
          ? album('a', title: 'Alba (Deluxe Edition)', tracks: 18)
          : album('b', title: 'Alba', tracks: 10);
      events.add(play(heard, march));
    }
    final albums = WrappedReport.build(2026, events, facts: facts).albums;
    expect(albums.single.name, 'Alba');
    expect(albums.single.plays, 8);
  });

  test('a song is as old as its first edition', () {
    Map<String, Object?> found(String title, String artist, int year) => {
      'trackName': title,
      'artistName': artist,
      'releaseDate': '$year-05-01T07:00:00Z',
    };
    final yesterday = song('Yesterday - Remastered 2009', artist: 'The Beatles');
    expect(
      WrappedService.firstYear(yesterday, [
        found('Yesterday (Remastered)', 'The Beatles', 2009),
        found('Yesterday', 'The Beatles', 1965),
        found('Yesterday', 'Altri', 1950),
        found('Yesterday Once More', 'The Beatles', 1940),
      ]),
      1965,
    );
    expect(WrappedService.firstYear(yesterday, const []), 0);
  });

  test('a playlist needs five plays from it', () {
    const often = PlayOrigin('p1', 'Corsa');
    const rarely = PlayOrigin('p2', 'Cena');
    final report = WrappedReport.build(2026, [
      for (var i = 0; i < 5; i++) play(song('$i'), march, from: often),
      for (var i = 0; i < 4; i++) play(song('$i'), march, from: rarely),
    ]);
    expect(report.playlists.map((p) => p.name), ['Corsa']);
  });

  test('the listening age comes from the five years played most', () {
    final years = <String, int>{};
    final events = <PlayEvent>[];
    for (var i = 0; i < 5; i++) {
      final old = song('vecchio $i');
      years[WrappedReport.songKey(old)] = 1984 + i;
      events.addAll([play(old, march), play(old, march)]);
    }
    for (var i = 0; i < 4; i++) {
      final recent = song('nuovo $i');
      years[WrappedReport.songKey(recent)] = 2025;
      events.addAll([for (var k = 0; k < 9; k++) play(recent, march)]);
    }
    // The recent songs are played more, but four are too few.
    final age = WrappedReport.build(2026, events, years: years).age!;
    expect((age.from, age.to, age.age), (1984, 1988, 58));
    expect(WrappedReport.build(2026, events).age, isNull);
  });

  test('the time machine looks at every past year on its own', () {
    final report = WrappedReport.build(2026, [
      play(song('oggi'), march),
      for (var i = 0; i < 5; i++) play(song('ieri $i', artist: 'Lumen'), DateTime(2025, 12, 1 + i)),
      play(song('uno solo'), DateTime(2024, 5)),
    ]);
    expect(report.past.map((p) => p.year), [2025]);
    expect(report.past.single.artist, 'Lumen');
  });

  test('listens keep their playlist, and those of older versions still read', () {
    final event = play(song('a'), march, from: const PlayOrigin('p1', 'Corsa'));
    final back = PlayEvent.fromMap(event.toMap())!;
    expect((back.from!.id, back.from!.title), ('p1', 'Corsa'));
    final old = play(song('a'), march).toMap();
    expect(old.containsKey('p'), isFalse);
    expect(PlayEvent.fromMap(old)!.from, isNull);
  });
}
