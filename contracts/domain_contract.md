# ReelDim 도메인 계약 v3.1.0

기준일: 2026-10-31 · 구현: `ios/ReelDimCore/Sources/ReelDimCore`, `android/core/src/main/kotlin/app/reeldim/core`

이 문서는 `01_functional_spec.md`의 상태 모델을 결정적으로 구현하기 위한 규범이다. 두 구현은 같은 입력에 대해 바이트 단위로 같은 정규 트레이스를 내야 한다(TC-SYS-010, `tools/compare_replay.py`).

## 0. v3.1 변경 요약

- **쓰기 요청과 효과 관측을 분리한다.** 실행기가 쓴 레벨은 `EFFECT_CLAIMED`이며 `COMMITTED`가 아니다.
- iOS 저널의 `claimedAt`이 `EFFECT_CLAIMED`를 표현한다. `phase`는 `ISSUED`로 남고, 다음 실행의 독립 읽기만 `COMMITTED`를 부여한다.
- `validatedBrightness`(구버전 import 호환)와 `claimedBrightness`는 모두 claim 경로로만 들어간다. `observedBrightness`만 `acknowledge` 경로로 들어간다.
- claim된 작업은 결과 시간 초과(45초)로 `RECOVERY_REQUIRED`가 되지 않는다. 다음 읽기가 patch면 commit, preimage면 indeterminate/recovery, 제3값이면 소유권 해제로 판정한다.
- `INV-13`~`INV-15`를 추가한다. 기존 `INV-01`~`INV-12`와 정규 트레이스는 바뀌지 않는다.

### v3.0 변경 요약

- 감광 대상이 Instagram 하나에서 **사용자가 선택한 앱 집합**으로 넓어졌다.
- 진입 감광과 알림 도착 감광이 앱별 플래그로 분리됐다.
- 알림 감광 세션은 **상단 배너 노출 시간**(`bannerVisibleMs`) 또는 알림 제거로 끝난다.
- Instagram은 `verifiedWording` 프리셋으로 기존 릴스 알림/클릭/45초 동작을 그대로 유지한다.
- v1 상태와 v1 시나리오 이벤트 이름은 호환 계층에서만 해석한다.
- 알림마다 독립 lease를 저장한다. Android는 HMAC key·generation을 정확히 비교하고, iOS는 자동화별 창 token으로 정확히 종료한다.
- 밝기는 여전히 단일 세션만 소유한다. 겹친 창은 같은 미결 dim 작업을 검증할 수 있고, 각 End는 자기 lease 하나만 닫는다.
- 진입 hold와 알림 lease를 분리해 진입이 배너보다 오래 유지되고, 외부 변경·저밝기 우회가 같은 알림 묶음에서 재감광을 일으키지 않는다.
- runtime 저장 schema 3은 schema 1/2의 활성 알림 세션과 진입 hold를 보존해 읽는다.

## 1. 값과 단위

| 항목 | 정의 |
|---|---|
| 밝기 레벨 | 정수. iOS는 정규화 밝기 × 10000(0.15 → 1500), Android는 `Settings.System.SCREEN_BRIGHTNESS` raw 값 |
| 목표 레벨 | iOS `floor(t × 10000 + 0.5)`, Android `clamp(floor(t × 255 + 0.5), 1, 255)` — 기본 1500 / 38 |
| 소유권 허용오차 | iOS 100(= 0.01), Android 1 raw 단계 |
| 이미 낮음 판정 | 관측 레벨 ≤ 목표 레벨이면 BYPASSED. 허용오차를 적용하지 않는다 |
| 유효 관측 범위 | iOS 0–10000이고 모드 없음, Android 0–255이고 모드 있음. 그 밖은 읽기 실패 |
| 시간 | 이벤트의 `at`은 같은 `epoch`(부팅 구간) 안에서 연속 단조 밀리초. 벽시계는 쓰지 않는다 |
| Android 알림 generation | 알림 버전의 동일성을 비교하는 불투명 토큰이다. 숫자 대소로 신구를 판단하지 않는다. 최신 관측 콜백의 분류로 갱신하고, 클릭은 토큰 일치로 검증한다 |
| 설정 유효 범위 | `targetBrightness` 유한값 0.01–1.00, `iosValidityMs` 정수 0–300000, `bannerVisibleMs` 정수 1000–8000. 하나라도 어긋나면 변경 전체를 거부 |
| 대상 | `Target{id, label, entry, notification, verifiedWording}` 최대 20개. id는 비어 있거나 중복될 수 없다. `verifiedWording`은 `id == com.instagram.android`에서만 허용한다. `entry`/`notification`과 함께 켤 수 있다(2026-10-28) |
| iOS 알림 창 | `bannerVisibleMs`는 알림 자동화가 기다린 뒤 복구하는 시간이다. 사용자가 스와이프로 지우는 순간이 아니라 배너가 자동으로 사라지는 시간을 근사한다 |

