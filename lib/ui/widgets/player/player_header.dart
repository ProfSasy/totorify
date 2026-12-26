import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import '../../../models/song.dart';
import '../../../services/app_settings.dart';
import '../../theme/app_ambience.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_tokens.dart';
import '../app_cover.dart';
import 'player_style.dart';

/// The bar on top of the player: close (or back to the player from the
/// lyrics and the queue), what is on screen, and the menu of the song.
class PlayerHeader extends StatelessWidget {
  const PlayerHeader({
    super.key,
    required this.tabIndex,
    required this.currentSong,
    required this.mediaItem,
    required this.palette,
    required this.onBackToPlayer,
    required this.onMenu,
  });

  /// 0 for the player, 1 for the lyrics, 2 for the queue.
  final int tabIndex;
  final Song? currentSong;
  final MediaItem mediaItem;
  final AmbientPalette palette;
  final VoidCallback onBackToPlayer;
  final VoidCallback onMenu;

  /// What plays, in the color of its cover, on top of the lyrics.
  Widget _pill() {
    return Container(
      height: 58,
      margin: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      decoration: BoxDecoration(
        // A step lighter than the background, which starts from the same
        // color.
        color: Color.lerp(palette.surface, palette.accent, 0.22),
        borderRadius: AppRadius.chip,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Torna al player',
            icon: Icon(AppIcons.back, color: playerInk, size: 20),
            onPressed: onBackToPlayer,
          ),
          AppCover(url: mediaItem.artUri?.toString(), size: 40, circle: true),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mediaItem.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: playerInk),
                ),
                Text(
                  mediaItem.artist ?? 'Artista',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: playerInk.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Altre opzioni',
            icon: Icon(AppIcons.more, color: playerInk, size: 24),
            onPressed: onMenu,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onMainTab = tabIndex == 0;
    // With the controls in glass, over the lyrics it is a pill as well.
    if (tabIndex == 1 && AppSettings.instance.playerControlsStyle.value == 1) return _pill();
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            tooltip: onMainTab ? 'Chiudi player' : 'Torna al player',
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(onMainTab),
                child: Icon(
                  onMainTab ? AppIcons.collapse : AppIcons.back,
                  color: playerInk,
                  size: onMainTab ? 32 : 20,
                ),
              ),
            ),
            onPressed: () {
              if (onMainTab) {
                Navigator.maybePop(context);
              } else {
                onBackToPlayer();
              }
            },
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(tabIndex),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tabIndex == 1
                          ? 'TESTO'
                          : tabIndex == 2
                              ? 'CODA'
                              : 'IN RIPRODUZIONE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.titled(TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.3,
                        color: playerInk.withValues(alpha: 0.72),
                      )),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      onMainTab
                          ? ((currentSong?.album?.isNotEmpty ?? false)
                              ? currentSong!.album!
                              : (mediaItem.artist ?? 'Totorify'))
                          : mediaItem.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: playerInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Altre opzioni',
            icon: Icon(AppIcons.more, color: playerInk, size: 26),
            onPressed: onMenu,
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
    );
  }
}
