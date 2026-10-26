# Swift ReelDimCore gap audit — 2026-10-26

## Main review — authoritative integration correction

The report below preserves the Swift worker's original audit, **not the final integrated source description**. Main rejected and removed its numeric notification-generation ordering guard: generations are opaque equality tokens, so the latest observed classification wins even for smaller or negative values. Both platforms now test `notificationGenerationsAreOpaqueAndLatestClassificationWins()`; click matching still requires exact equality. Invalid verified brightness observations still fail closed. Android also replaced cancelling timestamp XOR with a timestamp-pair hash (adapter2).

Main completed the Android environment/parity follow-up and connected the iOS production environment signature. Fresh baseline `tools/spec_check.py --run` exited0 with Swift/Kotlin122 scenarios and10,000 histories/506,574 steps matching. `ios-baseline-final.xcresult` generic-iOS build-for-testing exited0. [Main integration record](implementation-2026-10-26/MAIN_FOLLOWUPS.md) supersedes the pending-work and numeric-generation proposals below. Catalog57 UNIT PASS /41 INTEGRATION·DEVICE NOT_RUN remains unchanged. Sender MVP2 is a later separately supervised change, not covered by these baseline results.

## Original worker report — historical scope and result

Reviewed `01_functional_spec.md` FR-01–18, `contracts/domain_contract.md` §§1–6, all 98 entries in `04_test_case_catalog.json`, and the Swift core, engine/store, simulator, replay runner, and package tests under `ios/ReelDimCore/**`.

The initial audit fixed two reproducible reducer defects:

1. A delayed, older Android notification update could replace or remove a candidate from a newer generation. The reducer now ignores an update when the tracked same-key generation is newer. A removal event still consumes the candidate because the notification key was removed, but only an exact-generation `CLICK` can start entry confirmation.
2. A syntactically accepted `OPERATION_VERIFIED` could claim brightness ownership from an out-of-range read-back if it fell within the configured tolerance. The reducer now records that result as indeterminate and enters `RECOVERY_REQUIRED`.

The store/engine audit also found setup evidence was not tied to an installation, and a foreign manual-test snapshot could remain in the local store until a UI recovery path ran. Setup rows are now installation-scoped, unidentifiable legacy rows stay untrusted, and foreign test snapshots are removed transactionally without ever being applied. The follow-up below adds environment-version invalidation, read-time diagnostic TTL, and single-close failure handling. Full data reset still clears setup evidence; clearing diagnostic history alone does not.

## Requirement audit

| Requirement | Swift evidence and status |
|---|---|
| FR-01 | Candidate/update events only record state and diagnostics; no OS write occurs without entry/click. Scenario suite and notification-only fuzz check this. |
| FR-02 | `Levels.target` and `brightnessObserved` use the configured target, bypassing values at or below it. Existing reducer scenarios cover lower/equal and target application. |
| FR-03 | iOS candidate age is checked as an integer in the inclusive configured interval; candidates are consumed by the next entry. Existing boundary scenarios cover 44,999/45,000/45,001 ms and negative age. |
| FR-04 | Android click requires a current reel candidate and exact generation. Older updates are now ignored while a newer same-key candidate exists. Android device callback ordering remains an integration gate. |
| FR-05 | The iOS reducer combines candidate and entry events and rejects late candidates. The estimated-trigger wording belongs to the app UI and was not changed in this owned scope. |
| FR-06 | `Engine.step` commits the runtime state containing baseline and journal before an actuator write; shortcut writes pass through a separate SQLite validation transaction. Store failure returns `didCommit=false`, so no write follows. |
| FR-07 | Duplicate entry/session transitions, prepared/issued token checks, and duplicate/late operation results are guarded. Existing scenarios cover duplicate exit/ACK and old-session ACK. |
| FR-08 | Exit cleanup restores only fields still owned by the session; Android internal activity transitions are not treated as exit. Existing scenario coverage passes. |
| FR-09 | Observed changes release ownership and suppress automatic restoration of those fields. iOS cannot detect a user change that returns to the same value between observations; this documented platform limit remains. |
| FR-10 | Open/live journals are retained independently of diagnostic TTL; failed or indeterminate recovery remains durable. Existing journal and process/reboot engine tests pass. |
| FR-11 | OFF clears candidates and blocks new dim sessions while allowing cleanup of an existing owned session. Existing settings/cleanup scenarios pass. |
| FR-12 | Process restart and clock discontinuity clear candidates; installation/epoch mismatch events are rejected or reset through the lifecycle path. Existing lifecycle scenarios and reboot recovery tests pass. |
| FR-13 | Readiness requires the four local setup records and is blocked by a pending manual brightness test. Setup proof is installation-scoped and is transactionally invalidated when the caller supplies a changed or unverifiable environment signature. The main agent has connected that signature in the `ios/App` shared-engine factory; actual device re-verification is still pending. |
| FR-14 | The core stores classification in memory; persisted diagnostics contain fixed result codes, local session identifiers, and timestamps, not notification bodies, names, links, or account data. The 7-day/200-row retention applies on append and read/export. No network path exists in this package. |
| FR-15 | SQLite files are excluded from backup; foreign runtime state is discarded, test snapshots are installation-checked, and setup proof is now scoped to installation. Physical backup/restore was not exercised. |
| FR-16 | Reducer outcomes use distinct result diagnostics, while the Swift test runner distinguishes executed tests from catalog records. This audit does not change catalog execution statuses. |
| FR-17 | Engine validates the operation token inside the SQLite transaction and writes only when that transaction emitted the matching `WRITE_*` command. Stale/late results cannot complete a different live session. Invalid verified read-back now fails closed. |
| FR-18 | There is no background recovery or dim timer. Time advancement only expires candidates, cancels entry confirmation, or moves a timed-out issued operation to recovery. Existing no-timer scenarios pass. |

