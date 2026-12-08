import 'package:flutter/foundation.dart';

typedef PromptAction = Future<bool> Function();

/// Ensures at most one startup modal/overlay (tour, update, or review)
/// is shown per app session in strict priority order.
class StartupPromptCoordinator {
  StartupPromptCoordinator._();

  static final StartupPromptCoordinator instance = StartupPromptCoordinator._();

  bool _hasRunThisSession = false;

  /// Runs the idle startup prompt sequence once per session.
  ///
  /// Priority:
  /// 1. [tryShowHomeTour] — first-time onboarding spotlight
  /// 2. [tryShowUpdate] — Play Store update prompt (if not in cooldown)
  /// 3. [tryShowReview] — silent native In-App Review
  ///
  /// Returns the index (1..3) of the prompt that displayed, or `0` if none did.
  Future<int> run({
    required PromptAction tryShowHomeTour,
    required PromptAction tryShowUpdate,
    required PromptAction tryShowReview,
    Future<void> Function()? onSessionStarted,
  }) async {
    if (_hasRunThisSession) return 0;
    _hasRunThisSession = true;

    if (onSessionStarted != null) {
      try {
        await onSessionStarted();
      } on Object catch (_) {}
    }

    try {
      if (await tryShowHomeTour()) return 1;
    } on Object catch (_) {}

    try {
      if (await tryShowUpdate()) return 2;
    } on Object catch (_) {}

    try {
      if (await tryShowReview()) return 3;
    } on Object catch (_) {}

    return 0;
  }

  @visibleForTesting
  void reset() {
    _hasRunThisSession = false;
  }
}
