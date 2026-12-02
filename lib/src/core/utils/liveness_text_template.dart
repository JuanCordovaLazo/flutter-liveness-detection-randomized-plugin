/// Sustitucion de marcadores en los textos configurables de la libreria.
class LivenessTextTemplate {
  const LivenessTextTemplate._();

  /// Reemplaza `{attempts}` por el limite de intentos.
  static String forAttempts(String template, int attempts) {
    return template.replaceAll('{attempts}', '$attempts');
  }

  /// Reemplaza `{current}` y `{max}` por el intento actual y el limite.
  static String forAttempt(String template, {required int current, required int max}) {
    return template
        .replaceAll('{current}', '$current')
        .replaceAll('{max}', '$max');
  }
}
