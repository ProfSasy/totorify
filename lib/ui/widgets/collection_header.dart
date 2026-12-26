import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/app_settings.dart';
import '../theme/app_ambience.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import 'home_hero.dart' show MeltingPicture;
import 'top_bar.dart';

/// Top of a collection page: the artwork over a wash of its own color,
/// which fades into the page, and under it whatever describes the
/// collection. The artwork shrinks and fades as the page scrolls.
class CollectionHeader extends StatelessWidget {
  const CollectionHeader({
    super.key,
    required this.palette,
    required this.scrollOffset,
    required this.artwork,
    required this.child,
    this.pictureUrl,
  });

  /// Whether the pages open on their picture, edge to edge, with everything
  /// centred under it (`AppSettings.collectionHeaderStyle`).
  static bool get immersive => AppSettings.instance.collectionHeaderStyle.value == 1;

  /// How tall that picture is.
  static double pictureHeight(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return math.min(size.width * 1.05, size.height * 0.5);
  }

  /// Where the top bar turns solid over that picture.
  static double pictureReveal(BuildContext context) =>
      pictureHeight(context) - TopBar.extent(context) - 56;

  /// The muted color of the wide play button, from the picture.
  static Color playColor(AmbientPalette palette) =>
      Color.lerp(palette.surface, palette.accent, 0.35)!;

  /// Side of the artwork: large, but never so large that the title and the
  /// play button leave the first screen.
  static double artworkSize(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final designed = math.min(math.min(size.width * 0.6, size.height * 0.3), 260.0);
    // Smaller or larger, as the user wants it; never wider than the page.
    final scale = const [0.68, 1.0, 1.22][AppSettings.instance.collectionCoverSize.value.clamp(0, 2)];
    return math.min(designed * scale, size.width - 2 * AppSpacing.xl);
  }

  final AmbientPalette palette;
  final ValueListenable<double> scrollOffset;
  final Widget artwork;
  final Widget child;

  /// The picture to open on instead of [artwork], when [immersive].
  final String? pictureUrl;

  @override
  Widget build(BuildContext context) {
    final size = artworkSize(context);
    final wash = palette.washFor(Theme.of(context).colorScheme);
    final picture = pictureUrl;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Above the page: seen when the list is pulled down past its top.
        Positioned(
          left: 0,
          right: 0,
          top: -700,
          height: 700,
          child: AnimatedContainer(
            duration: AppMotion.ambience,
            color: wash,
          ),
        ),
        Positioned.fill(
          child: AnimatedContainer(
            duration: AppMotion.ambience,
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [wash, wash.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
        // Pulled down past its top, the picture grows and leaves no gap.
        if (picture != null)
          ValueListenableBuilder<double>(
            valueListenable: scrollOffset,
            builder: (context, offset, child) {
              final pull = offset < 0 ? -offset : 0.0;
              return Positioned(
                top: -pull,
                left: 0,
                right: 0,
                height: pictureHeight(context) + pull,
                child: child!,
              );
            },
            child: MeltingPicture(url: picture),
          ),
        if (picture != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              PageSpacing.margin,
              pictureHeight(context) - 84,
              PageSpacing.margin,
              AppSpacing.sm,
            ),
            child: child,
          )
        else
        Padding(
          // At the side margin of the page, in line with the songs below.
          padding: EdgeInsets.fromLTRB(
            PageSpacing.margin,
            TopBar.extent(context) + AppSpacing.xs,
            PageSpacing.margin,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ValueListenableBuilder<double>(
                  valueListenable: scrollOffset,
                  builder: (context, offset, artwork) {
                    final t = (offset / size).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: 1 - t,
                      child: Transform.scale(
                        scale: 1 - 0.22 * t,
                        alignment: Alignment.bottomCenter,
                        child: artwork,
                      ),
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 32,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: artwork,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              child,
            ],
          ),
        ),
      ],
    );
  }
}

/// Bar pinned over a collection page: the back button, and the title and a
/// surface in the collection's color once its header has scrolled away.
class CollectionTopBar extends StatelessWidget {
  const CollectionTopBar({
    super.key,
    required this.title,
    required this.palette,
    required this.scrollOffset,
    this.actions = const [],
    this.revealAt,
    this.scrim = false,
  });

  final String title;
  final AmbientPalette palette;
  final ValueListenable<double> scrollOffset;
  final List<Widget> actions;

  /// Scroll offset at which the bar becomes solid. Defaults to where the
  /// artwork of a [CollectionHeader] has gone.
  final double? revealAt;

  /// Puts a dark disc behind the back button, for headers that are a
  /// picture.
  final bool scrim;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final start = revealAt ?? CollectionHeader.artworkSize(context) - AppSpacing.md;
    final surface = Color.lerp(palette.washFor(cs).withValues(alpha: 1), cs.surfaceDim, 0.4)!;
    // The glyphs of the buttons stay in line with the side margin of the
    // page: as far in or out as the user moved it.
    final edge = math.max(0.0, AppSpacing.xs + PageSpacing.margin - AppSpacing.lg);

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: ValueListenableBuilder<double>(
        valueListenable: scrollOffset,
        builder: (context, offset, _) {
          final t = ((offset - start) / 40).clamp(0.0, 1.0);
          return Container(
            color: surface.withValues(alpha: t),
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: SizedBox(
              height: TopBar.height,
              child: Row(
                children: [
                  SizedBox(width: edge),
                  IconButton(
                    tooltip: 'Indietro',
                    style: scrim
                        ? IconButton.styleFrom(
                            backgroundColor:
                                Colors.black.withValues(alpha: 0.45 * (1 - t)),
                          )
                        : null,
                    icon: Icon(AppIcons.back, size: 20, color: cs.onSurface),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  Expanded(
                    child: Opacity(
                      opacity: t,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.tileTitle(cs).copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  ...actions,
                  SizedBox(width: edge),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A small fact about a collection (how many songs, how long), in a pill.
class FactPill extends StatelessWidget {
  const FactPill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceDim.withValues(alpha: 0.45),
        borderRadius: AppRadius.chip,
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
      ),
      child: Text(
        text,
        style: AppText.caption(cs).copyWith(color: cs.onSurface, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A round button beside the wide play button.
class RoundAction extends StatelessWidget {
  const RoundAction({super.key, required this.child});

  /// An [IconButton].
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.surfaceDim.withValues(alpha: 0.45),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
      ),
      child: SizedBox.square(dimension: 50, child: child),
    );
  }
}
