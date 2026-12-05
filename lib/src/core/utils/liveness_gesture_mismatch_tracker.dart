import 'package:flutter_liveness_detection_randomized_plugin/index.dart';

/// Decide, frame a frame, si se hizo un gesto distinto al solicitado y si el
/// solicitado se sostuvo lo suficiente para completarse.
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
///
/// Completar exige la misma cantidad de frames seguidos que cobrar un gesto
/// distinto ([isRequestedHeld]). Si completar bastara con un frame, un video
/// acelerado cuyas poses duran un frame procesado completaria cada gesto sin
/// que ninguna pose ajena llegara a contar. Con la misma exigencia, las poses
/// que alcanzan para completar alcanzan tambien para delatar las ajenas, sea
/// cual sea la cadencia de frames del dispositivo. El parpadeo es la
/// excepcion: dura un frame y nunca cuenta como gesto distinto.
class LivenessGestureMismatchTracker {
  LivenessGestureMismatchTracker({
    required this.predicates,
    required Iterable<LivenessDetectionStep> enabledSteps,
    this.requiredConsecutiveFrames = defaultConsecutiveFrames,
  }) : assert(
         requiredConsecutiveFrames >= minConsecutiveFrames,
         'requiredConsecutiveFrames must be at least $minConsecutiveFrames',
       ),
       _candidates = enabledSteps
           .where(
             (s) =>
                 s != LivenessDetectionStep.blink &&
                 s != LivenessDetectionStep.lookForward,
           )
           .toSet();

  /// Frames seguidos por defecto para completar el gesto pedido y para cobrar
  /// uno distinto.
  static const int defaultConsecutiveFrames = 2;

  /// Minimo admitido. Con un frame, el ruido de un frame suelto cobraria
  /// intentos a una persona real.
  static const int minConsecutiveFrames = 2;

  final LivenessGesturePredicates predicates;

  /// Frames procesados seguidos que exigen completar el gesto pedido y cobrar
  /// uno distinto. Es un solo valor para los dos a proposito: si difirieran,
  /// un video con poses de la duracion intermedia completaria sin ser cobrado.
  final int requiredConsecutiveFrames;
  final Set<LivenessDetectionStep> _candidates;

  final Set<LivenessDetectionStep> _excluded = {};
  LivenessDetectionStep? _streakStep;
  int _neutralCount = 0;
  int _streakCount = 0;
  LivenessDetectionStep? _heldStep;
  int _heldCount = 0;

  /// `true` si el gesto solicitado en el ultimo frame se cumplio en los frames
  /// seguidos que exige completarlo: uno para el parpadeo,
  /// [requiredConsecutiveFrames] para los demas. `lookForward` se completa
  /// por tiempo sostenido fuera de este tracker.
  bool get isRequestedHeld {
    final step = _heldStep;
    if (step == null) return false;
    final required = step == LivenessDetectionStep.blink
        ? 1
        : requiredConsecutiveFrames;
    return _heldCount >= required;
  }

  /// Gestos excluidos hasta la proxima pose neutra.
  Set<LivenessDetectionStep> get excluded => Set.unmodifiable(_excluded);

  /// Un ciclo nuevo no arrastra exclusiones ni rachas.
  void startCycle() {
    _excluded.clear();
    _neutralCount = 0;
    _resetStreak();
    _resetHeld();
  }

  /// El gesto [completed] se cumplio y empieza el siguiente.
  void onStepCompleted(LivenessDetectionStep completed) {
    _excluded.add(completed);
    _neutralCount = 0;
    _resetStreak();
    _resetHeld();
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
      _resetHeld();
      return null;
    }

    _neutralCount = predicates.isNeutral(face) ? _neutralCount + 1 : 0;
    if (_neutralCount >= requiredConsecutiveFrames) {
      _excluded.clear();
    }

    if (predicates.isPerformed(requested, face)) {
      _heldCount = _heldStep == requested ? _heldCount + 1 : 1;
      _heldStep = requested;
      _resetStreak();
      return null;
    }
    _resetHeld();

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

  void _resetHeld() {
    _heldStep = null;
    _heldCount = 0;
  }

  void _resetStreak() {
    _streakStep = null;
    _streakCount = 0;
  }
}
