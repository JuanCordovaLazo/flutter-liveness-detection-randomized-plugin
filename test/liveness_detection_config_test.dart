import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
