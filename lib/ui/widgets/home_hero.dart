import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart' show MediaItem;
import 'package:flutter/material.dart';

import '../../models/song.dart';
import '../../services/audio_handler.dart';
import '../../services/listening_stats.dart';
import '../../services/playback_log_service.dart';
import '../../services/storage_service.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import 'app_cover.dart';
import 'bounce_button.dart';
import 'player_sheet.dart';
import 'slow_beat.dart';

/// The top of the Home, edge to edge under the clock: songs, large, that
/// melt into the page and are leafed through sideways
/// (`AppSettings.homeHero`). The first is the one playing.
class HomeHero extends StatefulWidget {
  const HomeHero({
    super.key,
    required this.audioHandler,
    required this.onPlay,
    required this.empty,
  });

  final AudioPlayerHandler audioHandler;

  /// Plays a song that is not the current one, with what follows it.
  final void Function(Song song, List<Song> queue) onPlay;

  /// Shown while there is no song to show.
  final Widget empty;

  static const int maxSongs = 10;

  /// The songs to leaf through: the [current] one, the most played, then
  /// the last ones played. Each once, and only with a picture.
  static List<Song> pick({Song? current, Song? top, required List<Song> history}) {
    final seen = <String>{};
    return [
      for (final song in [?current, ?top, ...history])
        if (song.thumbnailUrl.isNotEmpty && seen.add(song.id)) song,
    ].take(maxSongs).toList();
  }

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> {
  final PageController _pages = PageController();
  late final StreamSubscription<MediaItem?> _playing;
  final ValueNotifier<int> _page = ValueNotifier<int>(0);

  // Kept as it is while the user leafs through it: playing one of the songs
  // puts it first in the history, and must not move the pages.
  List<Song> _songs = const [];
  String? _topId;
  String? _currentId;

  @override
  void initState() {
    super.initState();
    _currentId = widget.audioHandler.currentSong?.id;
    _pick();
    _playing = widget.audioHandler.mediaItem.listen((_) => _follow());
    StorageService.instance.historyNotifier.addListener(_onHistory);
  }

  @override
  void dispose() {
    _playing.cancel();
    StorageService.instance.historyNotifier.removeListener(_onHistory);
    _pages.dispose();
    _page.dispose();
    super.dispose();
  }

  void _pick() {
    final top = ListeningStats.instance.topSongs(StatsPeriod.month, limit: 1).firstOrNull;
    final repeated = top != null && top.plays >= 2 ? top.item : null;
    _topId = repeated?.id;
    _songs = HomeHero.pick(
      current: widget.audioHandler.currentSong,
      top: repeated,
      history: StorageService.instance.historyNotifier.value,
    );
  }

  void _onHistory() {
    // The first song ever, or a history the user has just emptied.
    if (_songs.isNotEmpty && StorageService.instance.historyNotifier.value.isNotEmpty) return;
    _rebuild(null);
  }

  bool _tabOnScreen = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tabOnScreen = TickerMode.valuesOf(context).enabled;
    _readyAround(_page.value);
  }

  /// Whether the user has the pages before their eyes: not in another tab,
  /// under the player, or with the phone locked.
  bool get _watched {
    final state = WidgetsBinding.instance.lifecycleState;
    return _tabOnScreen &&
        !PlayerSheet.isOpen &&
        (state == null || state == AppLifecycleState.resumed);
  }

