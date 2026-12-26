import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'app_tokens.dart';

/// Totorify visual language.
///
/// Neutral, almost black surfaces carry the content; color comes from the
/// music: the accent chosen by the user for the app's own actions, and the
/// cover of what is playing for the player (see `app_ambience.dart`). All
/// "on" colors are derived from luminance, which keeps buttons readable
/// with any accent, Pure White included.
class AppTheme {
  AppTheme._();

  // ── Core palette ────────────────────────────────────────────────────────
  static const Color darkBg = Color(0xFF121212);
  static const Color amoledBg = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF1A1A1A);
  static const Color darkSurfaceHigh = Color(0xFF242424);
  static const Color darkSurfaceHighest = Color(0xFF2E2E2E);
  static const Color amoledSurface = Color(0xFF101010);
  static const Color amoledSurfaceHigh = Color(0xFF1C1C1C);
  static const Color amoledSurfaceHighest = Color(0xFF262626);

  // Used only when no accent is passed; the app always passes the user's.
  static const Color accentColor = Color(0xFF1ED760);

  // Preset Colors for User Customization
  static const List<(String, Color)> presetColors = [
    ('Verde', Color(0xFF1ED760)),
    ('Coral', Color(0xFFFF2A54)),
    ('Cyan Sky', Color(0xFF00B4D8)),
    ('Electric Blue', Color(0xFF2A75FF)),
    ('Royal Purple', Color(0xFF9D4EDD)),
    ('Sunset Orange', Color(0xFFFF6B35)),
    ('Sun Gold', Color(0xFFFFB703)),
    ('Pure White', Color(0xFFEEEEEE)),
    ('Smeraldo', Color(0xFF10B981)),
    ('Menta', Color(0xFF3EE6B0)),
    ('Lime', Color(0xFFA3E635)),
    ('Turchese', Color(0xFF14B8A6)),
    ('Oceano', Color(0xFF0EA5E9)),
    ('Indaco', Color(0xFF6366F1)),
    ('Lavanda', Color(0xFFB794F6)),
    ('Ametista', Color(0xFFC026D3)),
    ('Magenta', Color(0xFFFF2D95)),
    ('Sakura', Color(0xFFFF8FB1)),
    ('Rosso YouTube', Color(0xFFFF2B2B)),
    ('Cremisi', Color(0xFFDC2626)),
    ('Corallo', Color(0xFFFF7F6B)),
    ('Pesca', Color(0xFFFFB38A)),
    ('Mandarino', Color(0xFFFF8C1A)),
    ('Ambra', Color(0xFFF59E0B)),
    ('Sabbia', Color(0xFFD6B98C)),
    ('Moka', Color(0xFFB08968)),
    ('Argento', Color(0xFFA8B2BD)),
    ('Neon', Color(0xFF39FF14)),
  ];

  /// Ink (near-black or near-white) that stays readable on [background].
  ///
  /// The 0.30 luminance threshold guarantees at least ~3.6:1 contrast for
  /// every preset accent (Pure White gets dark ink, coral keeps white).
  static Color inkOn(Color background) =>
      background.computeLuminance() > 0.30
          ? const Color(0xFF0B0B0B)
          : const Color(0xFFFFFFFF);

  /// Lightens [color] toward white, used for hints and pressed states.
  static Color lift(Color color, double amount) =>
      Color.lerp(color, Colors.white, amount)!;

  /// Builds the full Material color scheme for the current settings.
  ///
  /// With [tint] (the dark shade of a cover) the backgrounds lean towards
  /// it, and stay as dark as they were: text is as readable as without.
  ///
  /// [background], [surfaceColor], [text] and [textSecondary] are colors the
  /// user chose one by one: each replaces the designed one, and what is not
  /// chosen follows (white text turns dark on a light background).
  static ColorScheme schemeFor({
    required bool isAmoled,
    Color? customAccent,
    Color? tint,
    Color? background,
    Color? surfaceColor,
    Color? text,
    Color? textSecondary,
  }) {
    final primary = customAccent ?? accentColor;
    Color tinted(Color base, double amount) {
      if (tint == null) return base;
      final mixed = HSLColor.fromColor(Color.lerp(base, tint, amount)!);
      // Never lighter than the surface it replaces by more than a touch.
      final ceiling = HSLColor.fromColor(base).lightness + 0.05;
      return mixed.withLightness(mixed.lightness.clamp(0.0, ceiling)).toColor();
    }

    // Pure black stays pure black: that is what "Nero assoluto" is for.
    final bg = background ?? (isAmoled ? amoledBg : tinted(darkBg, 0.5));
    // The surfaces follow a background the user chose, a step towards its
    // ink each; a surface chosen brings its two brighter steps with it.
    Color step(Color from, double amount) => Color.lerp(from, inkOn(from), amount)!;
    final surface = surfaceColor ??
        (background != null
            ? step(background, 0.05)
            : tinted(isAmoled ? amoledSurface : darkSurface, 0.45));
    final surfaceHigh = (surfaceColor != null || background != null)
        ? step(surface, 0.05)
        : tinted(isAmoled ? amoledSurfaceHigh : darkSurfaceHigh, 0.4);
    final surfaceHighest = (surfaceColor != null || background != null)
        ? step(surface, 0.1)
        : tinted(isAmoled ? amoledSurfaceHighest : darkSurfaceHighest, 0.4);
    final custom = background != null || surfaceColor != null;
    final onSurface = text ?? (custom ? inkOn(bg) : Colors.white);
    final onSurfaceVariant = textSecondary ??
        (text == null && !custom
            ? const Color(0xFFB3B3B3)
            : Color.lerp(onSurface, bg, 0.32)!);
    final light = bg.computeLuminance() > 0.4;
    final secondary = Color.lerp(primary, const Color(0xFF7C6BFF), 0.35)!;
    final tertiary = Color.lerp(primary, const Color(0xFF3ED6C4), 0.45)!;

    return ColorScheme.dark(
      primary: primary,
      onPrimary: inkOn(primary),
      primaryContainer: primary.withValues(alpha: 0.24),
      onPrimaryContainer: lift(primary, 0.55),
      secondary: secondary,
      onSecondary: inkOn(secondary),
      secondaryContainer: secondary.withValues(alpha: 0.22),
      onSecondaryContainer: lift(secondary, 0.55),
      tertiary: tertiary,
      onTertiary: inkOn(tertiary),
      error: const Color(0xFFF15E6C),
      onError: Colors.white,
      errorContainer: const Color(0xFF3A1218),
      onErrorContainer: const Color(0xFFFFB3BB),
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      outline: onSurface.withValues(alpha: 0.30),
      outlineVariant: onSurface.withValues(alpha: 0.08),
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: const Color(0xFFEAEAEA),
      onInverseSurface: const Color(0xFF141414),
      inversePrimary: lift(primary, 0.5),
      surfaceTint: Colors.transparent,
    ).copyWith(
      // A light background: the status bar and the system's own pieces
      // take dark ink.
      brightness: light ? Brightness.light : Brightness.dark,
      surfaceDim: bg,
      surfaceBright: surfaceHigh,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHighest,
    );
  }

  /// The theme of one part of the app that has colors of its own: [base]
  /// (a theme made by [getTheme]) made again with another background and/or
  /// accent. Everything else [base] was made from stays: the other colors
  /// the user chose (boxes, text), the tint of the cover, font, corners and
  /// size. Without a choice, [base] itself.
  ///
  /// It is made from the same recipe as [base], by the same code, so no
  /// part of it (buttons, chips, dialogs, text...) keeps the old colors.
  /// The shared [AppRadius.scale] and [AppText.titleScale] are not touched.
  static ThemeData forScreen(ThemeData base, {Color? background, Color? accent}) {
    if (background == null && accent == null) return base;
    final look = base.extension<ThemeRecipe>();
    // Not one of ours: nothing to make it again from.
    if (look == null) return base;
    final wanted = look.copyWith(background: background, customAccent: accent);
    if (wanted == look) return base;
    // The big titles read the shared scale and font, not the recipe's: while
    // they differ (halfway through a change) the theme is not kept.
    if (wanted.titleScale != AppText.titleScale || wanted.titleFamily != AppText.titleFamily) {
      return _build(wanted);
    }
    // The tabs ask for their theme at every frame of a change of theme:
    // the same recipe gives back the same theme.
    final cached = _screenThemes[wanted];
    if (cached != null) return cached;
    if (_screenThemes.length >= 8) _screenThemes.clear();
    return _screenThemes[wanted] = _build(wanted);
  }

  static final Map<ThemeRecipe, ThemeData> _screenThemes = {};

  /// [fontFamily] is the font of the whole app (the platform's when null
  /// or empty); [tint] colors the backgrounds (see [schemeFor]);
  /// [cornerScale] is how round covers and cards are (see [AppRadius.scale]).
  static ThemeData getTheme({
    bool isAmoled = false,
    Color? customAccent,
    String? fontFamily,
    Color? tint,
    double cornerScale = 1.0,
    double titleScale = 1.0,
    String? titleFamily,
    int density = 1,
    Color? background,
    Color? surfaceColor,
    Color? text,
    Color? textSecondary,
    int revision = 0,
  }) {
    AppRadius.scale = cornerScale;
    AppText.titleScale = titleScale;
    AppText.titleFamily = titleFamily;
    return _build(ThemeRecipe(
      isAmoled: isAmoled,
      customAccent: customAccent,
      fontFamily: fontFamily,
      tint: tint,
      cornerScale: cornerScale,
      titleScale: titleScale,
      titleFamily: titleFamily,
      density: density,
      background: background,
      surfaceColor: surfaceColor,
      text: text,
      textSecondary: textSecondary,
      revision: revision,
    ));
  }

  /// The theme for [look]: the one place that turns a recipe into colors,
  /// for the app ([getTheme]) and for a screen with colors of its own
  /// ([forScreen]). It only reads the shared scale and font of the
  /// titles, it never writes them.
  static ThemeData _build(ThemeRecipe look) {
    final cs = schemeFor(
      isAmoled: look.isAmoled,
      customAccent: look.customAccent,
      tint: look.tint,
      background: look.background,
      surfaceColor: look.surfaceColor,
      text: look.text,
      textSecondary: look.textSecondary,
    );
    final bg = cs.surfaceDim;
    final density = look.density;
    final cornerScale = look.cornerScale;
    final chosenFont =
        (look.fontFamily == null || look.fontFamily!.isEmpty) ? null : look.fontFamily;
    // The text styles given to components below replace the ones of the
    // theme instead of building on them: they are given the font here, like
    // every other text.
    final fontFamily = chosenFont ??
        Typography.material2021(platform: defaultTargetPlatform).white.labelLarge?.fontFamily;
    TextStyle label(double size) => TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: FontWeight.w700,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: cs.brightness,
      colorScheme: cs,
      fontFamily: chosenFont,
      visualDensity: switch (density) {
        0 => VisualDensity.compact,
        2 => const VisualDensity(horizontal: 1, vertical: 1),
        _ => VisualDensity.standard,
      },
      // Part of the theme, so that what is drawn with it is drawn again
      // when it changes.
      extensions: [AppShape(cornerScale, revision: look.revision), look],
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      // Touches answer with a quiet highlight, never with a ripple.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: cs.onSurface.withValues(alpha: 0.06),
      // NOTE: no custom PageTransitionsTheme: iOS already defaults to the
      // Cupertino transition, and the builder class name differs across
      // Flutter releases (CI runs a newer stable than some dev machines).
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppText.screenTitle(cs).copyWith(fontFamily: look.titleFamily ?? fontFamily),
        iconTheme: IconThemeData(color: cs.onSurface, size: 22),
      ),
      cardTheme: CardThemeData(
        color: cs.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        // As [AppRadius.card], from the recipe rather than the shared scale.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md * cornerScale),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          disabledBackgroundColor: cs.onSurface.withValues(alpha: 0.12),
          disabledForegroundColor: cs.onSurfaceVariant,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: 14,
          ),
          shape: const StadiumBorder(),
          textStyle: label(15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.onSurface,
          side: BorderSide(color: cs.outline),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
          minimumSize: const Size(0, 34),
          shape: const StadiumBorder(),
          textStyle: label(13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.onSurface,
          textStyle: label(14),
        ),
      ),
      iconTheme: IconThemeData(color: cs.onSurface),
      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerHighest,
        selectedColor: cs.primary,
        disabledColor: cs.surfaceContainerHigh,
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          color: cs.onSurface,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: fontFamily,
          color: cs.onPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.chip),
        showCheckmark: false,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3.5,
        activeTrackColor: cs.onSurface,
        inactiveTrackColor: cs.onSurface.withValues(alpha: 0.22),
        thumbColor: cs.onSurface,
        overlayColor: cs.onSurface.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 5.5,
          elevation: 1,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cs.inverseSurface,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: cs.onInverseSurface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        // Above the mini player, which floats over the tab bar.
        insetPadding: const EdgeInsets.fromLTRB(AppSpacing.sm, 0, AppSpacing.sm, 72),
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: cs.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: cs.onSurfaceVariant,
          fontSize: 14,
          height: 1.4,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sheet),
        showDragHandle: false,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: cs.surfaceContainerHighest,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        textStyle: TextStyle(fontFamily: fontFamily, color: cs.onSurface, fontSize: 14),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: cs.onSurfaceVariant,
        textColor: cs.onSurface,
        titleTextStyle: AppText.tileTitle(cs).copyWith(fontFamily: fontFamily),
        subtitleTextStyle: AppText.tileSubtitle(cs)
            .copyWith(fontFamily: fontFamily, height: 1.35),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: cs.primary,
        selectionColor: cs.primary.withValues(alpha: 0.3),
        selectionHandleColor: cs.primary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.onSurface.withValues(alpha: 0.14),
        circularTrackColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? cs.onPrimary
              : cs.onSurfaceVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? cs.primary
              : cs.surfaceContainerHighest,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        textStyle: TextStyle(fontFamily: fontFamily, color: cs.onSurface, fontSize: 12),
      ),
      textTheme: _textTheme(cs),
    );
  }

  static TextTheme _textTheme(ColorScheme cs) => TextTheme(
        displaySmall: AppText.display(cs),
        headlineMedium: AppText.screenTitle(cs),
        titleLarge: AppText.sectionTitle(cs),
        titleMedium: AppText.tileTitle(cs),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: cs.onSurface,
          height: 1.35,
        ),
        bodySmall: AppText.caption(cs),
        labelLarge: AppText.tileTitle(cs),
        labelSmall: AppText.overline(cs),
      );
}

