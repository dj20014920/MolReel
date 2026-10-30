# ReelDim — 상태 머신 및 통합 테스트 명세

버전: 1.0.1 · 기준일: 2026-10-08 · 개정일: 2026-10-09  
설정 원장: `03_default_config.json`  
대상 기능: `01_functional_spec.md`, 도메인 계약: `contracts/domain_contract.md`  
**실행 상태: UNIT 계층은 Swift·Kotlin 구현에서 실행했다(각 케이스의 상태 표시, `reports/verification_report.md`). INTEGRATION·DEVICE 계층은 NOT_RUN이다.** iPhone 12 Pro에서 실제 한국어 릴스 알림→단축어 A/B/C→15%→복구, 이미 앱 안에서 수신, 알림 숨김·삭제 후 직접 진입, 일반 DM 대조군을 확인했다(`reports/qa-live-2026-10-11/README.md`). iPhone 네이티브·UI 및 Android 에뮬레이터 시험도 부분 증거다. Galaxy와 전체 케이스 절차를 실행한 것은 아니므로 부분 증거를 케이스 통과로 세지 않는다.

## 1. 공통 테스트 전제

기본값은 기능 ON, 목표 15%, iPhone 후보 유효시간 45000ms(상한 포함), Instagram 이탈 시 복구, 타이머 복구 없음이다. 개별 케이스에 별도 설정이 없으면 readiness=READY, 정상 권한, 읽기 가능한 밝기, 동일 기기·같은 부팅 구간, 정상 트랜잭션 저장소를 전제한다. 단, 신규 설치와 권한/실행 수명 게이트 테스트는 준비 미완료를 명시한다.

정규화 밝기 기본값은 0.60이다. iOS 적용값은 0.15, Android 기준 네이티브 밝기는 153→38→153으로 시험한다. 제조사별 변환은 실제 어댑터의 raw값과 함께 기록한다. 목표값을 물리적 휘도나 타 기기와 동일한 밝기로 해석하지 않는다.

`예상 상태`가 여러 개인 케이스는 전제의 관측 결과에 따라 분기하는 통합/실패 시나리오다. 실제 테스트 구현에서는 분기별 독립 실행으로 나누고 해당 가드와 결과를 기록한다. 단위 테스트는 기대 분기를 고정하여 비결정적 PASS를 만들지 않는다.

## 2. 검증 계층과 오라클

| 계층 | 검증 대상 | 성공 판정 근거 |
|---|---|---|
| UNIT | pure reducer·분류기·ClockAdapter 계약·멱등·경계값 | 입력 이벤트, 상태 전이, 명령 개수/값, 불변 스냅샷, 원장 |
| INTEGRATION | OS 어댑터·권한·DB·App Intent 연동·경합 | 실제 API 결과와 읽기 확인, 프로세스 수명, 저널 일치 |
| DEVICE | 실제 Instagram·단축어 A/B/C·One UI/iOS·잠금·지연 | 실제 사용자 행동 정답표 + OS 이벤트/설정값 + 기기 환경 기록 |

순수 로직에 `REASON_CLICK`을 주입하는 시험은 Instagram이 실제 그 이벤트를 전달하는지 증명하지 않는다. 단축어를 수동 실행한 성공은 실제 릴스 알림 필터의 성공이 아니다. 화면 녹화만으로 하드웨어 밝기 변경을 판정하지 않으며, OS 설정값 읽기와 필요한 경우 노출을 고정한 외부 촬영/계측을 함께 사용한다.

## 3. 표준 이벤트·명령 계약

테스트 어댑터는 다음 의미의 이벤트를 제공한다. 명칭은 ReelDim의 내부 계약이며 OS의 동명 API를 주장하지 않는다.

```text
REEL_CANDIDATE_OBSERVED, NOTIFICATION_UPDATED, NOTIFICATION_REMOVED
TARGET_ENTRY_OBSERVED(targetId), TARGET_EXIT_OBSERVED(targetId), TARGET_NOTIFICATION_OBSERVED(targetId)
NOTIFICATION_WINDOW_ENDED(sessionId), OTHER_APP_FOREGROUND_CONFIRMED
INSTAGRAM_ENTRY_OBSERVED, INSTAGRAM_EXIT_OBSERVED (v1 aliases)
SETTINGS_CHANGED, CAPABILITY_CHANGED, SCREEN_LOCK_OBSERVED
BRIGHTNESS_OBSERVED, EXTERNAL_SETTING_CHANGE_OBSERVED
SNAPSHOT_PERSISTED, SNAPSHOT_PERSIST_FAILED, JOURNAL_PERSISTED, JOURNAL_PERSIST_FAILED
OPERATION_ISSUED, OPERATION_VERIFIED, OPERATION_FAILED_NO_EFFECT
OPERATION_INDETERMINATE, PROCESS_RESTARTED, CLOCK_DISCONTINUITY, TIME_ADVANCED
MANUAL_RESTORE_REQUESTED, RECOVERY_DISMISSED, DATA_RESET_REQUESTED
```

`TIME_ADVANCED`는 가상 시간 경과만 알리며 기한 판정 외의 동작을 일으키지 않는다(TC-REC-022, TC-AND-009). 필드와 처리 규칙은 `contracts/domain_contract.md` §3–§5에 있다.

공통 메타데이터는 `eventId`, `observedAt`, `installationId`, `clockEpoch`, `source`이며 원본 시각·알림 ID는 실제 제공된 경우에만 추가한다. 원본 타임스탬프가 없는 이벤트를 테스트가 임의로 보강하여 실기기 안정성을 부풀리지 않는다.

명령 스파이는 `READ_BRIGHTNESS`, `WRITE_BRIGHTNESS`, `WRITE_AUTO_BRIGHTNESS_MODE`, `PERSIST_SNAPSHOT`, `PERSIST_JOURNAL`, `ISSUE_OPERATION`, `SHOW_RECOVERY_STATUS`, `RECORD_DIAGNOSTIC`, `WIPE_RUNTIME_DATA`를 추적한다. 후보는 런타임 상태와 함께 저장되므로 `CLEAR_CANDIDATE`는 두지 않고 상태 비교로 검증한다. 모든 쓰기에는 sessionId/opId/revision과 입력값·결과가 연결되어야 한다.

## 4. 상태·가드 커버리지 기준

기능명세의 9개 세션 상태를 모두 커버한다. 모든 정의된 전이를 최소 한 번 재생하고, 주요 가드의 참/거짓 양쪽을 시험한다. 45초 경계·중복·원래값 불변·외부 변경·OFF 후 정리·저널 저장 실패·이탈과 쓰기 경합·오래된 ACK·재부팅 무효화가 필수 P0다.

가상 시간을 쓰며 실제 sleep에 의존하지 않는다. iOS의 0/44999/45000/45001ms를 각각 고정 시험한다. 순서 교란은 A→B→C, B→A→C, A→B→B→C, A→B→C→늦은ACK, A→B→C→B 등의 개별 이력으로 실행한다. 외부 OS 쓰기를 DB와 원자적인 것처럼 만드는 mock을 사용하지 않는다.

프로퍼티 기반 테스트는 재현 가능한 시드를 기록하고, 정상/실패/중복 이벤트의 조합에서 기능명세 INV-01~12를 검사한다. 구현은 SplitMix64 시드 1–10000으로 이력 10000개(약 50만 리듀서 단계)를 두 플랫폼에서 같은 순서로 생성하며, 이벤트 없이 알림만 있는 이력 2000개로 INV-01을 따로 확인한다. 실기기에서 관측되지 않은 이벤트를 mock으로 넣은 결과와 실제 지원 환경을 분리한다.

## 5. 결과 분류

- `REQUIREMENT`: 구현이 기대 결과와 다르면 결함. P0 미통과는 배포 차단.
- `KNOWN_LIMITATION`: 설계상 직접 구별하지 못하거나 OS 실행이 보장되지 않는 상황. 재현했다고 제품 정확성 PASS로 집계하지 않는다.
- `NOT_RUN`: 아직 실행 안 함. 본 카탈로그의 현재 공통 값.

자동화의 코드 준수율과 사용자가 의도한 ‘실제 릴스 알림 탭’ 판별 정확도는 별도 지표다. iOS 아이콘/일반 DM 오인식은 한계라고 설명하더라도 실제 오탐 집계에서 제외하지 않는다.

## 6. 테스트 카탈로그

