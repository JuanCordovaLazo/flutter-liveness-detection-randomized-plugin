// Reproduce trazas reales de ML Kit contra las reglas de la vista.
//
// - reel_trace.log: el clip del ataque en bucle, grabado en el emulador con
//   tool/liveness_replay (app motorizado). Debe pasar casi siempre sin el
//   detector de gesto distinto, y casi nunca con el.
// - genuine_trace.log: una persona real completando ciclos en un dispositivo
//   fisico (Xiaomi 22101316G, 22 ciclos en dos corridas). Puede disparar el detector solo
//   cuando la persona se equivoca de gesto, y a lo sumo en 1 de cada 10
//   ciclos (criterio de D9). La traza tiene uno: pidio izquierda y giro a la
//   derecha.

import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/liveness_cycle_simulator.dart';

const _reelFixture = 'test/fixtures/reel_trace.log';
const _genuineFixture = 'test/fixtures/genuine_trace.log';

/// Gestos que habilita la app motorizado.
const _appSteps = [
  LivenessDetectionStep.blink,
  LivenessDetectionStep.lookLeft,
  LivenessDetectionStep.lookRight,
  LivenessDetectionStep.lookUp,
  LivenessDetectionStep.smile,
  LivenessDetectionStep.lookForward,
];

const _predicates = LivenessGesturePredicates(isIOS: false);

/// Tasa de ciclos completados sobre todas las permutaciones de gestos y
/// [starts] puntos de arranque repartidos en la traza.
double _passRate(
  List<TraceFrame> frames, {
  required bool withTracker,
  int starts = 12,
}) {
  final orders = permutations(_appSteps);
  final step = frames.length ~/ (starts + 1);
  var passed = 0;
  var total = 0;
  for (var s = 1; s <= starts; s++) {
    for (final order in orders) {
      final outcome = simulateCycle(
        frames: frames,
        start: s * step,
        order: order,
        predicates: _predicates,
        tracker: withTracker
            ? LivenessGestureMismatchTracker(
                predicates: _predicates,
                enabledSteps: _appSteps,
              )
            : null,
      );
      if (outcome == SimulatedOutcome.exhausted) continue;
      total++;
      if (outcome == SimulatedOutcome.completed) passed++;
    }
  }
  return total == 0 ? 0 : passed / total;
}

void main() {
  group('reel replay', () {
    late List<TraceFrame> frames;

    setUpAll(() => frames = loadTraceFrames(_reelFixture));

    test('the fixture holds enough frames with a face', () {
      expect(frames.where((f) => f.face != null).length, greaterThan(500));
    });

    test('without the mismatch rule the reel passes most orders', () {
      final rate = _passRate(frames, withTracker: false);
      printOnFailure('pass rate without tracker: $rate');
      // ignore: avoid_print
      print(
        'reel pass rate without tracker: ${(rate * 100).toStringAsFixed(1)} %',
      );
      expect(rate, greaterThan(0.5));
    });

    test('with the mismatch rule the reel almost never passes', () {
      final rate = _passRate(frames, withTracker: true);
      printOnFailure('pass rate with tracker: $rate');
      // ignore: avoid_print
      print(
        'reel pass rate with tracker: ${(rate * 100).toStringAsFixed(1)} %',
      );
      expect(rate, lessThanOrEqualTo(0.10));
    });
  });

  group('genuine replay', () {
    final missing = !File(_genuineFixture).existsSync();

    test(
      'a real person triggers the mismatch rule in at most 1 of 10 cycles',
      () {
        final frames = loadTraceFrames(_genuineFixture);
        final tracker = LivenessGestureMismatchTracker(
          predicates: _predicates,
          enabledSteps: _appSteps,
        );
        // Recorre los ciclos tal como se grabaron: el gesto pedido de cada
        // frame es el que figura en la traza.
        final mismatches = <String>[];
        var cycles = 0;
        LivenessDetectionStep? previous;
        for (final line in File(_genuineFixture).readAsLinesSync()) {
          final event = LivenessTrace.parse(line);
          if (event == null) continue;
          switch (event['t']) {
            case 'cycle':
              cycles++;
              tracker.startCycle();
              previous = null;
            case 'step':
              previous = LivenessDetectionStep.values.byName(event['step']);
              tracker.onStepCompleted(previous);
            case 'frame':
              final requested = LivenessDetectionStep.values.byName(
                event['step'],
              );
              final mismatch = tracker.onFrame(
                requested: requested,
                face: LivenessFaceMetrics.fromTrace(event),
              );
              if (mismatch != null) {
                mismatches.add(
                  '${event['ms']} ms: pidio ${requested.name}, '
                  'vio ${mismatch.name}',
                );
              }
          }
        }
        expect(frames, isNotEmpty);
        expect(cycles, greaterThanOrEqualTo(10));
        printOnFailure(mismatches.join('\n'));
        expect(mismatches.length, lessThanOrEqualTo(cycles ~/ 10));
      },
      skip: missing ? 'falta $_genuineFixture (tarea 1.5)' : false,
    );
  });
}
