import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_settings.dart';
import '../ordered_choice.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/element_scale.dart';
import 'glass.dart';

/// Tab bar of the app: three glyphs with their labels. It has no surface of
/// its own; the shell fades the content to black underneath it.
class TotorifyNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const TotorifyNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  /// Total height of the bar, safe area included, as tall as the user
  /// wants it (`BarSizes`). MainShell uses this to float the mini player
  /// right above it.
  static double totalHeight(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return BarSizes.dock
        ? BarSizes.navHeight + BarSizes.dockGap + _underDock(safe)
        : BarSizes.navHeight + safe;
  }

  /// The space under the floating dock: it comes closer to the edge than
  /// the whole safe area, clear of the home indicator.
  static double _underDock(double safe) => math.max(BarSizes.dockGap, safe - 10);

  // By name (`NavLayout`), with the position the shell knows each by.
  static const Map<String, (NavGlyph, String, int)> _items = {
    NavLayout.home: (NavGlyph.home, 'Home', 0),
    NavLayout.search: (NavGlyph.search, 'Cerca', 1),
    NavLayout.library: (NavGlyph.library, 'La tua libreria', 2),
    // Not a tab: it opens the menu to create or import, as Spotify's.
    NavLayout.create: (NavGlyph.create, 'Crea', createIndex),
  };

  /// Position of "Crea" among the items.
  static const int createIndex = 3;

  @override
  Widget build(BuildContext context) {
    // Read with the theme, which is made again when the user changes the
    // tabs: the bar is then drawn again.
    Theme.of(context);
    final look = AppSettings.instance;
    final tabs = NavLayout.tabs.visible(look.navTabs.value, look.navHiddenTabs.value);
    final dock = BarSizes.dock;
    final row = SizedBox(
      // In the dock, less the rim of the glass.
      height: BarSizes.navHeight - (dock ? 6 : 0),
      child: Row(
        children: [
          for (final (glyph, label, index) in [for (final id in tabs) _items[id]!])
            _NavItem(
              glyph: glyph,
              label: label,
              selected: index == currentIndex,
              showLabel: look.navShowLabels.value,
              activeStyle: look.navActiveStyle.value,
              dock: dock,
              onTap: () => onTap(index),
            ),
        ],
      ),
    );
    final safe = MediaQuery.paddingOf(context).bottom;
    if (!dock) {
      return Padding(padding: EdgeInsets.only(bottom: safe), child: row);
    }
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.lg, BarSizes.dockGap, AppSpacing.lg, _underDock(safe)),
      child: Glass(
        color: cs.surface.withValues(alpha: 0.72),
        line: cs.onSurface,
        borderRadius: BorderRadius.circular(BarSizes.navHeight / 2),
        child: Padding(padding: const EdgeInsets.all(3), child: row),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final NavGlyph glyph;
  final String label;
  final bool selected;
  final bool showLabel;

  /// The tab one is on: 0 brighter, 1 in the color of the app, 2 in a pill.
  final int activeStyle;

  /// In the floating dock the pill holds the name too, not the icon alone.
  final bool dock;
  final VoidCallback onTap;

  const _NavItem({
    required this.glyph,
    required this.label,
    required this.selected,
    required this.showLabel,
    required this.activeStyle,
    required this.dock,
    required this.onTap,
  });

  /// The size of the name, as large as the user wants it. A larger name
  /// does not add up with a large size of the text, which is already
  /// applied: the bar keeps its height.
  static double _labelSize(BuildContext context) {
    final factor = ElementScale.of(AppSettings.instance.textNavLabels);
    if (factor <= 1) return 10.5 * factor;
    final text = MediaQuery.textScalerOf(context).scale(1);
    return 10.5 * math.max(factor, text) / text;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = !selected
        ? cs.onSurfaceVariant
        : dock && activeStyle == 2
            // Over its own tint: light enough (or dark, on a light theme).
            ? Color.lerp(cs.primary, cs.onSurface, 0.5)!
            : (activeStyle == 1 ? cs.primary : cs.onSurface);
    final around = dock && selected && activeStyle == 2;
    final pill = selected && activeStyle == 2 && !dock;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (!selected) HapticFeedback.selectionClick();
            onTap();
          },
          // Never taller than the bar: with a large text in a low bar the
          // item shrinks a little instead of spilling out of it. When it
          // fits, it is laid out as it always was.
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: around ? 0.16 : 0),
              borderRadius: BorderRadius.circular(999),
              border: dock
                  ? Border.all(color: cs.primary.withValues(alpha: around ? 0.45 : 0))
                  : null,
            ),
            child: LayoutBuilder(
            builder: (context, box) => Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: box.maxWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1.0 : 0.94,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutBack,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: EdgeInsets.symmetric(horizontal: pill ? 16 : 0, vertical: pill ? 3 : 0),
                          decoration: BoxDecoration(
                            color: pill ? cs.primary.withValues(alpha: 0.26) : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: NavGlyphIcon(
                            glyph: glyph,
                            active: selected,
                            color: color,
                            size: BarSizes.navIcon,
                          ),
                        ),
                      ),
                      if (showLabel) ...[
                        SizedBox(height: BarSizes.navGap),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: _labelSize(context),
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: color,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}
