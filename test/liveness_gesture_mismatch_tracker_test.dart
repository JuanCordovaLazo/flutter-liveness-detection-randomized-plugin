import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

const _enabled = [
  LivenessDetectionStep.blink,
  LivenessDetectionStep.lookLeft,
  LivenessDetectionStep.lookRight,
  LivenessDetectionStep.lookUp,
  LivenessDetectionStep.smile,
  LivenessDetectionStep.lookForward,
];

// Android: lookLeft es yaw positivo, lookRight negativo.
const _neutral = LivenessFaceMetrics(
  yaw: 0,
  pitch: 0,
  smile: 0.05,
  leftEye: 0.95,
  rightEye: 0.95,
);
const _left = LivenessFaceMetrics(
  yaw: 30,
  pitch: 0,
  smile: 0.05,
  leftEye: 0.95,
  rightEye: 0.95,
);
const _right = LivenessFaceMetrics(
  yaw: -30,
  pitch: 0,
  smile: 0.05,
  leftEye: 0.95,
  rightEye: 0.95,
);
const _up = LivenessFaceMetrics(
  yaw: 0,
  pitch: 28,
  smile: 0.05,
  leftEye: 0.95,
  rightEye: 0.95,
);
const _smile = LivenessFaceMetrics(
  yaw: 0,
  pitch: 0,
  smile: 0.95,
  leftEye: 0.95,
  rightEye: 0.95,
);
const _blink = LivenessFaceMetrics(
  yaw: 0,
  pitch: 0,
  smile: 0.05,
  leftEye: 0.05,
  rightEye: 0.05,
);
// Mirando arriba con una sonrisa espuria, como se vio en la traza del reel.
const _upWithSmile = LivenessFaceMetrics(
  yaw: -1,
  pitch: 29,
  smile: 0.70,
  leftEye: 0.9,
  rightEye: 0.99,
);

LivenessGestureMismatchTracker _tracker({
  Iterable<LivenessDetectionStep>? steps,
}) => LivenessGestureMismatchTracker(
  predicates: const LivenessGesturePredicates(isIOS: false),
  enabledSteps: steps ?? _enabled,
)..startCycle();

/// Alimenta [frames] esperando [requested]; devuelve el primer gesto distinto.
LivenessDetectionStep? _feed(
  LivenessGestureMismatchTracker tracker,
  LivenessDetectionStep requested,
  List<LivenessFaceMetrics?> frames,
) {
  for (final frame in frames) {
    final result = tracker.onFrame(requested: requested, face: frame);
    if (result != null) return result;
  }
  return null;
}

