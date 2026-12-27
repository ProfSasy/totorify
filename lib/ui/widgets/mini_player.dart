import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart';

import '../../models/song.dart';
import '../../services/audio_handler.dart';
import '../../services/playback_log_service.dart';
import '../../services/storage_service.dart';
import '../../services/app_settings.dart';
import '../ordered_choice.dart';
import '../theme/app_ambience.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import 'app_cover.dart';
import 'devices_sheet.dart';
import 'favorite_button.dart';
import 'glass.dart';
import 'player_sheet.dart';
import 'slow_beat.dart';

/// The bar of what is playing, above the tab bar. It wears the color of the
/// cover: tap or swipe up to open the player, swipe sideways to change
/// track.
class MiniPlayer extends StatelessWidget {
  final AudioPlayerHandler audioHandler;

  /// Shown when nothing is playing any more, while the bar slides away: the
  /// last song it showed, held by whoever animates its exit.
  final MediaItem? leaving;

  const MiniPlayer({super.key, required this.audioHandler, this.leaving});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: audioHandler.mediaItem,
      builder: (context, mediaSnapshot) {
        final mediaItem = mediaSnapshot.data ?? leaving;
        if (mediaItem == null) return const SizedBox.shrink();

        return StreamBuilder<PlaybackState>(
          stream: audioHandler.playbackState,
          builder: (context, playbackSnapshot) {
            final isPlaying = playbackSnapshot.data?.playing ?? false;
            final processingState = playbackSnapshot.data?.processingState ??
                AudioProcessingState.idle;
            final isLoading =
                processingState == AudioProcessingState.loading ||
                    processingState == AudioProcessingState.buffering;

            return AmbientTint(
              artworkUrl: mediaItem.artUri?.toString(),
              fallback: Theme.of(context).colorScheme.primary,
              builder: (context, palette) => _MiniPlayerBody(
                audioHandler: audioHandler,
                mediaItem: mediaItem,
                isPlaying: isPlaying,
                isLoading: isLoading,
                palette: palette,
              ),
            );
          },
        );
      },
    );
  }
}

class _MiniPlayerBody extends StatelessWidget {
  final AudioPlayerHandler audioHandler;
  final MediaItem mediaItem;
  final bool isPlaying;
  final bool isLoading;
  final AmbientPalette palette;

  const _MiniPlayerBody({
    required this.audioHandler,
    required this.mediaItem,
    required this.isPlaying,
    required this.isLoading,
    required this.palette,
  });

  // White on the dark surfaces the mini player usually has; the text of
  // the theme when it is drawn in the theme's colors. Set as it is built.
  static Color _ink = Colors.white;

  /// The faint disc a button of the pill stands on.
  static BoxDecoration _disc(double alpha) => BoxDecoration(
        shape: BoxShape.circle,
        color: _ink.withValues(alpha: alpha * 0.6),
        border: Border.all(color: _ink.withValues(alpha: alpha)),
      );

  void _open(BuildContext context) {
    PlaybackLogService.instance.log('UI', 'mini player: apri');
    PlayerSheet.show(context, audioHandler);
  }

  /// [button] held to the height of the row, centred in it: in a lower
  /// row its padded tap area stands out over the room around the row
  /// instead of making it taller. As it is when [box] is null.
  static Widget _held(double? box, Widget button) => box == null
      ? button
      : SizedBox(
          height: box,
          child: OverflowBox(
            minHeight: 0,
            maxHeight: double.infinity,
            fit: OverflowBoxFit.deferToChild,
            child: button,
          ),
        );

