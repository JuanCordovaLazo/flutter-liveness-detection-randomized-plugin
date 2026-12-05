import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LivenessTrace', () {
    test('frame with a face carries the rounded metrics', () {
      final line = LivenessTrace.frame(
        ms: 120,
        step: 'smile',
        index: 2,
        yaw: 12.34567,
        pitch: -3.2,
        smile: 0.91234,
        leftEye: 0.8,
        rightEye: 0.75,
      );

      expect(line, startsWith('LIVENESS_TRACE '));
      expect(LivenessTrace.parse(line), {
        't': 'frame',
        'ms': 120,
        'step': 'smile',
        'idx': 2,
        'face': true,
        'yaw': 12.346,
        'pitch': -3.2,
        'smile': 0.912,
        'leo': 0.8,
        'reo': 0.75,
      });
    });

    test('frame without a face omits the metrics', () {
      final parsed = LivenessTrace.parse(
        LivenessTrace.frame(ms: 5, step: 'blink', index: 0, face: false),
      );

      expect(parsed, {
        't': 'frame',
        'ms': 5,
        'step': 'blink',
        'idx': 0,
        'face': false,
      });
    });

    test('cycle start, step and end round-trip', () {
      expect(
        LivenessTrace.parse(
          LivenessTrace.cycleStart(ms: 0, order: ['blink', 'lookForward']),
        ),
        {
          't': 'cycle',
          'ms': 0,
          'order': ['blink', 'lookForward'],
        },
      );
      expect(
        LivenessTrace.parse(
          LivenessTrace.stepDone(ms: 900, step: 'blink', index: 0),
        ),
        {'t': 'step', 'ms': 900, 'step': 'blink', 'idx': 0},
      );
      expect(
        LivenessTrace.parse(
          LivenessTrace.cycleEnd(ms: 5000, result: 'gestureFailed'),
        ),
        {'t': 'end', 'ms': 5000, 'result': 'gestureFailed'},
      );
      expect(
        LivenessTrace.parse(LivenessTrace.exit(ms: 5100, result: 'cancelled')),
        {'t': 'exit', 'ms': 5100, 'result': 'cancelled'},
      );
    });

    test('parse accepts a logcat prefix', () {
      final line =
          '12-04 18:38:33.706  4888  4888 I flutter : '
          '${LivenessTrace.cycleEnd(ms: 1, result: 'completed')}';

      expect(LivenessTrace.parse(line), {
        't': 'end',
        'ms': 1,
        'result': 'completed',
      });
    });

    test('parse rejects unrelated or broken lines', () {
      expect(LivenessTrace.parse('I flutter : Current Step: smile'), isNull);
      expect(LivenessTrace.parse('LIVENESS_TRACE {not json'), isNull);
      expect(LivenessTrace.parse('LIVENESS_TRACE [1,2]'), isNull);
    });
  });
}
