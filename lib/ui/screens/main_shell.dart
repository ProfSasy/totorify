import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import '../../services/app_settings.dart';
import '../../services/audio_handler.dart';
import '../../services/playback_log_service.dart';
import '../app_navigation.dart';
import '../widgets/mini_player.dart';
import '../widgets/slow_beat.dart';
import '../widgets/totorify_nav_bar.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import '../theme/app_route.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';

/// The frame of the app: three tabs, each with its own stack of pages (kept
/// while the user is in another tab), and
/// the tab bar and the mini player that stay on screen above all of them.
class MainShell extends StatefulWidget {
  final AudioPlayerHandler audioHandler;
  final VoidCallback onThemeChanged;

  const MainShell({
    super.key,
    required this.audioHandler,
    required this.onThemeChanged,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static Duration get _dockMotion =>
      SlowBeat.reducedMotion ? Duration.zero : const Duration(milliseconds: 260);

  static const List<String> _tabNames = ['home', 'cerca', 'libreria'];

  int _currentIndex = 0;

  // The last song the mini player showed, kept while it slides away when
  // nothing plays any more (it would otherwise vanish at once).
  MediaItem? _lastMediaItem;
  bool _hasSong = false;

  late final List<Widget> _tabs;

  /// The floating dock leaves the room to the page while one scrolls down,
  /// and the mini player takes its place; it is back scrolling up.
  final ValueNotifier<bool> _dockAway = ValueNotifier<bool>(false);
  late final List<NavigatorObserver> _pageWatchers = [
    for (var i = 0; i < AppNavigation.tabCount; i++) _PageWatcher(() => _dockAway.value = false),
  ];

  /// How much a page must scroll for the dock to leave.
  static const double _worthTheRoom = 120;

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    if (notification is ScrollUpdateNotification) {
      // Back at the top, however it got there (a tap on the status bar).
      if (metrics.pixels <= metrics.minScrollExtent) _dockAway.value = false;
    } else if (notification is UserScrollNotification) {
      switch (notification.direction) {
        case ScrollDirection.reverse:
          // With VoiceOver the tabs must stay where they are found, and a
          // page that hardly scrolls has no need of the room.
          _dockAway.value = BarSizes.dock &&
              metrics.maxScrollExtent - metrics.minScrollExtent > _worthTheRoom &&
              !MediaQuery.accessibleNavigationOf(context);
        case ScrollDirection.forward:
          _dockAway.value = false;
        case ScrollDirection.idle:
          break;
      }
    }
    return false;
  }

  /// A page made shorter (a filter) may have nothing left to scroll, and no
  /// gesture to bring the dock back.
  bool _onMetrics(ScrollMetricsNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis == Axis.vertical &&
        notification.depth == 0 &&
        (metrics.maxScrollExtent - metrics.minScrollExtent <= _worthTheRoom ||
            metrics.pixels <= metrics.minScrollExtent)) {
      _dockAway.value = false;
    }
    return false;
  }

  @override
  void dispose() {
    _dockAway.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    AppNavigation.currentTab.value = 0;
    AppNavigation.settingsBuilder = (_) => SettingsScreen(
          audioHandler: widget.audioHandler,
          onThemeChanged: widget.onThemeChanged,
        );
    _tabs = [
      _tab(0, HomeScreen(audioHandler: widget.audioHandler)),
      _tab(1, SearchScreen(audioHandler: widget.audioHandler)),
      _tab(2, LibraryScreen(audioHandler: widget.audioHandler)),
    ];
  }

  /// The theme of tab [index]: the app's, with the background and the
  /// accent chosen for that tab, if any.
  static ThemeData _tabTheme(ThemeData base, int index) {
    final colors = AppSettings.instance.tabColors(index);
    Color? chosen(Setting<int> c) => c.value == 0 ? null : Color(c.value);
    return AppTheme.forScreen(
      base,
      background: chosen(colors[0]),
      accent: chosen(colors[1]),
    );
  }

  /// Each tab can have a background and an accent of its own.
  Widget _tab(int index, Widget root) {
    final navigator = Navigator(
      key: AppNavigation.tabKeys[index],
      observers: [_pageWatchers[index]],
      onGenerateRoute: (settings) => appRoute<void>(
        settings: settings,
        builder: (_) => root,
      ),
    );
    return ListenableBuilder(
      // The colors of a tab are among the choices about the look, which
      // also make a new theme of the app (read below with Theme.of).
      listenable: Listenable.merge(AppSettings.instance.appearance),
      // The navigator is the same one at every change (and has a global
      // key): only the theme above it is made again, its pages stay.
      child: navigator,
      builder: (context, child) => Theme(
        data: _tabTheme(Theme.of(context), index),
        child: child!,
      ),
    );
  }