  /// The surface of the bar, or the glass of the pill.
  static Widget _frame({required bool pill, required Color surface, required Widget child}) {
    if (pill) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Glass(
          // Enough tint for the text to be read over a white cover.
          color: surface.withValues(alpha: 0.82),
          line: _ink,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          duration: AppMotion.ambience,
          child: child,
        ),
      );
    }
    return AnimatedContainer(
      duration: AppMotion.ambience,
      curve: Curves.easeOut,
      margin: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, 6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppRadius.floating,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // How the user wants it: the theme is made again when one of these
    // changes, and the mini player with it.
    final look = AppSettings.instance;
    final hidden = look.miniHiddenButtons.value;
    final textScale = ElementScale.of(look.textMiniPlayer);
    // As tall as the user wants it (`BarSizes`); as drawn at the designed
    // level.
    final level = look.miniPlayerHeight.value;
    final row = BarSizes.miniRowAt(level);
    final box = BarSizes.miniButtonBoxAt(level);
    final pill = look.miniPlayerShape.value == 1;
    // Always dark enough for its white text, whatever it takes its color
    // from: the cover, a neutral surface, or the color of the app.
    final themed = look.miniPlayerStyle.value == 3;
    final surface = switch (look.miniPlayerStyle.value) {
      1 => const Color(0xFF2A2A2A),
      2 => Color.lerp(cs.primary, Colors.black, 0.52)!,
      3 => cs.surfaceContainerHighest,
      _ => this.palette.surface,
    };
    _ink = themed ? cs.onSurface : Colors.white;
    // The color of the cover, darker on a light surface so it can be read.
    final palette = themed && cs.brightness == Brightness.light
        ? AmbientPalette(
            accent: Color.lerp(this.palette.accent, Colors.black, 0.32)!,
            surface: this.palette.surface,
            deep: this.palette.deep,
            fromArtwork: this.palette.fromArtwork,
          )
        : this.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -150) _open(context);
      },
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -200) {
          HapticFeedback.mediumImpact();
          PlaybackLogService.instance.log('UI', 'mini swipe: next');
          audioHandler.skipToNext();
        } else if (velocity > 200) {
          HapticFeedback.mediumImpact();
          PlaybackLogService.instance.log('UI', 'mini swipe: prev');
          audioHandler.skipToPrevious();
        }
      },
      child: _frame(
        pill: pill,
        surface: surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.sm,
                BarSizes.miniTopAt(level),
                pill ? AppSpacing.sm : 2,
                pill ? BarSizes.miniTopAt(level) : BarSizes.miniBottomAt(level),
              ),
              child: Row(
                children: [
                  if (pill)
                    _RingCover(
                      audioHandler: audioHandler,
                      mediaItem: mediaItem,
                      size: row + 6,
                      color: palette.accent,
                      showProgress: look.miniShowProgress.value,
                    )
                  else
                    AppCover(url: mediaItem.artUri?.toString(), size: row),
                  const SizedBox(width: 10),

                  // ── Title & Artist (marquee on overflow) ─────────────────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MarqueeText(
                          mediaItem.title,
                          style: TextStyle(
                            fontSize: 13.5 * textScale,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        // On another device: its name takes the artist's place.
                        ValueListenableBuilder<String?>(
                          valueListenable: audioHandler.remoteNameNotifier,
                          builder: (context, remote, artistRow) => remote == null
                              ? artistRow!
                              : Row(
                                  children: [
                                    Icon(AppIcons.devices, size: 13, color: palette.accent),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        remote,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5 * textScale,
                                          fontWeight: FontWeight.w700,
                                          color: palette.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                          child: Row(
                          children: [
                            ValueListenableBuilder<List<Song>>(
                              valueListenable:
                                  StorageService.instance.downloadsNotifier,
                              builder: (context, _, _) => StorageService.instance
                                      .isDownloaded(mediaItem.id)
                                  ? Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: Icon(AppIcons.downloaded,
                                          size: 13, color: palette.accent),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            Expanded(
                              child: Text(
                                mediaItem.artist ?? 'Artista',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5 * textScale,
                                  color: _ink.withValues(alpha: 0.72),
                                ),
                              ),
                            ),
                          ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (!hidden.contains(MiniPlayerButtons.devices))
                  _held(
                    box,
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: DevicesButton(
                        remoteName: audioHandler.remoteNameNotifier,
                        accent: palette.accent,
                        idle: _ink,
                        showName: false,
                        size: 22,
                      ),
                    ),
                  ),
                  if (!hidden.contains(MiniPlayerButtons.favorite))
                  _held(
                    box,
                    FavoriteButton(
                      song: () => audioHandler.currentSong,
                      activeColor: palette.accent,
                      size: 23,
                      source: 'mini',
                    ),
                  ),
                  if (!hidden.contains(MiniPlayerButtons.previous))
                  _SkipButton(
                    height: row,
                    round: pill,
                    tooltip: 'Brano precedente',
                    icon: AppIcons.previous,
                    onPressed: () {
                      PlaybackLogService.instance.log('UI', 'mini: prev');
                      audioHandler.skipToPrevious();
                    },
                  ),

                  // ── Play / Pause ──────────────────────────────────────────
                  Container(
                    width: pill ? row + 2 : 44,
                    height: pill ? row + 2 : row,
                    margin: EdgeInsets.symmetric(horizontal: pill ? 6 : 0),
                    decoration: pill ? _disc(0.18) : null,
                    child: AnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: isLoading
                        ? Center(
                            key: const ValueKey('loading'),
                            child: CupertinoActivityIndicator(
                              color: _ink,
                              radius: 9,
                            ),
                          )
                        : IconButton(
                            key: const ValueKey('button'),
                            padding: EdgeInsets.zero,
                            tooltip: isPlaying ? 'Pausa' : 'Riproduci',
                            onPressed: () {
                              PlaybackLogService.instance.log(
                                'UI',
                                isPlaying ? 'mini: pausa' : 'mini: play',
                              );
                              isPlaying
                                  ? audioHandler.pause()
                                  : audioHandler.play();
                            },
                            icon: AnimatedSwitcher(
                              duration: AppMotion.fast,
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(scale: anim, child: child),
                              child: Icon(
                                isPlaying ? AppIcons.pause : AppIcons.play,
                                key: ValueKey<bool>(isPlaying),
                                color: _ink,
                                size: BarSizes.miniPlayIconAt(level) - (pill ? 4 : 0),
                              ),
                            ),
                          ),
                    ),
                  ),
                  if (!hidden.contains(MiniPlayerButtons.next))
                  _SkipButton(
                    height: row,
                    round: pill,
                    tooltip: 'Brano successivo',
                    icon: AppIcons.next,
                    onPressed: () {
                      PlaybackLogService.instance.log('UI', 'mini: next');
                      audioHandler.skipToNext();
                    },
                  ),
                ],
              ),
            ),
            if (pill)
              const SizedBox.shrink()
            else if (look.miniShowProgress.value)
              _ProgressBar(audioHandler: audioHandler, mediaItem: mediaItem)
            else
              const SizedBox(height: 2),
          ],
        ),
      ),
    );
  }
}

