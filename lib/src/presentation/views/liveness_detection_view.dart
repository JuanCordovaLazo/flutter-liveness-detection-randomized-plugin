// ignore_for_file: depend_on_referenced_packages
import 'package:flutter_liveness_detection_randomized_plugin/index.dart';
import 'package:flutter_liveness_detection_randomized_plugin/src/core/constants/liveness_detection_step_constant.dart';
import 'package:flutter_liveness_detection_randomized_plugin/src/core/utils/liveness_image_resizer.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

List<CameraDescription> availableCams = [];

class _ImageCompressionRequest {
  final Uint8List bytes;
  final int quality;
  final int? maxWidth;
  final int? maxHeight;

  const _ImageCompressionRequest({
    required this.bytes,
    required this.quality,
    this.maxWidth,
    this.maxHeight,
  });
}

Future<List<int>?> _encodeCompressedJpg(
  _ImageCompressionRequest request,
) async {
  final img.Image? originalImage = img.decodeImage(request.bytes);
  if (originalImage == null) {
    return null;
  }

  final img.Image resizedImage = resizeImageIfNeeded(
    image: originalImage,
    maxWidth: request.maxWidth,
    maxHeight: request.maxHeight,
  );

  return img.encodeJpg(resizedImage, quality: request.quality);
}

class LivenessDetectionView extends StatefulWidget {
  final LivenessDetectionConfig config;

  const LivenessDetectionView({super.key, required this.config});

  @override
  State<LivenessDetectionView> createState() => _LivenessDetectionScreenState();
}

class _LivenessDetectionScreenState extends State<LivenessDetectionView> {
  // Camera related variables
  CameraController? _cameraController;
  int _cameraIndex = 0;
  bool _isBusy = false;
  bool _isTakingPicture = false;
  Timer? _backstopTimer;
  Timer? _gestureTimer;
  DateTime? _backstopDeadline;

  // Detection state variables
  late bool _isInfoStepCompleted;
  bool _isProcessingStep = false;
  bool _faceDetectedState = false;
  bool _isFinishing = false;
  List<LivenessDetectionStepItem> _shuffledSteps = [];
  DateTime? _lookForwardHoldStartedAt;
  XFile? _capturedChallengeImage;
  int _faceLossFrameCount = 0;
  int _lastGestureIndex = 0;
  bool _faceDetectedInCurrentWindow = false;
  bool _isDisposed = false;
  bool _isPromptOpen = false;
  bool _faceLossPrompted = false;
  bool _faceDetectedInAttempt = false;
  int _failedAttempts = 0;
  DateTime? _lastFrameProcessedAt;

