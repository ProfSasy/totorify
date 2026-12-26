import 'package:flutter/cupertino.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import 'bounce_button.dart';

/// Round play / pause button. Its color is whatever the artwork around it
/// gives; the glyph picks the ink that reads on it.
class PlayButton extends StatelessWidget {
  const PlayButton({
    super.key,
    required this.color,
    required this.playing,
    required this.onPressed,
    this.size = 56,
    this.loading = false,
  });

  final Color color;
  final bool playing;
  final bool loading;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.inkOn(color);
    return Semantics(
      button: true,
      label: playing ? 'Pausa' : 'Riproduci',
      child: BounceButton(
        scaleDown: 0.93,
        onPressed: onPressed,
        child: AnimatedContainer(
          duration: AppMotion.ambience,
          curve: Curves.easeOut,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: onPressed == null ? color.withValues(alpha: 0.4) : color,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: loading
              ? CupertinoActivityIndicator(color: ink, radius: size * 0.17)
              : AnimatedSwitcher(
                  duration: AppMotion.fast,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    playing ? AppIcons.pause : AppIcons.play,
                    key: ValueKey<bool>(playing),
                    size: size * 0.6,
                    color: ink,
                  ),
                ),
        ),
      ),
    );
  }
}

/// The play button of a page as wide as its row: a pill with its name.
class WidePlayButton extends StatelessWidget {
  const WidePlayButton({
    super.key,
    required this.color,
    required this.playing,
    required this.onPressed,
  });

  final Color color;
  final bool playing;
  final VoidCallback? onPressed;

  static const double height = 50;

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.inkOn(color);
    final label = playing ? 'Pausa' : 'Riproduci';
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: BounceButton(
        scaleDown: 0.96,
        onPressed: onPressed,
        child: AnimatedContainer(
          duration: AppMotion.ambience,
          curve: Curves.easeOut,
          height: height,
          decoration: BoxDecoration(
            color: onPressed == null ? color.withValues(alpha: 0.4) : color,
            borderRadius: AppRadius.chip,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(playing ? AppIcons.pause : AppIcons.play, size: 24, color: ink),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
