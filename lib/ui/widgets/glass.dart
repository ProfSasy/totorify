import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// A sheet of tinted glass: what is behind shows through, blurred, under a
/// hairline of light. The dock and the mini player are made of it.
///
/// It has no shadow on purpose: one would show through the glass.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.color,
    required this.borderRadius,
    required this.child,
    this.line = Colors.white,
    this.duration = Duration.zero,
  });

  /// The tint, with how much of it covers what is behind.
  final Color color;
  final BorderRadius borderRadius;

  /// The color the hairline is a shade of.
  final Color line;

  /// How long a change of tint takes.
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          decoration: BoxDecoration(color: color, borderRadius: borderRadius),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: line.withValues(alpha: 0.12)),
          ),
          child: child,
        ),
      ),
    );
  }
}
