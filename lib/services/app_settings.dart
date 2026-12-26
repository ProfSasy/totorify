import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// One choice of the user, kept across launches: its value now, and a
/// notifier for whoever shows it or depends on it.
class Setting<T> extends ValueNotifier<T> {
  Setting._(this.key, this.fallback, super.value);

  final String key;
  final T fallback;
  Box? _box;

  /// Changes and remembers it.
  Future<void> set(T value) async {
    this.value = value;
    await _box?.put(key, value);
  }

  void _load(Box box) {
    _box = box;
    final stored = box.get(key);
    if (stored == null) return;
    try {
      value = _cast(stored);
    } catch (e) {
      debugPrint('Setting "$key": valore non leggibile ($e)');
    }
  }

  T _cast(Object stored) {
    // Lists come back from the box as List<dynamic>.
    if (fallback is List<String>) return List<String>.from(stored as List) as T;
    if (fallback is double && stored is int) return stored.toDouble() as T;
    return stored as T;
  }
}

/// The settings of the app that are not part of the library: how it plays,
/// what it shows, what it remembers. Each is a [Setting] with its default.
///
/// Kept in a box of their own, so that a backup can carry them as they are
/// and the library boxes stay as they were.
class AppSettings {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  static const String boxName = 'kreate_prefs';

  final List<Setting<Object?>> _all = [];
  Box? _box;

  Setting<T> _setting<T>(String key, T fallback) {
    final setting = Setting<T>._(key, fallback, fallback);
    _all.add(setting as Setting<Object?>);
    return setting;
  }

  // ── Playback ────────────────────────────────────────────────────────────

  /// Parts of a YouTube video that are not the song (an intro, a skit) are
  /// skipped, as marked by the users of SponsorBlock.
  late final sponsorBlock = _setting<bool>('sponsor_block', true);

  /// Which kinds of segments are skipped (SponsorBlock categories).
  late final sponsorBlockCategories = _setting<List<String>>('sponsor_block_categories', const [
    'music_offtopic',
  ]);

  /// Every song plays at about the same loudness, as YouTube measures it.
  late final normalizeVolume = _setting<bool>('normalize_volume', true);

  /// A song saved as a music video plays from its studio recording, when
  /// YouTube Music has it: the master of the album, without the scenes.
  late final preferStudioAudio = _setting<bool>('prefer_studio_audio', true);

  /// The queue, and where it was, come back at the next launch.
  late final persistentQueue = _setting<bool>('persistent_queue', true);

  /// Shuffle stays on when something new is played.
  late final permanentShuffle = _setting<bool>('permanent_shuffle', false);

  /// A song that cannot be played is skipped, instead of stopping.
  late final skipUnplayable = _setting<bool>('skip_unplayable', true);

  /// On a mobile connection the lighter stream is played.
  late final saveDataOnCellular = _setting<bool>('save_data_on_cellular', false);

  /// How long two songs overlap, in seconds; 0 is no crossfade.
  late final crossfadeSeconds = _setting<int>('crossfade_seconds', 0);

  /// A song liked is downloaded too.
  late final downloadOnLike = _setting<bool>('download_on_like', false);

  // ── Lyrics ──────────────────────────────────────────────────────────────

  /// The sources of lyrics asked, in this order; those left out are off.
  late final lyricsSources = _setting<List<String>>('lyrics_sources', const [
    'youlyplus',
    'lrclib',
    'simpmusic',
    'betterlyrics',
    'unison',
    'kugou',
    'youtube',
  ]);

  /// 0 small, 1 normal, 2 large.
  late final lyricsTextSize = _setting<int>('lyrics_text_size', 1);

  /// Lines centred instead of aligned to the left.
  late final lyricsCentered = _setting<bool>('lyrics_centered', false);

  /// The lines not being sung are blurred.
  late final lyricsBlur = _setting<bool>('lyrics_blur', false);

  /// Lyrics timed word by word light up word by word (karaoke).
  late final lyricsWordSync = _setting<bool>('lyrics_word_sync', true);

  /// Each line shows its translation under it.
  late final lyricsTranslate = _setting<bool>('lyrics_translate', false);

  /// The language lyrics are translated into.
  late final lyricsTranslateTo = _setting<String>('lyrics_translate_to', 'it');