## 2. 상태

세션이 없으면 후보 유무로 `IDLE`/`ARMED`를 파생한다. 세션 상태는 `WAITING_ENTRY`, `PREPARING`, `DIMMED`, `BYPASSED`, `USER_CONTROLLED`, `RESTORING`, `RECOVERY_REQUIRED`다. `PREPARING`/`RESTORING`은 내부 단계 `READING → PERSISTING → AWAITING_ISSUE → ISSUED`를 가진다.

`effectiveEnabled = enabled ∧ readiness = READY ∧ 세션 ≠ RECOVERY_REQUIRED`. 후보 기록과 신규 세션 시작은 이 값이 참일 때만 한다. 이탈·OFF에 따른 정리는 이 값과 무관하게 한다.

세션은 `targetId`, `startedBy(ENTRY·NOTIFICATION·LEGACY_CLICK·MANUAL)`, `notificationKey`, `restoreDeadline`, `notificationWindowId`를 가진다. `RuntimeState`는 `entryHoldTarget`, `notificationDimSuppressed`, `notificationWindows[]`도 보유한다. `entryHoldTarget`은 현재 열린 대상 앱을, `notificationDimSuppressed`는 현재 hold 묶음에서 자동 재감광 금지를 나타낸다.

각 `NotificationWindow`는 고유 `windowId`, `targetId`, `deadlineAt`, 선택적인 Android `key`(HMAC)·`generation`, `operationId`, 마이그레이션용 `legacySessionId`, overflow 표시를 가진다. key·내용·앱 이름은 저장하지 않는다. 일반 lease는 최대 128개이며 대상별 보수적 overflow lease 하나씩을 더 둘 수 있다. overflow token도 미결 dim 작업을 검증할 수 있지만 End/제거로 조기 종료하지 않는다. 최신 알림의 기한까지 유지하며, overflow는 기한과 같거나 지난 첫 이벤트에서 자동 만료한다.

## 3. 이벤트

모든 이벤트는 `at`, `epoch`, `installationId`를 가진다. `PROCESS_RESTARTED`, `CLOCK_DISCONTINUITY` 외의 이벤트는 `installationId`나 `epoch`가 현재 상태와 다르면 진단만 남기고 무시한다(INV-12).