## Changes made

- `ios/ReelDimCore/Sources/ReelDimCore/Reducer.swift`
  - Ignore `NOTIFICATION_UPDATED` when an existing same-key candidate has a greater generation.
  - Validate verified brightness observations against platform bounds before ownership or restoration logic. Invalid values mark the operation indeterminate and preserve recovery state.
- `ios/ReelDimCore/Sources/ReelDimEngine/Store.swift`
  - Add installation identity to setup-evidence rows and filter reads by the owning installation.
  - Migrate legacy setup rows only when the existing runtime row identifies the same installation; orphaned rows remain untrusted.
  - Separate `clearDiagnostics` from clearing setup evidence.
  - Persist environment signatures by installation, enforce diagnostic retention on read, and nil the SQLite handle after close.
- `ios/ReelDimCore/Sources/ReelDimEngine/Engine.swift`
  - Scope each store to its installation. Clear foreign test snapshots transactionally on dispatch, test begin, or test restore, and never use them as restore targets.
  - Clear setup evidence during full runtime-data reset and invalidate it transactionally through the reducer when the environment signature changes.
- Added focused regressions for stale notification updates, invalid operation read-back, setup-evidence migration/foreign data, and diagnostic-clear versus full-reset behavior in the two Swift test targets.

## Verification

From `ios/ReelDimCore/`:

- `swift test` — **PASS**, exit 0.
- Engine integration suite: 37 test cases passed after the follow-up regressions.
- Core suite: 122 domain scenarios passed, including all shared contract scenario files; reducer regressions, config, classifier, diagnostics, and validation tests passed.
- Deterministic property suite: 10,000 seeded histories passed; the separate notification-only property run also passed.
- `git diff --check -- ios/ReelDimCore` — **PASS**.

## Follow-up fixes — 2026-10-26

The follow-up turns closed the following additional engine/store gaps in `ios/ReelDimCore/**`:

1. `Engine.init(..., environmentId: String? = nil, ...)` stores a non-empty signature in SQLite, scoped by installation. The default nil with no prior signature leaves standalone test engines unchanged. A changed signature, a first signature after legacy proof, or a known signature followed by nil clears only this installation's A/B/C/TEST proof and reduces `NEEDS_SETUP` through `capabilityChanged` in the same SQLite transaction. The reducer clears candidates; active brightness recovery state, test baselines, journals, and settings are preserved. A repeated identical signature does not invalidate newly recorded proof. Save or signature-write failure rolls back proof invalidation and throws from initialization. No actuator is available to construction; initialization rejects any unexpected reducer command that could require an OS read/write.
2. `Store.diagnostics(nowMs:)` prunes both seven-day-old and over-limit records on read/export as well as append. `Engine.diagnostics()` supplies its injected `wallMs` for deterministic engine tests. Diagnostics live outside `RuntimeState`; the test confirms an indeterminate recovery journal and baseline remain after diagnostic expiry.
3. Store close now nils its SQLite handle on both open failure and post-open initialization failure, so deinit cannot close the same handle twice. A malformed-database regression exercises post-open failure and a later successful open.
4. `Engine.diagnostics()` now holds the engine's recursive lock across the SQLite prune/read transaction, serializing it with same-engine dispatch. A concurrent read/dispatch regression checks that both paths commit without SQLite transaction errors.
5. `Store.loadState()` validates persisted target range, integral in-range validity, and `revision >= 1` before returning decoded runtime state. Malformed fractional validity is rejected by decoding; out-of-range finite and extreme finite target values are rejected before any `Levels.target` conversion. The regression verifies dispatch does not commit or write and the raw SQLite blob still contains the recovery baseline/journal after failure.