/// Previous or next, for who wants them in the mini player.
class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.height,
    required this.round,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final double height;

  /// On a disc of its own, in the pill.
  final bool round;
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: round ? height - 4 : 36,
      height: round ? height - 4 : height,
      decoration: round ? _MiniPlayerBody._disc(0.12) : null,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: () {
          HapticFeedback.selectionClick();
          onPressed();
        },
        icon: Icon(icon, color: _MiniPlayerBody._ink, size: round ? 21 : 26),
      ),
    );
  }
}

/// The round cover of the pill, with the progress of the song around it.
class _RingCover extends StatelessWidget {
  const _RingCover({
    required this.audioHandler,
    required this.mediaItem,
    required this.size,
    required this.color,
    required this.showProgress,
  });

  final AudioPlayerHandler audioHandler;
  final MediaItem mediaItem;
  final double size;
  final Color color;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final cover = Center(
      child: _TurningCover(
        playback: audioHandler.playbackIndicator,
        child: AppCover(url: mediaItem.artUri?.toString(), size: size - 8, circle: true),
      ),
    );
    if (!showProgress) return SizedBox.square(dimension: size, child: cover);
    final published = mediaItem.duration ?? Duration.zero;
    final total = published > Duration.zero
        ? published
        : (audioHandler.currentSong?.duration ?? Duration.zero);
    return SizedBox.square(
      dimension: size,
      child: ValueListenableBuilder<Duration>(
        valueListenable: audioHandler.positionNotifier,
        child: cover,
        builder: (context, position, child) => CustomPaint(
          painter: _RingPainter(
            progress: total.inMilliseconds > 0
                ? (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                : 0.0,
            color: color,
            track: _MiniPlayerBody._ink.withValues(alpha: 0.18),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// The round cover, turning like a record while the music plays. It stops
/// where it is with the music.
class _TurningCover extends StatefulWidget {
  const _TurningCover({required this.playback, required this.child});

  final ValueNotifier<(String?, bool)> playback;
  final Widget child;

  @override
  State<_TurningCover> createState() => _TurningCoverState();
}

class _TurningCoverState extends State<_TurningCover> {
  static const double _secondsPerTurn = 10;

  final ValueNotifier<double> _turns = ValueNotifier<double>(0);
  bool _turning = false;

  void _step() => _turns.value = (_turns.value + SlowBeat.step / _secondsPerTurn) % 1;

  void _follow() {
    final playing = widget.playback.value.$2;
    if (playing == _turning) return;
    _turning = playing;
    playing ? SlowBeat.instance.addListener(_step) : SlowBeat.instance.removeListener(_step);
  }

  @override
  void initState() {
    super.initState();
    widget.playback.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    widget.playback.removeListener(_follow);
    SlowBeat.instance.removeListener(_step);
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: _turns,
        builder: (context, turns, child) =>
            Transform.rotate(angle: turns * 2 * math.pi, child: child),
        child: RepaintBoundary(child: widget.child),
      );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.color, required this.track});

  final double progress;
  final Color color;
  final Color track;

  static const double _width = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    final rect = (Offset.zero & size).deflate(_width / 2);
    canvas.drawOval(rect, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// Isolated progress bar widget — rebuilds only on position/duration changes.
class _ProgressBar extends StatelessWidget {
  final AudioPlayerHandler audioHandler;
  final MediaItem mediaItem;

  const _ProgressBar({required this.audioHandler, required this.mediaItem});

  @override
  Widget build(BuildContext context) {
    final published = mediaItem.duration ?? Duration.zero;
    final total = published > Duration.zero
        ? published
        : (audioHandler.currentSong?.duration ?? Duration.zero);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(1),
        child: SizedBox(
          height: 2,
          child: ColoredBox(
            // Hairline track keeps the bar readable at 0%.
            color: _MiniPlayerBody._ink.withValues(alpha: 0.22),
            child: ValueListenableBuilder<Duration>(
              valueListenable: audioHandler.positionNotifier,
              builder: (context, position, _) {
                final progress = total.inMilliseconds > 0
                    ? (position.inMilliseconds / total.inMilliseconds)
                        .clamp(0.0, 1.0)
                    : 0.0;
                return FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress,
                  child: ColoredBox(color: _MiniPlayerBody._ink),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _MarqueeText extends StatefulWidget {
  final String text;
  final TextStyle style;

  const _MarqueeText(this.text, {required this.style});

  @override
  State<_MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<_MarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _overflow = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    );
  }

  @override
  void didUpdateWidget(covariant _MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final overflow =
            (painter.width - constraints.maxWidth).clamp(0.0, double.infinity);
        painter.dispose();
        if (overflow <= 0) {
          _overflow = 0;
          _controller.stop();
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
          );
        }
        if (_overflow != overflow && !_controller.isAnimating) {
          _overflow = overflow;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _overflow > 0) _controller.repeat(reverse: true);
          });
        }
        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                -_overflow * Curves.easeInOut.transform(_controller.value),
                0,
              ),
              child: child,
            ),
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: double.infinity,
              fit: OverflowBoxFit.deferToChild,
              child: Text(
                widget.text,
                maxLines: 1,
                softWrap: false,
                style: widget.style,
              ),
            ),
          ),
        );
      },
    );
  }
}
