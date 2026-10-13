# MolReel Android release engineering

Updated: 2026-10-12

> Historical worker report below. Main subsequently created an external private upload key, built and verified signed AAB/APK artifacts, published the internal-test release, and saved the owner tester list. The unsigned hash below is superseded by `evidence/android-signed-sha256.txt`. See [current release status](STATUS.md); screenshots, policy/listing work, closed testing, and production access remain incomplete.

## Release slice

- The Android display name is MolReel in English and Korean. English remains the base resource set, and both locales contain the same 110 string keys. The existing package and namespace remain `app.reeldim`.
- The launcher adaptive icon now references the supplied day and night `molreel_icon.png` resources. The old scale glyph foreground was removed. The visible artwork occupies about 62% of the icon width, inside the central adaptive-icon safe area. This is a source/resource check; no device or launcher screenshot was captured here.
- The target brightness now has a slider alongside the existing plus/minus controls. Opening the temporary brightness preview asks for confirmation; the preview does not run on app launch. Existing adaptive-brightness consent remains required when previewing would switch out of automatic mode.
- Unresolved preview snapshots now carry installation ownership, boot epoch, and the target value. Automatic recovery restores only when the same installation and boot still own the current expected brightness value (or the original value is already present). A reboot, foreign installation, unreadable state, or externally changed brightness leaves the snapshot intact. The recovery UI offers an explicit Restore or Keep current choice when ownership is known; otherwise it offers Keep current. Database v1 snapshots are retained during upgrade and can be attached to the current installation only when the saved runtime state proves ownership. Runtime/data-reset handling no longer discards an unresolved snapshot.
- Release signing reads only `MOLREEL_KEYSTORE_PATH`, `MOLREEL_KEYSTORE_PASSWORD`, `MOLREEL_KEY_ALIAS`, and `MOLREEL_KEY_PASSWORD`. All four must be set together or left unset. No key was generated, read, or logged in this work.
- Sender selection remains deferred. No Play Console or external account operation was performed.

## Changed source files

- `android/app/build.gradle.kts` — environment-only release signing configuration; package ID unchanged.
- `android/app/src/main/kotlin/app/reeldim/engine/Engine.kt` — ownership-aware preview snapshot and safe automatic/explicit restoration.
- `android/app/src/main/kotlin/app/reeldim/engine/Store.kt` — schema v2 snapshot fields and preservation through resets/legacy upgrade.
- `android/app/src/main/kotlin/app/reeldim/ui/MainActivity.kt` — preview confirmation and Restore/Keep actions.
- `android/app/src/main/kotlin/app/reeldim/ui/Screens.kt` — MolReel home title, target slider, confirmation and recovery UI.
- `android/app/src/main/res/mipmap-anydpi/ic_launcher.xml` — adaptive icon references the supplied icon resource.
- `android/app/src/main/res/values/colors.xml` — light icon background.
- `android/app/src/main/res/values-night/colors.xml` — dark icon background.
- `android/app/src/main/res/values/strings.xml` — English base display name and preview/recovery copy.
- `android/app/src/main/res/values-ko/strings.xml` — Korean display name and matching preview/recovery copy.
- `android/app/src/main/res/drawable/ic_launcher_foreground.xml` — removed obsolete scale glyph.
- `android/app/src/androidTest/kotlin/app/reeldim/EngineDeviceTest.kt` — recovery ownership, persistence, and explicit-choice instrumentation coverage.
- `android/core/src/main/kotlin/app/reeldim/core/BrightnessTestRecovery.kt` — pure recovery policy.
- `android/core/src/test/kotlin/app/reeldim/core/CoreTest.kt` — focused recovery policy tests.

The supplied day/night icon PNGs were used without editing their image data. Build outputs are under `android/app/build/`.

## Verification

JDK 17 was selected from the existing installation at `/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`.

- Passed: `./gradlew --no-daemon :core:test :app:compileDebugKotlin :app:compileDebugAndroidTestKotlin :app:lintDebug` — 15 host tests passed (including four new recovery-policy tests), debug app and Android instrumentation test Kotlin compiled, and debug lint completed with no errors. Android instrumentation tests were compiled, not run. Lint reported 8 warnings: two dependency update notices, five Cursor resource warnings, and the adaptive-icon monochrome suggestion.
- Passed: release bundle task `:app:bundleRelease`, with all four signing variables explicitly unset. Release compilation and `lintVitalRelease` completed.
- Artifact: `android/app/build/outputs/bundle/release/app-release.aab` (7.3 MiB), SHA-256 `8b8fbda95b6ccdfde7e0d3821dc8d8a038f1bb1688d761e869ea23065707fd64`. `jarsigner -verify` reported that the bundle is unsigned. It is a local unsigned candidate, not ready for Play upload until main signs a fresh bundle with the external upload keystore.
- A combined `:app:assembleDebug` attempt failed at D8 `:app:mergeLibDexDebug`: a compiled class path was reported outside its root because the checkout path was represented in both decomposed and precomposed Unicode forms (`/Users/dj/Desktop/몰릴` versus `/Users/dj/Desktop/몰릴`). The debug sources and instrumentation test sources did compile, and the release AAB task succeeded.
- No emulator or physical-device test, Instagram notification flow test, marketing screenshot capture, signed bundle, Play upload, or store review was performed here. Those remain main-owned release checks.

## Checkout provenance

This supplied checkout contains no Git metadata, so branch, HEAD, and staged/unstaged status could not be verified. No source control reset, cleanup, branch, or worktree operation was performed.
