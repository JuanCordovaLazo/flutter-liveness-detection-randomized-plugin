// Reproduce trazas reales de ML Kit contra las reglas de la vista.
//
// - reel_trace.log: el clip del ataque en bucle, grabado en el emulador con
//   tool/liveness_replay (app motorizado), a ~130 ms por frame. Debe pasar
//   casi siempre sin el tracker, y casi nunca con el.
// - reel_phone_trace.log: el mismo clip reproducido en un segundo telefono
//   frente a la camara del Xiaomi 22101316G (app motorizado, ~220-250 ms por
//   frame): 4 sesiones con 1.8.0 y 5 con D11. A esa cadencia cada pose del
//   clip acelerado dura un frame: la sesion 4 de 1.8.0 completo el ciclo
//   cuando completar bastaba con un frame; con D11 las 5 se bloquearon.
// - genuine_trace.log: una persona real en el mismo Xiaomi, 60 ciclos (24 en
//   el example/ del fork, 19 en la app con 1.8.0 y 17 en la app con D11).
//   Puede disparar el detector solo cuando se equivoca de gesto, y a lo sumo
//   en 1 de cada 10 ciclos (criterio de D9). La traza tiene tres: en todos
//   giro al lado contrario.

import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/liveness_cycle_simulator.dart';

const _reelFixture = 'test/fixtures/reel_trace.log';
const _reelPhoneFixture = 'test/fixtures/reel_phone_trace.log';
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

LivenessGestureMismatchTracker _newTracker() => LivenessGestureMismatchTracker(
  predicates: _predicates,
  enabledSteps: _appSteps,
);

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
        tracker: withTracker ? _newTracker() : null,
      );
      if (outcome == SimulatedOutcome.exhausted) continue;
      total++;
      if (outcome == SimulatedOutcome.completed) passed++;
    }
  }
  return total == 0 ? 0 : passed / total;
}

double _report(String label, double rate) {
  // ignore: avoid_print
  print('$label: ${(rate * 100).toStringAsFixed(1)} %');
  return rate;
}

/// Un ciclo grabado: el gesto pedido en cada frame y los gestos completados.
class _RecordedCycle {
  final events = <Map<String, dynamic>>[];
  String? result;
}

List<_RecordedCycle> _recordedCycles(String path) {
  final cycles = <_RecordedCycle>[];
  for (final line in File(path).readAsLinesSync()) {
    final event = LivenessTrace.parse(line);
    if (event == null) continue;
    switch (event['t']) {
      case 'cycle':
        cycles.add(_RecordedCycle());
      case 'end':
        if (cycles.isNotEmpty) cycles.last.result = event['result'] as String;
      case 'frame' || 'step':
        if (cycles.isNotEmpty && cycles.last.result == null) {
          cycles.last.events.add(event);
        }
    }
  }
  return cycles;
}

void main() {
  group('reel replay (emulator)', () {
    late List<TraceFrame> frames;

    setUpAll(() => frames = loadTraceFrames(_reelFixture));

    test('the fixture holds enough frames with a face', () {
      expect(frames.where((f) => f.face != null).length, greaterThan(500));
    });

    test('without the tracker the reel passes most orders', () {
      final rate = _report(
        'reel pass rate without tracker',
        _passRate(frames, withTracker: false),
      );
      expect(rate, greaterThan(0.5));
    });

    test('with the tracker the reel almost never passes', () {
      final rate = _report(
        'reel pass rate with tracker',
        _passRate(frames, withTracker: true),
      );
      expect(rate, lessThanOrEqualTo(0.10));
    });

    // Un frame de cada dos imita la cadencia de un telefono (~260 ms): cada
    // pose del clip queda en un solo frame.
    test('at a phone frame rate the reel still almost never passes', () {
      final phoneRate = [for (var i = 0; i < frames.length; i += 2) frames[i]];
      _report(
        'reel pass rate at phone rate without tracker',
        _passRate(phoneRate, withTracker: false),
      );
      final rate = _report(
        'reel pass rate at phone rate with tracker',
        _passRate(phoneRate, withTracker: true),
      );
      expect(rate, lessThanOrEqualTo(0.10));
    });
  });

  group('reel replay (second phone)', () {
    // Cada ciclo tal como se grabo, con el gesto pedido en cada frame: ningun
    // ciclo debe llegar a completar todos sus gestos.
    test('no recorded cycle completes with the tracker', () {
      final cycles = _recordedCycles(_reelPhoneFixture);
      expect(
        cycles.where((c) => c.result == 'completed'),
        isNotEmpty,
        reason: 'la traza debe incluir la sesion en que el ataque paso',
      );
      for (final cycle in cycles) {
        final tracker = _newTracker()..startCycle();
        var completed = 0;
        var failed = false;
        for (final event in cycle.events) {
          if (event['t'] == 'step') {
            // El gesto se completo en la grabacion: con el tracker solo
            // cuenta si ademas se sostuvo.
            final step = LivenessDetectionStep.values.byName(event['step']);
            final held =
                step == LivenessDetectionStep.lookForward ||
                tracker.isRequestedHeld;
            if (!held) {
              failed = true;
              break;
            }
            completed++;
            tracker.onStepCompleted(step);
            continue;
          }
          final mismatch = tracker.onFrame(
            requested: LivenessDetectionStep.values.byName(event['step']),
            face: LivenessFaceMetrics.fromTrace(event),
          );
          if (mismatch != null) {
            failed = true;
            break;
          }
        }
        expect(
          failed || completed < _appSteps.length,
          isTrue,
          reason: 'un ciclo del ataque completo $completed gestos',
        );
      }
    });

    test('the attack passes almost no orders', () {
      final frames = loadTraceFrames(_reelPhoneFixture);
      _report(
        'second phone pass rate without tracker',
        _passRate(frames, withTracker: false, starts: 6),
      );
      final rate = _report(
        'second phone pass rate with tracker',
        _passRate(frames, withTracker: true, starts: 6),
      );
      expect(rate, lessThanOrEqualTo(0.10));
    });
  });

  group('genuine replay', () {
    late List<_RecordedCycle> cycles;

    setUpAll(() => cycles = _recordedCycles(_genuineFixture));

    test(
      'a real person triggers the mismatch rule in at most 1 of 10 cycles',
      () {
        final mismatches = <String>[];
        for (final (index, cycle) in cycles.indexed) {
          final tracker = _newTracker()..startCycle();
          for (final event in cycle.events) {
            if (event['t'] == 'step') {
              tracker.onStepCompleted(
                LivenessDetectionStep.values.byName(event['step']),
              );
              continue;
            }
            final requested = LivenessDetectionStep.values.byName(
              event['step'],
            );
            final mismatch = tracker.onFrame(
              requested: requested,
              face: LivenessFaceMetrics.fromTrace(event),
            );
            if (mismatch != null) {
              mismatches.add(
                'ciclo ${index + 1}: pidio ${requested.name}, '
                'vio ${mismatch.name}',
              );
              break;
            }
          }
        }
        expect(cycles.length, greaterThanOrEqualTo(10));
        printOnFailure(mismatches.join('\n'));
        expect(mismatches.length, lessThanOrEqualTo(cycles.length ~/ 10));
      },
    );
  });
}