| 이벤트 | 필드 | 출처 |
|---|---|---|
| `REEL_CANDIDATE_OBSERVED` | — | iOS 자동화 A (Instagram 프리셋) |
| `NOTIFICATION_UPDATED` | targetId, packageName, personalProfile, key(HMAC), generation, classification, isGroupSummary | Android 게시/갱신/재연결 재분류 |
| `NOTIFICATION_REMOVED` | targetId, key, generation, reason(CLICK·CANCEL·CANCEL_ALL·APP_CANCEL·GROUP_SUMMARY_CANCELED·OTHER) | Android |
| `TARGET_ENTRY_OBSERVED` | targetId | Android 전경 관측, iOS 앱 열림 자동화 |
| `TARGET_EXIT_OBSERVED` | targetId | iOS 앱 닫힘 자동화 |
| `TARGET_NOTIFICATION_OBSERVED` | targetId | iOS 알림 자동화(키·내용 없음) |
| `NOTIFICATION_WINDOW_LEASE_ENDED` | windowId | iOS 알림 자동화별 창 종료 |
| `NOTIFICATION_WINDOW_ENDED` | sessionId | v1/v2 자동화가 보낸 이전 세션 종료 token 호환 |
| `OTHER_APP_FOREGROUND_CONFIRMED` | — | Android, 대상이 아닌 앱이 500ms 연속 전경 |
| `SCREEN_LOCK_OBSERVED` | — | Android 화면 꺼짐/키가드 |
| `SETTINGS_CHANGED` | 부분 설정(targets, bannerVisibleMs 포함) | 사용자 |
| `CAPABILITY_CHANGED` | readiness, reason | 준비 상태 평가 |
| `BRIGHTNESS_OBSERVED` | sessionId, purpose(DIM·RESTORE), 관측값 또는 실패 | 실행기 |
| `EXTERNAL_SETTING_CHANGE_OBSERVED` | 관측값 | Android 설정 변경 감시 |
| `SNAPSHOT_PERSISTED` / `SNAPSHOT_PERSIST_FAILED` | opId | 감광 스냅샷 저장 결과 |
| `JOURNAL_PERSISTED` / `JOURNAL_PERSIST_FAILED` | opId | 복구 명령 저널 저장 결과 |
| `OPERATION_ISSUED` | opId | 실행기의 쓰기 직전 검증 요청 |
| `OPERATION_VERIFIED` | opId, 쓰기 후 읽은 값 | 실행기 |
| `OPERATION_FAILED_NO_EFFECT` | opId, 읽은 값(선택) | 쓰기가 하나도 실행되지 않음 |
| `OPERATION_INDETERMINATE` | opId | 결과를 읽을 수 없음 |
| `PROCESS_RESTARTED` | foregroundTarget(targetId·""·null) | 새 프로세스의 첫 이벤트 |
| `CLOCK_DISCONTINUITY` | 새 epoch | 시계 연속성 상실 |
| `TIME_ADVANCED` | — | 가상 시간 경과. 기한 판정만 일으킨다 |
| `MANUAL_RESTORE_REQUESTED` | — | 사용자 |
| `RECOVERY_DISMISSED` | — | 다음 밝기 읽기가 앱 적용값이 아님(이미 돌아옴·적용 안 됨·사용자 변경) |
| `DATA_RESET_REQUESTED` | — | 사용자 |

v1 이벤트 이름(`INSTAGRAM_ENTRY_OBSERVED`, `INSTAGRAM_EXIT_OBSERVED`, `instagramForeground` 불리언)은 시나리오 러너와 앱 호환 계층에서만 Instagram 대상 id로 변환한다. 프로덕션 리듀서는 새 이름만 받는다.

## 4. 명령

`READ_BRIGHTNESS`, `PERSIST_SNAPSHOT`, `PERSIST_JOURNAL`, `ISSUE_OPERATION`, `WRITE_BRIGHTNESS`, `WRITE_AUTO_BRIGHTNESS_MODE`, `SHOW_RECOVERY_STATUS`, `RECORD_DIAGNOSTIC`, `WIPE_RUNTIME_DATA`.

후보는 런타임 상태의 일부로 상태와 함께 저장하므로 별도 `CLEAR_CANDIDATE` 명령은 두지 않는다.

**쓰기 검증 관문.** `ISSUE_OPERATION`을 받은 실행기는 쓰기 직전에 저장소 트랜잭션 안에서 `OPERATION_ISSUED`를 보낸다. 리듀서가 그 명령의 `WRITE_*`를 돌려준 경우에만, 그리고 그 트랜잭션이 커밋된 뒤에만 OS에 쓴다. 이탈·OFF·만료로 이미 취소된 명령은 이 관문에서 거부된다(TC-REC-008, iOS `ValidateOperation`). 허가 여부는 해당 트랜잭션이 반환한 쓰기 명령으로 판정한다. 트랜잭션 밖의 이전 상태와 이후 상태를 비교하면 다른 프로세스의 발행을 자신의 허가로 오인할 수 있다.

**결과 판정은 관측으로 한다.** 실행기의 "성공" 신호를 믿지 않는다. 쓰기 후 읽은 값을 필드별로 비교한다.