각 케이스의 단계·기대값은 기계 판독용 `04_test_case_catalog.json`에도 동일하게 들어 있다. 해당 JSON은 테스트 설계 카탈로그이며 Swift/Kotlin/단축어 실기기 harness 구현 자체는 아니다.

### 6.1. 설정과 공통 계약 — 8건

#### TC-CFG-001 · 확정 기본 설정의 로딩

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-08, FR-13, FR-18  
사전조건: 신규 설치, 설정 저장소 없음  
입력/절차: 기본 설정을 로드한다  
기대 결과: enabled=true, targetBrightness=0.15, iOS validity=45000ms, restore=ON_INSTAGRAM_EXIT; scheduledRestoreAfterMs=null; readiness는 NEEDS_SETUP이며 실제 감광은 아직 허용되지 않음  
예상 상태: `IDLE`

#### TC-CFG-002 · 준비 미완료에서 활성화 설정 유지

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-13  
사전조건: enabled=true, readiness=NEEDS_SETUP, brightness=0.60  
입력/절차: 릴스 후보와 진입 이벤트를 입력한다  
기대 결과: 신규 밝기/모드 쓰기 0회; 활성화 의도와 준비 미완료를 따로 표시  
예상 상태: `IDLE`

#### TC-CFG-003 · 대기 중 OFF

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-11  
사전조건: ARMED, enabled=true  
입력/절차: 사용자가 기능을 끈 후 진입한다  
기대 결과: 후보 삭제, enabled=false; 밝기/모드 쓰기 0회  
예상 상태: `IDLE`

#### TC-CFG-004 · 감광 중 OFF는 정리 허용

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08, FR-10, FR-11  
사전조건: DIMMED, baseline=0.60, applied=current=0.15, 소유권 유지  
입력/절차: 사용자가 OFF로 바꾼다  
기대 결과: 새 감광 0회; 복구 0.60 요청 1회, 읽기 확인 후 원장 종료; enabled=false 유지  
예상 상태: `IDLE`

#### TC-CFG-005 · 활성 세션 중 설정 변경 격리

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-07, FR-17, FR-18  
사전조건: DIMMED, configRevision=1, baseline=0.60  
입력/절차: 설정 revision=2를 저장한다  
기대 결과: 현재 세션의 baseline/configRevision 불변; 설정 변경만으로 반복 감광 없음; 다음 신규 세션만 revision=2 사용  
예상 상태: `DIMMED`

#### TC-CFG-006 · 잘못된 설정 입력 원자적 거부

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-17  
사전조건: 유효한 기본 설정이 저장됨  
입력/절차: targetBrightness에 NaN, 음수, 1초과 값을 각각 입력 → 유효시간에 음수와 비정수를 각각 입력  
기대 결과: 유효하지 않은 변경을 거부; 기존 설정과 활성 세션 원장 유지  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-CFG-007 · OFF 상태에서도 이탈 정리 액션 처리

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08, FR-11  
사전조건: OFF이나 이전 DIMMED 스냅샷이 남고 현재값이 적용값과 같음  
입력/절차: 자동화 C가 실행된다  
기대 결과: 복구를 수행하고 확인; OFF 검사를 이유로 C 전체를 조기 종료하지 않음  
예상 상태: `IDLE`

#### TC-CFG-008 · 소유 설정이 있는 데이터 초기화

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-06, FR-10  
사전조건: DIMMED, 복구 스냅샷 있음  
입력/절차: 앱의 데이터 초기화 기능을 실행한다  
기대 결과: 소유 필드 복구를 먼저 확인; 복구 실패 시 원장 삭제 보류; 복구 확인 뒤 초기화  
예상 상태: `IDLE, RECOVERY_REQUIRED`

### 6.2. 알림 분류 — 8건

#### TC-CLS-001 · 대상 외 앱의 동일 문구 무시

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-04, FR-14  
사전조건: 다른 패키지에서 릴스 공유와 같은 텍스트를 제공  
입력/절차: onNotificationPosted를 입력한다  
기대 결과: 후보 생성 0개; 밝기/모드 쓰기 0회  
예상 상태: `IDLE`

#### TC-CLS-002 · 검증된 릴스 공유 fixture

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-04  
사전조건: 테스트에 등록된 익명화 REEL_SHARE 구조 fixture  
입력/절차: 분류기를 실행한다  
기대 결과: REEL_SHARE 반환; 이벤트 처리 시 후보만 저장; 밝기 쓰기 0회  
예상 상태: `ARMED`

#### TC-CLS-003 · 릴스 단어만 포함한 일반 DM

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-04  
사전조건: 합성 일반 DM 본문: 릴스 그만 봐  
입력/절차: 분류기를 실행한다  
기대 결과: REEL_SHARE로 분류하지 않음; 후보 기반 감광 없음  
예상 상태: `IDLE`

#### TC-CLS-004 · 비공개·누락 알림 내용

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: 알림 본문/메시지 필드가 비공개 또는 누락  
입력/절차: 분류 후 클릭을 입력한다  
기대 결과: UNKNOWN 처리; 클릭 사유가 있어도 감광하지 않음  
예상 상태: `IDLE`

#### TC-CLS-005 · 그룹 요약의 릴스 단어

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: 요약 알림에 릴스와 일반 DM이 함께 표시됨  
입력/절차: 요약 알림 클릭을 입력한다  
기대 결과: GROUP_AMBIGUOUS 처리; 개별 릴스 클릭으로 간주하지 않음  
예상 상태: `IDLE`

#### TC-CLS-006 · 정규화와 새로운 언어

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04, FR-05  
사전조건: 등록된 한국어/영어 fixture와 미등록 언어 fixture  
입력/절차: 공백·대소문자·유니코드 변형을 입력한다  
기대 결과: 등록된 템플릿의 동등 변형은 동일 판정; 미등록 언어는 UNKNOWN; 발신자 이름 자체는 분류 근거로 사용하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-CLS-007 · 동일 알림 키의 최신 내용 우선

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04, FR-07  
사전조건: 키 K의 이전 세대/내용은 릴스  
입력/절차: 키 K가 일반 DM 내용으로 갱신된 뒤 클릭된다  
기대 결과: 최신 분류/세대로 판정; 과거 릴스 분류 때문에 감광하지 않음  
예상 상태: `IDLE`

#### TC-CLS-008 · 합성 fixture와 실제 알림 증거 분리

`BOTH` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-04, FR-05, FR-16  
사전조건: 실제 Instagram 한국어/영어 알림 형식은 아직 검증되지 않음  
입력/절차: 동의한 테스트 계정으로 실제 릴스와 일반 DM을 각각 전송한다  
기대 결과: 실제 구조·필터 반응을 관찰하여 익명화 fixture 등록; 합성 텍스트 성공만으로 G0 통과 판정 금지  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

### 6.3. Android 클릭·전경·권한 — 20건

#### TC-AND-001 · 알림 수신만으로 변경 없음

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01  
사전조건: IDLE, brightness=0.60  
입력/절차: 유효 릴스 알림 K 수신 후 앱을 열지 않는다  
기대 결과: 후보 K 존재; 밝기/모드 쓰기 0회  
예상 상태: `ARMED`

#### TC-AND-002 · 해당 알림 클릭과 전경 확인

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-04, FR-06  
사전조건: ARMED K, brightness=0.60, permissions ready  
입력/절차: K의 REASON_CLICK → Instagram 전경 확인 → 쓰기/읽기 성공  
기대 결과: WAITING_ENTRY와 PREPARING 경유; 원래 값 0.60 1회 저장; Android 목표 raw 38 요청 1회  
예상 상태: `DIMMED`

#### TC-AND-003 · 스와이프 제거

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-04  
사전조건: ARMED K  
입력/절차: K의 REASON_CANCEL을 입력한다  
기대 결과: 후보 K 삭제; 밝기/모드 쓰기 0회  
예상 상태: `IDLE`

#### TC-AND-004 · 전체 지우기·앱 자체 제거

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: ARMED K  
입력/절차: REASON_CANCEL_ALL 및 REASON_APP_CANCEL 시나리오를 따로 실행한다  
기대 결과: 클릭으로 승격하지 않음; 밝기/모드 쓰기 0회  
예상 상태: `IDLE`

#### TC-AND-005 · 릴스 후보 후 앱 아이콘 실행

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: ARMED K, REASON_CLICK 없음  
입력/절차: Instagram 전경 이벤트만 입력한다  
기대 결과: 감광하지 않음; K는 활성 알림이면 계속 후보  
예상 상태: `ARMED`