  /// Lines in other alphabets (Japanese, Korean, Russian…) show how they
  /// are pronounced in Latin letters.
  late final lyricsRomanize = _setting<bool>('lyrics_romanize', true);

  /// The lyrics of the next songs in the queue are looked up in advance.
  late final lyricsPreload = _setting<bool>('lyrics_preload', true);

  // ── Artificial intelligence (the key is in the keychain) ───────────────

  late final aiProvider = _setting<String>('ai_provider', 'anthropic');
  late final aiModel = _setting<String>('ai_model', '');

  /// For an OpenAI-compatible service other than OpenAI (OpenRouter…).
  late final aiEndpoint = _setting<String>('ai_endpoint', '');

  /// Lyrics are translated by the model instead of Google Translate.
  late final aiTranslation = _setting<bool>('ai_translation', false);

  // ── Updates ─────────────────────────────────────────────────────────────

  /// At every launch, GitHub is asked whether a newer version is out.
  late final checkUpdates = _setting<bool>('check_updates', true);

  // ── Appearance ──────────────────────────────────────────────────────────

  /// The player's background: 0 the cover's colors, 1 the cover itself,
  /// blurred, 2 black.
  late final playerBackground = _setting<int>('player_background', 0);

  /// The progress bar of the player: 0 normal, 1 thin, 2 thick, 3 wavy,
  /// 4 thick in the color of the cover, with sparks.
  late final seekBarStyle = _setting<int>('seek_bar_style', 0);

  /// The format of what plays (codec, bitrate) shown under the bar.
  late final showCodec = _setting<bool>('show_codec', false);

  /// Small vibrations when changing song with a swipe and the like.
  late final haptics = _setting<bool>('haptics', true);

  /// A different color of the app at every launch.
  late final randomAccent = _setting<bool>('random_accent', false);

  /// The font of the whole app: empty for the system's, the name of one of
  /// the system's families, or of a font the user imported (`FontLibrary`).
  late final fontFamily = _setting<String>('font_family', '');

  /// How large the text is, on top of the size chosen in iOS (1 = as is).
  late final textScale = _setting<double>('text_scale', 1.0);

  /// Where the colors of the app come from: 0 the color chosen, 1 the cover
  /// of what is playing for buttons and selections, 2 the cover for the
  /// backgrounds too.
  late final dynamicColor = _setting<int>('dynamic_color', 0);

  /// How round covers and cards are: 0 square, 1 as designed, 2 rounder,
  /// 3 roundest.
  late final cornerStyle = _setting<int>('corner_style', 1);

  /// The cover in the player: 0 as designed, 1 a disc, 2 smaller, 3 with a
  /// glow of its own color, 4 edge to edge behind the controls.
  late final playerCoverStyle = _setting<int>('player_cover_style', 0);

  /// Title and artist in the middle of the player instead of on the left.
  late final playerTitleCentered = _setting<bool>('player_title_centered', false);

  /// Where the song plays from ("YouTube (HLS)") under the artist.
  late final playerShowSource = _setting<bool>('player_show_source', true);

  /// The buttons under the transport that are hidden, by name: `devices`,
  /// `sources`, `lyrics`, `queue`.
  late final playerHiddenActions = _setting<List<String>>('player_hidden_actions', const []);

  /// The transport buttons: 0 as designed, 1 in a capsule of glass.
  late final playerControlsStyle = _setting<int>('player_controls_style', 0);

  /// Shuffle and repeat beside the transport buttons.
  late final playerShowModes = _setting<bool>('player_show_modes', true);

  /// The sections of the Home in the order the user wants them, by name
  /// (`HomeLayout`); empty for the designed order.
  late final homeSections = _setting<List<String>>('home_sections', const []);

  /// The sections of the Home the user does not want to see.
  late final homeHiddenSections = _setting<List<String>>('home_hidden_sections', const []);

  /// On top of the Home, edge to edge, the song played most lately.
  late final homeHero = _setting<bool>('home_hero', false);

  // Colors chosen one by one, as ARGB; 0 leaves the designed one.

  /// The background of the pages.
  late final colorBackground = _setting<int>('color_background', 0);

  /// Cards, sheets and the other surfaces that stand on the background.
  late final colorSurface = _setting<int>('color_surface', 0);