- 감광: 의도값과 일치한 필드만 적용된 것으로 본다. 밝기 값은 기준값에서 허용 오차를 넘게 떠나 의도값 쪽 구간 안에 있으면 일치로 본다(iOS가 쓰기를 서서히 반영하는 중의 읽기, 2026-10-29). 하나도 없으면 `FAILED_NO_EFFECT`로 종료. 일부만이면 적용된 필드를 즉시 보상 복구(TC-REC-015).
- 복구: 모든 필드가 원래 값이면 완료. 어떤 필드가 여전히 앱 적용값이면 효과 없음 → `RECOVERY_REQUIRED`. 남은 필드가 모두 제3의 값이면 외부 변경으로 보고 소유권을 반납하고 종료(TC-REC-019).

쓰기 순서: 감광은 모드(MANUAL) → 밝기, 복구는 밝기 → 모드.

## 5. 전이 규칙 요약

| 상황 | 결과 |
|---|---|
| 후보 수신, `effectiveEnabled` 거짓 | 기록하지 않음(TC-CFG-002) |
| 대상 진입, `entry=true`, 세션 없음 | 즉시 `PREPARING`, 감광 |
| 대상 진입, 같은 대상의 NOTIFICATION 세션 | `startedBy=ENTRY`, `notificationKey=null`, `restoreDeadline=null`로 승격 |
| 대상 진입, 다른 대상 세션 활성 | 현재 세션 `cleanup("TARGET_SWITCH")` 후 복구. 어댑터가 새 대상 진입을 1회 재생 |
| 대상 진입, `verifiedWording=true` | iOS는 후보 소비·45초 규칙, Android는 클릭·진입 규칙 유지 |
| 조합 대상(`verifiedWording`+`entry`/`notification`) | `entry`가 켜졌거나 같은 대상의 알림 창이 살아 있으면 일반 진입으로 처리하고 iOS 후보는 소비한다. 아니면 릴스 규칙. 같은 대상의 배너 세션 중에도 릴스 후보를 기록한다. Android 알림은 릴스 후보와 배너 창을 모두 만들며, 창이 처리한 클릭은 같은 키의 후보도 소비한다 |
| 일반 대상 알림, `notification=true` | 고유 lease 추가. 감광 세션이 없으면 하나 시작하고, 세션이 있으면 단일 밝기 소유권을 공유 |
| Android 같은 target·key·generation 갱신 | 같은 lease의 만료 시각만 갱신 |
| Android 같은 target·key, 다른 generation | 이전 lease를 교체. 지연된 옛 generation의 제거는 무시 |
| lease 수가 한도 초과 | 대상별 overflow lease로 보수적으로 보호, 최대 배너 기한 뒤 자동 해제 |
| 일반 대상 알림, `notification=false` | 후보/세션 없음 |
| Android `NOTIFICATION_REMOVED(CLICK)` | 해당 key·generation lease를 지우고 `entryHoldTarget`으로 승격. 다른 lease가 있어도 클릭된 창만 끝난다 |
| Android 그 외 제거 | 정확히 일치하는 target·key·generation lease만 즉시 종료 |
| iOS 창 종료 | 그 `windowId` lease 하나만 제거. 다른 창이 남아 있으면 복구하지 않는다 |
| 모든 알림 lease 만료, 진입 hold 없음 | `BANNER_HIDDEN` 후 복구 |
| iOS `Validate/Acknowledge` | live 창 token을 그 창의 operationId로 해석. 미결 단일 dim은 모든 live 창 token이 검증할 수 있고 한 번만 발행된다 |
| iOS End token 불일치/중복 | 무시. 다른 창을 종료하지 않는다 |
| 미발행 restore 중 새 알림 | 준비된 restore만 취소하고 기존 dim 유지 |
| 발행된 또는 수동 restore 중 새 알림 | restore 결과를 기다린다. lease가 여전히 살아 있으면 복구 후 한 번 새 dim 세션을 시작한다 |
| 외부 brightness 변경 또는 목표 이하 BYPASSED | 앱 소유권을 반납하거나 `notificationDimSuppressed`를 켠다. 남은 같은 묶음의 알림은 재감광하지 않는다. 명시적인 대상 진입 hold는 이 억제의 영향을 받지 않는다 |
| OFF, 대상 제거, 수동 복구, reset, lock, readiness 상실, epoch 변경 | 관련 hold와 lease를 정리한 뒤 기존 소유권 복구 규칙을 적용한다 |
| Android 클릭(Instagram 프리셋) | 같은 key·generation의 REEL_SHARE 후보일 때만 `WAITING_ENTRY`(기한 10000ms). 최근 2000ms 안의 Instagram 전경 관측이 있으면 바로 `PREPARING` |
| `WAITING_ENTRY` 중 다른 앱 전경 | 무시. 화면 잠금이나 기한 초과만 취소 |
| 감광 직전 읽기 | 실패 → 쓰기 없이 종료, readiness DEGRADED. 목표 이하 → BYPASSED. Android 자동 밝기이고 동의 없음 → 종료 |
| `ISSUED` 이후 이탈/OFF | 결과를 기다렸다가 적용됐으면 바로 복구(TC-REC-009) |
| `ISSUED` 이후 45000ms 결과 없음 | `INDETERMINATE` → `RECOVERY_REQUIRED`(TC-REC-028) |
| 같은 부팅 구간 재시작 | 쓰기 결과를 모르는 명령은 `RECOVERY_REQUIRED`. `DIMMED`이고 foregroundTarget이 세션 대상과 다르면 복구 |
| 재부팅(새 epoch) | 후보 폐기. 쓰기가 있었던 세션은 `RECOVERY_REQUIRED`. 화면이 여전히 앱 적용값일 때만 원래 값으로 되돌린다 |
| 다른 설치의 상태 | 런타임 상태 전체 폐기(설정만 유지), readiness NEEDS_SETUP |
| 세션 중 대상 삭제/OFF | 적용 후 `cleanup("TARGET_REMOVED")`/`cleanup("OFF")` |
| `RECOVERY_REQUIRED` | 사용자에게 묻지 않는다. 다음 밝기 읽기에서 어떤 필드가 여전히 앱 적용값이면 `MANUAL_RESTORE_REQUESTED`, 아니면 `RECOVERY_DISMISSED`로 끝낸다. 복구가 다시 실패하면 앱 화면은 유지로 끝내고 직접 맞추라고 안내한다 |
| 데이터 초기화 | 앱이 낮춘 값이 있으면 먼저 복구. 복구 확인 후에만 지운다 |