#### TC-AND-006 · 다른 일반 DM 알림 클릭

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: 릴스 K와 일반 DM D가 각각 존재  
입력/절차: D 클릭 후 Instagram 전경  
기대 결과: K를 클릭한 것으로 오인하지 않음; 밝기 쓰기 0회  
예상 상태: `ARMED`

#### TC-AND-007 · 복수 릴스 중 정확한 키 매칭

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04, FR-07  
사전조건: 서로 다른 키 K1/K2 릴스 후보  
입력/절차: K2만 클릭하고 전경 확인  
기대 결과: K2 근거로 세션 생성; K1 때문에 중첩 세션을 만들지 않음  
예상 상태: `DIMMED`

#### TC-AND-008 · 45초 넘은 활성 알림

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: 5분 전 릴스 K가 아직 활성이며 분류 가능  
입력/절차: K 클릭 후 Instagram 전경 확인  
기대 결과: iOS 45초 설정을 Android에 적용하지 않음; 정상 감광 수행  
예상 상태: `DIMMED`

#### TC-AND-009 · 클릭했으나 앱 진입 없음

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04, FR-16  
사전조건: ARMED K  
입력/절차: K 클릭 후 10초 동안 Instagram 전경 확인 실패  
기대 결과: 진입 대기 취소; 밝기/모드 쓰기 0회; 미진입 결과 기록  
예상 상태: `IDLE`

#### TC-AND-010 · 전경 이벤트가 클릭 콜백보다 먼저 도착

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04, FR-07  
사전조건: K 후보 있음  
입력/절차: Instagram 전경 관측 직후 K 클릭 콜백이 늦게 도착  
기대 결과: 신선한 현재 전경 관측을 재사용해 정상 판정; 중복 세션 없음  
예상 상태: `DIMMED`

#### TC-AND-011 · 클릭 후 제거 콜백이 오지 않음

`ANDROID` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-04, FR-16  
사전조건: 실제 Instagram 알림이 클릭되어도 제거되지 않는 환경  
입력/절차: 해당 알림을 실제 탭한다  
기대 결과: 임의 클릭 이벤트를 만들어내지 않음; 실제 탭 미검출로 집계; 그 알림 형식의 지원 한계 표시  
예상 상태: `ARMED`

#### TC-AND-012 · 이미 Instagram 전경일 때 식별 가능한 클릭

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-04  
사전조건: Instagram 전경, 세션 없음, K 후보 있음  
입력/절차: 실제 K 클릭 제거 이벤트 입력  
기대 결과: 새 전경 전환 자체를 필수로 요구하지 않음; 현재 전경 확인으로 1회 감광  
예상 상태: `DIMMED`

#### TC-AND-013 · 같은 Instagram 내부 Activity 전환

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08  
사전조건: DIMMED  
입력/절차: Instagram Activity pause/resume가 교차하지만 다른 앱이 전경이 아님  
기대 결과: 이탈로 판정하지 않음; 복구 쓰기 0회  
예상 상태: `DIMMED`

#### TC-AND-014 · 실제 다른 앱으로 이탈

`ANDROID` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08, FR-10  
사전조건: DIMMED, baseline raw153, current raw38  
입력/절차: 다른 일반 앱 전경이 500ms 지속됨  
기대 결과: 원래 raw153으로 복구 요청 1회; 결과 확인 뒤 세션 종료  
예상 상태: `IDLE`

#### TC-AND-015 · 일시적 알림 패널 표시

`ANDROID` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-08, FR-13  
사전조건: DIMMED, Instagram 표시 중  
입력/절차: 알림 패널을 열었다 닫는다  
기대 결과: 지원 어댑터는 단일 pause를 이탈로 쓰지 않음; 구별 불가 환경은 제한으로 기록하고 READY 범위 재검토  
예상 상태: `DIMMED`

#### TC-AND-016 · 사용정보 권한 미허용

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13, FR-18  
사전조건: 알림과 밝기 권한만 허용  
입력/절차: 자동 모드를 활성화하고 릴스 알림 탭  
기대 결과: 이탈 복구 준비 미완료 안내; 신규 감광 없음; 타이머 복구로 자동 대체하지 않음  
예상 상태: `IDLE`

#### TC-AND-017 · 타 앱 알림 클릭을 FGS 예외로 오인하지 않음

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13, FR-16  
사전조건: 우리 앱은 백그라운드, 지속 실행 경로 미준비  
입력/절차: Instagram 알림 클릭만으로 FGS 시작을 시도하는 경로를 검증  
기대 결과: 허용 근거 없는 시작을 전제로 READY 선언하지 않음; 차단/예외 발생 시 감광 전 안전 중단; 정책·실행 수명 게이트 미통과로 남김  
예상 상태: `IDLE`

#### TC-AND-018 · 리스너 단절 중 신규 감광 금지

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-13  
사전조건: 알림 접근이 정상이다가 리스너 단절  
입력/절차: 단절 상태에서 진입 이벤트 발생  
기대 결과: readiness=DEGRADED; 새 감광 0회; 기존 소유 세션이 있으면 가능한 정리 후 실패를 원장에 유지  
예상 상태: `IDLE, RECOVERY_REQUIRED`

#### TC-AND-019 · 재연결 활성 알림 재분류

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-01, FR-04, FR-07  
사전조건: 리스너 재연결, 현재 활성 K 존재  
입력/절차: getActiveNotifications 상당의 현황을 재처리  
기대 결과: 후보만 재구성; 과거 클릭/감광을 재생하지 않음  
예상 상태: `ARMED`

#### TC-AND-020 · 분할 화면·보안 폴더 지원 범위

`ANDROID` · `DEVICE` · `P1` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13, FR-16  
사전조건: 검증하지 않은 분할 화면 또는 별도 프로필  
입력/절차: 동일 알림/진입 시나리오 실행  
기대 결과: 지원 미검증 또는 UNSUPPORTED 표시; 기본 개인 프로필의 보장과 혼합하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

### 6.4. iOS A/B/C와 한계 — 24건

#### TC-IOS-001 · A만 실행

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-05  
사전조건: IDLE, brightness=0.60  
입력/절차: 릴스 필터 통과 A 실행  
기대 결과: 후보 시각만 저장; 밝기/복구 스냅샷 쓰기 없음  
예상 상태: `ARMED`

#### TC-IOS-002 · 동일 시각 진입

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-05  
사전조건: ARMED, 후보 시각 0ms, 밝기 0.60  
입력/절차: 진입 시각 0ms에서 B 실행  
기대 결과: 후보 1회 소비; 15% 요청 1회; 원래 밝기 0.60 저장  
예상 상태: `DIMMED`

#### TC-IOS-003 · 44.999초 경계

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-05  
사전조건: ARMED, 후보 시각 0ms, 밝기 0.60  
입력/절차: 진입 시각 44999ms에서 B 실행  
기대 결과: 후보 1회 소비; 15% 요청 1회; 원래 밝기 0.60 저장  
예상 상태: `DIMMED`

#### TC-IOS-004 · 45.000초 포함 경계

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-05  
사전조건: ARMED, 후보 시각 0ms, 밝기 0.60  
입력/절차: 진입 시각 45000ms에서 B 실행  
기대 결과: 후보 1회 소비; 15% 요청 1회; 원래 밝기 0.60 저장  
예상 상태: `DIMMED`

#### TC-IOS-005 · 45.001초 제외 경계

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-03, FR-05  
사전조건: ARMED, 후보 시각 0ms, 밝기 0.60  
입력/절차: 진입 시각 45001ms에서 B 실행  
기대 결과: 후보 만료; 밝기 쓰기 0회  
예상 상태: `IDLE`

#### TC-IOS-006 · 후보 없이 열림

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-03, FR-05  
사전조건: IDLE, 유효 후보 없음  
입력/절차: B 실행  
기대 결과: 감광 없음; 이미 켜진 Instagram 상태만 추적  
예상 상태: `IDLE`

#### TC-IOS-007 · 알림 기록보다 진입 시각이 앞섬

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-03, FR-12  
사전조건: 후보시각=1000ms  
입력/절차: entryTime=999ms 입력  
기대 결과: 음수 간격 거부; 감광 없음; 클록/이벤트 순서 오류 기록  
예상 상태: `IDLE`