Follow-up regressions cover same/changed/missing/unverifiable signatures, setup proof recorded after upgrade, active recovery and pending brightness-test baseline preservation, both SQLite write-failure rollback paths, read-time diagnostic expiry, recovery-journal retention, one-time close after failed Store initialization, concurrent diagnostics/dispatch, and corrupt persisted settings. The Engine integration suite now has 37 cases.

## Remaining cross-platform work

Before claiming canonical Swift/Kotlin parity, the Android owner must implement and test the equivalent of the follow-up environment and retention behavior in Android-owned files:

- Add an installation-scoped environment signature to Android engine construction and its local SQLite store; have Android app construction provide a non-sensitive OS-build/app-version/adapter signature and query the installed Instagram version through supported PackageManager APIs where available. Instagram-version introspection is unavailable to this iOS app, not inherently to Android.
- Transactionally compare/migrate the signature, invalidate only stale A/B/C/TEST setup proof on changed or unverifiable prior environment, and send `NEEDS_SETUP` through the reducer so candidates clear. Same signature must preserve newly completed proof. Keep brightness-test snapshots, session baselines, open/indeterminate journals, and settings intact, and fail engine construction closed if the transaction cannot commit. Add same/change/missing/repeated-signature, active-recovery, and injected save-failure tests.
- Prune diagnostics by seven-day TTL and the 200-row cap on read/export without touching recovery state, using an injectable wall clock for deterministic tests.
- Ensure any Android SQLite initialization failure closes/nulls its handle exactly once and add a failed-open/setup regression if the Android store has the same lifetime pattern.
- Android's concurrent `StateCodec.kt` work has added persisted-settings validation; the Android owner still needs to verify its corruption tests against the same target/validity/revision boundaries used here.

For iOS app integration, `ios/App` must pass the agreed signature to the new optional `environmentId` parameter from its shared-engine factory. This worker intentionally did not edit or verify `ios/App`. The signature must not claim Instagram-version awareness. Main has now connected that factory and compiled the iOS target; iPhone 12 Pro A/B/C and timing checks still await device automation authorization.

The package tests ran on macOS (`arm64e-apple-macos14.0`). No phone, simulator, Shortcut automation, Instagram notification, OS brightness adapter, or backup/restore operation was exercised. In `04_test_case_catalog.json`, the recorded 41 integration/device cases remain `NOT_RUN` (22 integration, 19 device); that status is not evidence that their corresponding reducer behavior is missing.

## Android parity coordination

The two reducer changes need matching implementation before claiming canonical Swift/Kotlin parity. The Android worker should update `android/core/src/main/kotlin/app/reeldim/core/Reducer.kt` and add focused regressions in `android/core/src/test/kotlin/app/reeldim/core/CoreTest.kt`:

1. In notification update handling, preserve the current candidate and emit the stale-update diagnostic when the incoming generation is lower than the tracked same-key generation. Keep the existing removal policy: a removal consumes the candidate, but mismatched generation never becomes a click.
2. Before applying `OPERATION_VERIFIED`, validate level and mode shape/range for the platform. Invalid observations must mark the journal `INDETERMINATE` and the session `RECOVERY_REQUIRED` with the same diagnostic code, `OPERATION_RESULT_INVALID_OBSERVATION`.

No contracts, shared scenarios, Android files, or app files were changed by this worker.
At handoff, `android/core/src/test/kotlin/app/reeldim/core/CoreTest.kt` already had concurrent uncommitted edits in the shared checkout; the Android owner should integrate into that live version rather than replacing it.

## Remaining gaps and gates

- `Setup.missing` establishes that A/B/C and the in-app brightness test reached the app successfully on this installation. Environment changes invalidate proof only when `ios/App` supplies the signature to `Engine`; this core stores the current signature per installation rather than copying it into every setup row. iOS cannot read Instagram's version or inspect whether a Shortcut was later disabled or deleted. `TC-SYS-007` remains a device-level gate.
- Real iPhone 12 Pro A/B/C execution, brightness latency/read-back, foreground timing, and late Shortcut continuation remain outside these host tests. The user explicitly reserved device testing to the main agent and prohibited this worker from controlling a phone or starting a simulator.
- Android notification lifecycle, background execution, brightness-mode behavior, and Kotlin parity remain the Android worker/main-agent responsibility.
- Existing documentation reports of prior device behavior were used only as context; they were not treated as current test evidence.
