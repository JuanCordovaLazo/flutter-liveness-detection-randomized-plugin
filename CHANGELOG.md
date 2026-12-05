# 1.9.0 🚀

## Breaking Changes

- A requested head turn, look up or down, or smile now completes only when it is seen in as many consecutive processed frames as a different gesture needs to be charged. A blink still completes in one frame and facing forward keeps its hold time. On slow devices (~250 ms per frame) an accelerated gesture reel showed each pose for a single frame, enough to complete under 1.8.0 but not to be charged
- Exclusions of completed gestures add up within a cycle and are released only after a neutral pose held for the same number of frames

## Improvements

- New `gestureConsecutiveFrames` in `LivenessDetectionConfig` (default 2, minimum 2). One value governs both completing and charging, so the two can never drift apart; values below 2 assert in debug and are raised to 2 in release
- Recorded traces of the attack on a second phone and more cycles of a real person on a physical device are added as test fixtures

---

# 1.8.0 🚀

## Breaking Changes

- Performing an enabled gesture other than the requested one now fails the cycle and consumes an attempt (`gestureMismatch`). A looping video that shows every gesture used to pass any shuffled order, because only the requested gesture was ever checked
- The different gesture uses the same thresholds that complete each gesture, and a frame that meets the requested gesture is never a mismatch
- Safeguards for a real person: blinking and facing forward never count; every gesture completed in the cycle is excused until the face holds a neutral pose for 2 frames; a different gesture must be seen in 2 consecutive processed frames

## Improvements

- New `gestureMismatchMessageText` in `LivenessDetectionConfig` for the retry prompt shown on a mismatch
- Gesture checks are pure functions (`LivenessGesturePredicates`, `LivenessGestureMismatchTracker`) tested against recorded ML Kit traces of the attack and of a real person
- In debug builds the view logs one `LIVENESS_TRACE` line per processed frame, so traces can be captured with `adb logcat`
- The example app adds a scenario that mirrors a production challenge configuration

---

# 1.7.0 🚀

## Breaking Changes

- The whole-attempt budget (the internal backstop that ended a cycle after `steps x window + margin`) is removed, together with `attemptTimeoutMessageText` and the `attemptTimeout` failure reason. It only existed to bound restarts that did not consume an attempt, and once every failure charges one, the per-gesture window always expires first, so it could never fire
- `LivenessCycleTiming.backstop` is renamed to `estimatedDuration` and is now only a UI estimate
- `LivenessDetectionFailure.backstopExpired` is replaced by `cameraUnavailable`

## Improvements

- The retry prompt is the single thing that ends an attempt, so the flow has one bound instead of two competing ones

---

# 1.6.0 🚀

## Breaking Changes

- Losing the detected face now consumes a failed attempt. Previously it restarted the cycle for free, which made hiding the face the cheapest way to force a restart and, with it, to swap the subject in front of the camera
- The "window ended with no face detected" case now also consumes an attempt, for the same reason
- All four failure reasons go through a single charging path, so there is no restart that skips the attempt counter while the counter is enabled

## Improvements

- The retry prompt for a lost face reports that the face was lost and that the attempt was consumed

---

# 1.5.1 🚀

## Bug Fixes

- The attempt budget no longer disappears after a restart that does not consume an attempt. The retry prompt cancels the budget clock while it is open, and a free restart used to leave it cancelled, so that attempt had no time limit. The budget now tracks a deadline and resumes with the time it had left.

---

# 1.5.0 🚀

## New Features

- The screen shows the current attempt against the limit, such as `Attempt 1 of 3`
- Every cycle restart now goes through a prompt that states the reason and offers `Continue` or `Cancel`, so the driver can prepare lighting and framing instead of attempts elapsing in a burst
- Four restart reasons are covered by the prompt: gesture not completed, face lost, window ended with no face, and the whole-attempt budget running out
- The prompt signals when it is the last attempt available
- All prompt texts are configurable: `attemptCounterText`, `retryDialogTitleText`, `gestureFailedMessageText`, `faceLostMessageText`, `attemptTimeoutMessageText`, `lastAttemptHintText`, `retryContinueText`, `retryCancelText`
- `LivenessTextTemplate` is exported so callers can check how placeholders are substituted

## Improvements

- The per-gesture window and the attempt budget do not run while the prompt is open, and gesture detection does not advance the cycle behind it
- Reaching the attempt limit shows the block screen instead of a retry prompt
- The attempt budget no longer consumes an attempt when no face was detected at any point during the attempt

## Tests

- Added coverage for the text placeholders, the attempt counter chip and the new config texts

---

# 1.4.4 🚀

## Bug Fixes

- The camera preview is now removed from the widget tree before the controller is disposed. Rebuilding a `CameraPreview` bound to an already disposed controller threw `CameraException(Disposed CameraController, buildPreview() was called on a disposed CameraController.)` and left the screen on a red error view
- Added a short drain margin between stopping the image stream and closing the camera, to reduce the intermittent native `SIGSEGV` in the `CameraBackground` thread observed on roughly one in four teardowns

