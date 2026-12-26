import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../models/album.dart';
import '../../models/artist.dart';
import '../../models/playlist.dart';
import '../../models/song.dart';
import '../../services/app_settings.dart';
import '../../services/audio_handler.dart';
import '../../services/cover_art_service.dart';
import '../../services/playback_log_service.dart';
import '../../services/playlist_importer_service.dart';
import '../../services/search_predictor.dart';
import '../../services/spotify_catalog_service.dart';
import '../../services/storage_service.dart';
import '../../services/track_matcher_service.dart';
import '../../services/ytmusic_catalog_service.dart';
import '../../services/ytmusic_service.dart';
import '../../services/spotify_service.dart';
import '../../services/spotify_internal_auth_service.dart';
import '../app_navigation.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import '../widgets/app_cover.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/app_skeleton.dart';
import '../widgets/bounce_button.dart';
import '../widgets/filter_pill.dart';
import '../widgets/player_sheet.dart';
import '../widgets/section_header.dart';
import '../widgets/song_options_sheet.dart';
import '../widgets/song_tile.dart';
import '../widgets/page_effect.dart';
import '../widgets/top_bar.dart';
import 'album_screen.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';
import '../theme/app_route.dart';

class SearchScreen extends StatefulWidget {
  final AudioPlayerHandler audioHandler;

  const SearchScreen({super.key, required this.audioHandler});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  // True while the microphone listens for a voice search.
  bool _listening = false;

  static const String _allKinds = 'Tutto';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  /// Kind of result shown: everything, or one of the pills.
  String _kind = _allKinds;
  List<Song> _results = [];
  List<Artist> _artistResults = [];
  List<Album> _albumResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  int _searchGeneration = 0;
  List<String> _recentSearches = [];
  bool _openingCategory = false;

  // While a query is typed: what it most likely is. The catalog is asked a
  // moment after each key ([_suggestDebounce]); the library is looked
  // through at once, at every key.
  SearchPredictions _predictions = const SearchPredictions();
  CatalogSuggestions _catalogSuggestions = const CatalogSuggestions();
  String _suggestedFor = '';
  Timer? _suggestDebounce;
  int _suggestGeneration = 0;
  // The request whose answer is shown: an older one arriving late is not.
  int _shownSuggestGeneration = 0;

  // The library made ready for the predictions, and the lists it was made
  // from: each change of them publishes a new list.
  LibraryIndex? _libraryIndex;
  List<Song>? _indexedHistory;
  List<Song>? _indexedFavorites;
  List<Playlist>? _indexedPlaylists;

  LibraryIndex get _library {
    final storage = StorageService.instance;
    final history = storage.getHistory();
    final favorites = storage.getFavorites();
    final playlists = storage.getPlaylists();
    final index = _libraryIndex;
    if (index != null &&
        identical(history, _indexedHistory) &&
        identical(favorites, _indexedFavorites) &&
        identical(playlists, _indexedPlaylists)) {
      return index;
    }
    _indexedHistory = history;
    _indexedFavorites = favorites;
    _indexedPlaylists = playlists;
    return _libraryIndex = LibraryIndex.of(
      history: history,
      favorites: favorites,
      playlists: [for (final playlist in playlists) ...playlist.songs],
    );
  }

  /// Ideas before a search when the history says nothing yet.
  static const List<String> _defaultQueries = [
    'Sanremo 2026',
    'Top Hits Italia',
    'Taylor Swift',
    'The Weeknd',
    'Sfera Ebbasta',
    'Coldplay',
    'Lofi Hip Hop',
    'Geolier',
  ];

  @override
  void initState() {
    super.initState();
    _recentSearches = StorageService.instance.getRecentSearches();
  }

  /// Ideas before a search: the artists the user listens to most, then a
  /// few of the moment to fill the row.
  List<String> get _suggestedQueries {
    final mine = _library.topArtists.take(6).toList();
    final seen = {for (final name in mine) name.toLowerCase()};
    return [
      ...mine,
      ..._defaultQueries.where((q) => seen.add(q.toLowerCase())),
    ].take(8).toList();
  }