#### TC-IOS-008 · 릴스 수신 후 아이콘 진입 오인식

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-05, FR-16  
사전조건: 실제 릴스 A가 기록되고 10초 경과  
입력/절차: 알림 대신 홈의 Instagram 아이콘을 누른다  
기대 결과: 시간 조건 때문에 감광할 수 있음; actual_entry=ICON, predicted_entry=REEL을 별도 집계; 직접 탭 감지 성공으로 계산하지 않음  
예상 상태: `DIMMED`

#### TC-IOS-009 · 릴스 수신 후 일반 DM 진입 오인식

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-05, FR-16  
사전조건: 릴스 A 기록 후 10초, 별도 일반 DM도 수신  
입력/절차: 일반 DM 알림을 누른다  
기대 결과: 시간 조건 때문에 감광할 수 있음; 일반 DM을 정확히 구별한다고 안내하지 않음  
예상 상태: `DIMMED`

#### TC-IOS-010 · 삭제한 릴스 알림의 후보 잔존

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-05, FR-16  
사전조건: 릴스 후보가 기록됨  
입력/절차: 원래 알림을 스와이프로 지운 후 45초 안에 Instagram 아이콘 실행  
기대 결과: 삭제 이벤트가 전달되지 않으면 후보가 남아 감광할 수 있음; 삭제 인식 기능을 허위로 추가하지 않음  
예상 상태: `DIMMED`

#### TC-IOS-011 · 이미 전경인 앱에 새 열림 이벤트 없음

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-05, FR-16  
사전조건: Instagram 이미 전경, 새 릴스가 도착  
입력/절차: 앱 내부 배너/대화를 통해 릴스에 접근  
기대 결과: 새 Is Opened가 없으면 감광 실행 없음; 미검출 한계로 집계  
예상 상태: `IDLE`

#### TC-IOS-012 · B보다 A가 늦게 실행

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-05, FR-16  
사전조건: 후보 없는 상태에서 B가 먼저 진입을 기록  
입력/절차: B 종료 → 그 후 A가 실행됨  
기대 결과: 소급 감광 없음; 이미 앱 전경으로 관측되면 후보를 다음 진입용으로 남기지 않음; LATE_CANDIDATE 결과 기록  
예상 상태: `IDLE`

#### TC-IOS-013 · 중복 B로 기준값 오염 방지

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-07  
사전조건: DIMMED baseline=0.60 applied=0.15  
입력/절차: 동일 진입 B를 두 번 추가 실행  
기대 결과: 새 밝기 쓰기 0회; baseline이 0.15로 덮어써지지 않음  
예상 상태: `DIMMED`

#### TC-IOS-014 · 후보는 최신 한 개·진입당 한 번

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-03, FR-07  
사전조건: A1 후 10초 뒤 A2 수신, 이후 10초 경과  
입력/절차: B 실행 후 C 종료, 다시 B 실행  
기대 결과: 첫 B에서 최신 후보만 1회 소비; 두 번째 B에는 과거 A1/A2로 감광 없음  
예상 상태: `IDLE`

#### TC-IOS-015 · 활성 세션 중 A가 다음 진입을 무장하지 않음

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-01, FR-07  
사전조건: DIMMED  
입력/절차: A 실행, C 종료, 새 알림 없이 B 실행  
기대 결과: 활성 세션 중 A는 다음 진입 후보로 유지되지 않음; 이탈 후 재진입에서 감광 없음  
예상 상태: `IDLE`

#### TC-IOS-016 · C 정상 복구

`IOS` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08, FR-10  
사전조건: DIMMED baseline=0.60 current=0.15  
입력/절차: C 실행 및 복구 읽기 확인  
기대 결과: 원래 밝기 0.60으로 복구; 후보/세션 정리  
예상 상태: `IDLE`

#### TC-IOS-017 · C 실행 누락

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-10, FR-16, FR-18  
사전조건: DIMMED, 사용자가 Instagram을 나갔지만 C가 실행되지 않음  
입력/절차: C 미실행 상태 관찰 → 다음 우리 앱/단축어 실행  
기대 결과: 실행되지 않은 C를 성공으로 기록하지 않음; 다음 호출에서 미완료 원장을 확인하고 복구/안내; 백그라운드 타이머로 반드시 복구된다고 보장하지 않음  
예상 상태: `DIMMED, RECOVERY_REQUIRED`

#### TC-IOS-018 · 다른 기기의 저장값 차단

`IOS` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-12, FR-15  
사전조건: iPhone A의 후보/스냅샷이 동기화 파일로 iPhone B에 들어옴  
입력/절차: B에서 진입/복구 시도  
기대 결과: installationId 불일치 런타임 상태 폐기; 다른 기기의 밝기 기준으로 쓰기 없음  
예상 상태: `IDLE`

#### TC-IOS-019 · 사용자 확인을 요구하는 자동화

`IOS` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13  
사전조건: A/B/C 중 하나가 매 실행 확인을 요구하거나 액션 권한 미허용  
입력/절차: 실제 릴스 알림 탭  
기대 결과: 무인 자동 실행 준비 완료로 표시하지 않음; 설정 미완료 항목과 마지막 검증 결과 표시  
예상 상태: `IDLE`

#### TC-IOS-020 · App Intent가 우리 앱을 전경으로 가져오는지 검증

`IOS` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-05, FR-08, FR-13  
사전조건: 실제 A/B/C + 앱 정의 액션 연결  
입력/절차: B와 C를 실제 Instagram 전환으로 실행  
기대 결과: 우리 앱/단축어 편집기로 전경을 빼앗지 않아야 함; 그렇게 되면 통합 게이트 실패이며 해당 경로 활성화 금지  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-IOS-021 · 제어 센터·잠금의 Is Closed 동작

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-08, FR-16  
사전조건: DIMMED  
입력/절차: 제어 센터, 알림 센터, 화면 잠금, 해제를 각각 시험  
기대 결과: 실제 Is Closed 발생 여부와 원복/미복구를 기록; OS 빌드별 제한 명시; 모든 경우를 다른 앱 이탈과 동일하게 보장하지 않음  
예상 상태: `DIMMED, IDLE, RECOVERY_REQUIRED`

#### TC-IOS-022 · 자동 밝기에 따른 값 변화

`IOS` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-09, FR-18  
사전조건: DIMMED, 시스템 자동 밝기 켜짐  
입력/절차: 주변 조명이 달라지고 이후 C 실행  
기대 결과: 반복해서 15%로 강제하지 않음; 현재값이 적용값과 다르면 외부 변경으로 처리; 자동 밝기 스위치를 앱이 임의 변경하지 않음  
예상 상태: `USER_CONTROLLED, IDLE`

#### TC-IOS-023 · 원본 알림 내용·ID 입력 미제공

`IOS` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-05, FR-14, FR-16  
사전조건: Notification 필터는 실행되지만 원문/원본시각/알림ID 입력이 없음  
입력/절차: A를 실행한다  
기대 결과: 필터 통과 및 자동화 관측시각까지만 근거로 저장; 가짜 Instagram 알림 ID나 발송시각을 생성하지 않음  
예상 상태: `ARMED`

#### TC-IOS-024 · OS 이벤트 순서와 액션 관측 순서 차이

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-10, FR-16, FR-17  
사전조건: 빠른 진입→이탈→재진입에서 자동화 실행 순서가 달라질 수 있음  
입력/절차: 여러 번 빠르게 앱을 전환하여 원본 이벤트/액션 실행 기록 비교  
기대 결과: 원본 시각 없는 경우 완전한 순서 재구성 보장 없음; 낡은 쓰기·복구 실패가 있으면 G3 통과 금지; 논리 이벤트 단위 성공과 실기기 성공을 분리  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

### 6.5. 밝기·복구·경합 — 28건

#### TC-REC-001 · 현재 10%는 유지

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-08  
사전조건: 유효 진입, 현재밝기=0.10  
입력/절차: 감광 판정 후 Instagram 이탈  
기대 결과: 밝기 쓰기/모드 쓰기/복구 쓰기 모두 0회; 중간 BYPASSED 경유  
예상 상태: `IDLE`

#### TC-REC-002 · 현재 정확히 15%는 유지

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-08  
사전조건: 유효 진입, 현재밝기=0.15  
입력/절차: 감광 판정 후 이탈  
기대 결과: OS 쓰기 0회; 불필요한 baseline 복구값 생성 없음  
예상 상태: `IDLE`

#### TC-REC-003 · 알림 시점이 아닌 진입 직전 밝기 저장

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-06, FR-08  
사전조건: 알림 수신 시 0.80, 진입 직전 사용자가 0.40으로 변경  
입력/절차: 유효 진입 후 이탈  
기대 결과: baseline=0.40; 감광 0.15 후 복구 0.40; 0.80으로 복구하지 않음  
예상 상태: `IDLE`