## 6. 저널

단계는 `PREPARED → ISSUED → COMMITTED`이고 실패는 `CANCELLED`, `FAILED_NO_EFFECT`, `INDETERMINATE`다. 결과 관측과 확정이 같은 트랜잭션에서 일어나므로 `VERIFIED`를 별도 단계로 저장하지 않는다. 열린 항목(PREPARED·ISSUED)은 기기당 최대 1개(INV-03). 닫힌 항목은 현재 세션 것과 최근 20개만 보존한다.

v3.1: 쓰기 실행 후 독립 읽기 전에는 `phase = ISSUED`이고 `claimedAt != nil`이다. 이 의미 상태를 `EFFECT_CLAIMED`라 부른다. `COMMITTED`는 `OPERATION_VERIFIED`(독립 읽기)에서만 기록한다. claim된 항목은 결과 시간 초과 대상이 아니다.

## 7. 발신자 선택 (Android MVP2 — 2026-10-26)

순수 도메인 이벤트·상태·정규 트레이스는 변경하지 않는다. Android 네이티브 엔진은 `NOTIFICATION_UPDATED`를 줄이기 전, 같은 SQLite 트랜잭션에서 선택 설정과 `SenderEvidence`의 세대·HMAC 식별값·정확한 이름을 검사한다. 선택 모드에서 증거 없음/일반 호출/선택 없음/불일치는 `UNKNOWN`으로 낮추므로 기존 경로가 모든 발신자를 허용하지 않는다. `NON_REEL`을 발신자 일치만으로 `REEL_SHARE`로 승격하지 않는다. 이 관문은 **Instagram verified 프리셋**에만 적용하며, 일반 대상은 본문을 읽지 않는다.

`Person.key`의 고유성 범위는 알림 제공 앱/개인 프로필의 로컬 계약이며 Instagram 계정 인증이 아니다. 공개 MessagingStyle의 명시적 비그룹·단일 key/이름 증거만 사용하며 Title만으로 대체하지 않는다. 실제 Instagram이 해당 증거를 주는지는 기기별 검증 전 미확인이다. iOS에는 안전한 고유 발신자 전달 경로가 없어 선택 모드를 노출하지 않으며 기존 A/B/C 계약만 유지한다.