  /// Typing: the predictions follow every key. The full search runs when
  /// the query is sent, or when there is nothing to predict.
  void _onQueryChanged(String value) {
    _suggestDebounce?.cancel();
    // A full search still on its way answers a query no longer there.
    _searchGeneration++;
    final clean = value.trim();
    if (clean.isEmpty) {
      _suggestGeneration++;
      setState(() {
        _results = [];
        _artistResults = [];
        _albumResults = [];
        _isSearching = false;
        _hasSearched = false;
        _predictions = const SearchPredictions();
      });
      return;
    }
    setState(() {
      _isSearching = false;
      _hasSearched = false;
      _predictions = _predict(clean);
    });
    // A link pasted is opened when sent, not predicted.
    if (clean.contains('://')) return;
    _suggestDebounce = Timer(
      const Duration(milliseconds: 140),
      () => _fetchSuggestions(clean),
    );
  }

  /// The predictions for [query] out of the library and the catalog's last
  /// answer. Until the catalog answers the new query, its answer to the
  /// previous one keeps only what still holds every word typed: going on
  /// with a word keeps the list steady, a new word does not show the old
  /// things.
  SearchPredictions _predict(String query) {
    final stale = _suggestedFor != query;
    final catalog = stale
        ? CatalogSuggestions(
            queries: _catalogSuggestions.queries
                .where((q) => SearchPredictor.holdsAll(query, q))
                .toList(),
            entities: _catalogSuggestions.entities
                .where((e) => SearchPredictor.holdsAll(query, SearchPredictor.textOf(e)))
                .toList(),
          )
        : _catalogSuggestions;
    return SearchPredictor.predict(
      query,
      catalog: catalog,
      library: _library,
      recent: _recentSearches,
    );
  }

  /// Asks the catalog about [query]. While the user keeps typing, the
  /// answer usually lands when the field already holds a letter or two
  /// more: it is shown all the same, trimmed to what still fits, so the
  /// list follows the typing instead of waiting for a pause.
  Future<void> _fetchSuggestions(String query) async {
    final generation = ++_suggestGeneration;
    final found = await YTMusicCatalogService.instance.suggestions(query);
    if (!mounted || _hasSearched || generation <= _shownSuggestGeneration) return;
    final current = _searchController.text.trim();
    final typedNow = SearchPredictor.words(current).join(' ');
    final asked = SearchPredictor.words(query).join(' ');
    if (typedNow.isEmpty || !typedNow.startsWith(asked)) return;
    _shownSuggestGeneration = generation;
    _catalogSuggestions = found;
    _suggestedFor = query;
    final predictions = _predict(current);
    if (current == query && predictions.entities.isEmpty && found.isEmpty) {
      // Nothing recognized (or the catalog did not answer): the full
      // search says whether anything is there.
      PlaybackLogService.instance.log('UI', 'search: nessun suggerimento per "$query", cerco');
      await _performSearch(query);
      return;
    }
    setState(() => _predictions = predictions);
  }

  /// A prediction was opened: its name joins the recent searches (not the
  /// half word typed to find it).
  Future<void> _rememberQuery(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    await StorageService.instance.addRecentSearch(clean);
    if (!mounted) return;
    setState(() => _recentSearches = StorageService.instance.getRecentSearches());
  }

  /// [text] goes in the field, to go on typing from it.
  void _fillQuery(String text) {
    final value = '$text ';
    _searchController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _onQueryChanged(value);
    _searchFocus.requestFocus();
  }

