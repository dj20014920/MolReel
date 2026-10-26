# ReelDim 도메인 계약 v1.0.1

기준일: 2026-10-09 · 구현: `ios/ReelDimCore/Sources/ReelDimCore`, `android/core/src/main/kotlin/app/reeldim/core`

이 문서는 `01_functional_spec.md`의 상태 모델을 결정적으로 구현하기 위한 규범이다. 두 구현은 같은 입력에 대해 바이트 단위로 같은 정규 트레이스를 내야 한다(TC-SYS-010, `tools/compare_replay.py`).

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
| 설정 유효 범위 | `targetBrightness` 유한값 0.01–1.00, `iosValidityMs` 정수 0–300000. 하나라도 어긋나면 변경 전체를 거부 |

## 2. 상태

세션이 없으면 후보 유무로 `IDLE`/`ARMED`를 파생한다. 세션 상태는 `WAITING_ENTRY`, `PREPARING`, `DIMMED`, `BYPASSED`, `USER_CONTROLLED`, `RESTORING`, `RECOVERY_REQUIRED`다. `PREPARING`/`RESTORING`은 내부 단계 `READING → PERSISTING → AWAITING_ISSUE → ISSUED`를 가진다.

`effectiveEnabled = enabled ∧ readiness = READY ∧ 세션 ≠ RECOVERY_REQUIRED`. 후보 기록과 신규 세션 시작은 이 값이 참일 때만 한다. 이탈·OFF에 따른 정리는 이 값과 무관하게 한다.

## 3. 이벤트

모든 이벤트는 `at`, `epoch`, `installationId`를 가진다. `PROCESS_RESTARTED`, `CLOCK_DISCONTINUITY` 외의 이벤트는 `installationId`나 `epoch`가 현재 상태와 다르면 진단만 남기고 무시한다(INV-12).

| 이벤트 | 필드 | 출처 |
|---|---|---|
| `REEL_CANDIDATE_OBSERVED` | — | iOS 자동화 A |
| `NOTIFICATION_UPDATED` | packageName, personalProfile, key(HMAC), generation, classification, isGroupSummary | Android 게시/갱신/재연결 재분류 |
| `NOTIFICATION_REMOVED` | key, generation, reason(CLICK·CANCEL·CANCEL_ALL·APP_CANCEL·GROUP_SUMMARY_CANCELED·OTHER) | Android |
| `INSTAGRAM_ENTRY_OBSERVED` | — | iOS 자동화 B, Android 전경 관측 |
| `INSTAGRAM_EXIT_OBSERVED` | — | iOS 자동화 C, iOS에서 ReelDim 앱이 전면에 온 경우 |
| `OTHER_APP_FOREGROUND_CONFIRMED` | — | Android, 다른 앱이 500ms 연속 전경 |
| `SCREEN_LOCK_OBSERVED` | — | Android 화면 꺼짐/키가드 |
| `SETTINGS_CHANGED` | 부분 설정 | 사용자 |
| `CAPABILITY_CHANGED` | readiness, reason | 준비 상태 평가 |
| `BRIGHTNESS_OBSERVED` | sessionId, purpose(DIM·RESTORE), 관측값 또는 실패 | 실행기 |
| `EXTERNAL_SETTING_CHANGE_OBSERVED` | 관측값 | Android 설정 변경 감시 |
| `SNAPSHOT_PERSISTED` / `SNAPSHOT_PERSIST_FAILED` | opId | 감광 스냅샷 저장 결과 |
| `JOURNAL_PERSISTED` / `JOURNAL_PERSIST_FAILED` | opId | 복구 명령 저널 저장 결과 |
| `OPERATION_ISSUED` | opId | 실행기의 쓰기 직전 검증 요청 |
| `OPERATION_VERIFIED` | opId, 쓰기 후 읽은 값 | 실행기 |
| `OPERATION_FAILED_NO_EFFECT` | opId, 읽은 값(선택) | 쓰기가 하나도 실행되지 않음 |
| `OPERATION_INDETERMINATE` | opId | 결과를 읽을 수 없음 |
| `PROCESS_RESTARTED` | instagramForeground(true·false·unknown) | 새 프로세스의 첫 이벤트 |
| `CLOCK_DISCONTINUITY` | 새 epoch | 시계 연속성 상실 |
| `TIME_ADVANCED` | — | 가상 시간 경과. 기한 판정만 일으킨다 |
| `MANUAL_RESTORE_REQUESTED` | — | 사용자 |
| `RECOVERY_DISMISSED` | — | 사용자가 "지금 밝기 유지"를 고름 |
| `DATA_RESET_REQUESTED` | — | 사용자 |

## 4. 명령

`READ_BRIGHTNESS`, `PERSIST_SNAPSHOT`, `PERSIST_JOURNAL`, `ISSUE_OPERATION`, `WRITE_BRIGHTNESS`, `WRITE_AUTO_BRIGHTNESS_MODE`, `SHOW_RECOVERY_STATUS`, `RECORD_DIAGNOSTIC`, `WIPE_RUNTIME_DATA`.

후보는 런타임 상태의 일부로 상태와 함께 저장되므로 별도 `CLEAR_CANDIDATE` 명령은 두지 않는다.

**쓰기 검증 관문.** `ISSUE_OPERATION`을 받은 실행기는 쓰기 직전에 저장소 트랜잭션 안에서 `OPERATION_ISSUED`를 보낸다. 리듀서가 그 명령의 `WRITE_*`를 돌려준 경우에만, 그리고 그 트랜잭션이 커밋된 뒤에만 OS에 쓴다. 이탈·OFF·만료로 이미 취소된 명령은 이 관문에서 거부된다(TC-REC-008, iOS `ValidateOperation`). 허가 여부는 해당 트랜잭션이 반환한 쓰기 명령으로 판정한다. 트랜잭션 밖의 이전 상태와 이후 상태를 비교하면 다른 프로세스의 발행을 자신의 허가로 오인할 수 있다.

