import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LivenessCycleTiming.gestureWindow', () {
    test('uses the configured seconds', () {
      expect(LivenessCycleTiming.gestureWindow(5), const Duration(seconds: 5));
      expect(LivenessCycleTiming.gestureWindow(8), const Duration(seconds: 8));
    });

    test('falls back to the default for non-positive values', () {
      expect(LivenessCycleTiming.gestureWindow(0), const Duration(seconds: 5));
      expect(LivenessCycleTiming.gestureWindow(-1), const Duration(seconds: 5));
    });
  });

  group('LivenessCycleTiming.backstop', () {
    test('sums one window per gesture plus the margin', () {
      expect(
        LivenessCycleTiming.backstop(stepCount: 6, secondsPerGesture: 5),
        const Duration(seconds: 35),
      );
    });

    test('honours a custom margin', () {
      expect(
        LivenessCycleTiming.backstop(
          stepCount: 2,
          secondsPerGesture: 5,
          margin: const Duration(seconds: 1),
        ),
        const Duration(seconds: 11),
      );
    });

    test('treats a non-positive step count as one step', () {
      expect(
        LivenessCycleTiming.backstop(stepCount: 0, secondsPerGesture: 5),
        const Duration(seconds: 10),
      );
    });
  });

  group('LivenessDetectionResult', () {
    test('distinguishes completed, cancelled, failed and blocked', () {
      const completed = LivenessDetectionResult.completed('/tmp/a.jpg');
      const cancelled = LivenessDetectionResult.failed(
        LivenessDetectionFailure.cancelled,
      );
      const gestureFailure = LivenessDetectionResult.failed(
        LivenessDetectionFailure.gestureTimeout,
      );
      const blocked = LivenessDetectionResult.blocked(Duration(minutes: 7));

      expect(completed.isCompleted, isTrue);
      expect(completed.imagePath, '/tmp/a.jpg');
      expect(completed.isBlocked, isFalse);

      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.isCompleted, isFalse);

      expect(gestureFailure.isCancelled, isFalse);
      expect(gestureFailure.isCompleted, isFalse);
      expect(gestureFailure.isBlocked, isFalse);

      expect(blocked.isBlocked, isTrue);
      expect(blocked.isCompleted, isFalse);
      expect(blocked.remainingCooldown, const Duration(minutes: 7));
    });
  });

  group('restart re-shuffles the cycle', () {
    test('keeps the final step pinned while the order changes', () {
      final config = LivenessDetectionConfig(
        useCustomizedLabel: true,
        customizedLabel: LivenessDetectionLabelModel(
          blink: 'blink',
          lookUp: 'up',
          lookDown: 'down',
          lookRight: 'right',
          lookLeft: 'left',
          smile: 'smile',
          lookForward: 'forward',
        ),
        takePhotoOnChallenge: LivenessDetectionStep.lookForward,
        lastChallenge: LivenessDetectionStep.lookForward,
        mustShuffle: true,
      );

      final first = LivenessChallengeFlowBuilder.buildSteps(
        config: config,
        random: Random(1),
      );
      final second = LivenessChallengeFlowBuilder.buildSteps(
        config: config,
        random: Random(2),
      );

      expect(first.last.step, LivenessDetectionStep.lookForward);
      expect(second.last.step, LivenessDetectionStep.lookForward);
      expect(
        first.map((item) => item.step).toList(),
        isNot(equals(second.map((item) => item.step).toList())),
      );
    });
  });
}