#### TC-REC-004 · 현재 밝기 읽기 실패

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-02, FR-06, FR-13  
사전조건: 유효 진입, brightness adapter read 실패  
입력/절차: PrepareDim 실행  
기대 결과: OS 쓰기 0회; 기준 밝기를 추측하지 않음; DEGRADED 사유 기록  
예상 상태: `IDLE`

#### TC-REC-005 · 스냅샷 저장 실패

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-06  
사전조건: 유효 진입, DB 저장 실패를 주입  
입력/절차: PrepareDim 실행  
기대 결과: 밝기/모드 쓰기 0회; readiness=DEGRADED  
예상 상태: `IDLE`

#### TC-REC-006 · 첫 OS 쓰기가 부작용 없이 실패

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-06, FR-10, FR-16  
사전조건: PREPARING, 저널 저장 완료  
입력/절차: FAILED_NO_EFFECT 결과 주입  
기대 결과: 실제 변경 없음으로 원장 종료; 불필요한 복구 쓰기 없음; 실패 결과 보존  
예상 상태: `IDLE`

#### TC-REC-007 · 쓰기 후 ACK 전에 종료

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-06, FR-10, FR-17  
사전조건: PREPARING, 실제 0.15 쓰기 성공  
입력/절차: Acknowledge 전에 프로세스를 종료하고 다시 실행  
기대 결과: baseline/미결 저널 보존; 결과를 무조건 실패·성공으로 단정하지 않음; 관측 기반 정리 전 신규 감광 없음  
예상 상태: `RECOVERY_REQUIRED`

#### TC-REC-008 · 종료가 Prepare와 OS 쓰기 사이에 발생

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-08, FR-17  
사전조건: PREPARING, 아직 쓰기 미발행  
입력/절차: EXIT 입력 후 ValidateOperation 호출  
기대 결과: 기존 감광 token 무효; 신규 감광 0회  
예상 상태: `IDLE`

#### TC-REC-009 · 발행한 감광이 이탈 후 늦게 완료

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-17  
사전조건: PREPARING의 명령이 이미 ISSUED  
입력/절차: EXIT 이후 DIM 적용 결과가 늦게 반환됨  
기대 결과: 기존 opId 원장에 결과 연결; 소유권 확인 후 정리 또는 RECOVERY_REQUIRED; 다음 세션의 기준값을 덮어쓰지 않음  
예상 상태: `IDLE, RECOVERY_REQUIRED`

#### TC-REC-010 · 서로 다른 진입의 동시 준비

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-06, FR-07, FR-17  
사전조건: 세션 없음, 유효한 두 Prepare 요청 경합  
입력/절차: 두 요청을 교차 실행  
기대 결과: 활성 세션 최대1, 미결 명령 최대1; baseline 최초 저장1회; 두 번째 요청은 no-op/보류  
예상 상태: `PREPARING, DIMMED`

#### TC-REC-011 · 감광 중 외부 밝기 변경

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-09  
사전조건: DIMMED baseline=0.60 applied=0.15  
입력/절차: 외부에서 0.40으로 변경한 사실을 관측한 뒤 이탈  
기대 결과: 밝기 수치 소유권 해제; 0.60 자동 복구 요청 없음; 현재 0.40 유지  
예상 상태: `IDLE`

#### TC-REC-012 · iOS에서 중간 조작 후 같은 값으로 돌아옴

`IOS` · `DEVICE` · `P0` · `KNOWN_LIMITATION` · **NOT_RUN**  
요구사항: FR-09, FR-16  
사전조건: DIMMED applied=0.15  
입력/절차: 사용자가 0.40으로 바꿨다가 C 실행 전 0.15로 되돌린다  
기대 결과: 끝점 비교만으로 중간 조작을 알 수 없음을 기록; 완벽한 사용자 조작 감지를 주장하지 않음  
예상 상태: `IDLE`

#### TC-REC-013 · 자동 밝기 모드 보존과 복구

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-02, FR-06, FR-08  
사전조건: 원래 AUTO, 일시 수동 전환 동의, 원래 raw153  
입력/절차: 감광 및 정상 이탈  
기대 결과: 원래 모드와 raw값 저장; 감광 동안 검증된 수동 모드·raw38 요청; 이탈 시 원래 raw값/모드를 소유권 조건으로 복구  
예상 상태: `IDLE`

#### TC-REC-014 · 자동 밝기 일시 전환 미동의

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13  
사전조건: AUTO 켜짐, 일시 변경 미동의  
입력/절차: 감광할 조건이 충족됨  
기대 결과: 해당 조건에서 자동 감광 보류; 모드/밝기 임의 변경 0회; 준비 제한 설명  
예상 상태: `IDLE`

#### TC-REC-015 · 모드만 변경한 뒤 밝기 쓰기 실패

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-06, FR-08, FR-10  
사전조건: 원래 AUTO, 모드 MANUAL 쓰기만 성공  
입력/절차: 밝기 쓰기 실패 주입  
기대 결과: 부분 변경 원장 기록; 앱 소유 모드만 AUTO로 보상 복구; 결과 확인 실패 시 원장 유지  
예상 상태: `IDLE, RECOVERY_REQUIRED`

#### TC-REC-016 · 사용자가 모드까지 바꾼 경우

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-09  
사전조건: DIMMED, 앱이 모드 MANUAL을 소유  
입력/절차: 사용자가 밝기와 자동 밝기 모드를 변경 후 이탈  
기대 결과: 외부 변경 필드의 소유권 해제; 사용자 모드/수치를 과거값으로 덮어쓰지 않음  
예상 상태: `IDLE`

#### TC-REC-017 · 밝기만 외부 변경했고 앱 소유 모드는 남음

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-08, FR-09  
사전조건: 원래 AUTO, 앱이 MANUAL로 변경, 사용자는 밝기값만 변경  
입력/절차: Instagram 이탈  
기대 결과: 과거 brightness 수치 복구 안 함; 앱이 소유한 MANUAL 모드만 원래 AUTO로 복구 가능; 센서에 의한 후속 값 변화와 수치 복구를 구분  
예상 상태: `IDLE`

#### TC-REC-018 · 복구 전 권한 회수

`ANDROID` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-13  
사전조건: DIMMED  
입력/절차: WRITE_SETTINGS를 회수한 뒤 이탈  
기대 결과: 권한 실패 표시; 복구 완료로 기록하지 않음; baseline/저널 유지, 신규 감광 중단  
예상 상태: `RECOVERY_REQUIRED`

#### TC-REC-019 · 복구 요청 성공값과 읽기값 불일치

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-09, FR-10, FR-16  
사전조건: RESTORING  
입력/절차: OS 반환은 성공이나 읽기값이 목표 복구값과 다름  
기대 결과: 외부 변경인지 결과 불명인지 재관측으로 구분; 확인 없이 COMPLETED 처리 금지; 읽은 값이 원래 값도 적용값도 아니면 외부 변경으로 보고 소유권 반납 후 종료; 적용값 그대로면 원장 유지  
예상 상태: `IDLE, RECOVERY_REQUIRED`

#### TC-REC-020 · 같은 부팅 구간의 미완료 세션 정리

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-17  
사전조건: 프로세스만 종료, baseline=0.60, current=0.15, 신뢰 가능한 비전경 확인  
입력/절차: 다음 실행에서 원장 복구  
기대 결과: 스냅샷/소유권 검증 후 복구 허용; 새로운 감광 세션을 먼저 만들지 않음  
예상 상태: `IDLE`

#### TC-REC-021 · 재부팅 후 오래된 스냅샷

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-12  
사전조건: 감광 원장이 남은 채 OS 재부팅  
입력/절차: 새 부팅 구간에서 앱/단축어 실행  
기대 결과: 후보 무효; 옛 수치 자동 적용 없음; 복구 필요 안내와 명시적 수동 경로  
예상 상태: `RECOVERY_REQUIRED`

#### TC-REC-022 · 유효시간 경과는 복구 트리거가 아님

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-18  
사전조건: DIMMED, Instagram 계속 전경  
입력/절차: 45초, 60초, 90초, 10분 경과 이벤트 입력  
기대 결과: 복구 쓰기 0회; 새 감광 반복 0회  
예상 상태: `DIMMED`

