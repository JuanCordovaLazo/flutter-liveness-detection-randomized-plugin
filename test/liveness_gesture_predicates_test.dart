import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const android = LivenessGesturePredicates(isIOS: false);
  const ios = LivenessGesturePredicates(isIOS: true);
  const neutral = LivenessFaceMetrics(
    yaw: 0,
    pitch: 0,
    smile: 0.05,
    leftEye: 0.95,
    rightEye: 0.95,
  );

  LivenessFaceMetrics face({
    double yaw = 0,
    double pitch = 0,
    double smile = 0.05,
    double leftEye = 0.95,
    double rightEye = 0.95,
  }) => LivenessFaceMetrics(
    yaw: yaw,
    pitch: pitch,
    smile: smile,
    leftEye: leftEye,
    rightEye: rightEye,
  );

  group('defaults match the previous view thresholds', () {
    test('fromThresholds without configuration', () {
      final p = LivenessGesturePredicates.fromThresholds(
        const [],
        isIOS: false,
      );
      expect(p.blinkLeftEyeMax, 0.25);
      expect(p.blinkRightEyeMax, 0.25);
      expect(p.smileMin, 0.65);
      expect(p.lookUpPitchMin, 20);
      expect(p.lookDownPitchMax, -15);
      // min(20, max(14, 45 / 2.5)) y min(15, max(8, 45 / 3)).
      expect(p.sideTurnYawMin, 18);
      expect(p.forwardAlignmentMax, 15);
    });

    test('fromThresholds reads the configured thresholds', () {
      final p = LivenessGesturePredicates.fromThresholds([
        LivenessThresholdBlink(
          leftEyeProbability: 0.3,
          rightEyeProbability: 0.2,
        ),
        LivenessThresholdSmile(probability: 0.8),
        LivenessThresholdHead(rotationAngle: 60),
      ], isIOS: false);
      expect(p.blinkLeftEyeMax, 0.3);
      expect(p.blinkRightEyeMax, 0.2);
      expect(p.smileMin, 0.8);
      expect(p.lookUpPitchMin, 60);
      expect(p.sideTurnYawMin, 20);
      expect(p.forwardAlignmentMax, 15);
    });
  });

  group('isPerformed at the threshold', () {
    test('blink needs both eyes strictly below the threshold', () {
      const s = LivenessDetectionStep.blink;
      expect(
        android.isPerformed(s, face(leftEye: 0.24, rightEye: 0.24)),
        isTrue,
      );
      expect(
        android.isPerformed(s, face(leftEye: 0.25, rightEye: 0.1)),
        isFalse,
      );
      expect(
        android.isPerformed(s, face(leftEye: 0.1, rightEye: 0.9)),
        isFalse,
      );
      expect(android.isPerformed(s, const LivenessFaceMetrics()), isFalse);
    });

    test('smile is strictly above the threshold', () {
      const s = LivenessDetectionStep.smile;
      expect(android.isPerformed(s, face(smile: 0.66)), isTrue);
      expect(android.isPerformed(s, face(smile: 0.65)), isFalse);
      expect(android.isPerformed(s, const LivenessFaceMetrics()), isFalse);
    });

    test('look up and look down use pitch', () {
      expect(
        android.isPerformed(LivenessDetectionStep.lookUp, face(pitch: 20.1)),
        isTrue,
      );
      expect(
        android.isPerformed(LivenessDetectionStep.lookUp, face(pitch: 20)),
        isFalse,
      );
      expect(
        android.isPerformed(LivenessDetectionStep.lookDown, face(pitch: -15.1)),
        isTrue,
      );
      expect(
        android.isPerformed(LivenessDetectionStep.lookDown, face(pitch: -15)),
        isFalse,
      );
    });

    test('side turns use the platform yaw sign', () {
      expect(
        android.isPerformed(LivenessDetectionStep.lookLeft, face(yaw: 18.1)),
        isTrue,
      );
      expect(
        android.isPerformed(LivenessDetectionStep.lookRight, face(yaw: -18.1)),
        isTrue,
      );
      expect(
        android.isPerformed(LivenessDetectionStep.lookLeft, face(yaw: 18)),
        isFalse,
      );
      expect(
        ios.isPerformed(LivenessDetectionStep.lookLeft, face(yaw: -18.1)),
        isTrue,
      );
      expect(
        ios.isPerformed(LivenessDetectionStep.lookRight, face(yaw: 18.1)),
        isTrue,
      );
    });

    test('look forward is alignment within the window', () {
      const s = LivenessDetectionStep.lookForward;
      expect(android.isPerformed(s, face(yaw: 14.9, pitch: -14.9)), isTrue);
      expect(android.isPerformed(s, face(yaw: 15)), isFalse);
      expect(android.isPerformed(s, face(pitch: -15)), isFalse);
    });
  });

  group('isNeutral', () {
    test('facing forward without a smile', () {
      expect(android.isNeutral(neutral), isTrue);
    });

    test('a turned head or a smile is not neutral', () {
      expect(android.isNeutral(face(yaw: 20)), isFalse);
      expect(android.isNeutral(face(pitch: 25)), isFalse);
      expect(android.isNeutral(face(smile: 0.9)), isFalse);
    });

    test('closed eyes are still neutral', () {
      expect(android.isNeutral(face(leftEye: 0.05, rightEye: 0.05)), isTrue);
    });
  });

  group('LivenessFaceMetrics.fromTrace', () {
    test('reads a frame with a face', () {
      final m = LivenessFaceMetrics.fromTrace({
        't': 'frame',
        'face': true,
        'yaw': -20,
        'pitch': 1.5,
        'smile': 0.7,
        'leo': 0.9,
        'reo': 0.8,
      })!;
      expect(m.yaw, -20.0);
      expect(m.pitch, 1.5);
      expect(m.smile, 0.7);
      expect(m.leftEye, 0.9);
      expect(m.rightEye, 0.8);
    });

    test('returns null without a face', () {
      expect(
        LivenessFaceMetrics.fromTrace({'t': 'frame', 'face': false}),
        isNull,
      );
    });
  });
}