  /// Titles and the main text.
  late final colorText = _setting<int>('color_text', 0);

  /// Subtitles and the text that stays in the background.
  late final colorTextSecondary = _setting<int>('color_text_secondary', 0);

  /// The set of icons: 0 as designed, 1 rounded, 2 sharp, 3 outlined.
  late final iconStyle = _setting<int>('icon_style', 0);

  /// How fast the app moves: 0 fast, 1 as designed, 2 slow.
  late final motionSpeed = _setting<int>('motion_speed', 1);

  /// How close the controls and rows of the app are: 0 compact, 1 as
  /// designed, 2 wide.
  late final uiDensity = _setting<int>('ui_density', 1);

  /// The size of the big titles: 0 small, 1 as designed, 2 large, 3 huge.
  late final titleSize = _setting<int>('title_size', 1);

  /// The font of the titles: 0 the one of the app, 1 made of dots.
  late final titleFont = _setting<int>('title_font', 0);

  /// What moves behind the pages: 0 nothing, 1 pixels falling like snow.
  late final pageEffect = _setting<int>('page_effect', 0);

  /// All the text of the app in bold.
  late final boldText = _setting<bool>('bold_text', false);

  // ── Colors of one tab (0 follows the rest of the app) ───────────────────

  late final homeBackground = _setting<int>('home_background', 0);
  late final homeAccent = _setting<int>('home_accent', 0);
  late final searchBackground = _setting<int>('search_background', 0);
  late final searchAccent = _setting<int>('search_accent', 0);
  late final libraryBackground = _setting<int>('library_background', 0);
  late final libraryAccent = _setting<int>('library_accent', 0);

  /// The background and accent chosen for a tab: 0 home, 1 search, 2 library.
  List<Setting<int>> tabColors(int tab) => switch (tab) {
        0 => [homeBackground, homeAccent],
        1 => [searchBackground, searchAccent],
        _ => [libraryBackground, libraryAccent],
      };

  /// How a screen comes in: 0 slide (with the swipe back), 1 fade, 2 zoom,
  /// 3 from the bottom, 4 none.
  late final pageTransition = _setting<int>('page_transition', 0);

  /// How much a pressed button shrinks: 0 not at all, 1 a little, 2 as
  /// designed, 3 a lot.
  late final tapFeedback = _setting<int>('tap_feedback', 2);

  /// How lists end: 0 they bounce, 1 they stop, 2 they bounce and slow down
  /// quickly (a firmer scroll).
  late final scrollFeel = _setting<int>('scroll_feel', 0);

  /// How the Canvas video sits in the full-screen player: 0 fills the screen
  /// (cropping the sides), 1 fits the width (sharper, bands above and below).
  late final canvasFit = _setting<int>('canvas_fit', 0);

  /// The scrim over the Canvas that keeps titles and controls readable:
  /// 0 dark (as designed), 1 light, 2 none.
  late final canvasVeil = _setting<int>('canvas_veil', 0);

  /// The looks the user saved, each as JSON (see `AppThemes`).
  late final savedThemes = _setting<List<String>>('saved_themes', const []);

  // ── Lists of songs ──────────────────────────────────────────────────────

  /// How close the rows are: 0 compact, 1 as designed, 2 wide.
  late final listDensity = _setting<int>('list_density', 1);

  /// The cover of a row: 0 hidden, 1 small, 2 as designed, 3 large.
  late final listCoverSize = _setting<int>('list_cover_size', 2);

  /// The length of the song after the artist.
  late final listShowDuration = _setting<bool>('list_show_duration', true);

  /// The "..." button at the end of a row (a long press opens the menu too).
  late final listShowMenu = _setting<bool>('list_show_menu', true);

  /// A swipe to the right puts the song in the queue.
  late final listSwipeToQueue = _setting<bool>('list_swipe_to_queue', true);

  /// The cards of the Home and of the artist pages: 0 small, 1 as
  /// designed, 2 large.
  late final cardSize = _setting<int>('card_size', 1);

  // ── Tab bar and mini player ─────────────────────────────────────────────

  /// The tabs in the order the user wants them, by name (`NavLayout`);
  /// empty for the designed order.
  late final navTabs = _setting<List<String>>('nav_tabs', const []);