/// How round covers and cards are, as part of the theme.
class AppShape extends ThemeExtension<AppShape> {
  const AppShape(this.cornerScale, {this.revision = 0});

  final double cornerScale;

  /// Changes whenever a choice about the look does, also one the theme
  /// itself does not carry (the size of the rows, the buttons shown): what
  /// reads the theme is then drawn again with it.
  final int revision;

  @override
  AppShape copyWith({double? cornerScale, int? revision}) =>
      AppShape(cornerScale ?? this.cornerScale, revision: revision ?? this.revision);

  @override
  AppShape lerp(AppShape? other, double t) => t < 0.5 ? this : (other ?? this);

  @override
  bool operator ==(Object other) =>
      other is AppShape && other.cornerScale == cornerScale && other.revision == revision;

  @override
  int get hashCode => Object.hash(cornerScale, revision);
}

/// What a theme was made from (the arguments of [AppTheme.getTheme]),
/// carried inside it: [AppTheme.forScreen] makes it again with another
/// background or accent and keeps everything else, the tint of the cover
/// included, which cannot be read back from the colors.
@immutable
class ThemeRecipe extends ThemeExtension<ThemeRecipe> {
  const ThemeRecipe({
    this.isAmoled = false,
    this.customAccent,
    this.fontFamily,
    this.tint,
    this.cornerScale = 1.0,
    this.titleScale = 1.0,
    this.titleFamily,
    this.density = 1,
    this.background,
    this.surfaceColor,
    this.text,
    this.textSecondary,
    this.revision = 0,
  });

