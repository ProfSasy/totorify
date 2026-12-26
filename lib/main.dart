import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter/services.dart';
import 'services/ai_service.dart';
import 'services/audio_handler.dart';
import 'services/auth_service.dart';
import 'services/canvas_file_cache.dart';
import 'services/app_settings.dart';
import 'services/canvas_service.dart';
import 'services/canvas_video_pool.dart';
import 'services/connect/connect_controller.dart';
import 'services/connect/connect_host.dart';
import 'services/connect/together_client.dart';
import 'services/download_service.dart';
import 'services/listening_stats.dart';
import 'services/network_watcher.dart';
import 'services/playback_log_service.dart';
import 'services/scrobbler.dart';
import 'services/session_keeper.dart';
import 'services/storage_service.dart';
import 'services/update_checker.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/main_shell.dart';
import 'services/app_themes.dart';
import 'services/font_library.dart';
import 'ui/theme/app_theme.dart';
import 'ui/theme/app_tokens.dart';
import 'ui/theme/dynamic_color.dart';
import 'ui/widgets/connect_request_prompt.dart';
import 'ui/theme/app_route.dart';
import 'ui/widgets/player_sheet.dart';

late AudioPlayerHandler audioHandler;

/// Routes every failure of the app into the diagnostic log: Flutter
/// framework errors, uncaught async errors, and the messages the services
/// print when they swallow an exception.
void _installErrorLogging() {
  final log = PlaybackLogService.instance;

  FlutterError.onError = (details) {
    final where = details.context?.toDescription();
    final summary = '${details.exceptionAsString()}'
        '${where == null ? '' : ' | $where'}'
        '${details.library == null ? '' : ' | ${details.library}'}';
    // A cover that fails to load is noise, not a bug: one line, no stack.
    if (details.library == 'image resource service') {
      log.log('IMG', summary);
    } else {
      log.error('FLUTTER', summary, details.stack);
    }
    if (kDebugMode) FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    log.error('ASYNC', error, stack);
    return true;
  };

  // Services report swallowed exceptions with debugPrint, which nobody can
  // read on a phone: keep those lines too.
  final printToConsole = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null && message.isNotEmpty) log.log('DBG', message);
    if (kDebugMode) printToConsole(message, wrapWidth: wrapWidth);
  };
}

void main() {
  // The zone catches what the two handlers above cannot see.
  runZonedGuarded(_startApp, (error, stack) {
    PlaybackLogService.instance.error('ZONE', error, stack);
  });
}

Future<void> _startApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorLogging();
  await PlaybackLogService.instance.init();

  // A failure during the start must not leave the launch screen up forever:
  // it is logged, and the app starts anyway when what every screen reads
  // (storage and the audio handler) is ready, or shows what went wrong.
  try {
    await _initServices();
  } catch (e, stack) {
    PlaybackLogService.instance.error('INIT', 'avvio interrotto: $e', stack);
    if (!_coreReady) {
      runApp(_StartupErrorApp(error: '$e'));
      return;
    }
  }
  runApp(const TotorifyApp());
}

// Set once storage and the audio handler are up: the app can run from there.
bool _coreReady = false;