  /// The tabs the user does not want in the bar. Home is always there.
  late final navHiddenTabs = _setting<List<String>>('nav_hidden_tabs', const []);

  /// The name of each tab under its icon.
  late final navShowLabels = _setting<bool>('nav_show_labels', true);

  /// The tab one is on: 0 brighter, 1 in the color of the app, 2 in a pill.
  late final navActiveStyle = _setting<int>('nav_active_style', 0);

  /// The tab bar: 0 on the edge of the screen, 1 a floating dock of glass.
  late final navBarStyle = _setting<int>('nav_bar_style', 0);

  /// The shape of the mini player: 0 a bar, 1 a pill of glass, with the
  /// progress around a round cover.
  late final miniPlayerShape = _setting<int>('mini_player_shape', 0);

  /// The mini player: 0 the colors of the cover, 1 a neutral surface,
  /// 2 the color of the app.
  late final miniPlayerStyle = _setting<int>('mini_player_style', 0);

  /// The buttons of the mini player that are hidden, by name: `devices`,
  /// `favorite`, `previous`, `next`. Previous and next start hidden.
  late final miniHiddenButtons =
      _setting<List<String>>('mini_hidden_buttons', const ['next', 'previous']);

  /// The thin progress line under the mini player.
  late final miniShowProgress = _setting<bool>('mini_show_progress', true);

  // ── Text and spacing of single elements ─────────────────────────────────
  // The size of the text of one element: 0..4, 2 as designed (`ElementScale`).

  /// The title of a song in the lists.
  late final textSongTitle = _setting<int>('text_song_title', 2);

  /// The artist (and the length) of a song in the lists.
  late final textSongSubtitle = _setting<int>('text_song_subtitle', 2);

  /// The title under a card.
  late final textCardTitle = _setting<int>('text_card_title', 2);

  /// The title of the song in the player.
  late final textPlayerTitle = _setting<int>('text_player_title', 2);

  /// The artist in the player.
  late final textPlayerArtist = _setting<int>('text_player_artist', 2);

  /// Title and artist in the mini player.
  late final textMiniPlayer = _setting<int>('text_mini_player', 2);

  /// The names of the tabs in the bar.
  late final textNavLabels = _setting<int>('text_nav_labels', 2);

  // The room around things: 0..3, 1 as designed (`PageSpacing`).

  /// The side margin of the pages.
  late final pageMargin = _setting<int>('page_margin', 1);

  /// The space above the title of a section.
  late final sectionGap = _setting<int>('section_gap', 1);

  /// The space between the cards of a row that scrolls sideways.
  late final cardGap = _setting<int>('card_gap', 1);

  // How tall the bars at the bottom are: 0..3, 1 as designed (`BarSizes`).

  /// The tab bar.
  late final navBarHeight = _setting<int>('nav_bar_height', 1);

  /// The mini player.
  late final miniPlayerHeight = _setting<int>('mini_player_height', 1);

  /// The sizes of text, the spacings and the heights above, for the
  /// settings that put them back as designed all at once.
  late final List<Setting<int>> elementLayout = [
    textSongTitle,
    textSongSubtitle,
    textCardTitle,
    textPlayerTitle,
    textPlayerArtist,
    textMiniPlayer,
    textNavLabels,
    pageMargin,
    sectionGap,
    cardGap,
    navBarHeight,
    miniPlayerHeight,
  ];

  // ── Pages ───────────────────────────────────────────────────────────────

  /// How many columns the grid of the Library has: 0 two, 1 three, 2 four.
  late final libraryColumns = _setting<int>('library_columns', 1);

  /// The artwork on top of a playlist or an album: 0 small, 1 as designed,
  /// 2 large.
  late final collectionCoverSize = _setting<int>('collection_cover_size', 1);

  /// The top of playlists, albums and artists: 0 as designed, 1 the picture
  /// edge to edge, with everything centred under it.
  late final collectionHeaderStyle = _setting<int>('collection_header_style', 0);

  /// The color of the cover washes over the top of the pages.
  late final pageWash = _setting<bool>('page_wash', true);

  /// The buttons under the transport of the player in the order the user
  /// wants them, by name; empty for the designed order.
  late final playerActionOrder = _setting<List<String>>('player_action_order', const []);