**결과 판정은 관측으로 한다.** 실행기의 "성공" 신호를 믿지 않는다. 쓰기 후 읽은 값을 필드별로 비교한다.

- 감광: 의도값과 일치한 필드만 적용된 것으로 본다. 하나도 없으면 `FAILED_NO_EFFECT`로 종료. 일부만이면 적용된 필드를 즉시 보상 복구(TC-REC-015).
- 복구: 모든 필드가 원래 값이면 완료. 어떤 필드가 여전히 앱 적용값이면 효과 없음 → `RECOVERY_REQUIRED`. 남은 필드가 모두 제3의 값이면 외부 변경으로 보고 소유권을 반납하고 종료(TC-REC-019).

쓰기 순서: 감광은 모드(MANUAL) → 밝기, 복구는 밝기 → 모드.

## 5. 전이 규칙 요약

| 상황 | 결과 |
|---|---|
| 후보 수신, `effectiveEnabled` 거짓 | 기록하지 않음(TC-CFG-002) |
| iOS 후보 수신, 세션 있음 또는 Instagram 전경으로 알려짐 | 기록하지 않음(LATE_CANDIDATE) |
| iOS 진입 | 기록된 후보는 결과와 무관하게 모두 소진. `0 ≤ 진입 − 후보 ≤ 45000`이고 같은 기기·부팅 구간이면 세션 시작 |
| Android 클릭 | 같은 key·generation의 REEL_SHARE 후보일 때만 `WAITING_ENTRY`(기한 10000ms). 최근 2000ms 안의 Instagram 전경 관측이 있으면 바로 `PREPARING` |
| `WAITING_ENTRY` 중 다른 앱 전경 | 무시(Instagram이 아직 뜨는 중일 수 있음). 화면 잠금이나 기한 초과만 취소 |
| 감광 직전 읽기 | 실패 → 쓰기 없이 종료, readiness DEGRADED. 목표 이하 → BYPASSED. Android 자동 밝기이고 동의 없음 → 종료 |
| `ISSUED` 이후 이탈/OFF | 결과를 기다렸다가 적용됐으면 바로 복구(TC-REC-009) |
| `ISSUED` 이후 15000ms 결과 없음 | `INDETERMINATE` → `RECOVERY_REQUIRED`(TC-REC-028) |
| 같은 부팅 구간 재시작 | 쓰기 결과를 모르는 명령은 `RECOVERY_REQUIRED`. `DIMMED`이고 Instagram 비전경 확인 → 복구 |
| 재부팅(새 epoch) | 후보 폐기. 쓰기가 있었던 세션은 `RECOVERY_REQUIRED`(자동 복구 금지) |
| 다른 설치의 상태 | 런타임 상태 전체 폐기(설정만 유지), readiness NEEDS_SETUP |
| `RECOVERY_REQUIRED` | 사용자 수동 복구 또는 "지금 밝기 유지"로만 끝난다 |
| 데이터 초기화 | 앱이 낮춘 값이 있으면 먼저 복구. 복구 확인 후에만 지운다 |

## 6. 저널

단계는 `PREPARED → ISSUED → COMMITTED`이고 실패는 `CANCELLED`, `FAILED_NO_EFFECT`, `INDETERMINATE`다. 결과 관측과 확정이 같은 트랜잭션에서 일어나므로 `VERIFIED`를 별도 단계로 저장하지 않는다. 열린 항목(PREPARED·ISSUED)은 기기당 최대 1개(INV-03). 닫힌 항목은 현재 세션 것과 최근 20개만 보존한다.

## MVP2 네이티브 발신자 관문 — 2026-10-26

순수 도메인 이벤트·상태·정규 트레이스는 변경하지 않는다. Android 네이티브 엔진은 `NOTIFICATION_UPDATED`를 줄이기 전, 같은 SQLite 트랜잭션에서 선택 설정과 `SenderEvidence`의 세대·HMAC 식별값·정확한 이름을 검사한다. 선택 모드에서 증거 없음/일반 호출/선택 없음/불일치는 `UNKNOWN`으로 낮추므로 기존 경로가 모든 발신자를 허용하지 않는다. `NON_REEL`을 발신자 일치만으로 `REEL_SHARE`로 승격하지 않는다.

`Person.key`의 고유성 범위는 알림 제공 앱/개인 프로필의 로컬 계약이며 Instagram 계정 인증이 아니다. 공개 MessagingStyle의 명시적 비그룹·단일 key/이름 증거만 사용하며 Title만으로 대체하지 않는다. 실제 Instagram이 해당 증거를 주는지는 기기별 검증 전 미확인이다. iOS에는 안전한 고유 발신자 전달 경로가 없어 선택 모드를 노출하지 않으며 기존 A/B/C 계약만 유지한다.

범위·선택 변경은 세대 회전·후보 삭제·설정 revision 증가를 원자적으로 커밋하고 이전 세대의 지연 알림/선택 동작을 거부한다. 활성 세션/미리 보기/복구 중 변경은 거부하여 기존 기준값·저널을 보존한다. 데이터 초기화의 기존 복구 보호를 통과한 뒤에만 선택을 삭제한다. 알림 generation은 여전히 불투명 **동일성 토큰**이며 숫자 비교로 신구를 판단하지 않는다.

## 7. 정규 트레이스

트레이스 한 줄은 `이벤트 | 명령들 | 상태`이며 형식은 `Canonical.swift`/`Canonical.kt`가 정의한다. 실수는 NaN/Inf를 이름으로, 나머지는 소수 6자리로 쓴다.
