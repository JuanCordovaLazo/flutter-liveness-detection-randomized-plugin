import 'package:flutter_liveness_detection_randomized_plugin/index.dart';

class FlutterLivenessDetectionRandomizedPlugin {
  FlutterLivenessDetectionRandomizedPlugin._privateConstructor();
  static final FlutterLivenessDetectionRandomizedPlugin instance =
      FlutterLivenessDetectionRandomizedPlugin._privateConstructor();
  final List<LivenessDetectionThreshold> _thresholds = [];

  List<LivenessDetectionThreshold> get thresholdConfig {
    return _thresholds;
  }

  /// Ejecuta un intento de verificación facial.
  ///
  /// El conteo de intentos fallidos ocurre dentro de la vista, en el momento en
  /// que un gesto falla; acá sólo se resetea el contador cuando el intento
  /// termina con foto. Un intento cancelado no consume intento.
  Future<LivenessDetectionResult> livenessDetection({
    required BuildContext context,
    required LivenessDetectionConfig config,
  }) async {
    if (config.enableCooldownOnFailure) {
      LivenessCooldownService.instance.configure(
        maxFailedAttempts: config.maxFailedAttempts,
        cooldownMinutes: config.cooldownMinutes,
      );
      final cooldownState = await LivenessCooldownService.instance
          .getCooldownState();
      if (cooldownState.isInCooldown) {
        if (context.mounted) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => LivenessCooldownWidget(
                cooldownState: cooldownState,
                isDarkMode: config.isDarkMode,
                maxFailedAttempts: config.maxFailedAttempts,
                titleText: config.cooldownTitleText,
                messageText: config.cooldownMessageText,
                remainingLabelText: config.cooldownRemainingLabelText,
                backButtonText: config.cooldownBackButtonText,
              ),
            ),
          );
        }
        return LivenessDetectionResult.blocked(
          cooldownState.remainingCooldownTime,
        );
      }
    }

    if (!context.mounted) {
      return const LivenessDetectionResult.failed(
        LivenessDetectionFailure.cancelled,
      );
    }

    final result = await Navigator.of(context).push<LivenessDetectionResult>(
      MaterialPageRoute<LivenessDetectionResult>(
        builder: (context) => LivenessDetectionView(config: config),
      ),
    );

    if (config.enableCooldownOnFailure && result?.isCompleted == true) {
      await LivenessCooldownService.instance.recordSuccessfulAttempt();
    }

    return result ??
        const LivenessDetectionResult.failed(
          LivenessDetectionFailure.cancelled,
        );
  }

  Future<String?> getPlatformVersion() {
    return FlutterLivenessDetectionRandomizedPluginPlatform.instance
        .getPlatformVersion();
  }
}