#### TC-REC-023 · 중복 이탈과 중복 ACK

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-07, FR-10, FR-17  
사전조건: DIMMED, 정상 복구 진행  
입력/절차: EXIT 두 번과 동일 opId ACK 두 번 입력  
기대 결과: 복구 도메인 완료1회; 원장 중복 종료/기준값 변경 없음  
예상 상태: `IDLE`

#### TC-REC-024 · 이전 세션 ACK가 새 세션 도착

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-17  
사전조건: 새 DIMMED 세션 S2, 이전 세션 S1 종료  
입력/절차: S1의 오래된 ACK 입력  
기대 결과: S2의 상태/baseline/소유권 불변; 오래된 결과는 S1 원장에만 반영  
예상 상태: `DIMMED`

#### TC-REC-025 · 복구 스냅샷 없는 수동 복구

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-06, FR-10  
사전조건: IDLE, baseline 없음  
입력/절차: 사용자가 수동 복구 실행  
기대 결과: 저장된 복구값 없음 표시; 50% 등 임의 기본값 쓰기 없음  
예상 상태: `IDLE`

#### TC-REC-026 · 알려진 미완료 수동 복구

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-15  
사전조건: 동일 기기 유효 스냅샷, 자동 소유권은 불명  
입력/절차: 사용자가 표시된 값 복구를 명시적으로 실행  
기대 결과: 사용자 승인 범위의 원래 값만 복구; 결과 확인 후 원장 정리; 다른 기기 스냅샷은 사용하지 않음  
예상 상태: `IDLE`

#### TC-REC-027 · 감광보다 더 낮은 값으로 외부 변경

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-09  
사전조건: DIMMED applied=0.15  
입력/절차: 외부에서 0.05로 바뀐 후 이탈  
기대 결과: 사용자/외부의 더 낮은 값 유지; 원래 0.60으로 올리지 않음  
예상 상태: `IDLE`

#### TC-REC-028 · 명령 만료가 새 쓰기 허가를 만들지 않음

`IOS` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-10, FR-17  
사전조건: ISSUED 명령이 멈췄고 나중에 재개될 수 있음  
입력/절차: 토큰 시간 만료 후 새 진입 시도  
기대 결과: 이전 미결 명령의 소멸을 추정하지 않음; 신규 쓰기 보류; 후속 재개에 의한 낡은 쓰기를 실제 경합 시험  
예상 상태: `RECOVERY_REQUIRED`

### 6.6. 시계·개인정보·품질 — 10건

#### TC-SYS-001 · 시계 전환/시간대 변화

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-03, FR-12  
사전조건: ARMED, 연속 단조시계가 정상  
입력/절차: 벽시계 변경·시간대 변경·불연속 클록 상황을 분리 입력  
기대 결과: 단순 시간대 변경은 같은 단조 간격 유지; 부팅 구간/연속성 불명은 후보 무효; 미래 후보 또는 음수 나이를 허용하지 않음  
예상 상태: `ARMED, IDLE`

#### TC-SYS-002 · 오프라인 핵심 동작

`BOTH` · `DEVICE` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-14  
사전조건: 설치·설정 완료, 새로운 유효 후보를 준비  
입력/절차: 네트워크를 끊은 뒤 후보 판정/진입/복구를 검증  
기대 결과: 외부 서버에 의존하는 앱 자체 요청 없음; 이미 전달된 후보의 로컬 처리와 복구 성공; Instagram의 신규 알림 수신 자체와 로컬 기능을 혼동하지 않음  
예상 상태: `IDLE`

#### TC-SYS-003 · 민감 알림 내용 비저장

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-14  
사전조건: 이름·메시지·릴스 URL이 포함된 테스트 알림  
입력/절차: 감광/복구 후 DB·로그·진단 내보내기 검사  
기대 결과: 원문·이름·URL·이미지·토큰이 없음; 허용된 메타데이터만 존재  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-SYS-004 · 로그 보존 한도

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-10, FR-14  
사전조건: 진단 200건 및 7일 경계 데이터  
입력/절차: 새 진단 이벤트 입력과 정리 수행  
기대 결과: 200건/7일 중 먼저 도달한 한도 적용; 미완료 복구 저널은 진단 로그 TTL로 삭제하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-SYS-005 · 유휴 상태 사용정보 폴링 없음

`ANDROID` · `INTEGRATION` · `P1` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-18  
사전조건: IDLE 또는 ARMED, 활성 세션 없음  
입력/절차: 충분한 대기 구간의 쿼리 호출을 계측  
기대 결과: 전경 감시용 사용정보 폴링0회; 알림 수신에 따른 후보 처리만 수행  
예상 상태: `IDLE, ARMED`

#### TC-SYS-006 · 설정/원장 DB 마이그레이션

`BOTH` · `INTEGRATION` · `P0` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-06, FR-10, FR-15  
사전조건: 구버전 미완료 세션이 존재  
입력/절차: DB 업그레이드 수행  
기대 결과: 유효 원장/기기 ID 유지 또는 안전한 복구 필요 상태; 원장 누락 상태에서 새 감광 허용 금지  
예상 상태: `RECOVERY_REQUIRED`

#### TC-SYS-007 · OS/Instagram 버전 변경 후 준비 상태

`BOTH` · `DEVICE` · `P1` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-13, FR-16  
사전조건: 이전 빌드는 검증됨, 앱/OS/Instagram이 변경됨  
입력/절차: 새 버전으로 첫 실행과 통합 테스트 수행  
기대 결과: 검증 시각/환경을 구분; 미검증 동작을 이전 성공률로 광고하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-SYS-008 · 첫 프레임 대비 지연 계측

`BOTH` · `DEVICE` · `P1` · `REQUIREMENT` · **NOT_RUN**  
요구사항: FR-16  
사전조건: 실제 기기와 실제 릴스 알림  
입력/절차: 실제 탭→첫 Instagram 화면→밝기 설정 변경 시각을 측정  
기대 결과: 알림 탭부터의 지연과 callback부터의 지연을 각각 기록; 밝기 변경 전 노출 프레임을 숨기지 않음; 화면 녹화만으로 물리적 화면 밝기 감소를 판정하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-SYS-009 · 테스트 실행 여부 표시

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-16  
사전조건: 테스트 카탈로그만 작성된 상태  
입력/절차: 리포트 생성  
기대 결과: 미실행=NOT_RUN; JSON 구조 검사 결과와 기능 테스트 결과 분리; KNOWN_LIMITATION 재현을 정확한 탭 감지 PASS로 집계하지 않음  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

#### TC-SYS-010 · 상태 모델 교차 플랫폼 재생

`BOTH` · `UNIT` · `P0` · `REQUIREMENT` · **PASS**  
요구사항: FR-06, FR-07, FR-10, FR-17  
사전조건: 동일 의미의 도메인 이벤트 fixtures  
입력/절차: Swift/Kotlin reducer에 동일 시간·관측값·명령 결과를 입력  
기대 결과: 플랫폼별 트리거 정책 외 공통 불변식 일치; 모든 P0 전이/가드의 양성·음성 분기 확인; 반복 이벤트·실패주입 시 스냅샷 불변  
예상 상태: `상태 강제 없음; 아래 검증 조건 확인`

## 7. 실제 기기 테스트 매트릭스

| 축 | 최소 시험 범위 |
|---|---|
| Android | 서로 다른 One UI/Android 조합의 Galaxy 2대 이상과 비교용 순정 Android 1대 권장 |
| iOS | iOS 27 계열의 서로 다른 iPhone 2대 이상, 정확한 OS 빌드 기록 |
| Instagram | 실행 버전, 개인/그룹 DM, 한국어/영어, 단일/묶음 알림 |
| 화면 | 잠금/해제, 앱 비전경/이미 전경, 홈/다른 앱/내부 화면 전환 |
| 밝기 | 목표보다 낮음/같음/높음, 자동 밝기 ON/OFF, 외부 변경 |
| 수명 | 정상 실행, 프로세스 종료, 강제 중지, 리스너 단절, 재부팅 |
| 타이밍 | 즉시 탭, 44.999/45/45.001초 논리 경계, 실제 45초 전후 탭, 오래된 알림 |
| 경합 | 감광 중 이탈, 이탈 중 재진입, 반복 A/B/C, 오래된 명령 재개 |

보안 폴더·업무 프로필·분할 화면·복제 앱·태블릿·외부 화면은 기본 지원표와 분리한다. 실제 하드웨어가 없는 항목은 NOT_RUN 또는 지원 범위 밖으로 명시한다.