  final bool isAmoled;
  final Color? customAccent;
  final String? fontFamily;
  final Color? tint;
  final double cornerScale;
  final double titleScale;
  final String? titleFamily;
  final int density;
  final Color? background;
  final Color? surfaceColor;
  final Color? text;
  final Color? textSecondary;
  final int revision;

  /// Only what is given changes (a null keeps the value).
  @override
  ThemeRecipe copyWith({Color? background, Color? customAccent}) => ThemeRecipe(
        isAmoled: isAmoled,
        customAccent: customAccent ?? this.customAccent,
        fontFamily: fontFamily,
        tint: tint,
        cornerScale: cornerScale,
        titleScale: titleScale,
        titleFamily: titleFamily,
        density: density,
        background: background ?? this.background,
        surfaceColor: surfaceColor,
        text: text,
        textSecondary: textSecondary,
        revision: revision,
      );

  // A recipe is not halfway between two: it switches, like [AppShape].
  @override
  ThemeRecipe lerp(ThemeRecipe? other, double t) => t < 0.5 ? this : (other ?? this);

  @override
  bool operator ==(Object other) =>
      other is ThemeRecipe &&
      other.isAmoled == isAmoled &&
      other.customAccent == customAccent &&
      other.fontFamily == fontFamily &&
      other.tint == tint &&
      other.cornerScale == cornerScale &&
      other.titleScale == titleScale &&
      other.titleFamily == titleFamily &&
      other.density == density &&
      other.background == background &&
      other.surfaceColor == surfaceColor &&
      other.text == text &&
      other.textSecondary == textSecondary &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(isAmoled, customAccent, fontFamily, tint, cornerScale,
      titleScale, titleFamily, density, background, surfaceColor, text, textSecondary, revision);
}
