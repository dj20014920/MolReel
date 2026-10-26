# ReelDim 검증 보고서

> 아래는2026-10-26 이전 자동 생성 실행의 기록이다. 이후 Target 확장이 진행돼 소스가 바뀌었으므로 현재 전체 checkout의 결과로 해석하지 않는다. 최신 수동 호스트 확인(Android49/Python45 통과), Swift 통합 실패와 실제 Android 재페어링 차단은 [작업 체크포인트](checkpoint-2026-10-26/README.md)를 따른다. 전체 기기/통합 케이스의 PASS로 승격하지 않았다.

생성일: 2026-10-26 · 생성 도구: `python3 tools/spec_check.py --run`

## 1. 문서 구조 검사

통과


구조 검사는 문서와 카탈로그의 일관성만 본다. 기능 결과가 아니다.

## 2. 자동 실행 결과

| 실행기 | 결과 |
|---|---|
| Swift `swift test` (ReelDimCore, ReelDimEngine) | 통과 |
| Kotlin `:core:test` | 실패 |
| 교차 플랫폼 재생 비교 | 불일치 |
| 보고서 도구 단위 테스트 | 통과 |
| Android 계측 테스트(기존 결과 파일, 이번 명령에서 재실행 안 함) | 통과 |

```text
CROSS_PLATFORM_REPLAY ERROR: [Errno 2] No such file or directory: '/Users/dj/Desktop/몰릴/android/core/build/replay/scenarios.txt'
```

## 3. 테스트 카탈로그 상태

| 계층 | PASS | FAIL | NOT_RUN |
|---|---:|---:|---:|
| UNIT | 1 | 1 | 55 |
| INTEGRATION | 0 | 0 | 22 |
| DEVICE | 0 | 0 | 19 |

요구사항 케이스 89건 중 PASS 1건. 구조적 한계(KNOWN_LIMITATION) 9건은 실행 여부와 무관하게 요구사항 통과로 세지 않는다.

INTEGRATION·DEVICE 케이스는 실제 Instagram, 단축어 자동화, 실기기가 필요하므로 NOT_RUN으로 둔다. 아래 부분 증거는 도메인 로직 재생이나 에뮬레이터 어댑터 시험이며 해당 케이스의 통과를 뜻하지 않는다.

| 케이스 | 계층 | 부분 증거 |
|---|---|---|
| TC-CFG-008 | INTEGRATION | 도메인 재생 `DOMAIN:TC-CFG-008@IOS:restore-then-reset` 미실행<br>도메인 재생 `DOMAIN:TC-CFG-008@ANDROID:restore-fails-reset-withheld` 미실행<br>SQLite 엔진 `EngineIntegration` 통과<br>에뮬레이터 `pendingBrightnessTestBlocksAutomaticSessionAndSurvivesReset` 통과 |
| TC-AND-016 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-016` 미실행 |
| TC-AND-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-018:no-session` 미실행<br>도메인 재생 `DOMAIN:TC-AND-018:owned-session-cleanup` 미실행<br>도메인 재생 `DOMAIN:TC-AND-018:cleanup-fails` 미실행 |
| TC-AND-019 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-019` 미실행 |
| TC-IOS-008 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-008` 미실행 |
| TC-IOS-011 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-011` 미실행 |
| TC-IOS-017 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-017` 미실행 |
| TC-IOS-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-IOS-018:snapshot` 미실행<br>도메인 재생 `DOMAIN:TC-IOS-018:candidate` 미실행<br>SQLite 엔진 `EngineIntegration.foreignLedgerIsDiscarded` 통과 |
| TC-REC-007 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-007` 미실행<br>SQLite 엔진 `EngineIntegration.writeWithoutAckBecomesRecovery` 통과<br>SQLite 엔진 `EngineIntegration.delayedAppWriteKeepsRecoveryLedger` 통과<br>SQLite 엔진 `EngineIntegration.invalidAcknowledgementKeepsRecoveryLedger` 통과 |
| TC-REC-009 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-009:late-success-restored` 미실행<br>도메인 재생 `DOMAIN:TC-REC-009:late-unknown` 미실행 |
| TC-REC-012 | DEVICE | 도메인 재생 `DOMAIN:TC-REC-012` 미실행 |
| TC-REC-013 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-013` 미실행<br>에뮬레이터 `autoBrightnessIsSwitchedBackWithConsent` 통과 |
| TC-REC-014 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-014` 미실행<br>에뮬레이터 `autoBrightnessWithoutConsentIsLeftAlone` 통과 |
| TC-REC-015 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-015:compensated` 미실행<br>도메인 재생 `DOMAIN:TC-REC-015:compensation-fails` 미실행 |
| TC-REC-016 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-016` 미실행<br>에뮬레이터 `userChangeIsKept` 통과 |
| TC-REC-017 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-017` 미실행<br>에뮬레이터 `userChangeIsKept` 통과 |
| TC-REC-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-018` 미실행<br>에뮬레이터 `revokedPermissionNeedsRecovery` 통과 |
| TC-REC-019 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-019:external` 미실행<br>도메인 재생 `DOMAIN:TC-REC-019:unconfirmed` 미실행 |
| TC-REC-020 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-020` 미실행<br>도메인 재생 `DOMAIN:TC-REC-020:foreground-unknown-waits` 미실행<br>에뮬레이터 `newProcessRestoresWhenInstagramIsGone` 통과<br>SQLite 엔진 `EngineIntegration.restoreAfterProcessRestart` 통과 |
| TC-REC-021 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-021` 미실행<br>도메인 재생 `DOMAIN:TC-REC-021:candidate-void` 미실행<br>SQLite 엔진 `EngineIntegration.rebootLeavesRecoveryToTheUser` 통과 |
| TC-REC-026 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-026` 미실행<br>SQLite 엔진 `EngineIntegration.writeWithoutAckBecomesRecovery` 통과<br>SQLite 엔진 `EngineIntegration.failedTestRestoreRetainsBaselineUntilReadBackConfirms` 통과<br>에뮬레이터 `failedBrightnessTestRestoreKeepsBaseline` 통과 |
| TC-REC-028 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-028` 미실행<br>SQLite 엔진 `EngineIntegration.staleTokenIsRefused` 통과 |
| TC-SYS-003 | INTEGRATION | SQLite 엔진 `EngineIntegration.diagnosticRetention` 통과 |
| TC-SYS-006 | INTEGRATION | SQLite 엔진 `EngineIntegration.unknownLedgerSchemaBlocksDimming` 통과<br>SQLite 엔진 `EngineIntegration.failedQueryIsNotAnEmptyLedger` 통과 |