실제 알림 탭, 아이콘 실행, 일반 DM 탭, 알림 삭제, 기존 전경 진입을 QA 수행자가 정답으로 라벨링한다. 이 정답을 앱의 추정 로그에서 역으로 만들어서는 안 된다. 실제 계정·메시지 원문은 공유 리포트에서 제거한다.

## 8. 제안하는 측정 목표와 출시 판정

아래는 아직 달성하지 않은 제안 목표다. 표본 수와 지연은 지원 기기/OS/Instagram 조합별로 기록하며 전체 합계만으로 취약 환경을 숨기지 않는다.

| 항목 | 제안 기준 |
|---|---|
| 순수 로직 | 모든 P0 기대 결과 및 INV-01~12 통과 |
| 알림 수신만/명시적 삭제 등 안전 케이스 | 각 주요 조합 100회에서 새 감광 0회. iOS 삭제 후 아이콘의 구조적 오인은 별도 집계 |
| 지원 시나리오 감광 | 플랫폼별 200회 이상 실제 탭, Android 98% 이상 / iOS 시간 상관 시나리오 95% 이상을 초기 목표로 측정 |
| 정상 실행의 이탈 복구 | 외부 변경 없는 정상 시나리오 200회 이상, 99% 이상 초기 목표; 미복구는 원인·지원범위 검토 없이 방치하지 않음 |
| 이벤트 이후 설정 반영 지연 | Android p95 1500ms 이내, iOS p95 3000ms 이내를 초기 목표로 측정 |
| 실제 탭 이후 지연 | OS 콜백 지연을 포함해 별도 기록. 첫 프레임 전 보호 성공률은 별도 지표 |
| 개인정보 | 원문/이름/URL/토큰 유출 0건 |
| 원장 무결성 | 스냅샷 오염·다른 기기 적용·다른 세션 ACK 오염 0건 |

성공률의 분모를 ‘앱이 후보라고 분류한 것’만으로 정하면 실패를 숨길 수 있다. 실제 사용자 행동을 기준으로 전체 시도 수, 알림 관측 실패, 후보 분류 실패, 진입 미검출, 감광 실패, 오인식, 복구 실패, 관측 불명을 모두 남긴다. 구조적 한계 케이스도 전체 사용자 의도 정확도 산출에는 포함한다.

정상 시나리오의 통합 성공과 강제 종료·OS 미실행 같은 한계는 분리한다. 그럼에도 지원 대상으로 선언한 경로에서 낡은 감광 명령이 반복 재개되거나 복구 원장이 오염되면 출시를 차단한다. iOS가 두 OS에서 ‘정확한 릴스 알림 탭만’ 판별한다는 기준을 충족했다고 쓰지 않는다.

## 9. 필수 제출 증거

각 실제 시험에는 기기/OS 빌드/Instagram 버전/언어/권한, 실제 사용자 행동, 후보·진입·이탈 시각, 감광/복구 명령과 읽기값, 세션·명령 ID, 전후 원장 상태, 재현 절차와 결과 분류를 포함한다. 영상은 익명화하고 실제 시스템 밝기 로그와 연결한다.

개발자가 구현한 테스트 실행기의 버전, fixture 버전, 랜덤 시드, 실행 일시도 기록한다. 원문이 포함된 알림 fixture는 일반 진단 로그로 내보내지 않는다.

## 10. 현재 검증 범위

`python3 tools/spec_check.py`는 JSON 구문, 설정값, 케이스 ID 고유성, 요구사항·상태 참조, 02와 04의 일치, 시나리오 참조를 검사해 `05_structure_validation.json`을 쓴다. 이것은 기능 결과가 아니다.

`python3 tools/spec_check.py --run`은 Swift·Kotlin 테스트, 교차 플랫폼 재생 비교, 보고서 도구 테스트를 실행하고 그 증거로 04의 `executionStatus`와 이 문서의 케이스 상태를 갱신하며 `reports/verification_report.md`를 쓴다. UNIT 케이스만 PASS가 될 수 있다. 실행기 실패·테스트 건너뜀·이전 Kotlin 결과 파일·빈/불완전 재생은 성공 증거로 인정하지 않으며, UNIT 증거가 누락돼도 명령은 실패로 종료한다. 기존 기기 결과 파일의 출처는 보고서에 명시하고 이번 실행과 구분한다. 실제 Instagram·단축어의 부분 실기기 결과는 별도 QA 보고서에 기록하지만, 전체 케이스 절차를 충족하지 않은 항목의 상태는 승격하지 않는다.

### 6.7. 다중 앱 대상 — 31건

#### TC-TGT-001 · 선택한 앱 진입/이탈 감광
`BOTH` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-19, FR-20  
전제: 앱 A가 진입 감광 대상이고 readiness=READY  
입력: TARGET_ENTRY_OBSERVED(A)를 보낸 뒤 OTHER_APP_FOREGROUND_CONFIRMED를 보낸다  
기대: 진입 시 목표 밝기로 1회 감광; 이탈 시 원래 값으로 복구; 다른 앱 설정 쓰기 0회  
예상 상태: `DIMMED`

#### TC-TGT-002 · 알림 배너 시간 경과 복구
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21  
전제: 앱 C가 알림 감광 대상, bannerVisibleMs=2500, readiness=READY  
입력: NOTIFICATION_UPDATED(C) 후 2501ms에 TIME_ADVANCED를 보낸다  
기대: 알림 도착만으로 감광; 배너 시간 경과 시 원래 값 복구; BANNER_HIDDEN 기록  
예상 상태: `DIMMED`

#### TC-TGT-003 · 알림 제거 시 즉시 복구
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21  
전제: 앱 C가 알림 감광 대상, bannerVisibleMs=5000  
입력: 알림 감광 세션 중 NOTIFICATION_REMOVED(CANCEL)를 보낸다  
기대: 배너 시간 전이라도 즉시 복구; 새 감광 없음  
예상 상태: `IDLE`

#### TC-TGT-004 · 알림 클릭은 진입 세션으로 승격
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21, FR-22  
전제: 앱 C가 알림 감광 대상, 알림 감광 세션 활성  
입력: NOTIFICATION_REMOVED(CLICK) 후 배너 시간을 넘기고 앱 이탈을 보낸다  
기대: 클릭 시 배너 타이머 취소; 앱 이탈까지 감광 유지; 이탈 시 복구  
예상 상태: `DIMMED`

#### TC-TGT-005 · iOS 알림 세션 토큰 종료
`IOS` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21, FR-24  
전제: iOS 앱 C가 알림 감광 대상, TARGET_NOTIFICATION_OBSERVED로 세션 시작  
입력: 다른 세션 토큰과 일치하는 토큰으로 NOTIFICATION_WINDOW_ENDED를 보낸다  
기대: 불일치 토큰은 무시; 일치 토큰에서만 복구  
예상 상태: `DIMMED`

#### TC-TGT-006 · 다른 대상 진입 시 기존 세션 복구
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-22  
전제: 앱 A 감광 세션 활성, 앱 B도 진입 감광 대상  
입력: TARGET_ENTRY_OBSERVED(B)를 보낸다  
기대: A 세션을 먼저 복구; 중첩 세션 없음; 복구 후 B 진입을 1회 재생할 수 있는 상태  
예상 상태: `IDLE`

#### TC-TGT-007 · 세션 중 대상 삭제
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-20  
전제: 앱 A 감광 세션 활성  
입력: SETTINGS_CHANGED로 대상 목록을 비운다  
기대: 세션 대상이 사라지면 소유 필드 복구; 설정 변경은 전체 적용  
예상 상태: `IDLE`

#### TC-TGT-008 · 미설정 앱 이벤트 무시
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-19  
전제: 대상 목록이 비어 있음  
입력: TARGET_ENTRY_OBSERVED를 보낸다  
기대: 밝기 읽기/쓰기 0회; TARGET_NOT_CONFIGURED 기록  
예상 상태: `IDLE`

#### TC-TGT-009 · OFF 중 알림 무시
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21  
전제: enabled=false, 앱 C가 알림 감광 대상  
입력: NOTIFICATION_UPDATED(C)를 보낸다  
기대: 후보/세션 없음; 밝기 쓰기 0회  
예상 상태: `IDLE`

#### TC-TGT-010 · 이미 목표 이하에서 알림 감광
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 현재 raw=30, 목표 raw=38, 앱 C 알림 감광 대상  
입력: NOTIFICATION_UPDATED(C)를 보낸다  
기대: BYPASSED 후 알림 세션 즉시 종료; 밝기 쓰기 0회  
예상 상태: `IDLE`

