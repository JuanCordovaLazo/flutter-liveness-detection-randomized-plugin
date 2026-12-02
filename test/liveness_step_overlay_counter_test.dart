import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<LivenessDetectionStepItem> buildSteps() => [
    LivenessDetectionStepItem(
      step: LivenessDetectionStep.blink,
      title: 'blink',
    ),
    LivenessDetectionStepItem(
      step: LivenessDetectionStep.lookLeft,
      title: 'left',
    ),
    LivenessDetectionStepItem(
      step: LivenessDetectionStep.lookForward,
      title: 'forward',
    ),
  ];

  Future<LivenessDetectionStepOverlayWidgetState> pumpOverlay(
    WidgetTester tester, {
    required Duration duration,
    String? attemptLabel,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LivenessDetectionStepOverlayWidget(
            steps: buildSteps(),
            onCompleted: () {},
            camera: const SizedBox(width: 10, height: 10),
            cameraController: null,
            isFaceDetected: true,
            showCurrentStep: true,
            showDurationUiText: true,
            duration: duration.inSeconds,
            attemptLabel: attemptLabel,
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.state<LivenessDetectionStepOverlayWidgetState>(
      find.byType(LivenessDetectionStepOverlayWidget),
    );
  }

  group('step overlay counter', () {
    testWidgets('shows the first step as 1 of N', (tester) async {
      await pumpOverlay(tester, duration: const Duration(seconds: 5));

      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('0/3'), findsNothing);
    });

    testWidgets('advances the counter with each completed step', (tester) async {
      final state = await pumpOverlay(
        tester,
        duration: const Duration(seconds: 5),
      );

      final advance = state.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await advance;

      expect(find.text('2/3'), findsOneWidget);
    });

    testWidgets('countdown reflects the per-gesture window, not the cycle', (
      tester,
    ) async {
      await pumpOverlay(tester, duration: const Duration(seconds: 5));

      expect(find.text('00:05'), findsOneWidget);
    });

    testWidgets('countdown restarts when the gesture advances', (tester) async {
      final state = await pumpOverlay(
        tester,
        duration: const Duration(seconds: 5),
      );

      // Consume part of the first window.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('00:02'), findsOneWidget);

      final advance = state.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await advance;

      // The new gesture gets a full window again.
      expect(find.text('00:05'), findsOneWidget);
    });

    testWidgets('shows the attempt label when provided', (tester) async {
      await pumpOverlay(
        tester,
        duration: const Duration(seconds: 5),
        attemptLabel: 'Intento 1 de 3',
      );

      expect(find.text('Intento 1 de 3'), findsOneWidget);
    });

    testWidgets('hides the attempt label when absent', (tester) async {
      await pumpOverlay(tester, duration: const Duration(seconds: 5));

      expect(find.textContaining('Intento'), findsNothing);
    });

    testWidgets('reset restores the first step and a full window', (
      tester,
    ) async {
      final state = await pumpOverlay(
        tester,
        duration: const Duration(seconds: 5),
      );

      final advance = state.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await advance;
      expect(find.text('2/3'), findsOneWidget);

      state.reset();
      await tester.pump();

      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('00:05'), findsOneWidget);
    });
  });
}