Future<void> _initServices() async {
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // Prefer portrait orientation
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize Storage Service (Hive DB)
  await StorageService.instance.init();
  PlaybackLogService.instance.log('INIT', 'storage pronto');
  // A new color at every launch, when the user wants it so.
  if (AppSettings.instance.randomAccent.value) {
    final colors = AppTheme.presetColors;
    final current = StorageService.instance.accentColor;
    final others = [for (final (_, color) in colors) if (color != current) color];
    await StorageService.instance.setAccentColor(others[Random().nextInt(others.length)]);
  }
  // The fonts the user brought in, before the first frame is drawn with one.
  await FontLibrary.instance.init();
  // Canvas videos kept from earlier listens; nothing waits for them.
  unawaited(CanvasFileCache.instance.init());

  // Restore the previous Google session, without holding the app back: it
  // needs the network, and offline it would delay the start for nothing.
  unawaited(AuthService.instance.init().then((_) {
    PlaybackLogService.instance.log(
      'INIT',
      'auth pronto (${AuthService.instance.isSignedIn ? 'account Google' : 'nessun account'})',
    );
  }));

  // Restore the user's Canvas preference.
  CanvasService.instance.isCanvasEnabledNotifier.value =
      StorageService.instance.isCanvasEnabled;

  // Initialize Audio Service for background & lockscreen playback
  audioHandler = await AudioService.init(
    builder: () => AudioPlayerHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'me.knighthat.totorify.channel.audio',
      androidNotificationChannelName: 'Riproduzione',
      // A white shape: Android shows a colored icon as a white square.
      androidNotificationIcon: 'drawable/ic_stat_totorify',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      // Native lock-screen / Control Center skip buttons.
      fastForwardInterval: Duration(seconds: 15),
      rewindInterval: Duration(seconds: 15),
    ),
  );
  _coreReady = true;

  // The colors of the cover of what plays, for who wants the app to follow.
  DynamicColor.instance.follow(audioHandler.mediaItem);

  // Other devices running Totorify can play instead of this one.
  // The queue of the last session comes back, paused.
  await SessionKeeper.instance.attach(audioHandler);
  await ListeningStats.instance.attach(audioHandler);
  await Scrobbler.instance.attach(audioHandler);
  unawaited(AiService.instance.init());
  unawaited(NetworkWatcher.instance.start());
  DownloadService.instance.downloadWhatIsLiked();

  ConnectController.instance.attach(audioHandler, name: ConnectHost.deviceName);
  // And this one can play for them, when the user turned that on.
  ConnectHost.instance.attach(audioHandler);
  TogetherClient.instance.attach(audioHandler);
  unawaited(ConnectHost.instance.apply());

  // Configure the shared audio session after all audio plugins are loaded.
  // The session is NOT activated here: activating it at launch would stop
  // whatever other app is already playing. Playback paths activate it.
  final session = await AudioSession.instance;
  try {
    await session.configure(const AudioSessionConfiguration.music());
  } catch (e, stack) {
    // The player still works with the default session: go on.
    PlaybackLogService.instance.error('SESSION', 'configurazione fallita: $e', stack);
  }

  // System integration, native semantics: a phone call pauses playback and
  // resumes it when it ends if we were playing; Siri/notifications duck the
  // volume instead. The session is re-activated so the Now Playing entry
  // (and lock screen controls) stay registered.
  var wasPlayingBeforeInterruption = false;
  session.interruptionEventStream.listen((event) {
    PlaybackLogService.instance.log(
      'SESSION',
      'interruzione audio ${event.begin ? 'inizio' : 'fine'} tipo=${event.type.name}'
      '${audioHandler.isRemote ? ' (suona un altro dispositivo: niente da fare)' : ''}',
    );
    // The music is on another device: what takes this phone's audio (another
    // app playing, a call) has nothing to interrupt there. Pausing here
    // would stop the TV each time a video is opened on the phone.
    if (audioHandler.isRemote) {
      wasPlayingBeforeInterruption = false;
      return;
    }
    if (event.begin) {
      if (event.type == AudioInterruptionType.duck) {
        unawaited(audioHandler.setVolume(0.25));
        return;
      }
      wasPlayingBeforeInterruption =
          audioHandler.playbackState.value.playing;
      unawaited(audioHandler.pause());
      return;
    }
    switch (event.type) {
      case AudioInterruptionType.duck:
        unawaited(audioHandler.setVolume(1.0));
        break;
      case AudioInterruptionType.pause:
      case AudioInterruptionType.unknown:
        unawaited(session.setActive(true));
        if (wasPlayingBeforeInterruption) {
          wasPlayingBeforeInterruption = false;
          unawaited(audioHandler.play());
        }
        break;
    }
  });
  session.becomingNoisyEventStream.listen((_) {
    // Headphones pulled out of the phone say nothing about a TV's speakers.
    if (audioHandler.isRemote) return;
    PlaybackLogService.instance.log('SESSION', 'uscita audio scollegata: pausa');
    unawaited(audioHandler.pause());
  });

  PlaybackLogService.instance.log('INIT', 'audio service + sessione configurati');
  // Once the app is up: Canvas and lyrics of the songs downloaded so far.
  unawaited(Future<void>.delayed(
    const Duration(seconds: 6),
    DownloadService.instance.backfillExtras,
  ));
}