  /// Explicit search: adds the query to the recent-searches list.
  /// A link pasted in the field opens what it points to: a video plays, a
  /// playlist or an album opens.
  Future<bool> _openLink(String text) async {
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || !uri.host.contains('.')) return false;
    final host = uri.host.toLowerCase();
    // A "radio" list (RD…) is YouTube's own mix after a video: the video
    // is what was shared.
    final list = uri.queryParameters['list'];
    final realList = list != null && !list.startsWith('RD');
    final isPlaylist = realList ||
        (host.contains('spotify.com') &&
            (uri.path.contains('/playlist/') || uri.path.contains('/album/')));
    final videoId = YTMusicService.videoIdOfLink(text);
    if (!isPlaylist && videoId == null) {
      if (host.contains('spotify.com') || host.contains('youtube') || host == 'youtu.be') {
        _showMessage('Questo link non si può aprire: incolla quello di un brano o di una playlist');
        return true;
      }
      return false;
    }
    PlaybackLogService.instance.log('UI', 'search: apro il link $text');
    setState(() => _isSearching = true);
    try {
      if (videoId != null && !realList) {
        final song = await YTMusicService.instance.songOfVideo(videoId);
        if (!mounted) return true;
        if (song == null) {
          _showMessage('Video non trovato');
        } else {
          unawaited(widget.audioHandler.startRadio(song));
          PlayerSheet.showOnPlay(context, widget.audioHandler);
        }
        return true;
      }
      final playlist = await PlaylistImporterService.instance.importFromUrl(text);
      if (!mounted) return true;
      if (playlist == null || playlist.songs.isEmpty) {
        _showMessage('Playlist non trovata');
      } else {
        await Navigator.push(
          context,
          appRoute<void>(
            builder: (_) => PlaylistScreen(
              playlist: playlist.copyWith(isSystem: true),
              audioHandler: widget.audioHandler,
            ),
          ),
        );
      }
      return true;
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
  }