  // ── Listening together ──────────────────────────────────────────────────

  /// Who listens along may also play, pause, skip and propose songs.
  late final togetherGuestsControl = _setting<bool>('together_guests_control', false);

  // ── Privacy ─────────────────────────────────────────────────────────────

  /// What is played is not added to the history (nor to the statistics).
  late final pauseListenHistory = _setting<bool>('pause_listen_history', false);

  /// What is searched is not remembered.
  late final pauseSearchHistory = _setting<bool>('pause_search_history', false);

  Future<void> init() async {
    // Created before the box is read, so that every one is loaded.
    _touchAll();
    try {
      _box = await Hive.openBox(boxName);
    } catch (e) {
      debugPrint('AppSettings: box non leggibile, ricreo ($e)');
      try {
        await Hive.deleteBoxFromDisk(boxName);
      } catch (_) {}
      _box = await Hive.openBox(boxName);
    }
    for (final setting in _all) {
      setting._load(_box!);
    }
  }

  // The late fields exist only once read.
  void _touchAll() {
    for (final _ in [
      sponsorBlock,
      sponsorBlockCategories,
      normalizeVolume,
      preferStudioAudio,
      persistentQueue,
      permanentShuffle,
      skipUnplayable,
      saveDataOnCellular,
      crossfadeSeconds,
      downloadOnLike,
      lyricsSources,
      lyricsTextSize,
      lyricsCentered,
      lyricsBlur,
      lyricsWordSync,
      lyricsTranslate,
      lyricsTranslateTo,
      lyricsRomanize,
      lyricsPreload,
      aiProvider,
      aiModel,
      aiEndpoint,
      aiTranslation,
      checkUpdates,
      haptics,
      randomAccent,
      savedThemes,
      ...appearance,
      togetherGuestsControl,
      pauseListenHistory,
      pauseSearchHistory,
    ]) {}
  }

  /// Every choice about how the app looks, in one list: what the theme is
  /// rebuilt on, what "restore the designed look" puts back, and what a
  /// saved look carries.
  late final List<Setting<Object?>> appearance = [
    playerBackground,
    seekBarStyle,
    showCodec,
    fontFamily,
    textScale,
    dynamicColor,
    cornerStyle,
    playerCoverStyle,
    playerTitleCentered,
    playerShowSource,
    playerHiddenActions,
    playerShowModes,
    playerActionOrder,
    homeSections,
    homeHiddenSections,
    colorBackground,
    colorSurface,
    colorText,
    colorTextSecondary,
    motionSpeed,
    homeBackground,
    homeAccent,
    searchBackground,
    searchAccent,
    libraryBackground,
    libraryAccent,
    uiDensity,
    titleSize,
    boldText,
    pageTransition,
    tapFeedback,
    scrollFeel,
    canvasFit,
    canvasVeil,
    iconStyle,
    listDensity,
    listCoverSize,
    listShowDuration,
    listShowMenu,
    listSwipeToQueue,
    cardSize,
    navTabs,
    navHiddenTabs,
    navShowLabels,
    navActiveStyle,
    miniPlayerStyle,
    miniHiddenButtons,
    miniShowProgress,
    libraryColumns,
    collectionCoverSize,
    pageWash,
    textSongTitle,
    textSongSubtitle,
    textCardTitle,
    textPlayerTitle,
    textPlayerArtist,
    textMiniPlayer,
    textNavLabels,
    pageMargin,
    sectionGap,
    cardGap,
    navBarHeight,
    miniPlayerHeight,
    titleFont,
    pageEffect,
    playerControlsStyle,
    homeHero,
    navBarStyle,
    miniPlayerShape,
    collectionHeaderStyle,
  ];

  /// Everything as it is stored, for a backup.
  Map<String, Object?> export() => {for (final s in _all) s.key: s.value};

  /// Puts back what [export] gave. Unknown keys are ignored.
  Future<void> restore(Map<String, Object?> values) async {
    for (final setting in _all) {
      if (!values.containsKey(setting.key)) continue;
      try {
        await setting.set(setting._cast(values[setting.key]!));
      } catch (e) {
        debugPrint('AppSettings.restore "${setting.key}": $e');
      }
    }
  }
}