/// Shown instead of the app when it could not start at all.
class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Totorify non è riuscito ad avviarsi',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Chiudi l\'app e riaprila. Se il problema resta, '
                  'segnala il messaggio qui sotto.',
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(error, style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TotorifyApp extends StatefulWidget {
  const TotorifyApp({super.key});

  @override
  State<TotorifyApp> createState() => _TotorifyAppState();
}

class _TotorifyAppState extends State<TotorifyApp> with WidgetsBindingObserver {
  // true after first-launch login is done (or skipped)
  bool _isLoggedIn = false;
  bool _wasSignedIn = false;

  @override
  void initState() {
    super.initState();
    // If already signed in from previous session, skip login screen. Where
    // there is no Google account to sign in with (Android), there is no
    // login screen at all.
    _isLoggedIn = StorageService.instance.hasSeenLogin || !AuthService.isAvailable;
    _wasSignedIn = AuthService.instance.isSignedIn;
    // Signing out from Settings must bring the user back to the login screen.
    AuthService.instance.addListener(_onAuthChanged);
    WidgetsBinding.instance.addObserver(this);
    PlaybackLogService.instance.log('APP', 'avvio UI');
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final signedIn = AuthService.instance.isSignedIn;
    // Only an actual sign-out goes back to the login screen. Someone using
    // the app without an account is "not signed in" all along, and must not
    // be thrown out by any other change of the auth state.
    if (_wasSignedIn && !signedIn && _isLoggedIn) {
      setState(() => _isLoggedIn = false);
    }
    _wasSignedIn = signedIn;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AuthService.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    PlaybackLogService.instance.log('APP', 'lifecycle=${state.name}');
    if (state == AppLifecycleState.paused) {
      CanvasVideoPool.instance.suspend();
      unawaited(SessionKeeper.instance.save());
      ListeningStats.instance.checkpoint();
    }
    if (state == AppLifecycleState.resumed) {
      CanvasVideoPool.instance.resume();
      unawaited(ConnectHost.instance.resumed());
    }
  }

  void _refreshTheme() {
    // The pure black background is read from the storage when the theme
    // is made: making it again is enough.
    setState(() {});
  }

  void _onLoginComplete() {
    StorageService.instance.setHasSeenLogin(true);
    setState(() => _isLoggedIn = true);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    // Everything the look of the app depends on: when one changes, the
    // theme is made again and the app crosses over to it.
    return ListenableBuilder(
      listenable: Listenable.merge([
        StorageService.instance.accentColorNotifier,
        ...settings.appearance,
        // Only when the app follows the music: otherwise every new cover
        // would build the whole app again for nothing.
        if (settings.dynamicColor.value > 0) DynamicColor.instance.palette,
        AppThemes.instance.applied,
      ]),
      builder: (context, _) {
        final accentColor = StorageService.instance.accentColorNotifier.value;
        // The colors of the cover of what is playing, when the user wants
        // the app to follow the music.
        final dynamicLevel = settings.dynamicColor.value;
        final palette = dynamicLevel > 0 ? DynamicColor.instance.palette.value : null;
        Color? chosen(Setting<int> color) => color.value == 0 ? null : Color(color.value);
        // The whole app moves faster or slower, as the user likes it.
        timeDilation = const [0.7, 1.0, 1.35][settings.motionSpeed.value.clamp(0, 2)];
        return MaterialApp(
          title: 'Totorify',
          scrollBehavior: const AppScrollBehavior(),
          debugShowCheckedModeBanner: false,
          // The size chosen in iOS is kept within what the dense player and
          // list layouts can take; the size chosen in the app goes on top.
          builder: (context, child) {
            final system = MediaQuery.textScalerOf(context).scale(1).clamp(0.9, 1.2);
            final chosen = settings.textScale.value.clamp(0.8, 1.4);
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(system * chosen),
                boldText: MediaQuery.boldTextOf(context) || settings.boldText.value,
              ),
              child: child!,
            );
          },
          theme: AppTheme.getTheme(
            isAmoled: StorageService.instance.isAmoledTheme,
            customAccent: palette?.accent ?? accentColor,
            fontFamily: settings.fontFamily.value,
            tint: dynamicLevel == 2 ? palette?.surface : null,
            cornerScale: AppRadius.scales[settings.cornerStyle.value.clamp(0, 3)],
            titleScale: AppText.titleScales[settings.titleSize.value.clamp(0, 3)],
            titleFamily: AppText.titleFamilies[settings.titleFont.value.clamp(0, 1)],
            density: settings.uiDensity.value,
            background: chosen(settings.colorBackground),
            surfaceColor: chosen(settings.colorSurface),
            text: chosen(settings.colorText),
            textSecondary: chosen(settings.colorTextSecondary),
            // Any choice about the look makes a new theme: what is on
            // screen is drawn again with it.
            revision: Object.hashAll([
              for (final setting in settings.appearance) '${setting.value}',
            ]),
          ),
          // Listen to audio handler errors and show snackbars
          home: _isLoggedIn
              ? _MainWithErrorListener(
                  audioHandler: audioHandler,
                  onThemeChanged: _refreshTheme,
                )
              : LoginScreen(onLoginComplete: _onLoginComplete),
        );
      },
    );
  }
}

