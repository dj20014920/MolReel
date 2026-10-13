# ReelDim 검증 보고서

생성일: 2026-10-11 · 생성 도구: `python3 tools/spec_check.py --run`

## 1. 문서 구조 검사

통과


구조 검사는 문서와 카탈로그의 일관성만 본다. 기능 결과가 아니다.

## 2. 자동 실행 결과

| 실행기 | 결과 |
|---|---|
| Swift `swift test` (ReelDimCore, ReelDimEngine) | 통과 |
| Kotlin `:core:test` | 통과 |
| 교차 플랫폼 재생 비교 | 일치 |
| 보고서 도구 단위 테스트 | 통과 |
| Android 계측 테스트(기존 결과 파일, 이번 명령에서 재실행 안 함) | 통과 |

```text
scenarios: swift=123 kotlin=123 lines, mismatches=0
  swift : TOTAL 122 FAILED 0
  kotlin: TOTAL 122 FAILED 0
fuzz: swift=10035 kotlin=10035 lines, mismatches=0
  swift : FUZZ histories=10000 reducerSteps=506574 violations=0 digest=bafb874ff0650832
  kotlin: FUZZ histories=10000 reducerSteps=506574 violations=0 digest=bafb874ff0650832
CROSS_PLATFORM_REPLAY MATCH
```

## 3. 테스트 카탈로그 상태

| 계층 | PASS | FAIL | NOT_RUN |
|---|---:|---:|---:|
| UNIT | 57 | 0 | 0 |
| INTEGRATION | 0 | 0 | 22 |
| DEVICE | 0 | 0 | 19 |

요구사항 케이스 89건 중 PASS 57건. 구조적 한계(KNOWN_LIMITATION) 9건은 실행 여부와 무관하게 요구사항 통과로 세지 않는다.

INTEGRATION·DEVICE 케이스는 실제 Instagram, 단축어 자동화, 실기기가 필요하므로 NOT_RUN으로 둔다. 아래 부분 증거는 도메인 로직 재생이나 에뮬레이터 어댑터 시험이며 해당 케이스의 통과를 뜻하지 않는다.

| 케이스 | 계층 | 부분 증거 |
|---|---|---|
| TC-CFG-008 | INTEGRATION | 도메인 재생 `DOMAIN:TC-CFG-008@IOS:restore-then-reset` 통과<br>도메인 재생 `DOMAIN:TC-CFG-008@ANDROID:restore-fails-reset-withheld` 통과<br>SQLite 엔진 `EngineIntegration` 통과<br>에뮬레이터 `pendingBrightnessTestBlocksAutomaticSessionAndSurvivesReset` 통과 |
| TC-AND-016 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-016` 통과 |
| TC-AND-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-018:no-session` 통과<br>도메인 재생 `DOMAIN:TC-AND-018:owned-session-cleanup` 통과<br>도메인 재생 `DOMAIN:TC-AND-018:cleanup-fails` 통과 |
| TC-AND-019 | INTEGRATION | 도메인 재생 `DOMAIN:TC-AND-019` 통과 |
| TC-IOS-008 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-008` 통과 |
| TC-IOS-011 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-011` 통과 |
| TC-IOS-017 | DEVICE | 도메인 재생 `DOMAIN:TC-IOS-017` 통과 |
| TC-IOS-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-IOS-018:snapshot` 통과<br>도메인 재생 `DOMAIN:TC-IOS-018:candidate` 통과<br>SQLite 엔진 `EngineIntegration.foreignLedgerIsDiscarded` 통과 |
| TC-REC-007 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-007` 통과<br>SQLite 엔진 `EngineIntegration.writeWithoutAckBecomesRecovery` 통과<br>SQLite 엔진 `EngineIntegration.delayedAppWriteKeepsRecoveryLedger` 통과<br>SQLite 엔진 `EngineIntegration.invalidAcknowledgementKeepsRecoveryLedger` 통과 |
| TC-REC-009 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-009:late-success-restored` 통과<br>도메인 재생 `DOMAIN:TC-REC-009:late-unknown` 통과 |
| TC-REC-012 | DEVICE | 도메인 재생 `DOMAIN:TC-REC-012` 통과 |
| TC-REC-013 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-013` 통과<br>에뮬레이터 `autoBrightnessIsSwitchedBackWithConsent` 통과 |
| TC-REC-014 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-014` 통과<br>에뮬레이터 `autoBrightnessWithoutConsentIsLeftAlone` 통과 |
| TC-REC-015 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-015:compensated` 통과<br>도메인 재생 `DOMAIN:TC-REC-015:compensation-fails` 통과 |
| TC-REC-016 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-016` 통과<br>에뮬레이터 `userChangeIsKept` 통과 |
| TC-REC-017 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-017` 통과<br>에뮬레이터 `userChangeIsKept` 통과 |
| TC-REC-018 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-018` 통과<br>에뮬레이터 `revokedPermissionNeedsRecovery` 통과 |
| TC-REC-019 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-019:external` 통과<br>도메인 재생 `DOMAIN:TC-REC-019:unconfirmed` 통과 |
| TC-REC-020 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-020` 통과<br>도메인 재생 `DOMAIN:TC-REC-020:foreground-unknown-waits` 통과<br>에뮬레이터 `newProcessRestoresWhenInstagramIsGone` 통과<br>SQLite 엔진 `EngineIntegration.restoreAfterProcessRestart` 통과 |
| TC-REC-021 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-021` 통과<br>도메인 재생 `DOMAIN:TC-REC-021:candidate-void` 통과<br>SQLite 엔진 `EngineIntegration.rebootLeavesRecoveryToTheUser` 통과 |
| TC-REC-026 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-026` 통과<br>SQLite 엔진 `EngineIntegration.writeWithoutAckBecomesRecovery` 통과<br>SQLite 엔진 `EngineIntegration.failedTestRestoreRetainsBaselineUntilReadBackConfirms` 통과<br>에뮬레이터 `failedBrightnessTestRestoreKeepsBaseline` 통과 |
| TC-REC-028 | INTEGRATION | 도메인 재생 `DOMAIN:TC-REC-028` 통과<br>SQLite 엔진 `EngineIntegration.staleTokenIsRefused` 통과 |
| TC-SYS-003 | INTEGRATION | SQLite 엔진 `EngineIntegration.diagnosticRetention` 통과 |
| TC-SYS-006 | INTEGRATION | SQLite 엔진 `EngineIntegration.unknownLedgerSchemaBlocksDimming` 통과<br>SQLite 엔진 `EngineIntegration.failedQueryIsNotAnEmptyLedger` 통과 |

## 4. 실기기·에뮬레이터 실행

실기기 결과는 OS 어댑터와 저장소를 실제 환경에서 확인한 것이다. Instagram 알림과 단축어 자동화가 빠져 있으므로 INTEGRATION·DEVICE 케이스를 PASS로 바꾸지 않는다.

- iOS 실기기 iPhone 12 Pro, iOS 27.0.1 (24A446): 30/31 통과
  - 기존 결과 파일: `reports/device-2026-10-11/installer-final.xcresult` (이번 명령에서 기기 시험을 재실행하지 않음)
  - 통과 `testAppModelBrightnessTestConfirmsDimAndRestore`
  - 통과 `testBrightnessChangeIsAppliedAsynchronously`
  - 통과 `testBrightnessUnitsAreExplicitAndRejectInvalidValues`
  - 실패 `testBundledAutomationTemplatesAreSigned`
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

없음