범위·선택 변경은 세대 회전·후보 삭제·설정 revision 증가를 원자적으로 커밋하고 이전 세대의 지연 알림/선택 동작을 거부한다. 활성 세션/미리 보기/복구 중 변경은 거부하여 기존 기준값·저널을 보존한다. 데이터 초기화의 기존 복구 보호를 통과한 뒤에만 선택을 삭제한다. 알림 generation은 여전히 불투명 **동일성 토큰**이며 숫자 비교로 신구를 판단하지 않는다.

## 8. 정규 트레이스

트레이스 한 줄은 `이벤트 | 명령들 | 상태`이며 형식은 `Canonical.swift`/`Canonical.kt`가 정의한다. 상태에는 `fg`, `banner`, `targets`, `cand`, `entry`, `suppressed`, `windows`, 세션의 `tgt`/`by`/`nkey`/`rdeadline`/`nwindow`가 포함된다. `label`은 플랫폼 간 결정성을 위해 포함하지 않는다. 실수는 NaN/Inf를 이름으로, 나머지는 소수 6자리로 쓴다.

## 9. 불변식

- `INV-01` 사용자가 해당 앱의 `notification`을 켜지 않으면 알림은 쓰기를 유발하지 않는다. 켠 경우 각 알림은 유한 lease를 만들고, 하나의 밝기 세션만 소유한다. 모든 lease가 끝나면 진입 hold가 없는 한 복구한다.
- `INV-02` 신규 감광 명령은 감광 직전 관측한 설정값보다 큰 값을 요청하지 않는다.
- `INV-03` 기기·사용자 프로필당 활성 세션 및 미결 밝기 명령은 각각 최대 1개다.
- `INV-04` 복구 스냅샷은 최초 쓰기 이전에 저장하고 세션 동안 불변이다.
- `INV-05` 실제 쓰기가 없었던 BYPASSED 세션은 복구 쓰기를 만들지 않는다.
- `INV-06` 소비된 후보는 다음 진입의 근거로 재사용되지 않는다.
- `INV-07` 설정 OFF/준비 미완료/복구 필요 상태에서 신규 감광이 없다.
- `INV-08` 현재 세션과 다른 명령의 완료는 현재 세션을 완료시키지 않는다.
- `INV-09` 소유권을 잃은 밝기 수치는 자동 복구하지 않는다.
- `INV-10` 기본값에는 시간 경과 기반 정상 복구가 없다. 예외는 사용자가 켠 알림 감광 세션의 유한 창(`bannerVisibleMs`)뿐이다.
- `INV-11` 종료 로그만으로 OS 복구 성공을 판정하지 않는다.
- `INV-12` 후보·저널·스냅샷은 다른 기기로 이동해 실행 근거가 되지 않는다.
- `INV-13` 독립 관측 없는 `COMMITTED`는 존재하지 않는다.
- `INV-14` 쓰기 요청값·실행기 성공 신호는 효과의 증거가 아니다. `EFFECT_CLAIMED`는 성공이 아니다.
- `INV-15` 한 실행에서 같은 필드에 대한 쓰기는 최대 1회다. 복구는 별도 실행의 읽기로 판정한다.

## 10. 저장 schema 3 마이그레이션

- schema 1/2 행만 구형 세션 필드로부터 hold를 유추한다. schema 3은 `entryHoldTarget = null`도 명시 상태로 간주하며, JSON 디코딩 시 임의 hold를 부활시키지 않는다.
- schema 1/2의 활성 `startedBy=NOTIFICATION` 세션이 복구 중·우회·복구 필요 상태가 아니면 `legacy:<sessionId>` lease로 옮긴다. `restoreDeadline`이 없으면 저장된 `lastAt + bannerVisibleMs`를 사용한다. Android key는 저장된 HMAC 값만 보존하고 generation은 미상(null)으로 남긴다.
- 구형 session/op token은 `legacySessionId` 또는 그 세션의 dim operation으로 계속 해석한다. 새 iOS 자동화는 반환된 `windowId`를 저장하고 창별 End에 사용한다.
- Android는 SQLite 행의 schema를 `StateCodec.decode(body, schema)`에 전달한다. iOS Store는 schema 1/2 JSON 디코딩 뒤 `migrateLegacyRuntimeState()`를 부르고, schema 3에는 부르지 않는다.
- 디코딩 후 창 개수(128개 일반 lease + 대상 최대 20개 overflow)·고유 ID·target·기한을 검증한다. 손상 상태는 밝기 쓰기를 차단한다.