  /// Listens to what the user says and searches it.
  Future<void> _voiceSearch() async {
    final speech = SpeechToText();
    var available = false;
    try {
      available = await speech.initialize();
    } catch (e) {
      debugPrint('SearchScreen voice: $e');
    }
    if (!available) {
      _showMessage('La ricerca vocale non è disponibile: controlla i permessi di microfono e dettatura');
      return;
    }
    PlaybackLogService.instance.log('UI', 'search: ricerca vocale');
    setState(() => _listening = true);
    await speech.listen(
      localeId: 'it_IT',
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 2),
      onResult: (result) {
        if (!mounted) return;
        _searchController.text = result.recognizedWords;
        if (result.finalResult) {
          setState(() => _listening = false);
          if (result.recognizedWords.trim().isNotEmpty) {
            _submitSearch(result.recognizedWords);
          }
        }
      },
    );
    // Stops by itself; the state follows.
    Future<void>.delayed(const Duration(seconds: 11), () {
      if (mounted && _listening) setState(() => _listening = false);
    });
  }

  Future<void> _submitSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _suggestDebounce?.cancel();
    _suggestGeneration++;
    if (await _openLink(clean)) return;
    await StorageService.instance.addRecentSearch(clean);
    if (!mounted) return;
    setState(() => _recentSearches = StorageService.instance.getRecentSearches());
    await _performSearch(clean);
  }

  Future<void> _performSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final generation = ++_searchGeneration;
    PlaybackLogService.instance.log('UI', 'search: cerco "$clean"');
    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    var found = const CatalogSearch();
    try {
      found = await YTMusicCatalogService.instance.search(clean);
    } catch (e) {
      debugPrint('SearchScreen catalog error: $e');
    }
    var songs = TrackMatcherService.instance.rankSearch(clean, found);

    if (songs.isEmpty && SpotifyInternalAuthService.instance.hasSpDcCookie) {
      try {
        songs = await SpotifyService.instance.searchTracks(clean);
      } catch (e) {
        debugPrint('SearchScreen Spotify error: $e');
      }
    }

    if (!mounted || generation != _searchGeneration) return;
    PlaybackLogService.instance.log(
      'UI',
      'search: "$clean" -> ${songs.length} brani, ${found.artists.length} artisti, '
      '${found.albums.length} album',
    );
    setState(() {
      _results = songs;
      _artistResults = found.artists.take(8).toList();
      _albumResults = found.albums.take(10).toList();
      _isSearching = false;
    });
    unawaited(_upgradeCovers(songs, generation));
  }

  /// Video results come with a YouTube frame as artwork: swap in the
  /// official album cover once it is resolved.
  Future<void> _upgradeCovers(List<Song> songs, int generation) async {
    if (!songs.any((s) => CoverArtService.needsOriginal(s.thumbnailUrl))) return;
    try {
      final upgraded = await CoverArtService.instance.withOriginalCovers(songs);
      if (!mounted || generation != _searchGeneration) return;
      setState(() => _results = upgraded);
    } catch (e) {
      debugPrint('SearchScreen._upgradeCovers: $e');
    }
  }

  Future<void> _clearRecentSearches() async {
    await StorageService.instance.clearRecentSearches();
    if (!mounted) return;
    setState(() => _recentSearches = []);
  }

  Future<void> _openCategory(SpotifyCategoryItem category) async {
    if (_openingCategory) return;
    _openingCategory = true;
    PlaybackLogService.instance
        .log('UI', 'search: categoria "${category.title}"');
    try {
      final songs = await SpotifyCatalogService.instance
          .getPlaylistSongs(category.playlistId);
      if (!mounted) return;

      final pl = Playlist(
        id: category.playlistId,
        title: category.title,
        description: 'I migliori brani del genere ${category.title}',
        thumbnailUrl: category.coverUrl,
        songs: songs,
        isSystem: true,
      );

      Navigator.push(
        context,
        appRoute(
          builder: (_) => PlaylistScreen(
            playlist: pl,
            audioHandler: widget.audioHandler,
          ),
        ),
      );
    } finally {
      _openingCategory = false;
    }
  }

  @override
  void dispose() {
    _suggestDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  bool get _searching => _searchController.text.isNotEmpty || _hasSearched;

  void _leaveSearch() {
    PlaybackLogService.instance.log('UI', 'search: chiudi ricerca');
    _searchFocus.unfocus();
    _searchController.clear();
    _onQueryChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: NowPlayingBackdrop(
              audioHandler: widget.audioHandler,
              intensity: 0.6,
              extent: 0.32,
            ),
          ),
          const Positioned.fill(child: PageEffect()),
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The title collapses while a search is active: the bar stays,
                // the header gets out of the way.
                AnimatedSize(
                  duration: AppMotion.base,
                  curve: AppMotion.standard,
                  alignment: Alignment.topLeft,
                  child: _searching
                      ? const SizedBox(width: double.infinity, height: AppSpacing.sm)
                      : SizedBox(
                          height: TopBar.height,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: PageSpacing.margin),
                            child: Row(
                              children: [
                                const ProfileButton(),
                                const SizedBox(width: AppSpacing.md),
                                Text(
                                  'Cerca',
                                  style: AppText.screenTitle(cs).copyWith(fontSize: 22),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      PageSpacing.margin, AppSpacing.xs, PageSpacing.margin, 0),
                  child: _buildSearchField(cs),
                ),
                if (_hasSearched && _hasResults) _buildResultFilters(),
                const SizedBox(height: AppSpacing.sm),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The field is light, like a sheet of paper on the dark page: it is the
  /// one thing this tab is for.
  Widget _buildSearchField(ColorScheme cs) {
    const ink = Color(0xFF121212);
    const hint = Color(0xFF5E5E5E);
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      // The field sits between two slots whose content changes as soon as
      // something is typed (the lens becomes a back arrow, a clear button
      // appears). The slots keep their place and the field its key: were
      // the field rebuilt from scratch, it would lose the focus and the
      // keyboard would close under the user's fingers.
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: _searching
                ? IconButton(
                    tooltip: 'Chiudi la ricerca',
                    icon: Icon(AppIcons.back, color: ink, size: 19),
                    onPressed: _leaveSearch,
                  )
                : Icon(AppIcons.search, color: ink, size: 24),
          ),
          Expanded(
            key: const ValueKey('search_field'),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _onQueryChanged,
              onSubmitted: _submitSearch,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              style: const TextStyle(
                color: ink,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
              cursorColor: ink,
              decoration: const InputDecoration(
                isCollapsed: true,
                hintText: 'Cosa vuoi ascoltare?',
                hintStyle: TextStyle(
                  color: hint,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: _isSearching
                ? const CupertinoActivityIndicator(color: ink, radius: 9)
                : _searchController.text.isEmpty
                    ? IconButton(
                        tooltip: 'Ricerca vocale',
                        icon: Icon(
                          AppIcons.mic,
                          color: _listening ? Theme.of(context).colorScheme.primary : hint,
                          size: 22,
                        ),
                        onPressed: _listening ? null : _voiceSearch,
                      )
                    : _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Cancella',
                        icon: Icon(AppIcons.clear, color: hint, size: 20),
                        onPressed: () {
                          _searchController.clear();
                          _onQueryChanged('');
                          _searchFocus.requestFocus();
                        },
                      )
                    : null,
          ),
        ],
      ),
    );
  }

  bool get _hasResults =>
      _results.isNotEmpty || _artistResults.isNotEmpty || _albumResults.isNotEmpty;

  List<Playlist> get _playlistMatches {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return StorageService.instance
        .getPlaylists()
        .where((p) => p.title.toLowerCase().contains(query))
        .take(5)
        .toList();
  }

  List<SpotifyCategoryItem> get _categoryMatches {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return SpotifyCatalogService.instance.browseCategories
        .where((c) => c.title.toLowerCase().contains(query))
        .take(5)
        .toList();
  }

  /// The kinds of result the search actually found, "all" first.
  List<String> get _kinds => [
        _allKinds,
        if (_results.isNotEmpty) 'Brani',
        if (_artistResults.isNotEmpty) 'Artisti',
        if (_albumResults.isNotEmpty) 'Album',
        if (_playlistMatches.isNotEmpty || _categoryMatches.isNotEmpty) 'Playlist',
      ];

  /// The kind being shown: a kind that a new search no longer has cannot
  /// stay selected.
  String get _activeKind => _kinds.contains(_kind) ? _kind : _allKinds;

  /// One pill per kind of result.
  Widget _buildResultFilters() {
    final kinds = _kinds;
    final selected = _activeKind;

    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(PageSpacing.margin, AppSpacing.md, PageSpacing.margin, 0),
        itemCount: kinds.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) => FilterPill(
          label: kinds[index],
          selected: kinds[index] == selected,
          onTap: () {
            PlaybackLogService.instance.log('UI', 'search: filtro "${kinds[index]}"');
            setState(() => _kind = kinds[index]);
          },
        ),
      ),
    );
  }

  /// What the body showed last, and a number that starts the switch between
  /// skeleton and results over: only the skeleton giving way to the results
  /// is animated.
  String? _lastBody;
  int _bodySwitcher = 0;

  Widget _buildBody() {
    if (!_hasSearched && _searchController.text.trim().isNotEmpty) {
      _lastBody = 'predictions';
      return _buildPredictions();
    }
    final skeleton = _isSearching && _results.isEmpty;
    final body = skeleton ? 'skeleton' : (_hasResults ? 'results' : 'other');
    // Results giving way to the skeleton again: at once, as before.
    if (body == 'skeleton' && _lastBody == 'results') _bodySwitcher++;
    _lastBody = body;
    if (body == 'other') return _buildOtherBody();

    // Only the results hold the tab's scroll controller (the browse view
    // holds it as well, but it is never in this switcher): the skeleton and
    // the results never use it together.
    return AnimatedSwitcher(
      key: ValueKey('body_switcher_$_bodySwitcher'),
      duration: AppMotion.base,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, ?current],
      ),
      child: skeleton
          ? const KeyedSubtree(
              key: ValueKey('skeleton'),
              child: SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                child: SongListSkeleton(count: 7),
              ),
            )
          : KeyedSubtree(
              key: const ValueKey('results'),
              child: _buildResults(),
            ),
    );
  }

  Widget _buildResults() {
    final userPlaylists = _playlistMatches;
    final categories = _categoryMatches;
    final playlistMatches = userPlaylists.length + categories.length;
    final kind = _activeKind;
    final all = kind == _allKinds;
    bool visible(String wanted) => all || kind == wanted;

    return ValueListenableBuilder<(String?, bool)>(
      valueListenable: widget.audioHandler.playbackIndicator,
      builder: (context, indicator, _) {
        final currentId = indicator.$2 ? indicator.$1 : null;

        return CustomScrollView(
          controller: AppNavigation.rootScrollers[AppNavigation.searchTab],
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            if (visible('Artisti') && _artistResults.isNotEmpty) ...[
              if (all)
                const SliverToBoxAdapter(
                  child: SectionHeader('Artisti', top: AppSpacing.md),
                ),
              if (all)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: ArtistChip.rowHeight,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding:
                          EdgeInsets.symmetric(horizontal: PageSpacing.margin),
                      itemCount: _artistResults.length,
                      separatorBuilder: (_, _) =>
                          SizedBox(width: PageSpacing.cardGap),
                      itemBuilder: (context, index) => ArtistChip(
                        artist: _artistResults[index],
                        onTap: () => ArtistScreen.open(
                          context,
                          widget.audioHandler,
                          artist: _artistResults[index],
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final artist = _artistResults[index];
                      return _ResultTile(
                        title: artist.name,
                        subtitle: artist.audience.isEmpty
                            ? 'Artista'
                            : 'Artista • ${artist.audience}',
                        coverUrl: artist.imageUrl,
                        icon: AppIcons.artist,
                        round: true,
                        onTap: () => ArtistScreen.open(
                          context,
                          widget.audioHandler,
                          artist: artist,
                        ),
                      );
                    },
                    childCount: _artistResults.length,
                  ),
                ),
            ],
            if (visible('Brani') && _results.isNotEmpty) ...[
              if (all)
                const SliverToBoxAdapter(
                  child: SectionHeader('Brani', top: AppSpacing.md, bottom: AppSpacing.sm),
                ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final song = _results[index];
                    return SongTile(
                      song: song,
                      isPlaying: currentId == song.id,
                      onTap: () {
                        widget.audioHandler.playSong(song, queue: _results);
                        PlayerSheet.showOnPlay(context, widget.audioHandler);
                      },
                    );
                  },
                  childCount: _results.length,
                ),
              ),
            ],
            if (visible('Album') && _albumResults.isNotEmpty) ...[
              if (all)
                const SliverToBoxAdapter(
                    child: SectionHeader('Album, singoli ed EP')),
              if (all)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: AlbumCard.rowHeight,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding:
                          EdgeInsets.symmetric(horizontal: PageSpacing.margin),
                      itemCount: _albumResults.length,
                      separatorBuilder: (_, _) =>
                          SizedBox(width: PageSpacing.cardGap),
                      itemBuilder: (context, index) => AlbumCard(
                        album: _albumResults[index],
                        onTap: () => AlbumScreen.open(
                          context,
                          widget.audioHandler,
                          _albumResults[index],
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final album = _albumResults[index];
                      return _ResultTile(
                        title: album.title,
                        subtitle: [
                          album.caption,
                          if (album.artist.isNotEmpty) album.artist,
                        ].join(' • '),
                        coverUrl: album.coverUrl,
                        icon: AppIcons.album,
                        onTap: () => AlbumScreen.open(
                          context,
                          widget.audioHandler,
                          album,
                        ),
                      );
                    },
                    childCount: _albumResults.length,
                  ),
                ),
            ],
            if (visible('Playlist') && playlistMatches > 0) ...[
              if (all) const SliverToBoxAdapter(child: SectionHeader('Playlist')),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index < userPlaylists.length) {
                      final playlist = userPlaylists[index];
                      return _ResultTile(
                        title: playlist.title,
                        subtitle: 'Playlist • ${playlist.songs.length} brani',
                        coverUrl: playlistCoverUrl(playlist),
                        icon: AppIcons.playlist,
                        onTap: () {
                          PlaybackLogService.instance.log('UI',
                              'search: apri playlist "${playlist.title}"');
                          Navigator.push(
                            context,
                            appRoute<void>(
                              builder: (_) => PlaylistScreen(
                                playlist: playlist,
                                audioHandler: widget.audioHandler,
                              ),
                            ),
                          );
                        },
                      );
                    }
                    final category = categories[index - userPlaylists.length];
                    return _ResultTile(
                      title: category.title,
                      subtitle: 'Playlist • Spotify',
                      coverUrl: category.coverUrl,
                      icon: AppIcons.playlist,
                      onTap: () => _openCategory(category),
                    );
                  },
                  childCount: playlistMatches,
                ),
              ),
            ],
            SliverToBoxAdapter(
                child: SizedBox(height: BarSizes.bottomInset)),
          ],
        );
      },
    );
  }

  /// What is shown while a query is typed: the things it most likely
  /// means (a tap opens or plays them), then the searches to complete it
  /// into, then the full search.
  Widget _buildPredictions() {
    final typed = _searchController.text.trim();
    final predictions = _predictions;
    final entities = predictions.entities.take(6).toList();

    return ValueListenableBuilder<(String?, bool)>(
      valueListenable: widget.audioHandler.playbackIndicator,
      builder: (context, indicator, _) {
        final currentId = indicator.$2 ? indicator.$1 : null;
        return ListView(
          key: const ValueKey('predictions'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.only(top: AppSpacing.xs, bottom: BarSizes.bottomInset),
          children: [
            for (final entity in entities) _buildEntity(entity, currentId),
            for (final (text, mine) in predictions.queries)
              _QueryTile(
                text: text,
                typed: typed,
                icon: mine ? AppIcons.history : AppIcons.search,
                onTap: () {
                  PlaybackLogService.instance.log('UI', 'search: suggerimento "$text"');
                  _searchController.text = text;
                  _submitSearch(text);
                },
                onFill: () => _fillQuery(text),
              ),
            _QueryTile(
              text: 'Tutti i risultati per “$typed”',
              typed: '',
              icon: AppIcons.search,
              onTap: () => _submitSearch(typed),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEntity(SearchEntity entity, String? currentId) {
    switch (entity) {
      case SongEntity(:final song, :final isVideo):
        return SongTile(
          key: ValueKey(entity.key),
          song: song,
          isPlaying: currentId == song.id,
          onTap: () {
            PlaybackLogService.instance.log(
                'UI', 'search: predizione brano "${song.title}"${isVideo ? ' (video)' : ''}');
            unawaited(_rememberQuery(
                '${song.title} ${song.artist.split(',').first.trim()}'));
            unawaited(widget.audioHandler.startRadio(song));
            PlayerSheet.showOnPlay(context, widget.audioHandler);
          },
        );
      case ArtistEntity(:final artist):
        return _ResultTile(
          key: ValueKey(entity.key),
          title: artist.name,
          subtitle: artist.audience.isEmpty ? 'Artista' : 'Artista • ${artist.audience}',
          coverUrl: artist.imageUrl,
          icon: AppIcons.artist,
          round: true,
          onTap: () {
            PlaybackLogService.instance.log('UI', 'search: predizione artista "${artist.name}"');
            unawaited(_rememberQuery(artist.name));
            ArtistScreen.open(context, widget.audioHandler, artist: artist);
          },
        );
      case AlbumEntity(:final album):
        return _ResultTile(
          key: ValueKey(entity.key),
          title: album.title,
          subtitle: [album.caption, if (album.artist.isNotEmpty) album.artist].join(' • '),
          coverUrl: album.coverUrl,
          icon: AppIcons.album,
          onTap: () {
            PlaybackLogService.instance.log('UI', 'search: predizione album "${album.title}"');
            unawaited(_rememberQuery(album.title));
            AlbumScreen.open(context, widget.audioHandler, album);
          },
        );
    }
  }

  /// No results, or the browse view before a search.
  Widget _buildOtherBody() {
    if (_hasSearched) {
      return AppEmptyState(
        icon: AppIcons.search,
        title: 'Nessun risultato',
        subtitle: 'Prova con un altro titolo o artista.',
      );
    }

    return _buildBrowseAllView();
  }

  /// What the tab shows before a search: the last searches, a few ideas,
  /// and the genres to browse.
  Widget _buildBrowseAllView() {
    final categories = SpotifyCatalogService.instance.browseCategories;
    final cs = Theme.of(context).colorScheme;

    Widget chip(String query, {IconData? icon}) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            PlaybackLogService.instance.log('UI', 'search: chip "$query"');
            _searchController.text = query;
            _submitSearch(query);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 7),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
              borderRadius: AppRadius.chip,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    query,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return CustomScrollView(
      controller: AppNavigation.rootScrollers[AppNavigation.searchTab],
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(),
      slivers: [
        if (_recentSearches.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              'Ricerche recenti',
              top: AppSpacing.md,
              trailing: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _clearRecentSearches,
                child: Text(
                  'Cancella',
                  style: AppText.caption(cs).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: PageSpacing.margin),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final query in _recentSearches)
                    chip(query, icon: AppIcons.history),
                ],
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(
          child: SectionHeader('Prova a cercare', top: AppSpacing.lg),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: PageSpacing.margin),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [for (final query in _suggestedQueries) chip(query)],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SectionHeader('Sfoglia tutto')),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
              PageSpacing.margin, 0, PageSpacing.margin, BarSizes.bottomInset),
          sliver: SliverGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
            childAspectRatio: 1.7,
            children: categories.map(_buildCategoryCard).toList(),
          ),
        ),
      ],
    );
  }

  /// Card of a genre: its color, its name, and a cover leaning out of the
  /// bottom right corner.
  Widget _buildCategoryCard(SpotifyCategoryItem category) {
    return BounceButton(
      onPressed: () => _openCategory(category),
      child: Container(
        decoration: BoxDecoration(
          color: category.color,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              top: AppSpacing.md,
              left: AppSpacing.md,
              right: 52,
              child: Text(
                category.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.15,
                  color: Colors.white,
                ),
              ),
            ),
            Positioned(
              bottom: -6,
              right: -16,
              child: Transform.rotate(
                angle: 25 * (math.pi / 180),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(-2, 3),
                      ),
                    ],
                  ),
                  child: AppCover(
                    url: category.coverUrl,
                    size: 70,
                    icon: AppIcons.playlist,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Row of a search result that is not a song: an artist, a release, a
/// playlist.
class _ResultTile extends StatelessWidget {
  const _ResultTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.icon,
    required this.onTap,
    this.round = false,
  });

  final String title;
  final String subtitle;
  final String? coverUrl;
  final IconData icon;
  final bool round;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: PageSpacing.margin, vertical: 7),
        child: Row(
          children: [
            AppCover(url: coverUrl, size: 50, circle: round, icon: icon),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // As the rows of songs (`AppSettings.textSongTitle`).
                    style: ElementScale.scaled(AppText.tileTitle(cs),
                        ElementScale.of(AppSettings.instance.textSongTitle)),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ElementScale.scaled(AppText.tileSubtitle(cs),
                        ElementScale.of(AppSettings.instance.textSongSubtitle)),
                  ),
                ],
              ),
            ),
            Icon(AppIcons.chevronRight, color: cs.onSurfaceVariant, size: 22),
          ],
        ),
      ),
    );
  }
}