---

# 1.4.3 🚀

## Bug Fixes

- Closing the verification while the image stream is live no longer crashes the process with a native `SIGSEGV` in the `CameraBackground` thread. The stream is stopped and the in-flight frame is awaited before the camera is released, on both the automatic end of an attempt and the back button
- The visible countdown now shows the window of the **current gesture** and restarts on every gesture, instead of showing the whole-cycle budget. The previous behaviour showed 35 s while each gesture only had 5 s, which made an attempt look like it ended before its time
- The step counter is 1-based (`1/6` instead of `0/6`) and is rendered as a chip, so the current gesture is easier to read

## New Features

- `LivenessDetectionStepOverlayWidget` accepts `onBackPressed`, letting the owner close the camera safely before the screen is removed

## Tests

- Added widget coverage for the 1-based step counter, the per-gesture countdown, its restart on advance and the reset path

---

# 1.4.2 🚀

## Bug Fixes

- The block screen countdown now derives from the cooldown end time instead of a persisted remaining-time value that never expired, so a new block no longer displays the remaining time of a previous block (observed as 05:14 for a fresh 10-minute block)
- The block screen no longer writes to SharedPreferences every second while counting down

## Tests

- Full suite passes unchanged; the countdown derives from absolute state covered by the cooldown service tests

---

# 1.4.1 🚀

## Bug Fixes

- The per-gesture window of the first gesture now starts when the camera preview is live, so camera initialization no longer consumes part of it (measured ~2.3 s on a Huawei CRT-LX3)
- A camera that fails to initialize now ends the attempt as a failed cycle instead of leaving the screen without a running window
- A gesture window that expires without any face detected in it no longer consumes a failed attempt; the cycle restarts and the backstop still bounds the attempt

## New Features

- The block screen text is now supplied by the caller through `cooldownTitleText`, `cooldownMessageText`, `cooldownRemainingLabelText` and `cooldownBackButtonText`. `cooldownMessageText` supports an `{attempts}` placeholder.

## Tests

- Added coverage for the cooldown text defaults, the `{attempts}` placeholder rendering and localized text from the caller

---

# 1.4.0 🚀

## Breaking Changes

- `livenessDetection()` now returns `LivenessDetectionResult` instead of `String?`, so callers can tell a captured photo from a cancellation, a failed cycle and a local block
- `durationLivenessVerify` is deprecated and ignored: the cycle budget is derived from `secondsPerGesture` and the number of steps

## New Features

- `secondsPerGesture` (default: 5) sets the window each gesture has to be resolved once it becomes the current one
- A gesture that exceeds its window counts as a failed attempt and starts a new cycle with a re-shuffled gesture order
- A per-attempt backstop derived from the step count and `secondsPerGesture` plus a margin bounds restarts that do not consume an attempt
- `LivenessDetectionResult` exposes `completed`, `failed(reason)` and `blocked(remainingCooldown)`

## Improvements

- Failed attempts are recorded when a gesture fails, not when the flow returns empty, so a single failure is never counted twice
- Cancelling the flow no longer consumes an attempt
- The overlay countdown now shows the budget derived from the gesture windows instead of an independent timer

## Tests

- Added coverage for the gesture window and backstop derivation, the result variants, re-shuffling between cycles, and the attempt/block rules

---

# 1.3.1 🚀

## New Features

- Added `faceLossGraceFrames` to configure face loss grace period (default: 3 frames)
- Added `frameProcessingInterval` to configure frame processing interval (default: 100ms)

## Improvements

- Made face loss detection timing and frame processing interval configurable for better control over detection sensitivity
- Updated all test files with new configuration parameters
- All tests passing with improved configuration coverage

---

# 1.3.0 🚀

## New Features

- Added `lookForward` as an optional challenge for final frontal face alignment before capture
- Added `lastChallenge` to pin any enabled challenge to the final position
- Added `mustShuffle` to control whether the effective challenge list is shuffled or preserved as declared
- Added `takePhotoOnChallenge` to decide which effective challenge triggers the photo capture
- Added `backButtonText`, `userFaceFoundText`, and `userFaceNotFoundText` for localized UI text customization
- Added `maxWidth` and `maxHeight` to constrain captured image output size while preserving aspect ratio
- Added `lookForward` to `LivenessDetectionLabelModel` for custom labeling of the forward-alignment step

## Improvements

- Centralized effective challenge list building for default and customized flows
- Final capture can now be decoupled from the final challenge through `takePhotoOnChallenge`
- Added post-capture image processing to resize and compress the output image when needed
- Optimized ML Kit face detection configuration and frame processing error handling
- Improved step overlay and circular progress animations with shorter, smoother transitions
- Expanded automated coverage with tests for challenge flow building, forward-face alignment, and image resizing

## Documentation

