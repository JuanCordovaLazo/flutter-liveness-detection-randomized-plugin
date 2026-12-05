import 'package:flutter_liveness_detection_randomized_plugin/index.dart';

/// Decide, frame a frame, si se hizo un gesto distinto al solicitado.
///
/// Un reel que recorre todos los gestos en bucle cumple cualquier orden si solo
/// se mira el gesto pedido. Este tracker hace que mostrar otro gesto antes del
/// pedido falle el ciclo, con tres resguardos para la persona real:
///
/// - El parpadeo y `lookForward` nunca cuentan como gesto distinto.
/// - Cada gesto completado queda excluido hasta ver una pose neutra, porque
///   la pose persiste al cambiar de gesto. Las exclusiones se acumulan: quien
///   sigue sonriendo mientras hace los gestos siguientes no pierde el intento
///   por la sonrisa. La pose neutra debe sostenerse
///   [requiredConsecutiveFrames] frames: una sonrisa suave que baja del umbral
///   en un frame suelto no libera la exclusion.
/// - Un gesto distinto debe sostenerse [requiredConsecutiveFrames] frames
///   procesados seguidos, para no cobrar por el ruido de un frame.
///
/// Si el frame cumple el gesto solicitado, no hay gesto distinto: completar
/// tiene prioridad.
class LivenessGestureMismatchTracker {
  LivenessGestureMismatchTracker({
    required this.predicates,
    required Iterable<LivenessDetectionStep> enabledSteps,
    this.requiredConsecutiveFrames = 2,
  }) : _candidates = enabledSteps
           .where(
             (s) =>
                 s != LivenessDetectionStep.blink &&
                 s != LivenessDetectionStep.lookForward,
           )
           .toSet();

  final LivenessGesturePredicates predicates;
  final int requiredConsecutiveFrames;
  final Set<LivenessDetectionStep> _candidates;

  final Set<LivenessDetectionStep> _excluded = {};
  LivenessDetectionStep? _streakStep;
  int _neutralCount = 0;
  int _streakCount = 0;

  /// Gestos excluidos hasta la proxima pose neutra.
  Set<LivenessDetectionStep> get excluded => Set.unmodifiable(_excluded);

  /// Un ciclo nuevo no arrastra exclusiones ni rachas.
  void startCycle() {
    _excluded.clear();
    _neutralCount = 0;
    _resetStreak();
  }

  /// El gesto [completed] se cumplio y empieza el siguiente.
  void onStepCompleted(LivenessDetectionStep completed) {
    _excluded.add(completed);
    _neutralCount = 0;
    _resetStreak();
  }

  /// Evalua un frame mientras se espera [requested]. [face] es `null` si el
  /// frame no tiene rostro. Devuelve el gesto distinto detectado, o `null`.
  LivenessDetectionStep? onFrame({
    required LivenessDetectionStep requested,
    required LivenessFaceMetrics? face,
  }) {
    if (face == null) {
      _neutralCount = 0;
      _resetStreak();
      return null;
    }

    _neutralCount = predicates.isNeutral(face) ? _neutralCount + 1 : 0;
    if (_neutralCount >= requiredConsecutiveFrames) {
      _excluded.clear();
    }

    if (predicates.isPerformed(requested, face)) {
      _resetStreak();
      return null;
    }

    final performed = _candidates
        .where(
          (s) =>
              s != requested &&
              !_excluded.contains(s) &&
              predicates.isPerformed(s, face),
        )
        .toList();

    if (performed.isEmpty) {
      _resetStreak();
      return null;
    }

    final detected = performed.contains(_streakStep)
        ? _streakStep!
        : performed.first;
    if (detected == _streakStep) {
      _streakCount++;
    } else {
      _streakStep = detected;
      _streakCount = 1;
    }

    if (_streakCount >= requiredConsecutiveFrames) {
      _resetStreak();
      return detected;
    }
    return null;
  }

  void _resetStreak() {
    _streakStep = null;
    _streakCount = 0;
  }
}
