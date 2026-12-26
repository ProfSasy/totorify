import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../models/artist.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../services/ai_mix_service.dart';
import '../../services/ai_service.dart';
import '../../services/app_settings.dart';
import '../../services/library_extras.dart';
import '../../services/listening_stats.dart';
import '../../services/audio_handler.dart';
import '../../services/auth_service.dart';
import '../../services/playback_log_service.dart';
import '../../services/recommendation_service.dart';
import '../../services/spotify_catalog_service.dart';
import '../../services/storage_service.dart';
import '../../services/wrapped_service.dart';
import '../app_navigation.dart';
import '../home_layout.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import '../widgets/app_cover.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/bounce_button.dart';
import '../widgets/cover_card.dart';
import '../widgets/filter_pill.dart';
import '../widgets/home_hero.dart';
import '../widgets/page_effect.dart';
import '../widgets/player_sheet.dart';
import '../widgets/section_header.dart';
import '../widgets/song_options_sheet.dart';
import '../widgets/song_tile.dart';
import '../widgets/top_bar.dart';
import 'artist_screen.dart';
import 'history_screen.dart';
import 'settings/settings_kit.dart' show askText;
import 'stats_screen.dart';
import 'wrapped_screen.dart';
import 'playlist_screen.dart';
import '../theme/app_route.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerHandler audioHandler;

  const HomeScreen({super.key, required this.audioHandler});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Each chip is a Spotify editorial playlist.
  static final List<String> _categories =
      SpotifyCatalogService.homeCategories.keys.toList();
  static const int _categorySongs = 30;
  static const int _quickTiles = 8;
  String _selectedCategory = _categories.first;

  List<Song> _trendingSongs = [];
  bool _isLoading = true;
  int _trendingGeneration = 0;

  /// What is being opened (a playlist or a mix): its card shows a spinner
  /// and nothing else can be opened meanwhile.
  String? _openingId;

  // "Mix" cards: one per artist the user plays most.
  List<Artist> _mixArtists = const [];
  String _mixSignature = '';

  String? _savedUserName;
  final ValueNotifier<bool> _barSolid = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    AuthService.instance.addListener(_onAuthChanged);
    StorageService.instance.historyNotifier.addListener(_refreshMixes);
    // The sections are drawn again when the user moves or hides one.
    AppSettings.instance.homeSections.addListener(_onAuthChanged);
    AppSettings.instance.homeHiddenSections.addListener(_onAuthChanged);
    AuthService.instance.getSavedUserName().then((name) {
      if (!mounted || name == null || name.isEmpty) return;
      setState(() => _savedUserName = name);
    });
    _fetchTrending();
    _refreshMixes();
  }

  void _onAuthChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AuthService.instance.removeListener(_onAuthChanged);
    StorageService.instance.historyNotifier.removeListener(_refreshMixes);
    AppSettings.instance.homeSections.removeListener(_onAuthChanged);
    AppSettings.instance.homeHiddenSections.removeListener(_onAuthChanged);
    _barSolid.dispose();
    super.dispose();
  }

  Future<void> _fetchTrending({bool refresh = false}) async {
    final generation = ++_trendingGeneration;
    final playlistId = SpotifyCatalogService.homeCategories[_selectedCategory]!;
    setState(() => _isLoading = true);
    final songs = await SpotifyCatalogService.instance
        .getPlaylistSongs(playlistId, refresh: refresh);
    // A stale response from a previously selected chip must not overwrite
    // the list of the current one.
    if (!mounted || generation != _trendingGeneration) return;
    setState(() {
      _trendingSongs = songs.take(_categorySongs).toList();
      _isLoading = false;
    });
  }

  /// Looks the mixes up again only when the artists played most change.
  void _refreshMixes() {
    final history = StorageService.instance.getHistory();
    final signature = RecommendationService.topArtistKeys(history).join('|');
    if (signature == _mixSignature) return;
    _mixSignature = signature;
    RecommendationService.instance.mixArtists(history).then((artists) {
      if (!mounted || _mixSignature != signature) return;
      setState(() => _mixArtists = artists);
    });
  }

  void _showUnavailable(String what) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$what non raggiungibile. Riprova tra poco.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// The pill chosen on top of the page: null shows everything.
  String? _feed;
  static const List<String> _feeds = ['Mix', 'Playlist', 'Artisti'];

  bool _shows(String feed) => _feed == null || _feed == feed;

  /// Whether the pill chosen has nothing to show yet.
  bool _feedIsEmpty() {
    final storage = StorageService.instance;
    return switch (_feed) {
      'Artisti' => storage.followedArtistsNotifier.value.isEmpty,
      'Playlist' => storage.playlistsNotifier.value.isEmpty &&
          LibraryExtras.instance.pins.value.isEmpty &&
          SpotifyCatalogService.instance.featuredPlaylists.isEmpty,
      'Mix' => _mixArtists.isEmpty &&
          !AiService.instance.configured.value &&
          ListeningStats.instance.topSongs(StatsPeriod.month, limit: 3).length < 3,
      _ => false,
    };
  }

  /// The avatar opens what the header used to hold, as Spotify's does.
  void _openProfileMenu() {
    PlaybackLogService.instance.log('UI', 'home: menu profilo');
    showAppSheet<void>(
      context,
      builder: (sheetContext) {
        void go(VoidCallback action) {
          Navigator.pop(sheetContext);
          action();
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(_firstName().isEmpty ? _greeting() : '${_greeting()}, ${_firstName()}'),
            if (WrappedService.instance.available() case final year?)
              SheetAction(
                icon: AppIcons.wrapped,
                label: 'Totorify Wrapped $year',
                subtitle: 'Il tuo anno in musica',
                onTap: () => go(() => WrappedScreen.open(context, year)),
              ),
            SheetAction(
              icon: AppIcons.stats,
              label: 'Le tue statistiche',
              subtitle: 'Tempo di ascolto, brani e artisti più ascoltati',
              onTap: () => go(_openStats),
            ),
            SheetAction(
              icon: AppIcons.history,
              label: 'Cronologia',
              subtitle: 'Quello che hai ascoltato, giorno per giorno',
              onTap: () => go(_openHistoryScreen),
            ),
            SheetAction(
              icon: AppIcons.settings,
              label: 'Impostazioni',
              onTap: () => go(() => ProfileButton.openSettings(context)),
            ),
          ],
        );
      },
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Buongiorno';
    if (hour >= 12 && hour < 18) return 'Buon pomeriggio';
    return 'Buonasera';
  }

  /// Only the given name: the header greets "Mario", not "Mario Rossi".
  /// The full name stays available in Settings → Account.
  String _firstName() {
    final raw = AuthService.instance.currentUser?.displayName?.trim() ??
        _savedUserName?.trim() ??
        '';
    if (raw.isEmpty) return '';
    return raw.split(RegExp(r'\s+')).first;
  }

  void _play(Song song, List<Song> queue) {
    widget.audioHandler.playSong(song, queue: queue);
    PlayerSheet.showOnPlay(context, widget.audioHandler);
  }

  void _openPlaylist(Playlist playlist) {
    Navigator.push(
      context,
      appRoute<void>(
        builder: (_) => PlaylistScreen(
          playlist: playlist,
          audioHandler: widget.audioHandler,
        ),
      ),
    );
  }

  /// Loads what a card stands for, with a spinner on the card meanwhile.
  Future<void> _open(
    String id, {
    required String what,
    required Future<List<Song>> Function() load,
    required void Function(List<Song> songs) then,
  }) async {
    if (_openingId != null) return;
    setState(() => _openingId = id);
    try {
      final songs = await load();
      if (!mounted) return;
      if (songs.isEmpty) {
        _showUnavailable(what);
      } else {
        then(songs);
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  Future<void> _openSpotifyPlaylist(SpotifyPlaylistBundle bundle) {
    PlaybackLogService.instance.log('UI', 'home: apri playlist "${bundle.title}"');
    return _open(
      bundle.id,
      what: 'Playlist',
      load: () => SpotifyCatalogService.instance.getPlaylistSongs(bundle.id),
      then: (songs) => _openPlaylist(Playlist(
        id: bundle.id,
        title: bundle.title,
        description: bundle.subtitle,
        thumbnailUrl: bundle.coverUrl,
        songs: songs,
        isSystem: true,
      )),
    );
  }

  Future<void> _openMix(Artist artist) {
    PlaybackLogService.instance.log('UI', 'home: apri mix "${artist.name}"');
    return _open(
      'mix_${artist.id}',
      what: 'Mix',
      load: () => RecommendationService.instance.mixOf(artist),
      then: (songs) => _openPlaylist(Playlist(
        id: 'mix_${artist.id}',
        title: 'Mix ${artist.name}',
        description: '${artist.name} e artisti simili, scelti per te',
        thumbnailUrl: artist.imageUrl,
        songs: songs,
        isSystem: true,
      )),
    );
  }

  void _openFavorites() {
    final favorites = StorageService.instance.getFavorites();
    PlaybackLogService.instance.log('UI', 'home: apri preferiti');
    _openPlaylist(Playlist(
      id: 'system_favorites',
      title: 'Brani che ti piacciono',
      songs: favorites,
      isSystem: true,
    ));
  }

  Future<void> _openAiMix() async {
    final mood = await askText(
      context,
      title: 'Mix con l\'IA',
      message: 'Che atmosfera vuoi? (facoltativo: "allegro", "per studiare"…)',
      placeholder: 'Qualsiasi',
      confirm: 'Crea',
    );
    if (mood == null || !mounted) return;
    PlaybackLogService.instance.log('UI', 'home: mix IA "${mood.trim()}"');
    setState(() => _openingId = 'ai_mix');
    try {
      final playlist = await AiMixService.instance.build(mood: mood);
      if (mounted) _openPlaylist(playlist);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  void _openStats() {
    PlaybackLogService.instance.log('UI', 'home: apri statistiche');
    Navigator.of(context, rootNavigator: true)
        .push(appRoute<void>(builder: (_) => const StatsScreen()));
  }

  void _openHistoryScreen() {
    PlaybackLogService.instance.log('UI', 'home: apri cronologia');
    Navigator.of(context, rootNavigator: true)
        .push(appRoute<void>(builder: (_) => const HistoryScreen()));
  }

  void _openPin(Pin pin) {
    PlaybackLogService.instance.log('UI', 'home: apri fissato "${pin.title}"');
    switch (pin.kind) {
      case Pin.song:
        final song = pin.asSong;
        if (song != null) _play(song, [song]);
      case Pin.artist:
        final artist = pin.asArtist;
        if (artist != null) ArtistScreen.open(context, widget.audioHandler, artist: artist);
      default:
        final playlist =
            StorageService.instance.getPlaylists().where((p) => p.id == pin.id).firstOrNull;
        if (playlist != null) {
          _openPlaylist(playlist);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Questa playlist non c'è più")),
          );
        }
    }
  }

  Widget _songRow(List<Song> songs) => _CardRow(
        height: CoverCard.heightFor(CoverCard.rowSize(118)),
        itemCount: songs.length,
        itemBuilder: (context, index) => CoverCard(
          imageUrl: songs[index].thumbnailUrl,
          title: songs[index].title,
          subtitle: songs[index].artist,
          size: CoverCard.rowSize(118),
          onTap: () => _play(songs[index], songs),
        ),
      );

  void _openHistory() {
    final history = StorageService.instance.getHistory();
    PlaybackLogService.instance.log('UI', 'home: apri cronologia');
    if (history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Qui troverai i brani che ascolti.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    _openPlaylist(Playlist(
      id: 'history',
      title: 'Ascoltati di recente',
      description: 'I tuoi ultimi brani riprodotti',
      songs: history,
      thumbnailUrl: history.first.thumbnailUrl,
      isSystem: true,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final storage = StorageService.instance;
    final topInset = TopBar.extent(context);
    final backdrop = NowPlayingBackdrop(audioHandler: widget.audioHandler);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: backdrop),
          const Positioned.fill(child: PageEffect()),
          NotificationListener<ScrollNotification>(
            onNotification: TopBar.watch(_barSolid),
            child: RefreshIndicator(
              edgeOffset: topInset,
              onRefresh: () {
                PlaybackLogService.instance.log('UI', 'home: refresh');
                return _fetchTrending(refresh: true);
              },
              color: cs.onPrimary,
              backgroundColor: cs.primary,
              child: CustomScrollView(
                controller: AppNavigation.rootScrollers[AppNavigation.homeTab],
                slivers: [
                  SliverToBoxAdapter(child: _buildTop(topInset)),
                  if (_feed == null) const SliverToBoxAdapter(child: WrappedBanner()),

                  // The sections, in the order the user chose (Impostazioni >
                  // Aspetto > Home), without the ones they hid.
                  for (final section in HomeLayout.visible(
                    AppSettings.instance.homeSections.value,
                    AppSettings.instance.homeHiddenSections.value,
                  ))
                    ...switch (section) {
                      HomeLayout.quick => <Widget>[
                  // ── Quick access: favourites, recents, charts ───────────
                  if (_feed == null)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: PageSpacing.margin),
                    sliver: ListenableBuilder(
                      listenable: Listenable.merge([
                        storage.historyNotifier,
                        widget.audioHandler.playbackIndicator,
                      ]),
                      builder: (context, _) => _buildQuickGrid(cs),
                    ),
                  ),
                      ],
                      HomeLayout.pinned => <Widget>[
                  // ── What the user pinned ────────────────────────────────
                  if (_shows('Playlist'))
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<List<Pin>>(
                      valueListenable: LibraryExtras.instance.pins,
                      builder: (context, pins, _) {
                        if (pins.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Fissati'),
                            _CardRow(
                              height: CoverCard.heightFor(CoverCard.rowSize(118)),
                              itemCount: pins.length,
                              itemBuilder: (context, index) {
                                final pin = pins[index];
                                final stored = pin.kind == Pin.playlist
                                    ? storage.getPlaylists().where((p) => p.id == pin.id).firstOrNull
                                    : null;
                                return CoverCard(
                                  imageUrl: stored == null
                                      ? pin.imageUrl
                                      : (playlistCoverUrl(stored) ?? pin.imageUrl),
                                  title: pin.title,
                                  subtitle: pin.subtitle,
                                  size: CoverCard.rowSize(118),
                                  circle: pin.kind == Pin.artist,
                                  icon: switch (pin.kind) {
                                    Pin.artist => AppIcons.artist,
                                    Pin.playlist => AppIcons.playlist,
                                    _ => AppIcons.note,
                                  },
                                  onTap: () => _openPin(pin),
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.aiMix => <Widget>[
                  // ── A mix made by the AI, when the user set it up ───────
                  if (_shows('Mix'))
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: AiService.instance.configured,
                      builder: (context, configured, _) {
                        if (!configured) return const SizedBox.shrink();
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                              PageSpacing.margin, AppSpacing.lg, PageSpacing.margin, 0),
                          child: Material(
                            color: cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: Icon(AppIcons.smart, color: cs.primary, size: 30),
                              title: const Text('Crea un mix con l\'IA'),
                              subtitle: const Text('Brani scelti per te dai tuoi ascolti'),
                              trailing: _openingId == 'ai_mix'
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Icon(AppIcons.chevronRight),
                              onTap: _openingId == 'ai_mix' ? null : _openAiMix,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.mixes => <Widget>[
                  // ── Mixes built on the listening history ────────────────
                  if (_mixArtists.isNotEmpty && _shows('Mix')) ...[
                    const SliverToBoxAdapter(child: SectionHeader('Mix per te')),
                    SliverToBoxAdapter(
                      child: _CardRow(
                        height: CoverCard.heightFor(CoverCard.rowSize(150), subtitleLines: 2),
                        itemCount: _mixArtists.length,
                        itemBuilder: (context, index) {
                          final artist = _mixArtists[index];
                          return CoverCard(
                            imageUrl: artist.imageUrl,
                            title: 'Mix ${artist.name}',
                            subtitle: '${artist.name} e artisti simili',
                            subtitleLines: 2,
                            size: CoverCard.rowSize(150),
                            badge: 'MIX',
                            icon: AppIcons.radio,
                            busy: _openingId == 'mix_${artist.id}',
                            onTap: () => _openMix(artist),
                          );
                        },
                      ),
                    ),
                  ],
                      ],
                      HomeLayout.recent => <Widget>[
                  // ── Recently played ─────────────────────────────────────
                  if (_feed == null)
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<List<Song>>(
                      valueListenable: storage.historyNotifier,
                      builder: (context, history, _) {
                        if (history.isEmpty) return const SizedBox.shrink();
                        final recent = history.take(12).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionHeader(
                              'Ascoltati di recente',
                              trailing: _SeeAll(onTap: _openHistory),
                            ),
                            _CardRow(
                              height: CoverCard.heightFor(CoverCard.rowSize(118)),
                              itemCount: recent.length,
                              itemBuilder: (context, index) {
                                final song = recent[index];
                                return CoverCard(
                                  imageUrl: song.thumbnailUrl,
                                  title: song.title,
                                  subtitle: song.artist,
                                  size: CoverCard.rowSize(118),
                                  onTap: () {
                                    PlaybackLogService.instance
                                        .log('UI', 'home: play "${song.title}"');
                                    _play(song, history);
                                  },
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.stats => <Widget>[
                  // ── From the statistics: the month's most played, and the
                  //    liked songs not heard for a while ─────────────────────
                  if (_shows('Mix'))
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<int>(
                      valueListenable: ListeningStats.instance.changes,
                      builder: (context, _, _) {
                        final stats = ListeningStats.instance;
                        final top = [
                          for (final entry in stats.topSongs(StatsPeriod.month, limit: 15))
                            if (entry.plays >= 2) entry.item,
                        ];
                        final forgotten =
                            stats.forgotten(storage.getFavorites()).take(15).toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (top.length >= 3) ...[
                              SectionHeader(
                                'I più ascoltati del mese',
                                trailing: _SeeAll(onTap: _openStats),
                              ),
                              _songRow(top),
                            ],
                            if (forgotten.length >= 3) ...[
                              const SectionHeader('Da riascoltare'),
                              _songRow(forgotten),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.artists => <Widget>[
                  // ── Followed artists ────────────────────────────────────
                  if (_shows('Artisti'))
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<List<Artist>>(
                      valueListenable: storage.followedArtistsNotifier,
                      builder: (context, artists, _) {
                        if (artists.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('I tuoi artisti'),
                            _CardRow(
                              height: CoverCard.heightFor(CoverCard.rowSize(118)),
                              itemCount: artists.length,
                              itemBuilder: (context, index) => CoverCard(
                                imageUrl: artists[index].imageUrl,
                                title: artists[index].name,
                                subtitle: 'Artista',
                                size: CoverCard.rowSize(118),
                                circle: true,
                                icon: AppIcons.artist,
                                onTap: () => ArtistScreen.open(
                                  context,
                                  widget.audioHandler,
                                  artist: artists[index],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.playlists => <Widget>[
                  // ── The user's playlists ────────────────────────────────
                  if (_shows('Playlist'))
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<List<Playlist>>(
                      valueListenable: storage.playlistsNotifier,
                      builder: (context, all, _) {
                        final playlists = [
                          for (final p in all)
                            if (!LibraryExtras.instance.isHidden(p.id)) p,
                        ];
                        if (playlists.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader('Le tue playlist'),
                            _CardRow(
                              height: CoverCard.heightFor(CoverCard.rowSize(140)),
                              itemCount: playlists.length,
                              itemBuilder: (context, index) {
                                final playlist = playlists[index];
                                return CoverCard(
                                  imageUrl: playlistCoverUrl(playlist),
                                  title: playlist.title,
                                  subtitle: '${playlist.songs.length} brani',
                                  size: CoverCard.rowSize(140),
                                  icon: AppIcons.playlist,
                                  onTap: () {
                                    PlaybackLogService.instance.log('UI',
                                        'home: apri playlist "${playlist.title}"');
                                    _openPlaylist(playlist);
                                  },
                                );
                              },
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.charts => <Widget>[
                  // ── Charts and new releases ─────────────────────────────
                  if (_shows('Playlist'))
                  const SliverToBoxAdapter(
                      child: SectionHeader('Classifiche e novità')),
                  if (_shows('Playlist'))
                  SliverToBoxAdapter(
                    child: _CardRow(
                      height: CoverCard.heightFor(CoverCard.rowSize(150), subtitleLines: 2),
                      itemCount:
                          SpotifyCatalogService.instance.featuredPlaylists.length,
                      itemBuilder: (context, index) {
                        final bundle =
                            SpotifyCatalogService.instance.featuredPlaylists[index];
                        return CoverCard(
                          imageUrl: bundle.coverUrl,
                          title: bundle.title,
                          subtitle: bundle.subtitle,
                          subtitleLines: 2,
                          size: CoverCard.rowSize(150),
                          icon: AppIcons.playlist,
                          busy: _openingId == bundle.id,
                          onTap: () => _openSpotifyPlaylist(bundle),
                        );
                      },
                    ),
                  ),
                      ],
                      HomeLayout.listenNow => <Widget>[
                  if (_feed == null) ...[
                  const SliverToBoxAdapter(child: SectionHeader('Da ascoltare ora')),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 34,
                      child: ListView.separated(
                        padding:
                            EdgeInsets.symmetric(horizontal: PageSpacing.margin),
                        scrollDirection: Axis.horizontal,
                        itemCount: _categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final category = _categories[index];
                          return FilterPill(
                            label: category,
                            selected: category == _selectedCategory,
                            onTap: () {
                              if (category == _selectedCategory) return;
                              PlaybackLogService.instance
                                  .log('UI', 'home: categoria $category');
                              setState(() => _selectedCategory = category);
                              _fetchTrending();
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),

                  if (_isLoading)
                    const SliverToBoxAdapter(child: SongListSkeleton(count: 6))
                  else if (_trendingSongs.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Center(
                          child: Text(
                            'Nessun brano trovato. Trascina in basso per riprovare.',
                            textAlign: TextAlign.center,
                            style: AppText.caption(cs),
                          ),
                        ),
                      ),
                    )
                  else
                    ValueListenableBuilder<(String?, bool)>(
                      valueListenable: widget.audioHandler.playbackIndicator,
                      builder: (context, indicator, _) {
                        final currentId = indicator.$2 ? indicator.$1 : null;
                        return SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final song = _trendingSongs[index];
                              return SongTile(
                                song: song,
                                isPlaying: currentId == song.id,
                                onTap: () => _play(song, _trendingSongs),
                              );
                            },
                            childCount: _trendingSongs.length,
                          ),
                        );
                      },
                    ),
                  ],
                      ],
                      _ => const <Widget>[],
                    },

                  // ── Songs by category ───────────────────────────────────
                  if (_feed != null && _feedIsEmpty())
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          switch (_feed) {
                            'Artisti' => 'Non segui ancora nessun artista: apri la pagina di un artista e tocca "Segui".',
                            'Playlist' => 'Nessuna playlist per ora: creane una o importala con "Crea".',
                            _ => 'I mix arrivano quando hai ascoltato un po\' di musica.',
                          },
                          textAlign: TextAlign.center,
                          style: AppText.caption(cs),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                      child: SizedBox(height: BarSizes.bottomInset)),
                ],
              ),
            ),
          ),

          // ── Header: profile, greeting, history and settings ─────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: TopBar(
              solid: _barSolid,
              backdrop: backdrop,
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Profilo',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _openProfileMenu,
                      child: const AbsorbPointer(child: ProfileButton()),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _feeds.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final feed = index == 0 ? null : _feeds[index - 1];
                          return FilterPill(
                            label: feed ?? 'Tutti',
                            selected: _feed == feed,
                            onTap: () {
                              PlaybackLogService.instance.log('UI', 'home: filtro ${feed ?? 'tutti'}');
                              setState(() => _feed = feed);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What the page starts with: the room of the bar, or a song edge to edge
  /// behind it, for who wants it.
  Widget _buildTop(double topInset) {
    final room = SizedBox(height: topInset + AppSpacing.sm);
    if (!AppSettings.instance.homeHero.value || _feed != null) return room;
    return ListenableBuilder(
      listenable: Listenable.merge([
        StorageService.instance.historyNotifier,
        ListeningStats.instance.changes,
      ]),
      builder: (context, _) {
        final history = StorageService.instance.historyNotifier.value;
        final top = ListeningStats.instance.topSongs(StatsPeriod.month, limit: 1).firstOrNull;
        final repeated = top != null && top.plays >= 2 && top.item.thumbnailUrl.isNotEmpty;
        final song = repeated ? top.item : history.firstOrNull;
        if (song == null || song.thumbnailUrl.isEmpty) return room;
        return HomeHero(
          song: song,
          label: repeated ? 'Il più ascoltato del mese' : 'Riprendi da qui',
          onPlay: () {
            PlaybackLogService.instance.log('UI', 'home: play in evidenza "${song.title}"');
            _play(song, repeated ? [song, ...history.where((s) => s.id != song.id)] : history);
          },
        );
      },
    );
  }

  /// Two columns of shortcuts: the favourites first, then the songs played
  /// last, and the charts where the history is still short.
  Widget _buildQuickGrid(ColorScheme cs) {
    final history = StorageService.instance.historyNotifier.value;
    final indicator = widget.audioHandler.playbackIndicator.value;
    final playingId = indicator.$2 ? indicator.$1 : null;

    final seen = <String>{};
    final recent = history
        .where((song) => seen.add(song.id))
        .take(_quickTiles - 1)
        .toList();
    final charts = SpotifyCatalogService.instance.featuredPlaylists
        .take(_quickTiles - 1 - recent.length);

    final tiles = <Widget>[
      _QuickTile(
        title: 'Brani che ti piacciono',
        cover: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [cs.primary, AppTheme.lift(cs.primary, 0.45)],
            ),
          ),
          child: Icon(AppIcons.heartFilled, color: cs.onPrimary, size: 24),
        ),
        onTap: _openFavorites,
      ),
      for (final song in recent)
        _QuickTile(
          title: song.title,
          cover: AppCover(url: song.thumbnailUrl, size: _QuickTile.height, radius: 0),
          playing: playingId == song.id,
          onTap: () {
            PlaybackLogService.instance.log('UI', 'home: play "${song.title}"');
            _play(song, history);
          },
        ),
      for (final bundle in charts)
        _QuickTile(
          title: bundle.title,
          cover: AppCover(
            url: bundle.coverUrl,
            size: _QuickTile.height,
            radius: 0,
            icon: AppIcons.playlist,
          ),
          busy: _openingId == bundle.id,
          onTap: () => _openSpotifyPlaylist(bundle),
        ),
    ];

    return SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: _QuickTile.height,
        mainAxisSpacing: AppSpacing.sm,
        crossAxisSpacing: AppSpacing.sm,
      ),
      delegate: SliverChildListDelegate(tiles),
    );
  }
}

/// A shortcut of the Home grid: small cover, two lines of title.
class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.title,
    required this.cover,
    required this.onTap,
    this.playing = false,
    this.busy = false,
  });

  static const double height = 56;

  final String title;
  final Widget cover;
  final bool playing;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BounceButton(
      onPressed: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(
          children: [
            SizedBox.square(dimension: height, child: cover),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: cs.onSurface,
                ),
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: CupertinoActivityIndicator(radius: 8),
              )
            else if (playing)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: PlayingBars(color: cs.primary, height: 14),
              )
            else
              const SizedBox(width: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}

/// A horizontal row of cards with the page margins.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
  });

  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        padding: EdgeInsets.symmetric(horizontal: PageSpacing.margin),
        scrollDirection: Axis.horizontal,
        itemCount: itemCount,
        // As far apart as the user wants the cards.
        separatorBuilder: (_, _) => SizedBox(width: PageSpacing.cardGap),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: AppSpacing.md, top: 4, bottom: 4),
        child: Text(
          'Mostra tutto',
          style: AppText.caption(cs).copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
