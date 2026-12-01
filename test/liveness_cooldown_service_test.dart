import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LivenessCooldownService.instance.configure(
      maxFailedAttempts: 3,
      cooldownMinutes: 10,
    );
    await LivenessCooldownService.instance.recordSuccessfulAttempt();
  });

  group('LivenessCooldownService attempts', () {
    test('starts with no failures and no block', () async {
      final state = await LivenessCooldownService.instance.getCooldownState();

      expect(state.failedAttempts, 0);
      expect(state.isInCooldown, isFalse);
    });

    test('does not block before the configured attempts', () async {
      final first = await LivenessCooldownService.instance
          .recordFailedAttempt();
      final second = await LivenessCooldownService.instance
          .recordFailedAttempt();

      expect(first.failedAttempts, 1);
      expect(first.isInCooldown, isFalse);
      expect(second.failedAttempts, 2);
      expect(second.isInCooldown, isFalse);
    });

    test('blocks once the configured attempts are exhausted', () async {
      for (var i = 0; i < 2; i++) {
        await LivenessCooldownService.instance.recordFailedAttempt();
      }
      final state = await LivenessCooldownService.instance
          .recordFailedAttempt();

      expect(state.failedAttempts, 3);
      expect(state.isInCooldown, isTrue);
      expect(state.remainingCooldownTime, greaterThan(Duration.zero));
      expect(
        state.remainingCooldownTime,
        lessThanOrEqualTo(const Duration(minutes: 10)),
      );
    });

    test('keeps the block across a fresh state read', () async {
      for (var i = 0; i < 3; i++) {
        await LivenessCooldownService.instance.recordFailedAttempt();
      }

      final state = await LivenessCooldownService.instance.getCooldownState();

      expect(state.isInCooldown, isTrue);
    });

    test('a successful attempt resets the counter and clears the block', () async {
      for (var i = 0; i < 3; i++) {
        await LivenessCooldownService.instance.recordFailedAttempt();
      }

      final state = await LivenessCooldownService.instance
          .recordSuccessfulAttempt();

      expect(state.failedAttempts, 0);
      expect(state.isInCooldown, isFalse);
    });

    test('honours a different attempt limit', () async {
      LivenessCooldownService.instance.configure(
        maxFailedAttempts: 2,
        cooldownMinutes: 5,
      );

      await LivenessCooldownService.instance.recordFailedAttempt();
      final state = await LivenessCooldownService.instance
          .recordFailedAttempt();

      expect(state.isInCooldown, isTrue);
      expect(
        state.remainingCooldownTime,
        lessThanOrEqualTo(const Duration(minutes: 5)),
      );
    });
  });
}
