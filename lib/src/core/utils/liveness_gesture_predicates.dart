import 'package:collection/collection.dart';
import 'package:flutter_liveness_detection_randomized_plugin/index.dart';

/// Metricas de un rostro que deciden los gestos. Se arman desde un [Face] de
/// ML Kit o desde una linea de [LivenessTrace], para que los tests usen los
/// mismos predicados que la vista.
class LivenessFaceMetrics {
  const LivenessFaceMetrics({
    this.yaw,
    this.pitch,
    this.smile,
    this.leftEye,
    this.rightEye,
  });

  factory LivenessFaceMetrics.fromFace(Face face) => LivenessFaceMetrics(
    yaw: face.headEulerAngleY,
    pitch: face.headEulerAngleX,
    smile: face.smilingProbability,
    leftEye: face.leftEyeOpenProbability,
    rightEye: face.rightEyeOpenProbability,
  );

  /// Desde un frame de [LivenessTrace.parse]. Devuelve `null` si el frame no
  /// tiene rostro.
  static LivenessFaceMetrics? fromTrace(Map<String, dynamic> frame) {
    if (frame['face'] != true) return null;
    double? read(String key) => (frame[key] as num?)?.toDouble();
    return LivenessFaceMetrics(
      yaw: read('yaw'),
      pitch: read('pitch'),
      smile: read('smile'),
      leftEye: read('leo'),
      rightEye: read('reo'),
    );
  }

  /// `headEulerAngleY`.
  final double? yaw;

  /// `headEulerAngleX`.
  final double? pitch;

  final double? smile;
  final double? leftEye;
  final double? rightEye;
}

/// Decide si un frame cumple cada gesto. Concentra los umbrales que antes
/// vivian en cada handler de la vista; completar un gesto y detectar un gesto
/// distinto usan exactamente estas reglas.
class LivenessGesturePredicates {
  const LivenessGesturePredicates({
    required this.isIOS,
    this.blinkLeftEyeMax = 0.25,
    this.blinkRightEyeMax = 0.25,
    this.smileMin = 0.65,
    this.lookUpPitchMin = 20,
    this.lookDownPitchMax = -15,
    this.sideTurnYawMin = 18,
    this.forwardAlignmentMax = 15,
  });

  /// Resuelve los umbrales igual que la vista: desde la configuracion de
  /// umbrales del plugin, con los mismos valores por defecto.
  factory LivenessGesturePredicates.fromThresholds(
    List<LivenessDetectionThreshold> thresholds, {
    required bool isIOS,
  }) {
    final blink =
        thresholds.firstWhereOrNull((t) => t is LivenessThresholdBlink)
            as LivenessThresholdBlink?;
    final smile =
        thresholds.firstWhereOrNull((t) => t is LivenessThresholdSmile)
            as LivenessThresholdSmile?;
    final head =
        thresholds.firstWhereOrNull((t) => t is LivenessThresholdHead)
            as LivenessThresholdHead?;
    final double rotationAngle = head?.rotationAngle ?? 45.0;

    return LivenessGesturePredicates(
      isIOS: isIOS,
      blinkLeftEyeMax: blink?.leftEyeProbability ?? 0.25,
      blinkRightEyeMax: blink?.rightEyeProbability ?? 0.25,
      smileMin: smile?.probability ?? 0.65,
      lookUpPitchMin: head?.rotationAngle ?? 20,
      lookDownPitchMax: head?.rotationAngle ?? -15,
      sideTurnYawMin: min(20.0, max(14.0, rotationAngle / 2.5)),
      forwardAlignmentMax: min(15.0, max(8.0, rotationAngle / 3)),
    );
  }

  /// El signo del yaw lateral se invierte en iOS.
  final bool isIOS;
  final double blinkLeftEyeMax;
  final double blinkRightEyeMax;
  final double smileMin;
  final double lookUpPitchMin;
  final double lookDownPitchMax;
  final double sideTurnYawMin;

  /// Desvio maximo de yaw y pitch para considerar el rostro de frente.
  final double forwardAlignmentMax;

  /// Si el frame cumple el gesto. Para [LivenessDetectionStep.lookForward]
  /// solo evalua la alineacion; el sostenimiento lo controla la vista.
  bool isPerformed(LivenessDetectionStep step, LivenessFaceMetrics face) {
    switch (step) {
      case LivenessDetectionStep.blink:
        return (face.leftEye ?? 1.0) < blinkLeftEyeMax &&
            (face.rightEye ?? 1.0) < blinkRightEyeMax;
      case LivenessDetectionStep.lookUp:
        return (face.pitch ?? 0) > lookUpPitchMin;
      case LivenessDetectionStep.lookDown:
        return (face.pitch ?? 0) < lookDownPitchMax;
      case LivenessDetectionStep.lookLeft:
      case LivenessDetectionStep.lookRight:
        return LivenessFaceOrientationHelper.isHeadTurnedForStep(
          step: step,
          headEulerAngleY: face.yaw,
          minYawThreshold: sideTurnYawMin,
          isIOS: isIOS,
        );
      case LivenessDetectionStep.smile:
        return (face.smile ?? 0) > smileMin;
      case LivenessDetectionStep.lookForward:
        return isFacingForward(face);
    }
  }

  bool isFacingForward(LivenessFaceMetrics face) =>
      LivenessFaceOrientationHelper.isFacingForward(
        headEulerAngleX: face.pitch,
        headEulerAngleY: face.yaw,
        maxPitch: forwardAlignmentMax,
        maxYaw: forwardAlignmentMax,
      );

  /// Pose neutra: de frente y sin sonrisa.
  bool isNeutral(LivenessFaceMetrics face) =>
      isFacingForward(face) && !isPerformed(LivenessDetectionStep.smile, face);
}