void main() {
  group('different gesture', () {
    test('a sustained turn while a smile is requested is a mismatch', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [
          _neutral,
          _left,
          _left,
        ]),
        LivenessDetectionStep.lookLeft,
      );
    });

    test('a smile while a turn is requested is a mismatch', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.lookRight, [_smile, _smile]),
        LivenessDetectionStep.smile,
      );
    });

    test('a gesture that is not enabled never counts', () {
      const down = LivenessFaceMetrics(yaw: 0, pitch: -30, smile: 0.05);
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [down, down, down]),
        isNull,
      );
    });

    test('the requested gesture alone, with neutral frames around, passes', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.lookUp, [
          _neutral,
          _neutral,
          _up,
          _up,
          _neutral,
        ]),
        isNull,
      );
    });

    test('a frame that meets the requested gesture is never a mismatch', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.lookUp, [
          _upWithSmile,
          _upWithSmile,
          _upWithSmile,
        ]),
        isNull,
      );
    });
  });

  group('blink', () {
    test('a blink never counts as a different gesture', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.lookLeft, [
          _blink,
          _blink,
          _blink,
        ]),
        isNull,
      );
    });

    test('other gestures still count while a blink is requested', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.blink, [_up, _up]),
        LivenessDetectionStep.lookUp,
      );
    });
  });

  group('look forward', () {
    test('facing forward never counts as a different gesture', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [
          _neutral,
          _neutral,
          _neutral,
        ]),
        isNull,
      );
    });

    test('a turn while looking forward is requested is a mismatch', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.lookForward, [_left, _left]),
        LivenessDetectionStep.lookLeft,
      );
    });
  });

  group('previous gesture', () {
    test('the pose that persists into the next gesture is excused', () {
      final tracker = _tracker()
        ..onStepCompleted(LivenessDetectionStep.lookLeft);
      expect(
        _feed(tracker, LivenessDetectionStep.lookRight, [
          _left,
          _left,
          _left,
          _right,
        ]),
        isNull,
      );
      expect(tracker.excluded, {LivenessDetectionStep.lookLeft});
    });

    test('after a neutral pose the previous gesture counts again', () {
      final tracker = _tracker()..onStepCompleted(LivenessDetectionStep.smile);
      expect(
        _feed(tracker, LivenessDetectionStep.lookLeft, [
          _smile,
          _neutral,
          _neutral,
          _smile,
          _smile,
        ]),
        LivenessDetectionStep.smile,
      );
    });

    // Traza real: una sonrisa suave baja del umbral en un solo frame y vuelve.
    test('a single neutral frame does not release the exclusion', () {
      final tracker = _tracker()..onStepCompleted(LivenessDetectionStep.smile);
      expect(
        _feed(tracker, LivenessDetectionStep.lookLeft, [
          _smile,
          _neutral,
          _smile,
          _smile,
        ]),
        isNull,
      );
      expect(tracker.excluded, {LivenessDetectionStep.smile});
    });

    test('the excused gesture does not hide other different gestures', () {
      final tracker = _tracker()
        ..onStepCompleted(LivenessDetectionStep.lookLeft);
      expect(
        _feed(tracker, LivenessDetectionStep.lookUp, [_smile, _smile]),
        LivenessDetectionStep.smile,
      );
    });

    // Traza real: se sonrie, se completa otro gesto sin volver a neutro y
    // la sonrisa sigue. No es un gesto distinto.
    test('exclusions add up until a neutral pose', () {
      const blinkSmiling = LivenessFaceMetrics(
        yaw: 0,
        pitch: 0,
        smile: 0.98,
        leftEye: 0.02,
        rightEye: 0.02,
      );
      final tracker = _tracker()..onStepCompleted(LivenessDetectionStep.smile);
      expect(
        _feed(tracker, LivenessDetectionStep.blink, [_smile, blinkSmiling]),
        isNull,
      );
      tracker.onStepCompleted(LivenessDetectionStep.blink);
      expect(
        _feed(tracker, LivenessDetectionStep.lookRight, [
          _smile,
          _smile,
          _smile,
        ]),
        isNull,
      );
      expect(tracker.excluded, {
        LivenessDetectionStep.smile,
        LivenessDetectionStep.blink,
      });
    });

    test('a neutral pose clears every exclusion at once', () {
      final tracker = _tracker()
        ..onStepCompleted(LivenessDetectionStep.smile)
        ..onStepCompleted(LivenessDetectionStep.lookLeft);
      expect(
        _feed(tracker, LivenessDetectionStep.lookUp, [
          _neutral,
          _neutral,
          _left,
          _left,
        ]),
        LivenessDetectionStep.lookLeft,
      );
      expect(tracker.excluded, isEmpty);
    });

    test('a new cycle clears the exclusion', () {
      final tracker = _tracker()
        ..onStepCompleted(LivenessDetectionStep.lookLeft)
        ..startCycle();
      expect(tracker.excluded, isEmpty);
      expect(
        _feed(tracker, LivenessDetectionStep.smile, [_left, _left]),
        LivenessDetectionStep.lookLeft,
      );
    });
  });

  group('requested gesture held', () {
    test('one frame of the requested turn does not complete it', () {
      final tracker = _tracker();
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      expect(tracker.isRequestedHeld, isFalse);
    });

    test('two consecutive frames of the requested turn complete it', () {
      final tracker = _tracker();
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      expect(tracker.isRequestedHeld, isTrue);
    });

    test('a frame that breaks the pose restarts the count', () {
      final tracker = _tracker();
      for (final face in [_left, _neutral, _left]) {
        tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: face);
      }
      expect(tracker.isRequestedHeld, isFalse);
    });

    test('a frame without a face restarts the count', () {
      final tracker = _tracker();
      for (final face in [_left, null, _left]) {
        tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: face);
      }
      expect(tracker.isRequestedHeld, isFalse);
    });

    test('a blink completes in one frame', () {
      final tracker = _tracker();
      tracker.onFrame(requested: LivenessDetectionStep.blink, face: _blink);
      expect(tracker.isRequestedHeld, isTrue);
    });

    test('completing a step restarts the count for the next one', () {
      final tracker = _tracker();
      tracker.onFrame(requested: LivenessDetectionStep.smile, face: _smile);
      tracker.onFrame(requested: LivenessDetectionStep.smile, face: _smile);
      tracker.onStepCompleted(LivenessDetectionStep.smile);
      expect(tracker.isRequestedHeld, isFalse);
      tracker.onFrame(requested: LivenessDetectionStep.lookUp, face: _up);
      expect(tracker.isRequestedHeld, isFalse);
    });

    // El ataque: un video acelerado cuyas poses duran un frame procesado
    // recorre los gestos. Ninguno se completa y ninguno se cobra.
    test('one-frame poses neither complete nor charge', () {
      final tracker = _tracker();
      for (final face in [_up, _neutral, _left, _right, _smile, _neutral]) {
        expect(
          tracker.onFrame(
            requested: LivenessDetectionStep.lookLeft,
            face: face,
          ),
          isNull,
        );
        expect(tracker.isRequestedHeld, isFalse);
      }
    });
  });

  group('configured frames', () {
    LivenessGestureMismatchTracker tracker3() => LivenessGestureMismatchTracker(
      predicates: const LivenessGesturePredicates(isIOS: false),
      enabledSteps: _enabled,
      requiredConsecutiveFrames: 3,
    )..startCycle();

    test('one frame is rejected', () {
      expect(
        () => LivenessGestureMismatchTracker(
          predicates: const LivenessGesturePredicates(isIOS: false),
          enabledSteps: _enabled,
          requiredConsecutiveFrames: 1,
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('three frames are needed to complete the requested gesture', () {
      final tracker = tracker3();
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      expect(tracker.isRequestedHeld, isFalse);
      tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _left);
      expect(tracker.isRequestedHeld, isTrue);
    });

    test('three frames are needed to charge a different gesture', () {
      expect(
        _feed(tracker3(), LivenessDetectionStep.smile, [_left, _left]),
        isNull,
      );
      expect(
        _feed(tracker3(), LivenessDetectionStep.smile, [_left, _left, _left]),
        LivenessDetectionStep.lookLeft,
      );
    });

    test('a blink still completes in one frame', () {
      final tracker = tracker3();
      tracker.onFrame(requested: LivenessDetectionStep.blink, face: _blink);
      expect(tracker.isRequestedHeld, isTrue);
    });
  });

  group('debounce', () {
    test('a single-frame detection does not count', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [
          _left,
          _neutral,
          _left,
          _neutral,
        ]),
        isNull,
      );
    });

    test('a frame without a face breaks the streak', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [_left, null, _left]),
        isNull,
      );
    });

    test('alternating different gestures do not add up', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [
          _left,
          _up,
          _left,
          _up,
        ]),
        isNull,
      );
    });

    test('two consecutive frames of the same gesture count', () {
      expect(
        _feed(_tracker(), LivenessDetectionStep.smile, [_up, _up]),
        LivenessDetectionStep.lookUp,
      );
    });

    test('a step change resets the streak', () {
      final tracker = _tracker();
      expect(
        tracker.onFrame(requested: LivenessDetectionStep.smile, face: _up),
        isNull,
      );
      tracker.onStepCompleted(LivenessDetectionStep.smile);
      expect(
        tracker.onFrame(requested: LivenessDetectionStep.lookLeft, face: _up),
        isNull,
      );
    });
  });
}
