import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../main.dart';
import '../../services/listening_stats.dart';
import '../../services/playback_log_service.dart';
import '../../services/storage_service.dart';
import '../../services/wrapped_report.dart';
import '../../services/wrapped_service.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import '../widgets/app_cover.dart';
import '../widgets/app_sheet.dart';
import '../widgets/bounce_button.dart';

part 'wrapped_stories.dart';

const List<String> _months = [
  'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno', //
  'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
];

String _date(DateTime day) => '${day.day} ${_months[day.month - 1]}';

/// 12345 → "12.345".
String _number(int value) => '$value'.replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+$)'),
  (_) => '.',
);

String _times(int plays) => plays == 1 ? '1 ascolto' : '${_number(plays)} ascolti';

/// The invitation at the top of the Home, from the day the Wrapped is out to
/// the end of January.
class WrappedBanner extends StatefulWidget {
  const WrappedBanner({super.key});

  @override
  State<WrappedBanner> createState() => _WrappedBannerState();
}

class _WrappedBannerState extends State<WrappedBanner> {
  Timer? _early;

  @override
  void initState() {
    super.initState();
    if (!WrappedCalendar.inSeason(DateTime.now())) return;
    // What the catalogs know is read before the Wrapped is opened, once the
    // app has finished starting.
    _early = Timer(const Duration(seconds: 10), () {
      final year = WrappedService.instance.available();
      if (year != null) unawaited(WrappedService.instance.prepare(year));
    });
  }

