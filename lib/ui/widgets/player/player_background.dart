import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../theme/app_ambience.dart';
import '../../theme/app_tokens.dart';
import '../app_cover.dart';
import 'player_style.dart';

/// The cover of the song, blurred and darkened, behind the whole player.
class BlurredCover extends StatelessWidget {
  const BlurredCover({super.key, required this.url, required this.palette});

  final String url;
  final AmbientPalette palette;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: palette.deep),
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 38, sigmaY: 38),
          child: Image(image: imageProviderFor(url), fit: BoxFit.cover),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.35),
                Colors.black.withValues(alpha: 0.5),
                Colors.black.withValues(alpha: 0.85),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The cover edge to edge in the upper part of the player, melting into the
/// blurred one under the title and the controls.
class FullBleedCover extends StatelessWidget {
  const FullBleedCover({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: FractionallySizedBox(
        heightFactor: 0.62,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black, Colors.black, Colors.transparent],
            stops: [0.0, 0.62, 1.0],
          ).createShader(rect),
          child: AnimatedSwitcher(
            duration: AppMotion.ambience,
            layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, ?current],
            ),
            child: DecoratedBox(
              key: ValueKey(url),
              position: DecorationPosition.foreground,
              // The clock and the header stay readable on a light cover.
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    PlayerStyle.shade.withValues(alpha: 0.62),
                    PlayerStyle.shade.withValues(alpha: 0.54),
                    PlayerStyle.shade.withValues(alpha: 0),
                  ],
                  stops: const [0.0, 0.2, 0.4],
                ),
              ),
              child: Image(
                image: imageProviderFor(url),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
