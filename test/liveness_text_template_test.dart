import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LivenessTextTemplate.forAttempt', () {
    test('replaces the current attempt and the limit', () {
      expect(
        LivenessTextTemplate.forAttempt(
          'Intento {current} de {max}',
          current: 2,
          max: 3,
        ),
        'Intento 2 de 3',
      );
    });

    test('keeps text without placeholders untouched', () {
      expect(
        LivenessTextTemplate.forAttempt(
          'Te perdimos',
          current: 1,
          max: 3,
        ),
        'Te perdimos',
      );
    });

    test('replaces every occurrence', () {
      expect(
        LivenessTextTemplate.forAttempt(
          '{current}/{max} y {current}',
          current: 3,
          max: 3,
        ),
        '3/3 y 3',
      );
    });
  });

  group('LivenessTextTemplate.forAttempts', () {
    test('replaces the attempt limit', () {
      expect(
        LivenessTextTemplate.forAttempts('Fallo {attempts} veces.', 3),
        'Fallo 3 veces.',
      );
    });
  });

  group('retry texts in the config', () {
    test('every reason has a message and the buttons are defined', () {
      final config = LivenessDetectionConfig();

      expect(config.gestureFailedMessageText, isNotEmpty);
      expect(config.faceLostMessageText, isNotEmpty);
      expect(config.attemptTimeoutMessageText, isNotEmpty);
      expect(config.lastAttemptHintText, isNotEmpty);
      expect(config.retryContinueText, isNotEmpty);
      expect(config.retryCancelText, isNotEmpty);
      expect(config.attemptCounterText, contains('{current}'));
      expect(config.retryDialogTitleText, contains('{max}'));
    });

    test('accepts localized texts from the caller', () {
      final config = LivenessDetectionConfig(
        attemptCounterText: 'Intento {current} de {max}',
        retryDialogTitleText: 'Intento {current} de {max}',
        gestureFailedMessageText: 'No se completo el gesto.',
        faceLostMessageText: 'Te perdimos.',
        attemptTimeoutMessageText: 'Se agoto el tiempo.',
        lastAttemptHintText: 'Ultimo intento.',
        retryContinueText: 'Continuar',
        retryCancelText: 'Cancelar',
      );

      expect(
        LivenessTextTemplate.forAttempt(
          config.attemptCounterText,
          current: 1,
          max: 3,
        ),
        'Intento 1 de 3',
      );
      expect(config.retryContinueText, 'Continuar');
      expect(config.retryCancelText, 'Cancelar');
    });
  });
}