  /// Another song plays: its page comes on screen, unless the user is
  /// looking at a page of another one.
  void _follow() {
    final id = widget.audioHandler.currentSong?.id;
    if (!mounted || id == null || id == _currentId) return;
    final seen = _songs.elementAtOrNull(_page.value)?.id;
    final watched = _watched;
    final follows = !watched || _currentId == null || seen == null || seen == _currentId;
    _currentId = id;
    final known = _songs.indexWhere((song) => song.id == id);
    if (known < 0) {
      _rebuild(follows ? null : seen);
    } else if (follows && watched && _pages.hasClients) {
      _pages.animateToPage(
        known,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    } else if (follows) {
      // No frame would move an animation nobody sees: there at once.
      _page.value = known;
      if (_pages.hasClients) _pages.jumpToPage(known);
    }
  }

  /// Picks the songs again, and stays on the page of [stayOn] if it is
  /// still there.
  void _rebuild(String? stayOn) {
    if (!mounted) return;
    setState(_pick);
    final index = stayOn == null ? 0 : _songs.indexWhere((song) => song.id == stayOn);
    _page.value = index < 0 ? 0 : index;
    if (_pages.hasClients) _pages.jumpToPage(_page.value);
  }

  void _press(Song song, {required bool current, required bool playing}) {
    PlaybackLogService.instance.log(
      'UI',
      'home: ${playing ? 'pausa' : 'play'} in evidenza "${song.title}"',
    );
    if (playing) {
      widget.audioHandler.pause();
    } else if (current) {
      // From where it was, not from the start.
      widget.audioHandler.play();
    } else {
      final shown = {for (final s in _songs) s.id};
      widget.onPlay(song, [
        ..._songs,
        for (final s in StorageService.instance.historyNotifier.value)
          if (shown.add(s.id)) s,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_songs.isEmpty) return widget.empty;
    final size = MediaQuery.sizeOf(context);
    final page = Scrollable.of(context).position;
    final height = (size.width * 1.12).clamp(0.0, size.height * 0.56);
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Pulled down past its top (to refresh), the picture grows with
          // the finger: its upper edge never comes on screen.
          AnimatedBuilder(
            animation: page,
            builder: (context, child) {
              final pull = page.hasPixels ? math.max(0.0, -page.pixels) : 0.0;
              return Positioned(
                top: -pull,
                left: 0,
                right: 0,
                height: height + pull,
                child: child!,
              );
            },
            child: MeltingPicture.of(
              child: AnimatedBuilder(
                animation: _pages,
                builder: (context, _) => _Covers(songs: _songs, at: _at),
              ),
            ),
          ),
          PageView.builder(
            controller: _pages,
            allowImplicitScrolling: true,
            itemCount: _songs.length,
            onPageChanged: (page) {
              _page.value = page;
              _readyAround(page);
            },
            itemBuilder: (context, index) => _buildPage(context, index, size.width),
          ),
          if (_songs.length > 1)
            Positioned(
              // Under the buttons, which slide past with their pages.
              left: 0,
              right: 0,
              bottom: 4,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _page,
                    builder: (context, page, _) => _Dots(count: _songs.length, page: page),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Where the pages are, also between one and the next.
  double get _at => _pages.hasClients && _pages.position.haveDimensions
      ? _pages.page!.clamp(0.0, _songs.length - 1.0)
      : _page.value.toDouble();

  /// The pictures at the sides are ready before the finger moves.
  void _readyAround(int page) {
    for (final index in [page - 1, page + 1]) {
      if (index < 0 || index >= _songs.length) continue;
      precacheImage(imageProviderFor(_songs[index].thumbnailUrl), context, onError: (_, _) {});
    }
  }

  /// The words of a page. They move much less than the finger and fade, so
  /// that those of two pages are never on screen together.
  Widget _buildPage(BuildContext context, int index, double width) {
    final song = _songs[index];
    return AnimatedBuilder(
      animation: _pages,
      builder: (context, child) {
        final away = index - _at;
        return Opacity(
          opacity: (1 - away.abs() * 2.2).clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(-away * width * 0.72, 0), child: child),
        );
      },
      child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: PageSpacing.margin,
          right: PageSpacing.margin,
          bottom: AppSpacing.lg,
          child: ValueListenableBuilder<(String?, bool)>(
            valueListenable: widget.audioHandler.playbackIndicator,
            builder: (context, indicator, _) {
              final current = widget.audioHandler.currentSong?.id == song.id;
              return _Caption(
                song: song,
                label: switch ((current, indicator.$2)) {
                  (true, true) => 'In riproduzione',
                  (true, false) => 'Riprendi da qui',
                  _ when song.id == _topId => 'Il più ascoltato del mese',
                  _ => 'Ascoltato di recente',
                },
                playing: current && indicator.$2,
                onPressed: () => _press(
                  song,
                  current: current,
                  playing: current && indicator.$2,
                ),
              );
            },
          ),
        ),
      ],
      ),
    );
  }
}

/// The covers, one over the other and always edge to edge: the next one
/// comes out of the one before as the finger moves, settling into place.
class _Covers extends StatelessWidget {
  const _Covers({required this.songs, required this.at});

