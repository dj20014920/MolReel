# MolReel iOS engineering

Updated: 2026-10-12

> Historical worker report below. Main subsequently restored the English template, fixed explicit-self test compilation errors, passed 13 simulator tests, archived/exported/uploaded build 1, and confirmed the TestFlight owner invitation. The missing-template build failure remains historical evidence, not the current blocker. See [current release status](STATUS.md); review submission still awaits contact completion.

## Release slice

- Engine startup now fails safely when Keychain identity access or opening the existing SQLite store fails. The lazy provider is lock-protected and caches only a successfully initialized engine; it never substitutes a fresh identity or database. The app keeps the last successfully loaded state, blocks state-changing actions while storage is unavailable, and presents an actionable retry/unlock message. App Intents require a working engine and committed storage operations before reporting success.
- The DEBUG UUID fixture path remains isolated from the user's Keychain and production ledger. Its existing READY and RECOVERY fixtures remain available.
- Visible app copy uses MolReel in English and Korean. The project configuration supplied by main sets English as the development language. The string catalog has 219 entries (215 existing entries and four startup/storage error entries), explicit English and Korean values for every entry, and the notification/help wording uses “sent you a reel.” Other locales fall back to English.
- Existing brightness slider, plus/minus controls, and consent dialog behavior remain in place. Bundle, module, class, and canonical shortcut workflow names remain unchanged.

## Worker-owned files

- `ios/App/ReelDim/Engine/DeviceIdentity.swift` — retryable, thread-safe lazy engine initialization and surfaced Keychain/SQLite initialization errors.
- `ios/App/ReelDim/UI/AppModel.swift` — fail-closed model actions, retained state on failed reads, and retry handling.
- `ios/App/ReelDim/UI/HomeView.swift` — persistent storage error and retry UI; actions are disabled until storage is available.
- `ios/App/ReelDim/Intents/AutomationIntents.swift` — require engine initialization and committed storage before successful automation results.
- `ios/App/ReelDim/Localizable.xcstrings` — English source language, English/Korean catalog values, MolReel visible copy, and startup/storage errors.
- `ios/App/DeviceTests/AppModelBehaviorTests.swift` — retry/journal preservation, unavailable-engine action gating, and SQLite-open failure coverage.
- `ios/App/DeviceTests/DeviceBrightnessTests.swift` — assertions for notification template selection in `en`, `fr`, `ko`, and `ko-KR`; B/C resource invariance; signed headers for Korean A, English A, B, and C.
- `ios/App/UITests/ReelDimUITests.swift` — seven visible app-title queries updated to MolReel.

Main-owned project files, resources, `ShortcutInstaller.swift`, `SetupView.swift`, and screenshot tests were not edited. No project regeneration or device/simulator operation was performed by this worker.

## Verification

- Passed Swift syntax parsing for the changed production and test sources with `xcrun swiftc -frontend -parse`. This checks syntax only; it does not type-check or compile the app/test targets.
- Passed string-catalog validation: `sourceLanguage=en`, 219 entries with explicit English and Korean localizations, no interpolation-token mismatches, and no visible localized value containing `ReelDim`.
- Passed source scan: no `try!` or `Engine.shared` references remain in `ios/App/ReelDim`. All seven existing UI test title queries use MolReel.
- Read-only header check: the currently present Korean A, B, and C shortcut resources begin with the signed `AEA1` header. The English A resource is currently missing from `ios/App/ReelDim/Resources/AutomationTemplates/`, so its header cannot be checked here. The four-resource and language-selection assertions are present in `DeviceBrightnessTests.swift`, but were not executed.
- `xcodebuild -quiet -project ios/App/ReelDim.xcodeproj -scheme ReelDim -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/molreel-ios-worker CODE_SIGNING_ALLOWED=NO build-for-testing` was attempted and exited 65 in the `Verify signed automation templates` build phase. The phase stopped on the missing `ReelDim-A-Notification-English.shortcut` before compiling the app or test targets. Main is investigating the disappearance and will restore the template and own the final compile.
- App tests were not run. No device brightness, simulator, screenshot, notification end-to-end, or physical English end-to-end test was performed.

## Checkout provenance

This supplied checkout contains no Git metadata, so branch, HEAD, and staged/unstaged status could not be verified. The signing log is present at `release/evidence/english-template-sign.log`; in this worker's current filesystem view, the signed English resource itself is absent, matching main's latest report that it disappeared there as well.
