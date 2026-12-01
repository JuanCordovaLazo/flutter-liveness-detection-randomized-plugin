import 'package:equatable/equatable.dart';

/// Motivo por el que un intento de verificación no terminó con una foto.
enum LivenessDetectionFailure {
  /// El usuario salió de la pantalla antes de completar el ciclo.
  cancelled,

  /// Un gesto no se resolvió dentro de su ventana.
  gestureTimeout,

  /// Se agotó el presupuesto total del intento.
  backstopExpired,

  /// Hay un bloqueo local activo y no se abrió la cámara.
  blocked,
}

/// Resultado de un intento de verificación facial.
///
/// Distingue un intento completado de uno cancelado, de un ciclo fallido y de
/// un intento rechazado por bloqueo, para que el llamador no tenga que tratar
/// todos los casos vacíos como equivalentes.
class LivenessDetectionResult extends Equatable {
  const LivenessDetectionResult._({
    this.imagePath,
    this.failure,
    this.remainingCooldown = Duration.zero,
  });

  const LivenessDetectionResult.completed(String imagePath)
    : this._(imagePath: imagePath);

  const LivenessDetectionResult.failed(LivenessDetectionFailure failure)
    : this._(failure: failure);

  const LivenessDetectionResult.blocked(Duration remaining)
    : this._(
        failure: LivenessDetectionFailure.blocked,
        remainingCooldown: remaining,
      );

  final String? imagePath;
  final LivenessDetectionFailure? failure;
  final Duration remainingCooldown;

  bool get isCompleted => imagePath != null;
  bool get isBlocked => failure == LivenessDetectionFailure.blocked;
  bool get isCancelled => failure == LivenessDetectionFailure.cancelled;

  @override
  List<Object?> get props => [imagePath, failure, remainingCooldown];
}