  final List<Song> songs;
  final double at;

  static const double _zoom = 0.14;

  @override
  Widget build(BuildContext context) {
    final under = at.floor();
    final part = at - under;
    final zoom = SlowBeat.reducedMotion ? 0.0 : _zoom;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Whole under the other: fading both, the page would show through.
        _cover(songs[under], scale: 1 + zoom * part),
        if (part > 0 && under + 1 < songs.length)
          _cover(
            songs[under + 1],
            scale: 1 + zoom * (1 - part),
            opacity: Curves.easeInOut.transform(part),
          ),
      ],
    );
  }

  Widget _cover(Song song, {required double scale, double opacity = 1}) => ClipRect(
        key: ValueKey(song.id),
        child: Transform.scale(
          scale: scale,
          child: Image(
            image: imageProviderFor(song.thumbnailUrl),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            opacity: AlwaysStoppedAnimation(opacity),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
}

/// Why the song is here, its name and the button.
class _Caption extends StatelessWidget {
  const _Caption({
    required this.song,
    required this.label,
    required this.playing,
    required this.onPressed,
  });

  final Song song;
  final String label;
  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final action = playing ? 'Pausa' : 'Riproduci';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.tileSubtitle(cs).copyWith(color: cs.onSurface)),
        const SizedBox(height: 2),
        Text(
          song.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppText.songTitle(cs),
        ),
        const SizedBox(height: 2),
        Text(
          song.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.tileSubtitle(cs).copyWith(fontSize: 14),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          button: true,
          label: '$action ${song.title}',
          onTap: onPressed,
          excludeSemantics: true,
          child: BounceButton(
            onPressed: onPressed,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 20, 9),
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.88),
                borderRadius: AppRadius.chip,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(playing ? AppIcons.pause : AppIcons.play, size: 22, color: cs.surfaceDim),
                  const SizedBox(width: 6),
                  Text(action, style: AppText.action(cs).copyWith(color: cs.surfaceDim)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Which page one is on: a longer dot among the others.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.page});

  final int count;
  final int page;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: AppMotion.base,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: i == page ? 14 : 5,
            height: 5,
            decoration: BoxDecoration(
              color: i == page
                  ? AppTheme.lift(cs.primary, 0.5)
                  : cs.onSurface.withValues(alpha: 0.32),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

/// A picture that fills its room, darkens under the clock and fades out
/// towards the bottom, into whatever is behind it.
class MeltingPicture extends StatelessWidget {
  const MeltingPicture({super.key, required String this.url}) : child = null;

  /// The same for a [child] that fills the room itself.
  const MeltingPicture.of({super.key, required Widget this.child}) : url = null;

  final String? url;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final dim = Theme.of(context).colorScheme.surfaceDim;
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black, Colors.black, Color(0x59000000), Colors.transparent],
          stops: [0.0, 0.42, 0.74, 1.0],
        ).createShader(rect),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Also on a white cover: dark behind the whole top bar, and
              // again behind the text at the bottom.
              colors: [
                dim.withValues(alpha: 0.66),
                dim.withValues(alpha: 0.56),
                dim.withValues(alpha: 0),
                dim.withValues(alpha: 0),
                dim.withValues(alpha: 0.72),
              ],
              stops: const [0.0, 0.24, 0.42, 0.46, 0.74],
            ),
          ),
          child: child ?? (url!.isEmpty
              ? null
              : Image(
                  image: imageProviderFor(url!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                )),
        ),
      ),
    );
  }
}
