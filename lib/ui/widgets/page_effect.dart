import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/app_settings.dart';
import 'player_sheet.dart';

/// What moves behind a page, when the user wants something to
/// (`AppSettings.pageEffect`): small pixels falling like snow.
class PageEffect extends StatelessWidget {
  const PageEffect({super.key});

  @override
  Widget build(BuildContext context) {
    // Read with the theme, which is made again when the choice changes.
    Theme.of(context);
    if (AppSettings.instance.pageEffect.value != 1) return const SizedBox.shrink();
    return const IgnorePointer(child: RepaintBoundary(child: _PixelSnow()));
  }
}

class _PixelSnow extends StatefulWidget {
  const _PixelSnow();

  @override
  State<_PixelSnow> createState() => _PixelSnowState();
}

class _PixelSnowState extends State<_PixelSnow> {
  // Its own slow beat instead of a ticker: pixels that drift need no more,
  // and the screen is not kept awake at its full rate for them.
  static const Duration _beat = Duration(milliseconds: 50);

  final ValueNotifier<double> _seconds = ValueNotifier<double>(0);
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still for who asked iOS for less motion, and in a tab not on screen.
    final moves = TickerMode.valuesOf(context).enabled && !MediaQuery.disableAnimationsOf(context);
    if (!moves) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(_beat, (_) => _step());
    }
  }

  void _step() {
    // Nobody sees it under the player, or while the app only plays.
    final state = WidgetsBinding.instance.lifecycleState;
    if (PlayerSheet.isOpen || (state != null && state != AppLifecycleState.resumed)) return;
    _seconds.value += _beat.inMilliseconds / 1000;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _SnowPainter(_seconds, Theme.of(context).colorScheme.onSurface),
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.seconds, this.color) : super(repaint: seconds);

  final ValueNotifier<double> seconds;
  final Color color;

  static final List<({double x, double y, double size, double speed, double alpha})> _flakes = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 36; i++)
        (
          x: random.nextDouble(),
          y: random.nextDouble(),
          size: 2 + random.nextInt(3).toDouble(),
          speed: 9 + random.nextDouble() * 16,
          alpha: 0.10 + random.nextDouble() * 0.20,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final height = size.height + 8;
    for (final flake in _flakes) {
      final y = (flake.y * height + seconds.value * flake.speed) % height - 4;
      final sway = 5 * math.sin(seconds.value * 0.5 + flake.x * 20);
      canvas.drawRect(
        Rect.fromLTWH(flake.x * size.width + sway, y, flake.size, flake.size),
        paint..color = color.withValues(alpha: flake.alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.color != color || old.seconds != seconds;
}