/// Row of a search to complete the query into: what was typed is plain,
/// what the suggestion adds is bold. The arrow puts it in the field
/// without searching, to go on typing.
class _QueryTile extends StatelessWidget {
  const _QueryTile({
    required this.text,
    required this.typed,
    required this.icon,
    required this.onTap,
    this.onFill,
  });

  final String text;
  final String typed;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onFill;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = ElementScale.scaled(AppText.tileTitle(cs),
        ElementScale.of(AppSettings.instance.textSongTitle));
    final plain = base.copyWith(fontWeight: FontWeight.w400, color: cs.onSurfaceVariant);
    final strong = base.copyWith(fontWeight: FontWeight.w700);
    final begins = typed.isNotEmpty &&
        text.length >= typed.length &&
        text.toLowerCase().startsWith(typed.toLowerCase());

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(left: PageSpacing.margin, right: AppSpacing.xs),
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              SizedBox(
                width: 50,
                child: Icon(icon, color: cs.onSurfaceVariant, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text.rich(
                  begins
                      ? TextSpan(children: [
                          TextSpan(text: text.substring(0, typed.length), style: plain),
                          TextSpan(text: text.substring(typed.length), style: strong),
                        ])
                      : TextSpan(text: text, style: strong),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onFill != null)
                IconButton(
                  tooltip: 'Completa la ricerca',
                  icon: Icon(AppIcons.fillQuery, color: cs.onSurfaceVariant, size: 20),
                  onPressed: onFill,
                )
              else
                const SizedBox(width: 48),
            ],
          ),
        ),
      ),
    );
  }
}
