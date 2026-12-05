import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('gestureConsecutiveFrames', () {
    test('defaults to two frames', () {
      final config = LivenessDetectionConfig();
      expect(config.gestureConsecutiveFrames, 2);
      expect(config.effectiveGestureConsecutiveFrames, 2);
    });

    test('accepts a larger value', () {
      final config = LivenessDetectionConfig(gestureConsecutiveFrames: 3);
      expect(config.effectiveGestureConsecutiveFrames, 3);
    });

    test('rejects a value below the minimum', () {
      expect(
        () => LivenessDetectionConfig(gestureConsecutiveFrames: 1),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('gestureMismatchMessageText', () {
    test('has a default message', () {
      expect(
        LivenessDetectionConfig().gestureMismatchMessageText,
        'A gesture other than the requested one was detected. '
        'Perform only the gesture shown.',
      );
    });

    test('uses the caller text when provided', () {
      expect(
        LivenessDetectionConfig(
          gestureMismatchMessageText: 'Se detecto otro gesto.',
        ).gestureMismatchMessageText,
        'Se detecto otro gesto.',
      );
    });
  });
}