  void _goToTab(int index) {
    if (index == TotorifyNavBar.createIndex) {
      // The library makes and keeps what is created: its menu opens there.
      PlaybackLogService.instance.log('UI', 'tab Crea');
      if (_currentIndex != 2) _goToTab(2);
      LibraryScreen.requestCreate();
      return;
    }
    if (index == _currentIndex) {
      AppNavigation.backToStart(index);
      return;
    }
    PlaybackLogService.instance.log('UI', 'tab ${_tabNames[index]}');
    FocusManager.instance.primaryFocus?.unfocus();
    AppNavigation.currentTab.value = index;
    _dockAway.value = false;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    // What is around the tabs (the fade under the tab bar, the tab bar,
    // what shows while a tab fades in) takes the colors of the tab on
    // screen: a background of its own would otherwise end in a band of the
    // app's. A change of these colors makes a new theme of the app, which
    // builds this again.
    final tabTheme = _tabTheme(Theme.of(context), _currentIndex);
    final cs = tabTheme.colorScheme;
    final bottomNavHeight = TotorifyNavBar.totalHeight(context);
    // The fade covers the mini player too, taller or lower as it is.
    final fade = 96 + BarSizes.miniExtra;
    // The glass of the dock needs something to show: the page only darkens
    // behind it.
    final dock = BarSizes.dock;

    return Scaffold(
      backgroundColor: tabTheme.scaffoldBackgroundColor,
      // Extend body behind the tab bar so content scrolls under it.
      extendBody: true,
      // The inner screens handle the keyboard inset themselves; resizing here
      // too would double-compensate and make the search field jump.
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // Hidden tabs keep their state but have their tickers paused; the
          // tab that comes on screen fades in.
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: NotificationListener<ScrollMetricsNotification>(
            onNotification: _onMetrics,
            child: IndexedStack(
            index: _currentIndex,
            children: [
              for (var i = 0; i < _tabs.length; i++)
                AnimatedOpacity(
                  opacity: i == _currentIndex ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: TickerMode(
                    enabled: i == _currentIndex,
                    child: _tabs[i],
                  ),
                ),
            ],
          ),
          ),
          ),

          // The content dissolves into the background behind the mini
          // player and the tab bar, which have no surface of their own.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottomNavHeight + fade,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      cs.surfaceDim.withValues(alpha: 0),
                      cs.surfaceDim.withValues(alpha: dock ? 0.35 : 0.9),
                      cs.surfaceDim.withValues(alpha: dock ? 0.8 : 1),
                    ],
                    // Solid from the top edge of the tab bar down.
                    stops: [0.0, 0.3, fade / (bottomNavHeight + fade)],
                  ),
                ),
              ),
            ),
          ),

          // ── Mini Player ─────────────────────────────────────────────────
          ValueListenableBuilder<bool>(
            valueListenable: _dockAway,
            builder: (context, away, child) => AnimatedPositioned(
              duration: _dockMotion,
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              bottom: bottomNavHeight -
                  (away && dock ? BarSizes.navHeight + BarSizes.dockGap : 0),
              child: child!,
            ),
            child: StreamBuilder<MediaItem?>(
              stream: widget.audioHandler.mediaItem,
              builder: (context, snapshot) {
                final item = snapshot.data;
                final hasSong = item != null;
                _hasSong = hasSong;
                if (hasSong) _lastMediaItem = item;
                return AnimatedSlide(
                  offset: hasSong ? Offset.zero : const Offset(0, 1.5),
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  // Gone: the song it kept for its exit is let go.
                  onEnd: () {
                    if (!_hasSong && _lastMediaItem != null && mounted) {
                      setState(() => _lastMediaItem = null);
                    }
                  },
                  child: AnimatedOpacity(
                    opacity: hasSong ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    // While it leaves it still shows the last song, but a
                    // tap would open a player with nothing to play.
                    child: IgnorePointer(
                      ignoring: !hasSong,
                      child: MiniPlayer(
                        audioHandler: widget.audioHandler,
                        leaving: _lastMediaItem,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),

      // Its icons are drawn on the fade above, in the tab's colors.
      bottomNavigationBar: Theme(
        data: tabTheme,
        child: ValueListenableBuilder<bool>(
          valueListenable: _dockAway,
          builder: (context, away, child) => IgnorePointer(
            ignoring: away && dock,
            child: AnimatedSlide(
              offset: Offset(0, away && dock ? 0.6 : 0),
              duration: _dockMotion,
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: away && dock ? 0 : 1,
                duration: AppMotion.fast,
                child: child,
              ),
            ),
          ),
          child: TotorifyNavBar(
            currentIndex: _currentIndex,
            onTap: _goToTab,
          ),
        ),
      ),
    );
  }
}

/// Tells when a page of a tab opens or closes.
class _PageWatcher extends NavigatorObserver {
  _PageWatcher(this.onChange);

  final VoidCallback onChange;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Not for the first page, made while the shell itself is built.
    if (previousRoute != null) onChange();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => onChange();
}