#### TC-TGT-011 · Instagram verified 프리셋 유지
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-19, FR-21  
전제: 기본 대상 목록(Instagram verifiedWording=true)  
입력: 릴스 후보만 수신한 뒤 클릭·진입·이탈을 보낸다  
기대: 알림만으로 쓰기 0회; 클릭과 진입 뒤에만 감광; 이탈 시 복구  
예상 상태: `IDLE`

#### TC-TGT-012 · 대상 설정 검증
`ANDROID` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-19  
전제: 앱 A가 일반 진입 감광 대상  
입력: verifiedWording=true이며 Instagram이 아닌 대상을 SETTINGS_CHANGED로 보낸다  
기대: 변경 전체 거부; 기존 대상 목록 유지; SETTINGS_REJECTED_targets 기록  
예상 상태: `IDLE`

#### TC-TGT-013 · v1 상태 마이그레이션
`BOTH` · `INTEGRATION` · `P1` · `REQUIREMENT`  
요구사항: FR-19  
전제: targets·bannerVisibleMs가 없는 v1 저장 상태  
입력: 저장 상태를 로드한다  
기대: Instagram verified 프리셋과 기본 배너 시간으로 해석; 복구 원장은 보존  
예상 상태: `IDLE`

#### TC-TGT-014 · 대상별 준비 상태
`BOTH` · `INTEGRATION` · `P1` · `REQUIREMENT`  
요구사항: FR-23  
전제: 대상 A는 자동화 증거가 있고 대상 B는 없음  
입력: 준비 상태를 재평가한다  
기대: B가 미완료면 READY 아님; A의 증거만으로 전체 READY를 만들지 않음  
예상 상태: `IDLE`

#### TC-TGT-015 · 만료된 알림 세션 토큰 무시
`IOS` · `UNIT` · `P0` · `REQUIREMENT`  
요구사항: FR-21  
전제: iOS 알림 감광 세션 활성  
입력: 현재 세션과 다른 토큰으로 NOTIFICATION_WINDOW_ENDED를 보낸다  
기대: 상태 유지; STALE_SESSION_TOKEN 기록  
예상 상태: `DIMMED`

#### TC-TGT-016 · 관측 상실 시 소유 밝기 복구
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-20, FR-23  
전제: 앱 A 감광 세션이 DIMMED이고 전경 관측이 READY  
입력: CAPABILITY_CHANGED(NEEDS_SETUP, USAGE_ACCESS)를 보낸다  
기대: 이탈을 관측할 수 없으므로 소유 필드를 즉시 복구; 신규 감광은 READY 전까지 금지; NOT_READY_RESTORE 기록  
예상 상태: `IDLE`

#### TC-BURST-001 · 같은 알림의 갱신과 세대 교체
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 대상 앱, Android  
입력: 같은 키 알림을 같은 세대로 갱신하고 새 세대로 교체한 뒤 이전·현재 세대를 차례로 제거한다  
기대: 같은 세대 갱신은 창 1개 유지; 이전 세대 제거는 현재 창에 영향 없음; 마지막 창 제거 후 1회 복구  
예상 상태: `IDLE`

#### TC-BURST-002 · 연속 알림 창의 개별 종료
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 대상 앱, iOS  
입력: 배너 시간 안에 알림 2개를 받고 각 창을 차례로 끝낸다  
기대: 첫 창 종료 뒤에도 감광 유지; 마지막 창 종료 뒤 1회 복구  
예상 상태: `IDLE`

#### TC-BURST-003 · 알림 감광 중 진입하면 이탈까지 유지
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-20, FR-21  
전제: 진입·알림을 모두 켠 대상 앱, iOS  
입력: 알림 감광 중 앱에 들어가고 배너 시간이 지난 뒤 나간다  
기대: 진입으로 이탈 전까지 유지; 배너 만료로 복구하지 않음; 이탈 시 복구  
예상 상태: `IDLE`

#### TC-BURST-004 · 알림 감광 중 사용자 변경 존중
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 세션 DIMMED, Android  
입력: 사용자가 밝기를 바꾼 뒤 배너 시간이 지난다  
기대: 사용자 변경을 덮어쓰지 않음; 배너 만료 시 억제 해제  
예상 상태: `IDLE`

#### TC-BURST-005 · 알림 감광 중 기능 끄기
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 세션 DIMMED, iOS  
입력: 감광 중 기능을 끈다  
기대: 즉시 복구; 남은 알림 창 정리  
예상 상태: `IDLE`

#### TC-BURST-006 · 알림 감광 중 데이터 초기화
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 세션 DIMMED, iOS  
입력: 감광 중 데이터 초기화를 요청한다  
기대: 복구 뒤 초기화; 남은 알림 창 정리  
예상 상태: `IDLE`

#### TC-BURST-007 · 복구 쓰기 진행 중 새 알림
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 대상 앱, iOS  
입력: 창 종료로 복구 쓰기가 진행 중일 때 같은 앱 알림이 다시 온다  
기대: 진행 중인 복구를 끝낸 뒤 새 창으로 다시 감광; 기준 밝기 유지  
예상 상태: `DIMMED`

#### TC-BURST-008 · 복구 쓰기 발행 전 새 알림
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-21  
전제: 알림 감광 대상 앱, iOS  
입력: 창 종료로 복구가 준비됐지만 발행 전일 때 같은 앱 알림이 다시 온다  
기대: 발행 전 복구 취소; 중복 쓰기 없이 감광 유지  
예상 상태: `DIMMED`

#### TC-BURST-009 · 알림 감광 사용자 변경 뒤 다른 대상 진입
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-22  
전제: 알림 대상 A 감광 중 사용자 변경, 진입 대상 B  
입력: B에 들어간다  
기대: 알림 감광 억제 유지; 진입 대상은 새로 감광  
예상 상태: `DIMMED`

#### TC-TGT-017 · 인스타그램 릴스와 알림 트리거 동시 사용
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19, FR-21  
전제: 다른 앱만 선택된 상태, iOS  
입력: Instagram을 릴스+알림으로 저장하고 릴스 후보·알림을 받은 뒤 배너 시간이 지나고 들어갔다 나간다  
기대: 조합 설정 저장; 배너 동안 감광 후 복구; 남은 릴스 후보로 진입 시 다시 감광; 이탈 시 복구  
예상 상태: `IDLE`

#### TC-TGT-018 · 배너 감광 중 도착한 릴스 후보 보존
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19, FR-21  
전제: Instagram 릴스+알림, iOS  
입력: 배너 감광 중 릴스 후보가 기록되고 배너가 끝난 뒤 진입한다  
기대: 활성 배너 세션 때문에 후보를 버리지 않음; 진입 시 후보 소비 후 감광  
예상 상태: `IDLE`

#### TC-TGT-019 · 릴스와 앱 열기 동시 사용
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19, FR-20  
전제: Instagram 릴스+앱 열기, iOS  
입력: 후보 없이 들어갔다 나오고, 후보 뒤 다시 들어간다  
기대: 앱 열기가 후보 없는 진입도 감광; 후보는 진입에서 소비  
예상 상태: `IDLE`

#### TC-TGT-020 · 릴스+알림에서 후보 없는 진입
`IOS` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19  
전제: Instagram 릴스+알림, iOS, 활성 창 없음  
입력: 릴스 후보 없이 들어간다  
기대: 감광하지 않음; ENTRY_WITHOUT_CANDIDATE 기록  
예상 상태: `IDLE`

#### TC-TGT-021 · 릴스 알림 탭이 배너 창을 이탈까지 유지
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19, FR-21  
전제: Instagram 릴스+알림, Android  
입력: 릴스 알림이 온 뒤 배너 시간 안에 눌러 들어간다  
기대: 알림으로 감광; 탭으로 이탈까지 유지; 같은 키의 릴스 후보 소비  
예상 상태: `IDLE`

#### TC-TGT-022 · 배너가 끝난 뒤 릴스 알림 탭
`ANDROID` · `UNIT` · `P1` · `REQUIREMENT`  
요구사항: FR-19, FR-21  
전제: Instagram 릴스+알림, Android  
입력: 배너 시간이 지난 뒤 같은 릴스 알림을 눌러 들어간다  
기대: 배너 만료 시 복구; 남은 릴스 후보로 다시 감광; 이탈 시 복구  
예상 상태: `IDLE`
