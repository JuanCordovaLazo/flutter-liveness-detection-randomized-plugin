/// Presupuesto de tiempo de un intento de verificación facial.
///
/// El intento se compone de un ciclo de gestos; cada gesto tiene su ventana y
/// el intento completo tiene un backstop que lo acota.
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

  /// Backstop de un intento: una ventana por gesto más el margen.
  ///
  /// Acota los reinicios que no consumen intento (pérdida de rostro) para que
  /// un ciclo no pueda prolongarse indefinidamente.
  static Duration backstop({
    required int stepCount,
    required int secondsPerGesture,
    Duration margin = defaultBackstopMargin,
  }) {
    final steps = stepCount <= 0 ? 1 : stepCount;
    return gestureWindow(secondsPerGesture) * steps + margin;
  }
}