## 4. 실기기·에뮬레이터 실행

실기기 결과는 OS 어댑터와 저장소를 실제 환경에서 확인한 것이다. Instagram 알림과 단축어 자동화가 빠져 있으므로 INTEGRATION·DEVICE 케이스를 PASS로 바꾸지 않는다.

- iOS 실기기 iPhone 12 Pro, iOS 27.0.1 (24A446): 31/31 통과
  - 기존 결과 파일: `reports/device-2026-10-11/installer-final-3.xcresult` (이번 명령에서 기기 시험을 재실행하지 않음)
  - 통과 `testAppModelBrightnessTestConfirmsDimAndRestore`
  - 통과 `testBrightnessChangeIsAppliedAsynchronously`
  - 통과 `testBrightnessUnitsAreExplicitAndRejectInvalidValues`
  - 통과 `testBundledAutomationTemplatesAreSigned`
  - 통과 `testCancelledAppModelTestRestoresButDoesNotPassSetup`
  - 통과 `testCandidateTimeBoundariesWithInjectedClockOnDevice`
  - 통과 `testDisableRestoresAndPreventsNewDimming`
  - 통과 `testEngineDimsAndRestoresOnDevice`
  - 통과 `testExitBeforeValidationRefusesToken`
  - 통과 `testInvalidReadAndAcknowledgementNeverLoseRecovery`
  - 통과 `testKeychainIdentityIsStableAndDeviceOnly`
  - 통과 `testLateAcknowledgementAfterExitReturnsRestoreToken`
  - 통과 `testLegacyTestSnapshotNeedsExplicitApproval`
  - 통과 `testLowAndExactTargetBrightnessBypassWithoutWrites`
  - 통과 `testLowBrightnessManualTestDoesNotClaimWriteCapability`
  - 통과 `testManualTestPreservesExternalBrightness`
  - 통과 `testManualTestRebootDoesNotAutomaticallyRestore`
  - 통과 `testMissingShortcutTokensFailClosed`
  - 통과 `testNotificationAndUnarmedEntryNeverWrite`
  - 통과 `testObservedUserChangeIsKeptOnExit`
  - 통과 `testPendingTestResetIsBlockedAndKeepCurrentDoesNotWrite`
  - 통과 `testRecreatedEngineRecoversUnacknowledgedWrite`
  - 통과 `testReentrantExitDuringRealScreenWriteDoesNotDeadlock`
  - 통과 `testRuntimeSaveFailureDoesNotWriteOrClaimCommit`
  - 통과 `testScreenBrightnessWriteReadsBack`
  - 통과 `testShortcutTokenFlowOnDevice`
  - 통과 `testStoreFileIsExcludedFromBackup`
  - 통과 `testBrightnessTestSurvivesHomeAndForeground`
  - 통과 `testFreshSetupAndBrightnessButtonOnDevice`
  - 통과 `testKilledManualTestRestoresOnActualProcessRelaunch`
  - 통과 `testRecoveryExposesSavedValueAndKeepCurrentChoice`
- Android  에뮬레이터 pripic36(AVD) - 16: 13/13 통과
  - 기존 결과 파일: `TEST-pripic36(AVD) - 16-_app-.xml` (이번 명령에서 기기 시험을 재실행하지 않음)
  - 통과 `dimsOnEntryAndRestoresOnExit`
  - 통과 `snapshotCommitFailureNeverWritesBrightness`
  - 통과 `userChangeIsKept`
  - 통과 `diagnosticFailureRollsBackState`
  - 통과 `revokedPermissionNeedsRecovery`
  - 통과 `testSnapshotFailureIsReportedToCaller`
  - 통과 `newProcessRestoresWhenInstagramIsGone`
  - 통과 `brightnessTestCannotOverlapAutomaticSession`
  - 통과 `autoBrightnessWithoutConsentIsLeftAlone`
  - 통과 `autoBrightnessIsSwitchedBackWithConsent`
  - 통과 `foreignBrightnessTestIsNeverRestored`
  - 통과 `failedBrightnessTestRestoreKeepsBaseline`
  - 통과 `pendingBrightnessTestBlocksAutomaticSessionAndSurvivesReset`

## 5. 실패 케이스

- TC-SYS-010: replay:MATCH
