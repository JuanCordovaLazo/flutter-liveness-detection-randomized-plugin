import 'dart:convert';

/// Lineas de traza de la verificacion, para capturar con `adb logcat` y
/// convertir en fixtures de test.
///
/// Cada linea es `LIVENESS_TRACE <json>`. Solo lleva metricas numericas del
/// rostro, nunca imagenes.
class LivenessTrace {
  LivenessTrace._();

  static const String prefix = 'LIVENESS_TRACE';

  /// Inicio de un ciclo con el orden de gestos que se va a pedir.
  static String cycleStart({required int ms, required List<String> order}) =>
      _line({'t': 'cycle', 'ms': ms, 'order': order});

  /// Un frame procesado. Sin rostro, solo se informa la ausencia.
  static String frame({
    required int ms,
    required String step,
    required int index,
    bool face = true,
    double? yaw,
    double? pitch,
    double? smile,
    double? leftEye,
    double? rightEye,
  }) => _line({
    't': 'frame',
    'ms': ms,
    'step': step,
    'idx': index,
    'face': face,
    if (face) ...{
      'yaw': _round(yaw),
      'pitch': _round(pitch),
      'smile': _round(smile),
      'leo': _round(leftEye),
      'reo': _round(rightEye),
    },
  });

  /// Un gesto completado.
  static String stepDone({
    required int ms,
    required String step,
    required int index,
  }) => _line({'t': 'step', 'ms': ms, 'step': step, 'idx': index});

  /// Fin de un ciclo: `completed` o el motivo del fallo (`gestureFailed`,
  /// `faceLost`, ...). Cada ciclo termina con exactamente una de estas lineas.
  static String cycleEnd({required int ms, required String result}) =>
      _line({'t': 'end', 'ms': ms, 'result': result});

  /// Salida de la pantalla de verificacion: `completed`, `cancelled` o
  /// `blocked`. No es un ciclo: un fallo seguido de cancelar emite un `end` y
  /// un `exit`.
  static String exit({required int ms, required String result}) =>
      _line({'t': 'exit', 'ms': ms, 'result': result});

  /// Devuelve el JSON de una linea de traza, o `null` si no lo es. Tolera el
  /// prefijo de logcat antes del marcador.
  static Map<String, dynamic>? parse(String line) {
    final at = line.indexOf('$prefix ');
    if (at < 0) return null;
    try {
      final decoded = jsonDecode(line.substring(at + prefix.length + 1));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static String _line(Map<String, Object?> data) =>
      '$prefix ${jsonEncode(data)}';

  static double? _round(double? value) =>
      value == null ? null : (value * 1000).roundToDouble() / 1000;
}
