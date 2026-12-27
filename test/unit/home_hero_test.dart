import 'package:flutter_test/flutter_test.dart';
import 'package:kreate_ios/models/song.dart';
import 'package:kreate_ios/ui/widgets/home_hero.dart';

Song _song(String id, {bool cover = true}) => Song(
      id: id,
      title: id,
      artist: 'a',
      duration: const Duration(seconds: 200),
      thumbnailUrl: cover ? 'https://example.test/$id.png' : '',
    );

List<String> _ids(List<Song> songs) => [for (final song in songs) song.id];

void main() {
  test('the song playing comes first, then the most played, then the last ones', () {
    final songs = HomeHero.pick(
      current: _song('now'),
      top: _song('top'),
      history: [_song('b'), _song('c')],
    );
    expect(_ids(songs), ['now', 'top', 'b', 'c']);
  });

  test('a song is there once', () {
    final songs = HomeHero.pick(
      current: _song('a'),
      top: _song('a'),
      history: [_song('a'), _song('b'), _song('b')],
    );
    expect(_ids(songs), ['a', 'b']);
  });

  test('songs without a picture are left out', () {
    final songs = HomeHero.pick(
      current: _song('now', cover: false),
      history: [_song('a', cover: false), _song('b')],
    );
    expect(_ids(songs), ['b']);
  });

  test('nothing played yet, nothing to show; and never too many', () {
    expect(HomeHero.pick(history: const []), isEmpty);
    final many = [for (var i = 0; i < 40; i++) _song('s$i')];
    expect(HomeHero.pick(history: many), hasLength(HomeHero.maxSongs));
  });
}