  @override
  void dispose() {
    _early?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ListeningStats.instance.changes,
      builder: (context, _, _) {
        final year = WrappedService.instance.available();
        if (year == null || !WrappedCalendar.inSeason(DateTime.now())) {
          return const SizedBox.shrink();
        }
        const look = _Look.intro;
        return Padding(
          padding: EdgeInsets.fromLTRB(PageSpacing.margin, 0, PageSpacing.margin, AppSpacing.lg),
          child: Semantics(
            button: true,
            label: 'Apri Totorify Wrapped $year',
            onTap: () => WrappedScreen.open(context, year),
            excludeSemantics: true,
            child: BounceButton(
              onPressed: () => WrappedScreen.open(context, year),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: CustomPaint(
                  painter: _Shapes(look, 3),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Totorify Wrapped $year',
                                style: TextStyle(
                                  color: look.ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Il tuo anno in musica è qui',
                                style: TextStyle(color: look.ink, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: look.ink, shape: BoxShape.circle),
                          child: Icon(AppIcons.play, color: look.paper, size: 26),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The year in music, told in stories: a tap on the right goes on, one on the
/// left goes back, a finger held down stops the time.
class WrappedScreen extends StatefulWidget {
  const WrappedScreen({super.key, required this.year});

  final int year;

  static void open(BuildContext context, int year) {
    PlaybackLogService.instance.log('UI', 'wrapped: apri $year');
    Navigator.of(context, rootNavigator: true).push(
      // Not a page to swipe back from: the cards inside swipe sideways.
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        pageBuilder: (_, _, _) => WrappedScreen(year: year),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends State<WrappedScreen> with SingleTickerProviderStateMixin {
  final WrappedService _service = WrappedService.instance;
  final GlobalKey _page = GlobalKey();
  late WrappedReport _report = _service.report(widget.year);
  late List<_Story> _stories = _storiesOf(_report);
  _Story _story = _Story.intro;
  bool _sharing = false;

  // Of the listening age: what the user guesses, and whether it was shown.
  double _guess = 30;
  bool _ageShown = false;

  late final AnimationController _clock;

  int get _index => math.max(0, _stories.indexOf(_story));

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: const Duration(seconds: 9))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _go(1);
      });
    _service.updates.addListener(_refresh);
    unawaited(_service.prepare(widget.year));
  }

  /// More is known of the songs: stories may join those there are.
  void _refresh() {
    if (!mounted) return;
    setState(() {
      _report = _service.report(widget.year);
      _stories = _storiesOf(_report);
      if (!_stories.contains(_story)) _story = _stories.last;
    });
  }

  @override
  void dispose() {
    _service.updates.removeListener(_refresh);
    _clock.dispose();
    super.dispose();
  }

  static List<_Story> _storiesOf(WrappedReport report) => [
    for (final story in _Story.values)
      if (story == _Story.intro || (report.enough && story.has(report))) story,
  ];

  /// Whether the story goes on by itself: not the first one, not where there
  /// is something to do, not for who asked for less motion or listens to the
  /// screen.
  bool get _runs {
    final features = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return !_story.waits &&
        _story != _stories.last &&
        !features.reduceMotion &&
        !features.disableAnimations &&
        !features.accessibleNavigation;
  }

  void _resume() {
    if (mounted && _runs) unawaited(_clock.forward());
  }

  void _go(int step) {
    final next = _index + step;
    if (next < 0) return;
    if (next >= _stories.length) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _story = _stories[next]);
    _clock.value = 0;
    _resume();
  }

  /// Stops the time while [action] is in front.
  Future<void> _hold(Future<void> Function() action) async {
    _clock.stop();
    await action();
    _resume();
  }

  Future<void> _share() async {
    final boundary = _page.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || _sharing) return;
    setState(() => _sharing = true);
    try {
      // The buttons leave the picture first.
      await WidgetsBinding.instance.endOfFrame;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/totorify_wrapped_${widget.year}_${_story.name}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      PlaybackLogService.instance.log('UI', 'wrapped: condivido ${_story.name}');
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      PlaybackLogService.instance.error('UI', 'condivisione del wrapped: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _savePlaylist() async {
    final title = 'I tuoi brani top ${widget.year}';
    final storage = StorageService.instance;
    if (storage.getPlaylists().any((playlist) => playlist.title == title)) {
      _say('"$title" è già nella tua libreria');
      return;
    }
    final songs = [for (final entry in _report.songs.take(100)) entry.song!];
    final playlist = await storage.createPlaylist(
      title,
      description: 'Dal tuo Totorify Wrapped',
      thumbnailUrl: songs.first.thumbnailUrl,
    );
    await storage.addSongsToPlaylist(playlist.id, songs);
    if (mounted) _say('"$title" è nella tua libreria');
  }

  void _playSample(WrappedEntry genre) {
    PlaybackLogService.instance.log('UI', 'wrapped: assaggio di ${genre.name}');
    // Time to listen: the next story waits for a tap.
    _clock.stop();
    unawaited(audioHandler.playSong(genre.song!));
    _say('${genre.name}: ${genre.song!.title}');
  }

  void _receipts(String title, List<WrappedEntry> entries) => unawaited(
    _hold(
      () => showAppSheet<void>(
        context,
        builder: (_) => _Receipt(title: title, year: widget.year, entries: entries),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final look = _story.look;
    final padding = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: look.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: look.paper,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // VoiceOver has buttons of its own in the bar.
          excludeFromSemantics: true,
          onTapUp: (details) =>
              _go(details.globalPosition.dx < MediaQuery.sizeOf(context).width * 0.3 ? -1 : 1),
          onLongPressStart: (_) => _clock.stop(),
          onLongPressEnd: (_) => _resume(),
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) > 350) Navigator.of(context).maybePop();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                key: _page,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: CustomPaint(
                    key: ValueKey(_story),
                    painter: _Shapes(look, _story.index),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        padding.top + 72,
                        AppSpacing.xl,
                        padding.bottom + AppSpacing.md,
                      ),
                      child: DefaultTextStyle(
                        // With the font the user chose.
                        style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                          color: look.ink,
                          fontSize: 16,
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                        child: Column(
                          children: [
                            Expanded(child: _Fit(child: _Sharing(_sharing, child: _content(look)))),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              'Totorify Wrapped ${widget.year}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: padding.top + 8,
                left: AppSpacing.md,
                right: AppSpacing.md,
                child: _bar(look),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(_Look look) => Column(
    children: [
      if (_stories.length > 1)
        ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _clock,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < _stories.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          value: i < _index ? 1 : (i > _index ? 0 : (_runs ? _clock.value : 1)),
                          color: look.ink,
                          backgroundColor: look.ink.withValues(alpha: 0.28),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      Row(
        children: [
          IconButton(
            tooltip: 'Chiudi',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(AppIcons.close, color: look.ink),
          ),
          const Spacer(),
          if (MediaQuery.accessibleNavigationOf(context)) ...[
            if (_index > 0)
              IconButton(
                tooltip: 'Storia precedente',
                onPressed: () => _go(-1),
                icon: Icon(AppIcons.previous, color: look.ink),
              ),
            if (_index < _stories.length - 1)
              IconButton(
                tooltip: 'Storia successiva',
                onPressed: () => _go(1),
                icon: Icon(AppIcons.next, color: look.ink),
              ),
          ],
          if (_report.enough && _story != _Story.intro)
            IconButton(
              tooltip: 'Condividi',
              onPressed: _sharing ? null : () => unawaited(_hold(_share)),
              icon: Icon(AppIcons.share, color: look.ink),
            ),
        ],
      ),
    ],
  );

  Widget _content(_Look look) {
    final report = _report;
    switch (_story) {
      case _Story.intro:
        return _intro(look);
      case _Story.minutes:
        return _Minutes(report);
      case _Story.introTrack:
        return _IntroTrack(report.intro!);
      case _Story.genres:
        return _Genres(report, look, onPlay: _playSample);
      case _Story.age:
        return _Age(
          report,
          look,
          guess: _guess,
          shown: _ageShown,
          onGuess: (value) => setState(() => _guess = value),
          onShow: () => setState(() => _ageShown = true),
        );
      case _Story.journey:
        return _Journey(report);
      case _Story.songs:
        return _Top(
          title: 'I tuoi brani top',
          entries: report.songs,
          look: look,
          onReceipt: () => _receipts('Brani', report.songs),
          extra: _Pill('Salva la playlist', AppIcons.playlist, look, () => unawaited(_savePlaylist())),
        );
      case _Story.status:
        return _PortraitStory(
          'La tua situazione sentimentale con la musica',
          report.status!,
        );
      case _Story.artists:
        return _Top(
          title: 'I tuoi artisti top',
          subtitle: '${_number(report.artistCount)} artisti in tutto',
          entries: report.artists,
          look: look,
          circle: true,
          onReceipt: () => _receipts('Artisti', report.artists),
        );
      case _Story.cards:
        return _Cards(report.cards);
      case _Story.albums:
        return _Crate(
          report.albums,
          look,
          onReceipt: () => _receipts('Album', report.albums),
        );
      case _Story.playlists:
        return _Top(
          title: 'Le tue playlist top',
          entries: report.playlists,
          look: look,
          onReceipt: () => _receipts('Playlist', report.playlists),
        );
      case _Story.place:
        return _PortraitStory(
          'Se il tuo anno in musica fosse un posto',
          report.place!,
          songs: report.songs.take(3).toList(),
        );
      case _Story.past:
        return _Past(report);
      case _Story.summary:
        return _Summary(report, look);
    }
  }

  Widget _intro(_Look look) {
    final report = _report;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Big('Il tuo\nanno in\nmusica', size: 62),
        const SizedBox(height: AppSpacing.lg),
        if (report.enough) ...[
          Text(
            'Dal ${_date(report.from)} al ${_date(report.until)} ${report.year}'
            '${report.partial ? ': gli ascolti di prima non sono stati registrati' : ''}.',
          ),
          const SizedBox(height: AppSpacing.xl),
          _Pill('Inizia', AppIcons.play, look, () => _go(1)),
          const SizedBox(height: AppSpacing.md),
          // Keeps its room, so nothing moves when it is done.
          SizedBox(
            height: 40,
            child: ValueListenableBuilder<double?>(
              valueListenable: _service.progress,
              builder: (context, value, _) => value == null
                  ? const SizedBox.shrink()
                  : Text(
                      'Leggo generi e anni dei tuoi brani: ${(value * 100).round()}%. '
                      'Se inizi ora, quelle storie arrivano appena pronte.',
                      style: const TextStyle(fontSize: 13),
                    ),
            ),
          ),
        ] else
          Text(
            'Servono almeno ${WrappedReport.minSongs} brani e ${WrappedReport.minArtists} artisti '
            'diversi, ascoltati per 30 secondi o più. Finora: ${report.songCount} brani e '
            '${report.artistCount} artisti nel ${report.year}.',
          ),
      ],
    );
  }
}