## 11. v3.1.0 개정 반영 (2026-10-31)

이 절은 v3.0.0의 §1–§10을 대체하지 않는다. 2026-10-31 실기기·코드 검증에서 확인된 공백을 v3.1.0으로 확정한 기록이다. §1–§10과 `INV-01`~`INV-15`가 함께 적용된다.

### 11.1 확인된 결함

- iOS 알림 경로가 쓰기 직전에 읽은 요청값을 `OPERATION_VERIFIED`의 관측값으로 사용했다(`AutomationIntents.swift`의 `validatedBrightness`). 요청값은 관측이 아니다.
- 저널의 `COMMITTED`가 독립 읽기 없이도 부여될 수 있었다. "쓰기 요청됨"과 "효과 확인됨"이 같은 단계로 취급됐다.
- 결과: 화면이 실제로 바뀌지 않았는데 성공으로 기록되고, 이후 복구 기준값이 오염될 수 있었다.

### 11.2 확정 구현

1. `JournalEntry.claimedAt`이 `EFFECT_CLAIMED`를 표현한다. `phase`는 `ISSUED`로 유지한다. `effectClaimed`는 `phase == .issued && claimedAt != nil`이다.
2. `AcknowledgeOperationIntent`의 우선순위는 `observedBrightness` → `acknowledge`, 없으면 `claimedBrightness`(또는 구버전 `validatedBrightness`) → `claim`, 둘 다 없으면 앱 읽기 → `acknowledge`다.
3. `Engine.claim(token:claimed:)`은 op의 patch level과 claim 값이 허용오차 안에서 일치할 때만 `OPERATION_EFFECT_CLAIMED`를 기록한다. 불일치는 no-op이며 성공이 아니다.
4. `Engine.claimResolution`은 다음 실행의 독립 읽기로 claim을 판정한다. patch와 같으면 `OPERATION_VERIFIED`(COMMITTED), preimage와 같으면 `OPERATION_INDETERMINATE`(RECOVERY_REQUIRED), 제3값이면 `OPERATION_VERIFIED` 후 기존 소유권 해제 경로로 보낸다.
5. claim된 항목은 45초 결과 시간 초과에서 제외한다. 앱이 종료돼도 다음 실행의 읽기로 복구/확인한다.
6. 기존 `COMMITTED` 기록은 소급 승격하지 않는다. 과거 기록은 당시의 증거로만 남는다.
7. 새 C 자동화는 MolReel 알림만 받고, B 자동화는 대상 앱 알림만 받는다. 두 경로 모두 claim을 사용하며 실행당 쓰기는 1회다.

### 11.3 추가 불변식

- `INV-13` 독립 관측 없는 `COMMITTED`는 존재하지 않는다.
- `INV-14` 쓰기 요청값·실행기 성공 신호는 효과의 증거가 아니다. `EFFECT_CLAIMED`는 성공이 아니다.
- `INV-15` 한 실행에서 같은 필드에 대한 쓰기는 최대 1회다. 복구는 별도 실행의 읽기로 판정한다.

### 11.4 수용 기준과 증거

- 요청값만으로 `COMMITTED`가 되는 경로 0건: `claimAloneDoesNotCommitAndTheNextReadDoes` 외 3개 테스트 통과 (E1).
- claim 후 다음 읽기에서 commit/no-effect/recovery: `claimAlone…`, `claimThenBaselineRead…`, `claimedRestore…` 통과 (E1).
- claim이 timeout으로 recovery가 되지 않음: `claimIsNotTimedOutIntoRecovery` 통과 (E1).
- 기존 `INV-01`~`INV-12`와 정규 트레이스 유지: Swift 62 engine + 26 core/sim 테스트 통과, 156 시나리오 통과 (E1).
- 12 Pro 실기기 확인은 `reports/architecture-review-2026-10-31/REPORT.ko.md` §18 대장에서 E2로 갱신한다.
