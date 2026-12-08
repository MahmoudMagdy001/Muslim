import 'package:flutter_test/flutter_test.dart';
import 'package:muslim/core/bootstrap/startup_prompt_coordinator.dart';

void main() {
  group('StartupPromptCoordinator', () {
    setUp(StartupPromptCoordinator.instance.reset);

    test('stops after home tour when tour is shown (blocks update & review)', () async {
      var updateCalled = false;
      var reviewCalled = false;
      var sessionStarted = false;

      final result = await StartupPromptCoordinator.instance.run(
        onSessionStarted: () async => sessionStarted = true,
        tryShowHomeTour: () async => true,
        tryShowUpdate: () async {
          updateCalled = true;
          return true;
        },
        tryShowReview: () async {
          reviewCalled = true;
          return true;
        },
      );

      expect(sessionStarted, isTrue);
      expect(result, 1);
      expect(updateCalled, isFalse);
      expect(reviewCalled, isFalse);
    });

    test('stops after update when tour is skipped and update is shown', () async {
      var reviewCalled = false;

      final result = await StartupPromptCoordinator.instance.run(
        tryShowHomeTour: () async => false,
        tryShowUpdate: () async => true,
        tryShowReview: () async {
          reviewCalled = true;
          return true;
        },
      );

      expect(result, 2);
      expect(reviewCalled, isFalse);
    });

    test('falls through to review when neither tour nor update is shown', () async {
      final result = await StartupPromptCoordinator.instance.run(
        tryShowHomeTour: () async => false,
        tryShowUpdate: () async => false,
        tryShowReview: () async => true,
      );

      expect(result, 3);
    });

    test('is idempotent within the same session (second run is a no-op)', () async {
      var calls = 0;

      final first = await StartupPromptCoordinator.instance.run(
        tryShowHomeTour: () async {
          calls++;
          return false;
        },
        tryShowUpdate: () async => false,
        tryShowReview: () async => true,
      );

      final second = await StartupPromptCoordinator.instance.run(
        tryShowHomeTour: () async {
          calls++;
          return true;
        },
        tryShowUpdate: () async => true,
        tryShowReview: () async => true,
      );

      expect(first, 3);
      expect(second, 0);
      expect(calls, 1);
    });
  });
}