  // Brightness Screen
  Future<void> setApplicationBrightness(double brightness) async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(
        brightness,
      );
    } catch (e) {
      throw 'Failed to set application brightness';
    }
  }

  Future<void> resetApplicationBrightness() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (e) {
      throw 'Failed to reset application brightness';
    }
  }

  // Steps related variables
  late final List<LivenessDetectionStepItem> steps;
  final GlobalKey<LivenessDetectionStepOverlayWidgetState> _stepsKey =
      GlobalKey<LivenessDetectionStepOverlayWidgetState>();

  Future<XFile?> _compressImage(XFile originalFile) async {
    final int quality = widget.config.imageQuality;
    final int? maxWidth = widget.config.maxWidth;
    final int? maxHeight = widget.config.maxHeight;

    if (!shouldPostProcessCapturedImage(
      quality: quality,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    )) {
      return originalFile;
    }

    try {
      final bytes = await originalFile.readAsBytes();

      final tempDir = await getTemporaryDirectory();
      final String targetPath =
          '${tempDir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg';

      final compressedBytes = await compute(
        _encodeCompressedJpg,
        _ImageCompressionRequest(
          bytes: Uint8List.fromList(bytes),
          quality: quality,
          maxWidth: maxWidth,
          maxHeight: maxHeight,
        ),
      );

      if (compressedBytes == null) {
        return originalFile;
      }

      final File compressedFile = await File(
        targetPath,
      ).writeAsBytes(compressedBytes);

      return XFile(compressedFile.path);
    } catch (e) {
      debugPrint("Error compressing image: $e");
      return originalFile;
    }
  }

  @override
  void initState() {
    _preInitCallBack();
    super.initState();
    if (widget.config.enableCooldownOnFailure) {
      LivenessCooldownService.instance.configure(
        maxFailedAttempts: widget.config.maxFailedAttempts,
        cooldownMinutes: widget.config.cooldownMinutes,
      );
      LivenessCooldownService.instance.initializeCooldownTimer();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _postFrameCallBack());
  }

  @override
  void dispose() {
    _isDisposed = true;
    _backstopTimer?.cancel();
    _backstopTimer = null;
    _gestureTimer?.cancel();
    _gestureTimer = null;
    _stopCameraSafely();

    if (widget.config.isEnableMaxBrightness) {
      resetApplicationBrightness();
    }
    super.dispose();
  }

  /// Detiene el image stream y espera el frame en vuelo antes de liberar la
  /// camara. Desmontar la vista con el stream vivo hacia caer el proceso con un
  /// SIGSEGV en el hilo nativo CameraBackground.
  Future<void> _stopCameraSafely() async {
    final controller = _cameraController;
    if (controller == null) return;

    // El preview tiene que salir del arbol ANTES de liberar el controlador: si
    // se reconstruye contra uno ya liberado, CameraPreview lanza
    // CameraException("Disposed CameraController") y la pantalla queda en error.
    if (mounted && !_isDisposed) {
      setState(() => _cameraController = null);
      await WidgetsBinding.instance.endOfFrame;
    } else {
      _cameraController = null;
    }

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      debugPrint('Error stopping image stream: $e');
    }

    var waited = 0;
    while (_isBusy && waited < 40) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      waited++;
    }

    // Margen para que el hilo nativo drene los buffers antes de cerrar: cerrar
    // con frames recien entregados provoca un SIGSEGV intermitente.
    await Future<void>.delayed(const Duration(milliseconds: 300));

    try {
      await controller.dispose();
    } catch (e) {
      debugPrint('Error disposing camera: $e');
    }
  }

  void _preInitCallBack() {
    _isInfoStepCompleted = !widget.config.startWithInfoScreen;
    _capturedChallengeImage = null;

    // Initialize and shuffle steps fresh each time
    _initializeShuffledSteps();

    if (widget.config.isEnableMaxBrightness) {
      setApplicationBrightness(1.0);
    }
  }

  void _postFrameCallBack() async {
    availableCams = await availableCameras();
    if (availableCams.any(
      (element) =>
          element.lensDirection == CameraLensDirection.front &&
          element.sensorOrientation == 90,
    )) {
      _cameraIndex = availableCams.indexOf(
        availableCams.firstWhere(
          (element) =>
              element.lensDirection == CameraLensDirection.front &&
              element.sensorOrientation == 90,
        ),
      );
    } else {
      _cameraIndex = availableCams.indexOf(
        availableCams.firstWhere(
          (element) => element.lensDirection == CameraLensDirection.front,
        ),
      );
    }
    if (!widget.config.startWithInfoScreen) {
      _startLiveFeed();
    }

    // Steps are shuffled fresh in _preInitCallBack
  }

  void _startLiveFeed() async {
    unawaited(_loadAttemptState());
    final camera = availableCams[_cameraIndex];
    _cameraController = CameraController(
      camera,
      widget.config.cameraResolution,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    _cameraController?.initialize().then((_) {
      if (!mounted) return;
      _cameraController?.startImageStream(_processCameraImage);
      setState(() {});
      // La ventana del primer gesto arranca con el preview en vivo: el tiempo
      // de inicializacion de la camara no debe consumirla.
      _startBackstopTimer();
      _armGestureTimer();
    }).catchError((Object e) {
      debugPrint('Error initializing camera: $e');
      if (!mounted) return;
      _onDetectionCompleted(
        failure: LivenessDetectionFailure.backstopExpired,
      );
    });
  }

  /// Presupuesto total del intento: una ventana por gesto más un margen.
  Duration get _cycleBudget {
    return LivenessCycleTiming.backstop(
      stepCount: _getStepsToUse().length,
      secondsPerGesture: widget.config.secondsPerGesture,
    );
  }

  /// Arma el backstop. Con `reset` empieza un presupuesto nuevo; sin `reset`
  /// conserva el tiempo que le reste, para que un reinicio sin cobro no
  /// devuelva el ciclo a un intento sin limite.
  void _startBackstopTimer({bool reset = true}) {
    _backstopTimer?.cancel();
    if (reset || _backstopDeadline == null) {
      _backstopDeadline = DateTime.now().add(_cycleBudget);
    }

    final remaining = _backstopDeadline!.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _backstopTimer = Timer(Duration.zero, _onBackstopExpired);
      return;
    }
    _backstopTimer = Timer(remaining, _onBackstopExpired);
  }

  /// Rearma la ventana del gesto vigente. Se cancela y se vuelve a armar cada
  /// vez que el gesto actual cambia.
  void _armGestureTimer() {
    _gestureTimer?.cancel();
    _faceDetectedInCurrentWindow = false;
    _gestureTimer = Timer(
      LivenessCycleTiming.gestureWindow(widget.config.secondsPerGesture),
      _onGestureTimeout,
    );
  }

  /// Un gesto que no se resuelve dentro de su ventana cuenta como intento
  /// fallido. Si nunca hubo rostro en la ventana, el motorizado no pudo
  /// intentar el gesto: no se cobra intento. En ambos casos el reinicio se
  /// anuncia y el motorizado decide si continua.
  Future<void> _onGestureTimeout() async {
    if (!mounted || _isFinishing || _isPromptOpen) return;

    if (!_faceDetectedInCurrentWindow) {
      await _promptRetry(reason: _RetryReason.faceLost, charged: false);
      return;
    }

    if (!widget.config.enableCooldownOnFailure) {
      await _promptRetry(reason: _RetryReason.gestureFailed, charged: false);
      return;
    }

    final state = await LivenessCooldownService.instance
        .recordFailedAttempt();
    if (!mounted || _isFinishing) return;
    _failedAttempts = state.failedAttempts;

    if (state.isInCooldown) {
      _onDetectionCompleted(
        failure: LivenessDetectionFailure.blocked,
        remainingCooldown: state.remainingCooldownTime,
      );
      return;
    }

    await _promptRetry(reason: _RetryReason.gestureFailed, charged: true);
  }

  /// El backstop acota los reinicios que no consumen intento (pérdida de
  /// rostro) para que un ciclo no pueda prolongarse indefinidamente. Si nunca
  /// hubo rostro en el intento, no se cobra.
  Future<void> _onBackstopExpired() async {
    if (!mounted || _isFinishing || _isPromptOpen) return;

    if (!_faceDetectedInAttempt) {
      await _promptRetry(reason: _RetryReason.faceLost, charged: false);
      return;
    }

    if (!widget.config.enableCooldownOnFailure) {
      await _promptRetry(reason: _RetryReason.attemptTimeout, charged: false);
      return;
    }

    final state = await LivenessCooldownService.instance
        .recordFailedAttempt();
    if (!mounted || _isFinishing) return;
    _failedAttempts = state.failedAttempts;

    if (state.isInCooldown) {
      _onDetectionCompleted(
        failure: LivenessDetectionFailure.blocked,
        remainingCooldown: state.remainingCooldownTime,
      );
      return;
    }

    await _promptRetry(reason: _RetryReason.attemptTimeout, charged: true);
  }

  int get _attemptLimit => widget.config.maxFailedAttempts;

  int get _currentAttempt => (_failedAttempts + 1).clamp(1, _attemptLimit);

  int get _remainingAttempts => _attemptLimit - _failedAttempts;

  String get _attemptLabel => LivenessTextTemplate.forAttempt(
    widget.config.attemptCounterText,
    current: _currentAttempt,
    max: _attemptLimit,
  );

  String _messageFor(_RetryReason reason) {
    switch (reason) {
      case _RetryReason.gestureFailed:
        return widget.config.gestureFailedMessageText;
      case _RetryReason.faceLost:
        return widget.config.faceLostMessageText;
      case _RetryReason.attemptTimeout:
        return widget.config.attemptTimeoutMessageText;
    }
  }

  /// Detiene los relojes, explica por que se reinicia el ciclo y espera la
  /// decision del motorizado. Nada corre mientras el aviso esta abierto.
  Future<void> _promptRetry({
    required _RetryReason reason,
    required bool charged,
  }) async {
    if (!mounted || _isFinishing || _isPromptOpen) return;

    _isPromptOpen = true;
    _gestureTimer?.cancel();
    _gestureTimer = null;
    _backstopTimer?.cancel();
    _backstopTimer = null;

    final current = _currentAttempt;
    final isLast = _remainingAttempts <= 1;

    bool? proceed;
    try {
      proceed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            LivenessTextTemplate.forAttempt(
              widget.config.retryDialogTitleText,
              current: current,
              max: _attemptLimit,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_messageFor(reason)),
              if (isLast) ...[
                const SizedBox(height: 12),
                Text(
                  widget.config.lastAttemptHintText,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(widget.config.retryCancelText),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(widget.config.retryContinueText),
            ),
          ],
        ),
      );
    } finally {
      _isPromptOpen = false;
    }

    if (!mounted || _isFinishing) return;

    if (proceed == true) {
      _restartCycle(resetsBackstop: charged);
    } else {
      _onDetectionCompleted(failure: LivenessDetectionFailure.cancelled);
    }
  }

  Future<void> _loadAttemptState() async {
    final state = await LivenessCooldownService.instance.getCooldownState();
    if (!mounted) return;
    setState(() => _failedAttempts = state.failedAttempts);
  }

  Future<void> _processCameraImage(CameraImage cameraImage) async {
    if (_isDisposed || _isBusy || _isPromptOpen || !_shouldProcessNextFrame()) {
      return;
    }

    final camera = availableCams[_cameraIndex];
    final imageRotation = InputImageRotationValue.fromRawValue(
      camera.sensorOrientation,
    );
    if (imageRotation == null) return;

    InputImage? inputImage;

    if (Platform.isAndroid) {
      if (cameraImage.format.group == ImageFormatGroup.nv21) {
        inputImage = InputImage.fromBytes(
          bytes: cameraImage.planes[0].bytes,
          metadata: InputImageMetadata(
            size: Size(
              cameraImage.width.toDouble(),
              cameraImage.height.toDouble(),
            ),
            rotation: imageRotation,
            format: InputImageFormat.nv21,
            bytesPerRow: cameraImage.planes[0].bytesPerRow,
          ),
        );
      }
    } else if (Platform.isIOS) {
      if (cameraImage.format.group == ImageFormatGroup.bgra8888) {
        inputImage = InputImage.fromBytes(
          bytes: cameraImage.planes[0].bytes,
          metadata: InputImageMetadata(
            size: Size(
              cameraImage.width.toDouble(),
              cameraImage.height.toDouble(),
            ),
            rotation: imageRotation,
            format: InputImageFormat.bgra8888,
            bytesPerRow: cameraImage.planes[0].bytesPerRow,
          ),
        );
      }
    }

    if (inputImage != null) {
      _lastFrameProcessedAt = DateTime.now();
      _processImage(inputImage);
    }
  }

  bool _shouldProcessNextFrame() {
    final DateTime now = DateTime.now();
    if (_lastFrameProcessedAt == null) {
      return true;
    }

    return now.difference(_lastFrameProcessedAt!) >=
        widget.config.frameProcessingInterval;
  }

  Future<void> _processImage(InputImage inputImage) async {
    if (_isDisposed || _isBusy || _isPromptOpen) return;
    _isBusy = true;

    final faces = await MachineLearningKitHelper.instance.processInputImage(
      inputImage,
    );

    if (inputImage.metadata?.size != null &&
        inputImage.metadata?.rotation != null) {
      if (faces.isEmpty) {
        _resetLookForwardHold();
        _faceLossFrameCount++;
        final bool shouldReset =
            LivenessFaceOrientationHelper.hasExceededFaceLossGracePeriod(
              faceLossFrameCount: _faceLossFrameCount,
              gracePeriodFrames: widget.config.faceLossGraceFrames,
            );

        if (shouldReset && !_faceLossPrompted) {
          _faceLossPrompted = true;
          _setFaceDetectedState(false);
          unawaited(
            _promptRetry(reason: _RetryReason.faceLost, charged: false),
          );
        }
      } else {
        _faceLossFrameCount = 0;
        _faceLossPrompted = false;
        _faceDetectedInAttempt = true;
        _faceDetectedInCurrentWindow = true;
        _setFaceDetectedState(true);
        final currentIndex = _stepsKey.currentState?.currentIndex ?? 0;
        if (currentIndex != _lastGestureIndex) {
          _lastGestureIndex = currentIndex;
          _armGestureTimer();
          _faceDetectedInCurrentWindow = true;
        }
        List<LivenessDetectionStepItem> currentSteps = _getStepsToUse();
        if (currentIndex < currentSteps.length) {
          _detectFace(face: faces.first, step: currentSteps[currentIndex].step);
        }
      }
    } else {
      _resetLookForwardHold();
      _restartCycle(resetsBackstop: false);
    }

    _isBusy = false;
  }

  void _setFaceDetectedState(bool isDetected) {
    if (_faceDetectedState == isDetected || !mounted) {
      _faceDetectedState = isDetected;
      return;
    }

    setState(() => _faceDetectedState = isDetected);
  }

  void _detectFace({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    if (_isProcessingStep) return;

    debugPrint('Current Step: $step');

    switch (step) {
      case LivenessDetectionStep.blink:
        _resetLookForwardHold();
        await _handlingBlinkStep(face: face, step: step);
        break;

      case LivenessDetectionStep.lookRight:
        _resetLookForwardHold();
        await _handlingTurnRight(face: face, step: step);
        break;

      case LivenessDetectionStep.lookLeft:
        _resetLookForwardHold();
        await _handlingTurnLeft(face: face, step: step);
        break;

      case LivenessDetectionStep.lookUp:
        _resetLookForwardHold();
        await _handlingLookUp(face: face, step: step);
        break;

      case LivenessDetectionStep.lookDown:
        _resetLookForwardHold();
        await _handlingLookDown(face: face, step: step);
        break;

      case LivenessDetectionStep.smile:
        _resetLookForwardHold();
        await _handlingSmile(face: face, step: step);
        break;

      case LivenessDetectionStep.lookForward:
        await _handlingLookForward(face: face, step: step);
        break;
    }
  }

  Future<void> _completeStep({required LivenessDetectionStep step}) async {
    _gestureTimer?.cancel();
    final bool shouldCaptureOnThisStep = _shouldCaptureOnThisStep(step);

    if (shouldCaptureOnThisStep) {
      await _takePicture(continueFlow: true);
    }

    await _stepsKey.currentState?.nextPage();

    _stopProcessing();

    if (!_isLastEffectiveStep(step)) {
      _lastGestureIndex =
          _stepsKey.currentState?.currentIndex ?? _lastGestureIndex;
      _armGestureTimer();
    }
  }

  Future<void> _takePicture({bool continueFlow = false}) async {
    _gestureTimer?.cancel();
    try {
      if (_cameraController == null || _isTakingPicture) return;

      if (mounted) setState(() => _isTakingPicture = true);
      await _cameraController?.stopImageStream();

      final XFile? clickedImage = await _cameraController?.takePicture();
      if (clickedImage == null) {
        if (continueFlow) {
          await _resumeImageStream();
        } else {
          _startLiveFeed();
        }
        if (mounted) setState(() => _isTakingPicture = false);
        return;
      }

      final XFile? finalImage = await _compressImage(clickedImage);

      debugPrint('Final image path: ${finalImage?.path}');

      if (continueFlow) {
        _capturedChallengeImage = finalImage;
        await _resumeImageStream();
        if (mounted) setState(() => _isTakingPicture = false);
        return;
      }

      _onDetectionCompleted(imgToReturn: finalImage);
    } catch (e) {
      debugPrint('Error taking picture: $e');
      if (mounted) setState(() => _isTakingPicture = false);
      if (continueFlow) {
        await _resumeImageStream();
      } else {
        _startLiveFeed();
      }
    }
  }

  Future<void> _resumeImageStream() async {
    if (_cameraController == null) {
      return;
    }

    if (!_cameraController!.value.isInitialized) {
      return;
    }

    if (_cameraController!.value.isStreamingImages) {
      return;
    }

    await _cameraController?.startImageStream(_processCameraImage);
  }

  Future<void> _handleFlowCompleted() async {
    if (_capturedChallengeImage != null) {
      _onDetectionCompleted(imgToReturn: _capturedChallengeImage);
      return;
    }

    await _takePicture();
  }

  void _onDetectionCompleted({
    XFile? imgToReturn,
    LivenessDetectionFailure? failure,
    Duration remainingCooldown = Duration.zero,
  }) async {
    if (_isFinishing) return;
    _isFinishing = true;

    _backstopTimer?.cancel();
    _backstopTimer = null;
    _gestureTimer?.cancel();
    _gestureTimer = null;

    final String? imgPath = imgToReturn?.path;

    final LivenessDetectionResult result;
    if (imgPath != null) {
      result = LivenessDetectionResult.completed(imgPath);
    } else if (failure == LivenessDetectionFailure.blocked) {
      result = LivenessDetectionResult.blocked(remainingCooldown);
    } else {
      result = LivenessDetectionResult.failed(
        failure ?? LivenessDetectionFailure.cancelled,
      );
    }

    if (imgPath != null) {
      final File imageFile = File(imgPath);
      final int fileSizeInBytes = await imageFile.length();
      final double sizeInKb = fileSizeInBytes / 1024;
      debugPrint('Image result size : ${sizeInKb.toStringAsFixed(2)} KB');
    }
    if (widget.config.isEnableSnackBar &&
        failure != LivenessDetectionFailure.cancelled) {
      final snackBar = SnackBar(
        content: Text(
          imgPath != null
              ? 'Verification of liveness detection success!'
              : 'Verification of liveness detection failed, please try again. '
                    '(Exceeds time limit ${_cycleBudget.inSeconds} second.)',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(snackBar);
    }
    await _stopCameraSafely();
    if (!mounted) return;
    Navigator.of(context).pop(result);
  }

  /// Reinicia el ciclo re-barajando el orden de los gestos.
  ///
  /// `resetsBackstop` distingue un intento nuevo (gesto fallido) de un
  /// reinicio que no consume intento (pérdida de rostro), que debe seguir
  /// acotado por el backstop ya vigente.
  void _restartCycle({required bool resetsBackstop}) {
    if (!mounted) return;

    _gestureTimer?.cancel();

    setState(() {
      _initializeShuffledSteps();
      _resetLookForwardHold();
      _capturedChallengeImage = null;
      _faceLossFrameCount = 0;
      _lastGestureIndex = 0;
    });

    _stepsKey.currentState?.reset();

    if (resetsBackstop) {
      _faceDetectedInAttempt = false;
    }
    _startBackstopTimer(reset: resetsBackstop);
    _armGestureTimer();
  }

  void _startProcessing() {
    if (!mounted) return;
    if (mounted) setState(() => _isProcessingStep = true);
  }

  void _stopProcessing() {
    if (!mounted) return;
    if (mounted) setState(() => _isProcessingStep = false);
  }

  /// Initialize and shuffle steps fresh each time
  void _initializeShuffledSteps() {
    _shuffledSteps = LivenessChallengeFlowBuilder.buildSteps(
      config: widget.config,
      defaultSteps: stepLiveness,
    );
  }

  /// Helper method to get the shuffled steps list
  List<LivenessDetectionStepItem> _getStepsToUse() {
    return _shuffledSteps;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.config.isDarkMode ? Colors.black : Colors.white,
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Stack(
      children: [
        _isInfoStepCompleted
            ? _buildDetectionBody()
            : LivenessDetectionTutorialScreen(
                duration: _cycleBudget.inSeconds,
                isDarkMode: widget.config.isDarkMode,
                onStartTap: () {
                  if (mounted) setState(() => _isInfoStepCompleted = true);
                  _startLiveFeed();
                },
              ),
      ],
    );
  }

  Widget _buildDetectionBody() {
    if (_cameraController == null ||
        _cameraController?.value.isInitialized == false) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }

    return Stack(
      children: [
        Container(
          height: MediaQuery.of(context).size.height,
          width: MediaQuery.of(context).size.width,
          color: widget.config.isDarkMode ? Colors.black : Colors.white,
        ),
        LivenessDetectionStepOverlayWidget(
          cameraController: _cameraController,
          duration: widget.config.secondsPerGesture,
          showDurationUiText: widget.config.showDurationUiText,
          isDarkMode: widget.config.isDarkMode,
          isFaceDetected: _faceDetectedState,
          backButtonText: widget.config.backButtonText,
          userFaceFoundText: widget.config.userFaceFoundText,
          userFaceNotFoundText: widget.config.userFaceNotFoundText,
          camera: CameraPreview(_cameraController!),
          attemptLabel: _attemptLabel,
          onBackPressed: () => _onDetectionCompleted(
            failure: LivenessDetectionFailure.cancelled,
          ),
          key: _stepsKey,
          steps: _getStepsToUse(),
          showCurrentStep: widget.config.showCurrentStep,
          completionDelay: _getCompletionDelay(),
          onCompleted: _handleFlowCompleted,
        ),
      ],
    );
  }

  Duration _getCompletionDelay() {
    final LivenessDetectionStep? takePhotoOnChallenge =
        _getEffectiveTakePhotoOnChallenge();
    if (takePhotoOnChallenge == LivenessDetectionStep.lookForward) {
      return Duration.zero;
    }

    return const Duration(milliseconds: 500);
  }

  LivenessDetectionStep? _getEffectiveTakePhotoOnChallenge() {
    return LivenessChallengeFlowBuilder.resolveTakePhotoOnChallenge(
      config: widget.config,
      steps: _getStepsToUse(),
    );
  }

  bool _isLastEffectiveStep(LivenessDetectionStep step) {
    final List<LivenessDetectionStepItem> currentSteps = _getStepsToUse();
    return currentSteps.isNotEmpty && currentSteps.last.step == step;
  }

  bool _shouldCaptureOnThisStep(LivenessDetectionStep step) {
    final LivenessDetectionStep? takePhotoOnChallenge =
        _getEffectiveTakePhotoOnChallenge();
    return takePhotoOnChallenge == step && !_isLastEffectiveStep(step);
  }

  void _resetLookForwardHold() {
    _lookForwardHoldStartedAt = null;
  }

  double _getLookForwardAlignmentThreshold() {
    final headTurnThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdHead)
            as LivenessThresholdHead?;
    final double rotationAngle = headTurnThreshold?.rotationAngle ?? 45.0;

    return min(15.0, max(8.0, rotationAngle / 3));
  }

  double _getSideTurnThreshold() {
    final headTurnThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdHead)
            as LivenessThresholdHead?;
    final double rotationAngle = headTurnThreshold?.rotationAngle ?? 45.0;

    return min(20.0, max(14.0, rotationAngle / 2.5));
  }

  Future<void> _handlingBlinkStep({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final blinkThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdBlink)
            as LivenessThresholdBlink?;

    if ((face.leftEyeOpenProbability ?? 1.0) <
            (blinkThreshold?.leftEyeProbability ?? 0.25) &&
        (face.rightEyeOpenProbability ?? 1.0) <
            (blinkThreshold?.rightEyeProbability ?? 0.25)) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingTurnRight({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final bool isTurnedRight =
        LivenessFaceOrientationHelper.isHeadTurnedForStep(
          step: step,
          headEulerAngleY: face.headEulerAngleY,
          minYawThreshold: _getSideTurnThreshold(),
          isIOS: Platform.isIOS,
        );

    if (isTurnedRight) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingTurnLeft({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final bool isTurnedLeft = LivenessFaceOrientationHelper.isHeadTurnedForStep(
      step: step,
      headEulerAngleY: face.headEulerAngleY,
      minYawThreshold: _getSideTurnThreshold(),
      isIOS: Platform.isIOS,
    );

    if (isTurnedLeft) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingLookUp({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final headTurnThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdHead)
            as LivenessThresholdHead?;
    if ((face.headEulerAngleX ?? 0) >
        (headTurnThreshold?.rotationAngle ?? 20)) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingLookDown({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final headTurnThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdHead)
            as LivenessThresholdHead?;
    if ((face.headEulerAngleX ?? 0) <
        (headTurnThreshold?.rotationAngle ?? -15)) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingSmile({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final smileThreshold =
        FlutterLivenessDetectionRandomizedPlugin.instance.thresholdConfig
                .firstWhereOrNull((p0) => p0 is LivenessThresholdSmile)
            as LivenessThresholdSmile?;

    if ((face.smilingProbability ?? 0) >
        (smileThreshold?.probability ?? 0.65)) {
      _startProcessing();
      await _completeStep(step: step);
    }
  }

  Future<void> _handlingLookForward({
    required Face face,
    required LivenessDetectionStep step,
  }) async {
    final DateTime now = DateTime.now();
    final double alignmentThreshold = _getLookForwardAlignmentThreshold();
    final bool isFacingForward =
        LivenessFaceOrientationHelper.isFaceAlignedForStep(
          step: step,
          face: face,
          maxPitch: alignmentThreshold,
          maxYaw: alignmentThreshold,
        );

    if (!isFacingForward) {
      _resetLookForwardHold();
      return;
    }

    _lookForwardHoldStartedAt ??= now;

    if (!LivenessFaceOrientationHelper.hasSatisfiedLookForwardHold(
      startedAt: _lookForwardHoldStartedAt!,
      now: now,
    )) {
      return;
    }

    _resetLookForwardHold();
    _startProcessing();
    await _completeStep(step: step);
  }
}

/// Motivo por el que el ciclo se reinicia, para elegir el mensaje del aviso.
enum _RetryReason { gestureFailed, faceLost, attemptTimeout }
