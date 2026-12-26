import 'package:flutter/material.dart';

import '../../models/song.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import 'app_cover.dart';
import 'bounce_button.dart';

/// The top of the Home, edge to edge under the clock: a song, large, that
/// melts into the page (`AppSettings.homeHero`).
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.song,
    required this.label,
    required this.onPlay,
  });

  final Song song;

  /// Why this song is here.
  final String label;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final height = (size.width * 1.12).clamp(0.0, size.height * 0.56);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MeltingPicture(url: song.thumbnailUrl),
          Positioned(
            left: PageSpacing.margin,
            right: PageSpacing.margin,
            bottom: AppSpacing.lg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.tileSubtitle(cs).copyWith(color: cs.onSurface)),
                const SizedBox(height: 2),
                Text(
                  song.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.screenTitle(cs),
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
                  label: 'Riproduci ${song.title}',
                  onTap: onPlay,
                  excludeSemantics: true,
                  child: BounceButton(
                    onPressed: onPlay,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 9, 20, 9),
                      decoration: BoxDecoration(
                        color: AppTheme.lift(cs.primary, 0.5),
                        borderRadius: AppRadius.chip,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(AppIcons.play, size: 22, color: const Color(0xFF0B0B0B)),
                          const SizedBox(width: 6),
                          Text(
                            'Riproduci',
                            style: AppText.action(cs).copyWith(color: const Color(0xFF0B0B0B)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A picture that fills its room, darkens under the clock and fades out
/// towards the bottom, into whatever is behind it.
class MeltingPicture extends StatelessWidget {
  const MeltingPicture({super.key, required this.url});

  final String url;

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
          child: url.isEmpty
              ? null
              : Image(
                  image: imageProviderFor(url),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
        ),
      ),
    );
  }
}
