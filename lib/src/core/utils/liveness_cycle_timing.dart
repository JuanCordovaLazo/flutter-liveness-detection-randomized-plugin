/// Presupuesto de tiempo de un intento de verificación facial.
///
/// El intento se compone de un ciclo de gestos; cada gesto tiene su ventana.
/// El total es solo una estimacion para textos de UI.
class LivenessCycleTiming {
  const LivenessCycleTiming._();

  /// Ventana por defecto para resolver un gesto, en segundos.
  static const int defaultSecondsPerGesture = 5;

  /// Margen añadido al presupuesto total del intento.
  static const Duration defaultBackstopMargin = Duration(seconds: 5);

  /// Ventana de un gesto. Un valor no positivo cae al default.
  static Duration gestureWindow(int secondsPerGesture) {
    final seconds = secondsPerGesture <= 0
        ? defaultSecondsPerGesture
        : secondsPerGesture;
    return Duration(seconds: seconds);
  }

  /// Duracion estimada de un intento completo: una ventana por gesto más un
  /// margen. Solo sirve para textos de UI; no acota nada.
  static Duration estimatedDuration({
    required int stepCount,
    required int secondsPerGesture,
    Duration margin = defaultBackstopMargin,
  }) {
    final steps = stepCount <= 0 ? 1 : stepCount;
    return gestureWindow(secondsPerGesture) * steps + margin;
  }
}
