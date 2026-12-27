import 'dart:async';

import 'package:flutter/widgets.dart';

import 'player_sheet.dart';

/// One slow beat for all the small things that move on their own (the snow,
/// the cover turning in the mini player). They need no more than this, and
/// moving together they draw the screen once instead of once each. It runs
/// only while somebody listens.
class SlowBeat extends ChangeNotifier {
  SlowBeat._();

  static final SlowBeat instance = SlowBeat._();

  static const Duration interval = Duration(milliseconds: 50);
  static double get step => interval.inMilliseconds / 1000;

  Timer? _timer;

  /// Whether the user asked for less motion. The "Reduce Motion" of iOS is
  /// a flag of its own, not in the [MediaQuery].
  static bool get reducedMotion {
    final features = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.reduceMotion || features.disableAnimations;
  }

  void _tick() {
    // Nobody sees it under the player, or while the app only plays.
    final state = WidgetsBinding.instance.lifecycleState;
    if (PlayerSheet.isOpen || (state != null && state != AppLifecycleState.resumed)) return;
    if (reducedMotion) return;
    notifyListeners();
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _timer ??= Timer.periodic(interval, (_) => _tick());
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    _timer?.cancel();
    _timer = null;
  }
}
