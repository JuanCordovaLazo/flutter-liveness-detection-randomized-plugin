import 'package:camera/camera.dart';
import 'package:flutter_liveness_detection_randomized_plugin/src/core/enums/liveness_detection_step.dart';
import 'package:flutter_liveness_detection_randomized_plugin/src/core/utils/liveness_gesture_mismatch_tracker.dart';
import 'package:flutter_liveness_detection_randomized_plugin/src/models/liveness_detection_label_model.dart';

class LivenessDetectionConfig {
  final bool startWithInfoScreen;

  /// Deprecado. El presupuesto del intento se deriva de
  /// `secondsPerGesture * pasos + margen` (ver `LivenessCycleTiming`).
  @Deprecated(
    'The cycle budget is derived from secondsPerGesture and the step count. '
    'This value is ignored.',
  )
  final int? durationLivenessVerify;

  /// Ventana, en segundos, para resolver cada gesto desde que pasa a ser el
  /// gesto vigente.
  final int secondsPerGesture;
  final bool showDurationUiText;
  final bool useCustomizedLabel;
  final LivenessDetectionLabelModel? customizedLabel;
  final bool isEnableMaxBrightness;
  final int imageQuality;
  final int? maxWidth;
  final int? maxHeight;
  final ResolutionPreset cameraResolution;
  final bool enableCooldownOnFailure;
  final int maxFailedAttempts;
  final int cooldownMinutes;
  final bool isEnableSnackBar;
  @Deprecated('Ignored. Use mustShuffle and lastChallenge instead.')
  final bool shuffleListWithSmileLast;
  final LivenessDetectionStep? lastChallenge;
  final LivenessDetectionStep? takePhotoOnChallenge;
  final bool? mustShuffle;
  final bool showCurrentStep;
  final bool isDarkMode;
  final String backButtonText;
  final String userFaceFoundText;
  final String userFaceNotFoundText;

  /// Texto del titulo de la pantalla de bloqueo.
  final String cooldownTitleText;

  /// Mensaje de la pantalla de bloqueo. `{attempts}` se reemplaza por el
  /// limite de intentos configurado.
  final String cooldownMessageText;

  /// Etiqueta del tiempo restante en la pantalla de bloqueo.
  final String cooldownRemainingLabelText;

  /// Texto del boton de la pantalla de bloqueo.
  final String cooldownBackButtonText;

  /// Plantilla del chip de intento. `{current}` y `{max}` se sustituyen.
  final String attemptCounterText;

  /// Titulo del aviso de reintento. `{current}` y `{max}` se sustituyen.
  final String retryDialogTitleText;

  /// Mensaje del aviso cuando el gesto vigente no se completo a tiempo.
  final String gestureFailedMessageText;

  /// Mensaje del aviso cuando el ciclo se reinicia sin consumir intento.
  final String faceLostMessageText;

  /// Mensaje del aviso cuando se detecto un gesto distinto al solicitado.
  final String gestureMismatchMessageText;

  /// Texto que se agrega al aviso cuando no quedan intentos posteriores.
  final String lastAttemptHintText;

  final String retryContinueText;
  final String retryCancelText;
  final int faceLossGraceFrames;
  final Duration frameProcessingInterval;

  /// Frames procesados seguidos en que debe verse un gesto, tanto para
  /// completar el solicitado como para cobrar uno distinto (el parpadeo se
  /// completa siempre en uno). Minimo
  /// [LivenessGestureMismatchTracker.minConsecutiveFrames]: un valor menor se
  /// eleva a ese minimo. Subirlo exige sostener mas los gestos; en un
  /// dispositivo que procesa un frame cada 250 ms, 2 frames son ~250-500 ms.
  final int gestureConsecutiveFrames;

  LivenessDetectionConfig({
    this.startWithInfoScreen = false,
    @Deprecated(
      'The cycle budget is derived from secondsPerGesture and the step count. '
      'This value is ignored.',
    )
    this.durationLivenessVerify = 45,
    this.secondsPerGesture = 5,
    this.showDurationUiText = false,
    this.useCustomizedLabel = false,
    this.customizedLabel,
    this.isEnableMaxBrightness = true,
    this.imageQuality = 100,
    this.maxWidth,
    this.maxHeight,
    this.cameraResolution = ResolutionPreset.high,
    this.enableCooldownOnFailure = true,
    this.maxFailedAttempts = 3,
    this.cooldownMinutes = 10,
    this.isEnableSnackBar = true,
    @Deprecated('Ignored. Use mustShuffle and lastChallenge instead.')
    this.shuffleListWithSmileLast = false,
    this.lastChallenge,
    this.takePhotoOnChallenge,
    this.mustShuffle,
    this.showCurrentStep = false,
    this.isDarkMode = true,
    this.backButtonText = 'Back',
    this.userFaceFoundText = 'User Face Found',
    this.userFaceNotFoundText = 'User Face Not Found...',
    this.cooldownTitleText = 'Too Many Failed Attempts',
    this.cooldownMessageText =
        'You have failed liveness verification {attempts} times.\n'
        'Please wait before trying again.',
    this.cooldownRemainingLabelText = 'Remaining Wait Time',
    this.cooldownBackButtonText = 'Back',
    this.attemptCounterText = 'Attempt {current} of {max}',
    this.retryDialogTitleText = 'Attempt {current} of {max}',
    this.gestureFailedMessageText =
        'The gesture was not completed in time. '
        'Make sure your face is well framed and well lit.',
    this.faceLostMessageText =
        'We lost your face. Keep it inside the frame and try again.',
    this.gestureMismatchMessageText =
        'A gesture other than the requested one was detected. '
        'Perform only the gesture shown.',
    this.lastAttemptHintText = 'This is your last attempt.',
    this.retryContinueText = 'Continue',
    this.retryCancelText = 'Cancel',
    this.faceLossGraceFrames = 3,
    this.frameProcessingInterval = const Duration(milliseconds: 100),
    this.gestureConsecutiveFrames =
        LivenessGestureMismatchTracker.defaultConsecutiveFrames,
  }) : assert(
         !useCustomizedLabel || customizedLabel != null,
         'customizedLabel must not be null when useCustomizedLabel is true',
       ),
       assert(
         maxWidth == null || maxWidth > 0,
         'maxWidth must be greater than 0',
       ),
       assert(
         maxHeight == null || maxHeight > 0,
         'maxHeight must be greater than 0',
       ),
       assert(
         secondsPerGesture > 0,
         'secondsPerGesture must be greater than 0',
       ),
       assert(
         gestureConsecutiveFrames >=
             LivenessGestureMismatchTracker.minConsecutiveFrames,
         'gestureConsecutiveFrames must be at least '
         '${LivenessGestureMismatchTracker.minConsecutiveFrames}',
       );

  /// [gestureConsecutiveFrames] con el minimo aplicado. Los `assert` no corren
  /// en release: este es el valor que usa la vista.
  int get effectiveGestureConsecutiveFrames =>
      gestureConsecutiveFrames <
          LivenessGestureMismatchTracker.minConsecutiveFrames
      ? LivenessGestureMismatchTracker.minConsecutiveFrames
      : gestureConsecutiveFrames;
}
