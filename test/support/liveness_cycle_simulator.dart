import 'package:flutter_liveness_detection_randomized_plugin/index.dart';

/// Un frame grabado en una traza: instante y metricas (o `null` sin rostro).
class TraceFrame {
  const TraceFrame(this.ms, this.face);

  final int ms;
  final LivenessFaceMetrics? face;
}

/// Lee los frames de una traza `LIVENESS_TRACE`, en orden y con tiempo
/// continuo: los huecos entre ciclos (avisos, reinicios) se comprimen al
/// intervalo tipico para que el flujo se pueda recorrer desde cualquier punto.
List<TraceFrame> loadTraceFrames(String path) {
  final frames = <TraceFrame>[];
  int? lastRaw;
  var clock = 0;
  for (final line in File(path).readAsLinesSync()) {
    final event = LivenessTrace.parse(line);
    if (event == null || event['t'] != 'frame') continue;
    final raw = event['ms'] as int;
    if (lastRaw != null) {
      final gap = raw - lastRaw;
      clock += (gap > 0 && gap <= 500) ? gap : 100;
    }
    lastRaw = raw;
    frames.add(TraceFrame(clock, LivenessFaceMetrics.fromTrace(event)));
  }
  return frames;
}

enum SimulatedOutcome { completed, timeout, mismatch, exhausted }

/// Recorre [frames] desde [start] pidiendo los gestos de [order] con las
/// reglas de la vista: `lookForward` exige sostener la pose, cada gesto tiene
/// [window] y, si hay [tracker], un gesto distinto falla el ciclo y completar
/// exige lo mismo que en la vista ([LivenessGestureMismatchTracker.isRequestedHeld]).
/// Sin [tracker] se simula el comportamiento previo: un frame que cumple el
/// gesto lo completa.
SimulatedOutcome simulateCycle({
  required List<TraceFrame> frames,
  required int start,
  required List<LivenessDetectionStep> order,
  required LivenessGesturePredicates predicates,
  LivenessGestureMismatchTracker? tracker,
  Duration window = const Duration(seconds: 5),
  Duration lookForwardHold =
      LivenessFaceOrientationHelper.defaultLookForwardHoldDuration,
}) {
  tracker?.startCycle();
  var stepIndex = 0;
  var windowStart = frames[start].ms;
  int? holdStart;

  for (var i = start; i < frames.length; i++) {
    final frame = frames[i];
    final requested = order[stepIndex];

    if (frame.ms - windowStart >= window.inMilliseconds) {
      return SimulatedOutcome.timeout;
    }

    if (tracker?.onFrame(requested: requested, face: frame.face) != null) {
      return SimulatedOutcome.mismatch;
    }

    final face = frame.face;
    if (face == null) {
      holdStart = null;
      continue;
    }

    var done = false;
    if (requested == LivenessDetectionStep.lookForward) {
      if (predicates.isFacingForward(face)) {
        holdStart ??= frame.ms;
        done = frame.ms - holdStart >= lookForwardHold.inMilliseconds;
      } else {
        holdStart = null;
      }
    } else if (tracker != null) {
      done = tracker.isRequestedHeld;
    } else {
      done = predicates.isPerformed(requested, face);
    }

    if (done) {
      tracker?.onStepCompleted(requested);
      holdStart = null;
      stepIndex++;
      if (stepIndex == order.length) return SimulatedOutcome.completed;
      windowStart = frame.ms;
    }
  }
  return SimulatedOutcome.exhausted;
}

/// Todas las permutaciones de [items].
List<List<T>> permutations<T>(List<T> items) {
  if (items.length <= 1) return [List.of(items)];
  final result = <List<T>>[];
  for (var i = 0; i < items.length; i++) {
    final rest = List.of(items)..removeAt(i);
    for (final tail in permutations(rest)) {
      result.add([items[i], ...tail]);
    }
  }
  return result;
}