/// Wraps MainShell and listens to audioHandler.errorStream for snackbars
class _MainWithErrorListener extends StatefulWidget {
  final AudioPlayerHandler audioHandler;
  final VoidCallback onThemeChanged;

  const _MainWithErrorListener({
    required this.audioHandler,
    required this.onThemeChanged,
  });

  @override
  State<_MainWithErrorListener> createState() => _MainWithErrorListenerState();
}

class _MainWithErrorListenerState extends State<_MainWithErrorListener> {
  StreamSubscription<String>? _errorSub;
  StreamSubscription<String>? _downloadSub;
  StreamSubscription<String>? _connectSub;
  StreamSubscription<String>? _infoSub;

  @override
  void initState() {
    super.initState();
    // A download that fails would otherwise just stop spinning.
    _downloadSub = DownloadService.instance.failures.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    });
    _connectSub = ConnectController.instance.notices.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    });
    // A newer version on GitHub: said once, a moment after the start.
    if (AppSettings.instance.checkUpdates.value) {
      Future<void>.delayed(const Duration(seconds: 5), () async {
        final update = await UpdateChecker.instance.check();
        if (update == null || !mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          // SideStore offers it from the Totorify source once GitHub built it.
          content: Text('C\'è una nuova versione di Totorify: aggiornala da SideStore → My Apps'),
        ));
      });
    }
    _infoSub = widget.audioHandler.infoStream.listen((msg) {
      if (!mounted || PlayerSheet.isOpen) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
    });
    _errorSub = widget.audioHandler.errorStream.listen((msg) {
      // The open player covers the snack bar and shows the message itself.
      if (!mounted || PlayerSheet.isOpen) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    });
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _downloadSub?.cancel();
    _connectSub?.cancel();
    _infoSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A device that asks to play here is answered from any screen.
    return ConnectRequestPrompt(
      child: MainShell(
        audioHandler: widget.audioHandler,
        onThemeChanged: widget.onThemeChanged,
      ),
    );
  }
}