- Updated README and examples to document the new challenge flow controls, localized text options, and image resizing settings
- Expanded the example scenarios to cover the new flow configuration combinations

## Compatibility

- `shuffleListWithSmileLast` is now ignored; use `lastChallenge` to pin the final challenge explicitly

---

# 1.2.1 🚀

## Improvements

- ⬆️ **Kotlin updated to 2.1.0** for better performance and support 16KB google page size policy
- ⬆️ **compileSdk & targetSdk bumped to 36** (Android 16)
- ☕ **Java & Kotlin JVM target upgraded to VERSION_17**
- 📱 **minSdk raised to 24** (Android 7.0)
- 🗑️ **Removed `useLegacyPackaging`** — no longer needed with modern AGP
- 🔍 **google_mlkit_face_detection updated to 0.13.2** for improved face detection accuracy
- 🐦 **Flutter minimum version bumped to 3.38.7**

---

# 1.1.0 🚀

## BREAKING CHANGES

- 🔄 **API Refactor**: All parameters now consolidated into `LivenessDetectionConfig`
- 📦 **Simplified API**: `livenessDetection()` method now only requires `context` and `config`
- 🛠️ **Migration Required**: Update your implementation to use the new unified config approach

## New Features

- ⏱️ **NEW**: Automatic cooldown feature after 3 failed verification attempts. 10-minute waiting period with persistent countdown (survives app restarts). `enableCooldownOnFailure` parameter to control cooldown feature

## Bug Fixes

- 🛠️ **Fixed customizedLabel logic**: Corrected skip challenge behavior (empty string now properly skips)
- ✅ **Added validation**: `customizedLabel` must not be null when `useCustomizedLabel` is true
- 🔄 **Improved consistency**: Unified steps handling logic across the codebase

## Other Changes

- ✅ Moved `isEnableSnackBar` to config
- ✅ Moved `shuffleListWithSmileLast` to config
- ✅ Moved `showCurrentStep` to config
- ✅ Moved `isDarkMode` to config
- Update compile sdk and Gradle version for example & change deprecated .withOpacity(0.2) to .withAlpha(51) (Thanks to https://github.com/erikwibowo)

### Migration Guide:

**Before (v1.0.x):**

```dart
await plugin.livenessDetection(
  context: context,
  config: LivenessDetectionConfig(...),
  isEnableSnackBar: true,
  shuffleListWithSmileLast: true,
  showCurrentStep: true,
  isDarkMode: false,
);
```

**After (v1.1.0+):**

```dart
await plugin.livenessDetection(
  context: context,
  config: LivenessDetectionConfig(
    isEnableSnackBar: true,
    shuffleListWithSmileLast: true,
    showCurrentStep: true,
    isDarkMode: false,
    // ... other parameters
  ),
);
```

## 1.0.8 🚀

- 📦 Add packagingOptions with useLegacyPackaging for Android compatibility
- 🛠️ Fix InputImageConverterError for unsupported image formats
- 📷 Add configurable camera resolution preset (cameraResolution parameter)
- ⚡ Improved error handling for ML Kit face detection
- 🔧 Platform-specific image format optimization (NV21 for Android, BGRA8888 for iOS)

## 1.0.7 🚀

- ⚡ Update google_mlkit_face_detection for better compability to newest flutter version

## 1.0.6 🚀

- 🛠️ Fix issue camera preview freeze while start liveness detection
- 🎨 Face preview now looks better, no longer stretching
- 🎨 Add parameter to adjust image quality liveness result

## 1.0.5 🚀

- 🛠️ Improve security liveness challenge
- 🎨 Add set to max brightness option
- 🛠️ Update readme.md

## 1.0.4 🚀

- ⚡ Improved performance during liveness challenge verification
- 🎭 Customizable liveness challenge labels
- ⏳ Flexible security verification duration
- 🎲 Adjustable number of liveness challenges

## 1.0.3 🚀

- 🛠️ Adjust to compatible camera dependency to prevent face not found
- 🔐 Ajdust threshold for smile and look down challenge
- 🎨 Add showCurrentStep parameter (default : false)
- 🎨 Add Light and Dark mode

## 1.0.2 🚀

### Update README.md

- 🛠️ Update readme.md file

## 1.0.1 🚀

### Update dependencies 🛠️

- 🛠️ Update camera dependencies and also add camera_android_camerax for better experience while using liveness detection

## 1.0.0 🚀

### Introducing Flutter Liveness Detection Randomized Plugin!

✨ First Major Release Highlights:

- 🎯 Smart Liveness Detection System
- 🎲 Dynamic Random Challenge Generator
- 🔐 Enhanced Security Protocols
- 📱 Cross-Platform Support (iOS & Android)
- ⚡ Real-time Processing
- 🎨 Sleek & Modern UI
- 🛠️ Developer-Friendly Integration

Ready to revolutionize your biometric authentication? Let's make your app more secure! 💪
