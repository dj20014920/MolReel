# ReelDim — iOS / Android 상세 기능명세서

문서 버전: 1.0.1 (변경 내역은 §12)  
작성·공식 문서 확인일: 2026-10-08, 개정일: 2026-10-09  
문서 상태: 구현 기준. 순수 로직(G1)은 iOS·Android 구현과 함께 검증했다. iPhone 12 Pro의 실제 한국어 릴스 알림→A/B/C 감광·복구와 일부 경계 행동은 확인했다(`reports/qa-live-2026-10-11/README.md`). 부분 증거이며 G0·G2–G5 전체 통과나 출시 완료를 뜻하지 않는다.  
결정적 구현 규범: `contracts/domain_contract.md`  
범위: Instagram 릴스 공유 알림을 계기로 진입할 때 밝기를 낮추고 Instagram 이탈 시 복구하는 개인용 유틸리티.

## 출시 범위 결정 — 2026-10-12

1차 MVP는 **릴스 알림 뒤 Instagram 진입 시 감광, 이탈 시 복구**이며 보낸 사람을 제한하지 않는다. 필수 동작과 복구 안전성을 확인한 뒤 두 스토어에 심사를 제출하고, 심사 대기 중 사람을 지정하는 2차 MVP를 개발한다. 대상자 선택은 1차 요구사항이 아니다. 이 범위 결정은 아래의 플랫폼 한계·사용자 변경 존중·복구 보호 계약을 완화하지 않는다. 제출 상태와 남은 항목은 `RELEASE_PLAN.md`를 따른다.

## 1. 확정 설정과 제품 계약

| 설정 | 확정값 | 정확한 의미 |
|---|---:|---|
| 기능 활성화 | `enabled = true` | 사용자의 활성화 의도. 권한과 자동화 준비 완료를 의미하지 않는다. |
| 목표 밝기 | `0.15`, 화면 표기 `15%` | 기존 밝기에서 15%를 빼는 것이 아니라 운영체제에 요청할 밝기 설정값이다. |
| iPhone 알림 유효시간 | `45,000ms` | 릴스 후보 기록부터 Instagram 진입 이벤트까지의 허용 간격. 밝기 유지시간이 아니다. |
| 복구 방식 | `ON_INSTAGRAM_EXIT` | Instagram을 벗어나면 해당 세션이 소유한 설정만 복구한다. |
| 자동 복구 타이머 | 없음 | 45초·60초·90초 경과만으로 복구하지 않는다. |
| 진입 시 밝기 증가 | 금지 | 현재 설정값이 15% 이하라면 밝기와 자동 밝기 모드를 변경하지 않는다. |
| 사용자/외부 변경 | 관측된 변경 우선 | 앱이 바꾼 뒤 다른 값으로 바뀌었다면 원래 밝기 수치를 덮어쓰지 않는다. |
| 데이터 처리 | 기기 내부 | 계정·서버·Instagram 로그인·AI·OCR을 요구하지 않는다. |
| Android 자동 밝기 일시 해제 | `androidTemporaryManualConsent = false` | 사용자가 허용하기 전에는 자동 밝기가 켜진 기기에서 감광하지 않는다(§5.6). |

**우선순위:** 사용자 명시적 조작 → 미완료 복구 보호 → 신규 밝기 감소. 기능을 끄더라도 이미 변경한 설정의 정리·복구는 허용한다.

### 1.1 지원 범위와 한계

Android는 알림이 클릭 사유로 제거되었다는 `REASON_CLICK` 이벤트와 해당 알림의 분류를 연결한다. 이는 모든 알림 탭을 보장하는 전역 클릭 콜백이 아니다. 클릭 시 제거되지 않거나 요약 알림인 경우는 별도 검증이 필요하다. [S01]

iPhone은 단축어의 Notification 필터와 Instagram `Is Opened` / `Is Closed`를 조합한다. 공식 문서에 있는 것은 알림 **수신** 및 앱 **열림·전환** 트리거다. 아래의 시간 상관관계 설계는 특정 Instagram 알림 탭을 직접 확인하는 기능이 아니다. [S02][S03]

| 상황 | Android 계약 | iPhone 계약 |
|---|---|---|
| 릴스 알림 도착만 | 밝기 변경 없음 | 밝기 변경 없음 |
| 식별된 릴스 알림 탭 후 Instagram 전경 | 검증된 클릭 이벤트로 실행 | 후보 기록 후 45초 이내 앱 열림이면 실행 |
| 릴스 후보 없이 앱 아이콘 실행 | 변경 없음 | 변경 없음 |
| 릴스 후보 직후 앱 아이콘·일반 DM으로 진입 | 변경 없음 | 오인식 가능. 직접 구별 불가 |
| 45초 넘은 릴스 알림 탭 | 실제 식별된 활성 알림이면 가능 | 변경 없음 |
| 이미 Instagram 전경인 상태 | 실제 클릭 이벤트가 있다면 판정 가능 | 새 열림 이벤트가 없으면 실행 안 됨 |
| Instagram 내부에서 다른 화면으로 이동 | 복구 안 함 | 복구 안 함 |
| 첫 영상 프레임 이전에 밝기 변경 | 보장하지 않음 | 보장하지 않음 |

릴스가 아니라 DM 대화방으로 열리는 경우에도 **Instagram 진입**이 판정 범위다. 실제 릴스 재생 시작·종료 및 화면 속 내용을 감지하지 않는다. 이 앱은 HDR 제거, 화면의 물리적 휘도 상한, 모든 섬광 차단을 보장하지 않는다.

### 1.2 비지원·제외 범위

탈옥·루팅·비공개 API, 접근성 서비스로 DM 화면을 상시 수집하는 방식, 화면 녹화/OCR, 알림 가로채기·재게시, 임의의 Instagram PendingIntent 실행, 미디어 다운로드, 알림 전송자별 화이트리스트는 v1 범위 밖이다. 한국어·영어 알림을 1차 검증 언어로 한다. Android 개인 프로필의 기본 Instagram 설치와 iPhone 단일 기기를 기준으로 하며, 업무 프로필·보안 폴더·복제 앱·분할 화면·외부 디스플레이는 실기기 검증 전 미지원으로 표시한다.

### 1.3 MVP2 개발 추가 계약 — 2026-10-26

개발 버전 **1.1.0 (iOS 4 / Android 6)**만의 선택 기능이며 제출한 MVP1 바이너리와 구분한다. 기본 범위는 기존처럼 **모든 발신자**다.

- Android 홈·설정에서 `모든 발신자 / 선택한 발신자만`을 명시하고, Android 11(API 30) 이상에서 최근의 검증된 1:1 릴스 알림으로 한 사람을 동의 후 선택·변경·삭제한다. 표시 이름만 입력하는 기능은 없다.
- 선택 가능한 증거는 공개 `Notification.MessagingStyle`의 모든 메시지에 동일한 `Person.key`·이름이 있고, 명시적으로 그룹이 아니며, 대화 제목이 없고 알림 제목과 이름이 정확히 같은 경우다. 이름 자체인 key, 누락·요약·그룹·서로 다른 메시지 발신자는 제외한다. key 원문 대신 기기 전용 HMAC만 처리 후 보관한다.
- `Person.key`는 알림 제공 앱의 로컬 식별 계약이지 Instagram 계정 ID나 계정 인증 API가 아니다. Instagram이 이 필드를 제공한다는 실기기 근거는 아직 없으며, 없는 알림에서는 지정 기능이 **이용 불가/감광 없음**이다. 같은 이름·다른 key는 불일치, 이름이나 key 변경은 재선택이 필요하다.
- 선택 모드에서 선택 없음·미상·그룹·이전 선택 세대·일반 DM은 후보를 만들지 않는다. 기존 일반 호출도 네이티브 엔진 트랜잭션에서 재검증하므로 발신자 판정을 우회하지 못한다.
- 발신자·범위 변경 시 선택 세대를 회전하고 기존 후보를 같은 DB 트랜잭션에서 지운다. 복구나 미리 보기 중에는 변경을 거부한다. 복구 원장·기준값·사용자 밝기는 건드리지 않으며 선택 삭제만으로 모든 발신자로 전환하지 않는다. 복구 후 확인한 초기화에서 선택 정보도 삭제한다.
- iOS 27 공개 Shortcuts 알림 조건은 제목·부제·메시지이며 고유 Instagram 발신자 ID가 아니다. 현재 A에는 발신자 입력이 없고 동명이인·단체 대화를 안전하게 판별할 수 없어 **선택 모드는 제공하지 않는다**. 홈·설정·연결에 모든 발신자 범위와 비지원 이유를 표시한다. 제목 필터나 회전 토큰만으로 계정 신원을 검증했다고 주장하지 않는다.
- 신규 안내는 KO/EN만 제공한다. 다른 언어의 새 문구는 영어로 명시적 대체하며 원어민 검수를 주장하지 않는다. 순수 Swift/Kotlin 코어와 정규 트레이스 형식은 그대로 유지한다.

## 2. 기능 요구사항

| ID | 필수 요구사항 |
|---|---|
| FR-01 | 알림 수신 이벤트만으로 밝기 또는 자동 밝기 모드를 쓰지 않는다. |
| FR-02 | 정상 진입 시 `requested = min(currentSetting, 0.15)`를 적용한다. 이미 같거나 낮으면 OS 쓰기를 수행하지 않는다. |
| FR-03 | iOS의 유효성 조건은 `0 ≤ entryTime - candidateTime ≤ 45000ms`다. 경계값을 반올림하지 않는다. |
| FR-04 | Android는 해당 알림 키·세대·최신 분류와 클릭 사유를 확인하고 Instagram 전경을 확인한 뒤 적용한다. |
| FR-05 | iOS는 알림 필터 통과 기록과 앱 열림 이벤트를 조합하며 추정 모드임을 UI에 표시한다. |
| FR-06 | 실제 변경 전 복구 스냅샷과 명령 저널을 내구성 있게 저장한다. 저장 실패 시 변경하지 않는다. |
| FR-07 | 같은 세션의 중복 알림·중복 열림·중복 완료 콜백으로 원래 밝기를 덮어쓰지 않는다. |
| FR-08 | Instagram 이탈 시 소유권이 남은 필드만 복구한다. 앱 내부 화면 이동은 이탈이 아니다. |
| FR-09 | 관측된 외부 밝기 변경 후에는 기존 밝기 수치를 자동으로 복구하지 않는다. |
| FR-10 | 복구 확인 전 스냅샷·저널을 삭제하지 않는다. 불확실하면 신규 변경을 중단한다. |
| FR-11 | 사용자가 기능을 끄면 후보를 제거하고 신규 감소를 금지하며, 진행 중 세션은 안전하게 정리한다. |
| FR-12 | OS 재부팅·기기 변경·클록 불연속 이후 오래된 후보로 실행하지 않는다. |
| FR-13 | 권한/자동화 미완료 상태를 정상 작동 중으로 표시하지 않는다. |
| FR-14 | 알림 원문·메시지 링크·Instagram 로그인 정보·발신자 key 원문을 영구 저장/전송하지 않는다. MVP2 Android 선택 기능에서 사용자가 동의한 표시 이름·기기 내 HMAC 식별값만 선택 설정으로 로컬 저장하며 삭제/확인 초기화를 제공한다. 진단에는 포함하지 않는다. |
| FR-15 | 기기 간 복구 스냅샷 공유를 금지한다. iCloud 등에서 가져온 런타임 상태는 폐기한다. |
| FR-16 | 미동작·미복구·오인식을 별도 결과로 기록한다. 테스트 미실행을 성공으로 표시하지 않는다. |
| FR-17 | 진입 전·종료 직전·외부 쓰기 완료 확인 시 설정 버전, 세션 ID, 명령 ID를 검증한다. |
| FR-18 | 사용자 요청 없는 주기적 재감광·자동 타이머 복구·백그라운드 재실행을 추가하지 않는다. |

## 3. 상태 모델

### 3.1 활성화 상태와 세션 상태의 분리

`enabled`는 사용자 설정이다. `readiness`는 런타임의 준비 상태이며 다음 네 값 중 하나다.

| readiness | 의미 |
|---|---|
| `NEEDS_SETUP` | 권한·단축어 설치·첫 실동작 점검 중 하나 이상 미완료 |
| `READY` | 지원 환경이고 필요한 권한과 실행 경로가 확인됨 |
| `DEGRADED` | 과거에는 준비되었으나 리스너 단절·자동화 오류·관측 신뢰성 저하 발생 |
| `UNSUPPORTED` | OS/환경/정책/실행 경로가 본 자동 모드의 지원 범위를 충족하지 못함 |

`effectiveEnabled = enabled && readiness == READY && session.state != RECOVERY_REQUIRED`

이 값은 **신규 감광**의 허용 여부다. `effectiveEnabled=false`라도 복구 경로는 별도로 실행할 수 있다. iOS의 READY는 최근 검증 상태이지, 타 앱이 모든 자동화의 현재 활성 여부를 완벽하게 열람했다는 의미가 아니다.

### 3.2 세션 상태

| state | 의미 | OS 설정 쓰기 |
|---|---|---|
| `IDLE` | 세션 없음. 사용할 후보 없음 | 없음 |
| `ARMED` | 사용할 알림 후보 존재 | 없음 |
| `WAITING_ENTRY` | Android 클릭 확인 후 전경 진입 확인 대기 | 없음 |
| `PREPARING` | 밝기 읽기, 복구 저널 저장, 명령 준비/진행 | 검증된 감광 명령만 |
| `DIMMED` | 앱의 감광이 확인되어 소유권 유지 | 반복 감광 금지 |
| `BYPASSED` | 원래 밝기가 낮아서 변경하지 않은 세션 | 없음 |
| `USER_CONTROLLED` | 외부 변경을 관측하여 밝기 수치 소유권 반납 | 밝기 수치 쓰기 없음 |
| `RESTORING` | 소유 필드 복구 명령 준비/진행 | 소유 필드 복구만 |
| `RECOVERY_REQUIRED` | 결과 불명·권한 상실·저널 불일치로 자동 진행 중단 | 명시적으로 검증된 정리 명령만 |

후보 저장소는 세션과 분리한다. Android에서는 현재 세션 중에도 다른 활성 알림 후보를 기록할 수 있으나 이를 근거로 현재 세션을 중첩 생성하지 않는다. 따라서 `DIMMED` 상태에 후보가 존재할 수 있다. 세션 종료 후 남은 유효 후보가 있으면 `ARMED`, 없으면 `IDLE`이 된다.

```text
IDLE --릴스 후보--> ARMED
ARMED --Android 해당 알림 클릭--> WAITING_ENTRY
WAITING_ENTRY --Instagram 전경 확인--> PREPARING
ARMED --iOS 45초 이내 Instagram 열림--> PREPARING
PREPARING --현재 밝기 ≤ 15%, 쓰기 없음--> BYPASSED
PREPARING --저널 저장 + 쓰기 + 읽기 확인--> DIMMED
DIMMED --외부 변경 관측--> USER_CONTROLLED
DIMMED --Instagram 이탈--> RESTORING
USER_CONTROLLED --이탈--> RESTORING(소유 모드 필드만) 또는 세션 종료
BYPASSED --이탈--> 세션 종료(쓰기 없음)
WAITING_ENTRY --화면 잠금 또는 10초 초과--> 세션 종료(쓰기 없음)
RESTORING --필드별 결과 확인--> 세션 종료
RESTORING --남은 필드가 모두 제3의 값--> 소유권 반납 후 세션 종료
PREPARING / DIMMED / RESTORING --결과 불명--> RECOVERY_REQUIRED
RECOVERY_REQUIRED --관측 기반 조정, 사용자 복구, 또는 사용자의 "지금 밝기 유지"--> 세션 종료
```

### 3.3 주요 전이 규칙

| 출발 | 이벤트 | 조건/조치 | 도착 |
|---|---|---|---|
| IDLE/ARMED | 후보 알림 수신 | `effectiveEnabled`(켜짐·READY·복구 필요 아님), 신뢰 가능한 분류. 후보만 저장. 준비 미완료 중의 알림은 기록하지 않는다 | ARMED |
| ARMED | iOS 후보 만료 | 유효 후보 없음. 지연 타이머가 아니라 다음 판정/정리 때도 만료 가능 | IDLE |
| ARMED | Android 비클릭 제거 | 해당 후보 삭제. 밝기 변경 없음 | ARMED 또는 IDLE |
| ARMED | Android 클릭 | 최신 후보와 일치. 10초 진입 확인 한도 시작 | WAITING_ENTRY |
| WAITING_ENTRY | 확인 시간 초과·화면 잠금 | 후보 소비. 밝기 변경 없음 | ARMED 또는 IDLE |
| WAITING_ENTRY | 다른 앱 전경 확인 | 무시. 알림을 누른 직후에는 Instagram이 뜨기 전까지 다른 화면이 전경일 수 있다 | WAITING_ENTRY |
| ARMED | iOS 앱 열림 | 같은 기기·연속 클록·미소비 후보·0~45000ms | PREPARING |
| PREPARING | 스냅샷 저장 실패 | OS 쓰기 0회. 오류 기록 | IDLE, readiness=DEGRADED |
| PREPARING | 이탈/비활성화 | 새 쓰기 취소. 이미 발행한 명령은 결과 확인 후 정리 | RESTORING 또는 RECOVERY_REQUIRED |
| DIMMED | 중복 열림/클릭 | 기준 밝기 불변. 세션 중첩 금지 | DIMMED |
| DIMMED | 45초 경과 | 아무 조치 없음 | DIMMED |
| DIMMED | 원래 값과 다른 외부 변경 | 밝기 수치 소유권 해제 | USER_CONTROLLED |
| DIMMED/USER_CONTROLLED | 이탈/기능 끄기 | 필드별 소유권 검사 후 복구 | RESTORING 또는 세션 종료 |
| RESTORING | 중복 이탈/콜백 | 동일 명령이면 멱등 처리 | RESTORING 또는 세션 종료 |
| RESTORING | 복구 후 읽기가 적용값 그대로 | 효과 없음. 스냅샷 유지 | RECOVERY_REQUIRED |
| RESTORING | 복구 후 읽기가 원래 값도 적용값도 아님 | 외부 변경으로 보고 소유권 반납 | 세션 종료 |
| PREPARING(쓰기 발행됨) | 15초 동안 결과 없음 | 결과 불명. 신규 감광 차단 | RECOVERY_REQUIRED |
| RECOVERY_REQUIRED | 사용자의 "지금 밝기 유지" | 복구 쓰기 없이 원장 종료 | IDLE 또는 ARMED |
| 모든 상태 | 이전 sessionId/opId 결과 | 현재 상태 변경 금지. 저널에 오래된 결과로만 반영 | 유지 또는 복구 필요 |
| 모든 상태 | 재부팅/기기 불일치 | 후보 폐기. 오래된 스냅샷 자동 적용 금지 | IDLE 또는 RECOVERY_REQUIRED |

### 3.4 불변식

`INV-01` 알림 수신만 있는 실행 이력에서 OS 밝기/모드 쓰기 수는 0이다.  
`INV-02` 신규 감광 명령은 감광 직전 관측한 설정값보다 큰 값을 요청하지 않는다. 물리적 휘도 상한과는 다르다.  
`INV-03` 기기·사용자 프로필당 활성 세션 및 미결 밝기 명령은 각각 최대 1개다.  
`INV-04` 복구 스냅샷은 최초 쓰기 이전에 저장하고 세션 동안 불변이다.  
`INV-05` 실제 쓰기가 없었던 BYPASSED 세션은 복구 쓰기를 만들지 않는다.  
`INV-06` 소비된 iOS 후보는 다음 진입의 근거로 재사용되지 않는다.  
`INV-07` 설정 OFF/준비 미완료/복구 필요 상태에서 신규 감광이 없다.  
`INV-08` 현재 세션과 다른 명령의 완료는 현재 세션을 완료시키지 않는다.  
`INV-09` 소유권을 잃은 밝기 수치는 자동 복구하지 않는다.  
`INV-10` 기본값에는 시간 경과 기반 정상 복구가 없다.  
`INV-11` 종료 로그만으로 OS 복구 성공을 판정하지 않는다. 읽기 검증 또는 명시적 미확인 상태가 필요하다.  
`INV-12` 후보·저널·스냅샷은 다른 기기로 이동해 실행 근거가 되지 않는다.

## 4. 데이터 모델과 명령 프로토콜

### 4.1 영속 데이터

| 엔터티 | 필수 필드 | 보존 정책 |
|---|---|---|
| `Settings` | schemaVersion, revision, enabled, targetBrightness(0.01–1.00), iosValidityMs(정수 0–300000, 설정 파일의 `ios.notificationValidityMs`), androidTemporaryManualConsent, restorePolicy | 사용자 설정. 범위를 벗어난 변경은 전체 거부. 내보내기는 명시적 조작만 |
| `SenderSelection` (MVP2 Android 네이티브) | selectedOnly, 선택한 label/HMAC digest(선택), generation | 기본 모든 발신자. 선택 동의 때만 이름·HMAC 저장. 변경 시 세대 회전·후보 무효화. 확인 초기화 때 삭제 |
| `CapabilityStatus` | platform, OSBuild, appVersion, adapterVersion, permissionStates, lastVerifiedAt, readiness, reason | 로컬. 지원 환경 변경 시 재점검 |
| `ReelCandidate` | candidateId, installationId, clockEpoch, observedAtMs, classification, generation | iOS 최대 1개, 45초 판정용이며 진입 시 결과와 무관하게 소진. Android는 REEL_SHARE로 분류된 활성 알림만 |
| `Session` | sessionId, entrySequence, startedAt, state, configRevision, platform, exitObserved, baseline, applied, fieldOwnership | 종료 검증까지 유지. 이력에는 원문 없음 |
| `OperationJournal` | opId, sessionId, revision, type, preimage, intendedPatch, phase, observedResult, errorCode | 미완료 항목은 정리 전 삭제 금지 |
| `DiagnosticEvent` | 시각, 플랫폼, 이벤트 종류, 결과 코드, 세션 무작위 ID, 지연, 버전 | 원문 없이 최대 200건 또는 7일 중 먼저 도달한 한도 |

Android의 후보에는 `packageName`, 프로필 구분, 알림 키의 로컬 HMAC, 최초 게시 시각/세대, 최신 분류, 요약 알림 여부를 추가한다. 릴스 URL·이름·원문 전체는 저장하지 않는다. 동일 키가 재사용되면 최신 세대/분류로 갱신한다. 리스너 재연결 시 현재 활성 알림을 재분류하되 과거 클릭 이벤트를 생성하지 않는다.

기본 저장소는 네이티브 로컬 트랜잭션 저장소다. Android는 Room/SQLite를 구현 선택지로, iOS는 앱과 App Intent 실행 경로가 공유하는 SQLite를 선택한다. 별도 프로세스가 관여하면 App Group 등 적절한 공유 컨테이너와 프로세스 간 트랜잭션을 사용한다. `UserDefaults`의 여러 독립 키나 JavaScript 저장소를 복구 트랜잭션의 원장으로 삼지 않는다.

단축어 Storage의 기기 간 동기화가 공식적으로 설명되어 있으므로, 제품의 런타임 원장은 단축어 전역 Storage가 아니라 기기 로컬 DB로 둔다. 단축어만 사용하는 실험판에서도 최소한 기기별 네임스페이스가 필요하며, 이를 로컬 전용 저장과 동일하다고 주장하지 않는다. [S04]

### 4.2 시간·식별자

45초는 **자동화가 후보를 기록한 시각**을 기본 기준으로 삼는다. Instagram의 서버 발송 시각이나 알림 원본 시각이 자동화에 확실하게 전달된다고 가정하지 않는다. 지연된 알림 자동화의 실행은 실제 수신 시점보다 늦을 수 있으며 해당 차이는 통합 테스트에 기록한다.

제품의 ClockAdapter는 절전 시간을 포함하는 연속 단조시계와 기기 부팅 구간 식별을 제공해야 한다. Android의 구현 후보는 `elapsedRealtime()`이며 iOS 구현은 선택한 연속 시계 어댑터의 프로세스 간 비교·재부팅 검출을 검증한다. 벽시계는 표시와 이상 탐지용으로 사용한다. 부팅 구간·시계 연속성을 확인하지 못하면 후보를 무효화한다. 단축어 실험판이 벽시계만 쓴다면 그 제한을 별도 표시한다.

밝기는 정수 레벨로 비교한다. iOS는 정규화 값 × 10000, Android는 raw 값이다. 목표 레벨, 허용오차, 반올림 규칙은 `contracts/domain_contract.md` §1을 따른다.

`candidateId`, `sessionId`, `opId`, `eventId`는 역할별로 분리한다. 단축어 Notification이 Instagram의 원본 알림 고유 ID를 제공한다고 가정하지 않는다. 임의로 만든 eventId는 우리 호출의 식별자일 뿐 원본 알림 ID가 아니다.

### 4.3 명령 처리

도메인 인터페이스:

```text
reduce(state, event, observation, config) -> nextState + commands
command = {opId, sessionId, revision, type, intendedPatch}
executor(command) -> observedResult | failed | indeterminate
```

저널 단계는 `PREPARED → ISSUED → COMMITTED`를 기본으로 하며, 실패 상태로 `CANCELLED`, `FAILED_NO_EFFECT`, `INDETERMINATE`를 둔다. 쓰기 후 읽은 값의 검증과 확정은 같은 트랜잭션에서 일어나므로 VERIFIED를 별도로 저장하지 않는다.

실행기는 쓰기 직전에 `OPERATION_ISSUED`로 검증 관문을 통과해야 하며, 그 트랜잭션이 커밋된 뒤에만 OS에 쓴다. 결과는 실행기의 성공 신호가 아니라 쓰기 후 읽은 값으로 필드별 판정한다. 전체 이벤트·명령 목록과 판정 규칙은 `contracts/domain_contract.md` §3–§5에 있다.

외부 OS 쓰기와 DB 커밋을 하나의 원자 트랜잭션으로 만들 수 있다고 가정하지 않는다. 동일 명령의 도메인 처리를 멱등화하되 실제 OS 쓰기의 exactly-once를 주장하지 않는다. 쓰기 후 앱이 종료되면 관측 기반으로 정리한다. 만료된 명령 토큰을 곧바로 새 명령 허가로 간주하지 않는다. 오래된 실행이 재개할 수 있으면 RECOVERY_REQUIRED로 묶는다.

Swift actor/Kotlin mutex는 프로세스 내부 직렬화 용도로만 사용한다. 교차 프로세스 경합에는 DB 트랜잭션·revision 조건부 갱신을 함께 적용한다. 순수 Reducer와 OS 어댑터는 별도 테스트한다.

## 5. Android 상세 명세

### 5.1 범위와 모듈

개발 기준 minSdk는 API 29로 제안한다. 이는 제품 단순화 선택이며 REASON_CLICK 자체는 API 26부터 존재한다. 배포 대상 SDK·FGS 정책은 출시 시점에 다시 검토한다. [S01]

모듈은 `InstagramNotificationListener`, `ReelClassifier`, `NotificationCandidateStore`, `ForegroundObserver`, `BrightnessController`, `SessionCoordinator`, `RecoveryCoordinator`, `NativeSettingsBridge`로 나눈다. React/Capacitor를 사용하는 경우 UI와 설정 호출만 공통화하고 감지·상태·복구는 네이티브에서 수행한다.

### 5.2 권한 및 준비 상태

알림 접근, 시스템 설정 변경, 사용정보 접근을 단계적으로 설명한다. 본 설정의 복구 방식이 앱 이탈이므로 사용정보 접근과 검증된 이탈 관측 경로는 **본 자동 모드에 필요한 조건**이다. 권한이 없는데 60초 타이머로 몰래 대체하지 않는다.

시스템 설정 변경은 `WRITE_SETTINGS`, `Settings.System.canWrite()`, `ACTION_MANAGE_WRITE_SETTINGS` 경로를 사용한다. 사용정보 쿼리는 `UsageStatsManager`의 특별 접근 허용이 필요하다. [S05][S06]

FGS를 선택하면 관련 선언과 상태 알림을 설계한다. 알림 표시 권한이 FGS 생성의 모든 OS 조건과 동일한 것은 아니므로 별도로 점검한다. 필요한 상태/복구 UI를 제공할 수 없는 환경은 준비 미완료로 표시하거나 검증된 수동 복구 UI를 제공한다.

### 5.3 알림 분류

처리 순서는 패키지·프로필 확인 → 요약 여부 확인 → 구조화 텍스트 추출 → 정규화 → 템플릿 분류 → 후보 갱신이다. 대상 패키지는 개인 프로필의 `com.instagram.android`를 시작점으로 실기기에서 검증한다. `EXTRA_TEXT`, `EXTRA_BIG_TEXT`, 메시지 구조 등 실제 제공되는 필드를 검사하되 없는 필드를 채워 넣지 않는다.

NFKC 정규화, 영문 소문자화, 연속 공백 축약을 적용한다. 기본 판정은 **릴스 공유를 나타내는 검증된 템플릿**이다. `릴스` 단어만 포함된 일반 대화(예: “릴스 그만 봐”)는 양성으로 판정하지 않는다. `nn님` 이름 패턴은 릴스의 근거가 아니며 고정 이름 규칙을 요구하지 않는다.

분류값은 `REEL_SHARE`, `NON_REEL`, `UNKNOWN`, `GROUP_AMBIGUOUS`다. 문구 예시는 실제 Instagram 문구로 단정하지 않는다. 친구 계정의 동의하에 한국어·영어 실제 알림을 관찰하고 익명화한 템플릿을 fixture로 등록한 후 규칙을 확정한다. 혼합 대화/내용 비공개/새 언어/요약 알림은 확신이 없으면 감광하지 않는다.

배포 빌드에는 검증된 템플릿이 아직 없다(`fixtures/notification_templates.json`의 항목은 모두 합성 자리표시자이며 `verified=false`). 앱은 검증된 템플릿이 하나도 없으면 READY가 되지 않는다. 사용자는 "릴스 알림 문구 등록" 화면에서 실제로 받은 Instagram 알림 하나를 골라 등록할 수 있다. 이때 보낸 사람 이름(알림 제목)을 본문에서 와일드카드로 바꾼 문구만 저장하며, 알림 원문은 프로세스 메모리의 최근 5건에만 있고 저장하지 않는다. 이름을 본문에서 찾지 못하면 등록하지 않는다.

### 5.4 클릭과 진입

`onNotificationPosted`는 후보만 갱신한다. `onNotificationRemoved(..., reason)`에서 `reason == REASON_CLICK`이고 최신 `REEL_SHARE` 후보와 같은 알림 세대일 때만 진입 확인을 시작한다. 스와이프, 전체 삭제, 앱 자체 제거, 그룹 정리 사유는 클릭으로 승격하지 않는다. [S01]

Instagram이 실제 전경임을 현재 관측으로 확인하면 PREPARING으로 진행한다. 클릭과 앱 전경 이벤트는 어느 순서로 올 수 있으므로, 직전에 관측한 Instagram 전경도 신선도(기본 2000ms, `android.foregroundObservationMaxAgeMs`)를 확인하여 사용할 수 있다. 그보다 오래된 관측이면 진입 확인 대기로 들어가고, 어댑터가 현재 전경을 한 번 조회해 확인한다. 전경 확인 대기는 최대 10초이며 이것은 **진입 확인 취소 한도**이지 시청/복구 타이머가 아니다. 잠금 해제나 실행이 이 한도를 넘으면 미동작으로 남긴다. 이미 Instagram이 전경이라도 실제 식별 가능한 클릭이 오면 판정할 수 있다.

릴스 후보가 있는 상태에서 앱 아이콘만 실행하면 변경하지 않는다. Android에는 iOS의 45초 만료를 적용하지 않으며, 여전히 활성인 오래된 알림이 정확히 식별되면 클릭할 때 판정한다.

### 5.5 전경 관측과 실행 수명

사용정보 이벤트를 조회하여 앱 단위 전경을 추적한다. 단일 `ACTIVITY_PAUSED`만으로 이탈을 선언하지 않는다. 같은 Instagram 패키지의 내부 Activity 전환과 다른 앱 전환을 분리한다. [S06][S07]

개발 기본값은 진입 대기/활성 세션에서 250ms 단위 관측, 다른 일반 앱·런처가 500ms 연속 전경으로 확인되면 이탈이다. 이 수치는 제품 설계값이며 배터리·지연 시험 후 변경 이력을 남긴다. IDLE/ARMED에서는 앱 사용 이력을 상시 폴링하지 않는다. 화면 잠금·화면 꺼짐을 신뢰성 있게 관측하면 세션 종료를 시도하고, 해제 후 기존 후보를 자동 재사용하지 않는다.

리스너에 묶인 실행 경로가 세션 전체에서 관측·복구를 유지할 수 있는지 먼저 검증한다. 별도 지속 서비스가 필요하면 사용자에게 보이는 앱 화면에서 켜기 조작으로 시작하는 FGS 경로를 검증한다. **Instagram 알림 클릭은 우리 앱에 대한 UI 조작이라고 가정하지 않으며**, 그 클릭 덕분에 우리 앱의 FGS 시작 제한이 자동 면제된다고 구현하지 않는다. Android는 백그라운드 FGS 시작을 제한한다. [S08]

필요한 서비스 유형 후보가 `specialUse`라면 실제 용도 설명과 Play 검토가 필요하다. `mediaPlayback`, `dataSync` 등 무관한 유형으로 우회하지 않는다. 실행 수명/정책 검증을 통과하지 못하면 readiness를 READY로 올리지 않는다. 리스너나 서비스 재시작을 영구적으로 보장하지 않는다. [S09][S10]

### 5.6 밝기와 자동 밝기

공개 시스템 설정의 `SCREEN_BRIGHTNESS`는 1~255 범위로 설명된다. 구현 기준 매핑은 `targetRaw = clamp(round(0.15 × 255), 1, 255) = 38`이다. 이는 네이티브 설정 요청값이지 모든 Galaxy에서 밝기 슬라이더의 시각적 15%나 같은 물리적 휘도를 보장하는 값은 아니다. OS/제조사 매핑은 별도로 측정한다. [S05]

밝기 읽기 실패·범위 밖 값·모드 읽기 실패 시 감광하지 않는다. 현재 네이티브 요청값이 목표 이하이면 BYPASSED로 진입하며 자동 밝기 모드도 바꾸지 않는다.

자동 밝기가 켜져 있고 감광하려면 일시적으로 수동 모드로 전환하는 동작을 온보딩에서 별도 설명하고 허용받는다. 미허용이면 그 환경에서 자동 모드를 보류한다. 원래 밝기 raw값과 자동 밝기 모드를 모두 저장하고, 모드와 밝기 쓰기를 단계별로 확인한다. 자동 모드에서는 시스템이 밝기를 바꿀 수 있다. 원래 raw값을 실제 순간 광량과 동일하다고 취급하지 않는다. [S05]

복구는 필드별 소유권으로 한다. 외부 변경이 없으면 원래 밝기값을 복구한 뒤 원래 자동 밝기 모드를 복구한다. 사용자가 밝기값을 변경했다면 그 수치는 유지하되, 앱이 끈 자동 밝기 모드가 여전히 앱 소유라면 원래 모드만 복구할 수 있다. 이때 센서가 밝기를 다시 조절할 수 있음을 안내한다. 사용자가 모드까지 변경한 경우 해당 모드도 덮어쓰지 않는다. OEM 환경에서 효과적인 읽기/쓰기 검증이 되지 않으면 지원 환경에서 제외한다.

## 6. iOS 상세 명세

### 6.1 구성

초기 자동 모드 지원 기준은 iOS 27로 둔다. 공식 iOS 27 사용자 가이드의 Notification 필터 및 App 열림/닫힘을 사용한다. 더 낮은 버전은 동일 기능 존재와 전체 동작을 별도 검증하기 전 지원하지 않는다. [S02][S03]

구성은 앱 설정 UI + 네이티브 로컬 원장 + App Intent 액션 + 단축어 A/B/C다. App Intent가 우리 앱 화면을 앞으로 가져오면 Instagram 이탈 이벤트와 간섭하므로, 백그라운드에서 설정·기록을 처리하고 실제 밝기 요청은 검증된 단축어 기본 액션으로 수행하는 경로를 1차 구현 대상으로 한다. 백그라운드 실행·잠금 상태·액션 입출력 전달은 실기기 게이트이며 아직 검증된 구현물은 없다. [S11]

### 6.2 자동화 A — 후보 기록 전용

트리거는 Instagram Notification이며 Message/Subtitle/Title 필터를 사용할 수 있다. 실제 언어별 릴스 공유 문구를 검증하여 가능한 한 좁은 필터를 구성한다. 본문·원본 시각·고유 알림 ID가 입력으로 전달되는지는 별도 확인한다. 원문 입력이 없다면 필터 통과 이벤트라는 근거까지만 기록한다. [S02]

동작은 설정·기기 식별 확인 → 현재 관측 시각으로 후보 생성/교체 → 종료다. 밝기 읽기/쓰기·원래 밝기 저장은 하지 않는다. Instagram이 이미 전경이라고 최근 열림 이벤트로 알려진 경우 또는 활성 세션 중에는 후보를 다음 진입용으로 남기지 않는다. 앱 전경 상태 역시 자동화 이벤트로 추적한 최선의 관측값이며 OS의 완전한 전경 API라고 표현하지 않는다.

### 6.3 자동화 B — 진입 및 감광

트리거는 Instagram `Is Opened`다. 첫 동작에서 entrySequence와 진입 관측 시각을 기록한다. 동일 기기의 미소비 후보가 존재하고 0~45000ms이면 해당 후보를 소비한 후 감광을 준비한다. 여러 후보를 묶어 유지하지 않고 최신 1개만 사용하며, 그 진입 이전에 남은 기록을 모두 소진한다.

밝기는 **알림이 왔을 때가 아닌 실제 감광 직전** 읽는다. 현재 15% 이하이면 BYPASSED로 끝낸다. 그보다 밝으면 원래 값 저장 → 명령 준비 → 토큰·세션·이탈 여부 재검증 → 단축어 Set Brightness 요청 → 1초 대기 → 다시 읽기 → 완료 반영 순서로 실행한다.

iPhone은 밝기 변경을 비동기로 반영한다. iPhone 12 Pro(iOS 27.0.1)에서 앱 화면 API로 0.6 → 0.15를 쓰면 직후 읽기는 0.6, 약 400ms 뒤 0.15였다. 따라서 앱 화면 경로는 값이 반영될 때까지(최대 1.5초) 기다린 뒤 읽고, 앱 화면·단축어 경로 모두 다시 읽은 값이 쓰기 전 값 그대로면 "효과 없음"이 아니라 "결과 불명"으로 보고해 RECOVERY_REQUIRED로 보호한다. 비유한값(NaN/Infinity)·0–1 범위 밖의 관측은 정상 밝기로 보정하지 않고 읽기 실패/결과 불명으로 처리한다. 늦게 반영된 감광이 원장 없이 남는 것을 막기 위해서다.

진입 이벤트 뒤에야 A가 실행된 경우에는 같은 진입에 소급해서 감광하지 않는다. 앞선 제안의 “짧게 기다린 뒤 새 후보를 다시 읽기”는 진입 후 도착한 알림 때문에 원치 않는 감광을 만들 수 있으므로 **v1에서 제거한다**. 대신 해당 누락을 로그에 기록한다. 진입 뒤 실행된 A는 새 진입용으로도 남기지 않는다.

iOS는 현재 소유권을 연속 감시하는 상주 프로세스를 전제하지 않는다. 감광은 1회 요청이며 15%를 계속 강제하는 감시 루프를 만들지 않는다. 자동 밝기는 기기 설정을 유지하며, 주변 밝기에 따라 값이 바뀔 수 있다. [S12]

### 6.4 자동화 C — 이탈 및 복구

트리거는 Instagram `Is Closed`다. 앱 닫기 또는 다른 앱으로 전환할 때 실행하는 공식 트리거를 사용한다. [S03]

닫힘 이벤트를 기록하여 미발행 감광 명령을 취소하고, 활성 세션이 있으면 현재 밝기를 읽는다. 앱 적용값과 비교하여 소유권이 유지되는 경우에만 원래 밝기로 복구하고 다시 읽어 확인한다. BYPASSED에는 아무것도 하지 않는다. 현재 값이 적용값과 다르면 외부 변경으로 분류하여 자동 복구를 건너뛴다.

기능 OFF라도 C의 정리 단계는 실행한다. 다만 단축어 자체가 삭제/비활성화되었거나 OS가 실행을 누락하면 C를 강제로 실행할 수 있다고 가정하지 않는다. 다음 앱/단축어 실행에서 미완료 세션을 탐지하고 복구 안내를 표시한다. ReelDim 앱 화면이 전면에 왔다는 사실은 Instagram이 전면이 아니라는 확실한 관측이므로 이탈로 처리해 남은 세션을 정리한다(TC-IOS-017). 수동 복구 액션은 별도로 제공한다. iOS에 상시 타이머를 추가하면 문제가 해결된다고 설계하지 않는다.

### 6.5 소유권과 경합의 한계

iOS의 소유권 비교 기본 허용오차는 설정값 ±0.01(1%포인트)다. Android는 네이티브 raw 1단계를 기준으로 어댑터별 검증한다. 허용오차는 측정 오차를 위한 개발 상수이며 사용자 변화의 완벽한 인식 기준이 아니다.

현재 값이 같다는 사실만으로 사용자가 중간에 밝기를 바꾸지 않았다고 증명할 수 없다. 자동 밝기·다른 자동화·사용자 조작의 원인도 항상 구별할 수 없다. 따라서 UI에는 “관측된 외부 변경은 유지”라고 설명한다.

세 단축어가 동시에 실행될 수 있는 상황에서 DB와 OS 밝기 쓰기를 원자적으로 묶을 수 없다. App Intent의 Prepare/Validate/Acknowledge 토큰을 쓰더라도 검증 직후와 Set Brightness 사이의 경합을 완전히 제거했다고 주장하지 않는다. 늦게 재개된 B가 C 이후 쓰는 경우를 중점 시험한다. 미결 명령의 결과가 불명확하면 신규 세션을 막고 복구 필요 상태로 남긴다. 단축어 호출 순서와 실제 OS 이벤트 순서가 다른 경우 원본 시각이 없으면 완벽한 재구성은 불가능한 한계로 기록한다.

### 6.6 App Intent 계약(앱에서 정의할 액션명)

단축어의 기본 동작으로 실제 밝기를 읽고 쓰므로, 앱 정의 액션은 토큰으로 이어진다. B와 C의 흐름은 같다: "기기 세부사항 가져오기(현재 밝기)" → 진입/이탈 처리 → 토큰이 있으면 "밝기 변경 확인" → 결과가 0 이상이면 "밝기 설정" → 다시 현재 밝기 → "밝기 변경 결과 보고"(새 토큰이 오면 확인부터 반복). 상세 구성은 `shortcuts/README.md`.

| 앱 정의 액션(코드 이름) | 입력 | 결과/제약 |
|---|---|---|
| 릴스 알림 기록 (`RecordReelCandidateIntent`) | 없음 | 내부에서 현재 단조 시각으로 후보 생성. 원문·과거 시각을 외부 입력으로 받지 않음 |
| Instagram 진입 처리 (`BeginInstagramEntryIntent`) | 현재 화면 밝기(0–1, 0–100도 허용) | 감광할 작업 토큰 또는 빈 값. 후보 소비·스냅샷 저장을 한 트랜잭션으로 처리 |
| Instagram 이탈 처리 (`BeginInstagramExitIntent`) | 현재 화면 밝기 | 소유권이 남은 경우의 복구 작업 토큰 또는 빈 값. 기능 OFF여도 정리 |
| 밝기 변경 확인 (`ValidateOperationIntent`) | 토큰 | 설정할 밝기(0–1) 또는 -1. 이미 취소·만료된 토큰은 -1 |
| 밝기 변경 결과 보고 (`AcknowledgeOperationIntent`) | 토큰, 설정 후 다시 읽은 밝기 | 읽은 값으로만 성공 판정. 늦은 감광 결과 뒤 바로 복구가 필요하면 새 토큰 |
| ReelDim 상태 가져오기 (`GetAutomationStatusIntent`) | 없음 | 앱이 마지막으로 기록한 상태. 자동화 설정 자체를 확인한 결과가 아님 |

수동 복구와 밝기 바꾸기 확인은 화면 밝기를 직접 바꿀 수 있는 앱 화면 안에서만 제공한다. 보관된 동일 기기 스냅샷만 사용하며 임의 기본값을 쓰지 않는다.

이 표의 액션명은 ReelDim이 구현할 이름이며 Apple 내장 액션명이나 제공되는 완제품을 의미하지 않는다.

## 7. 복구·오류·사용자 제어

### 7.1 이탈 정의

Android는 검증된 다른 앱/홈 전환을 기준으로 한다. Instagram 내부 DM→피드→릴스 전환은 복구하지 않는다. 알림창·제어 패널의 일시적 표시를 곧바로 앱 종료로 추정하지 않는다. 지원 환경에서 안정적인 구별이 안 되면 그 조건을 미지원/제한으로 보고한다.

iOS는 Is Closed가 제공하는 이벤트를 따른다. 제어 센터·알림 센터·화면 잠금에서 해당 이벤트가 어떻게 발생하는지는 OS 빌드별 검증 항목이다. Android와 같은 세밀한 전경 구별이 된다고 주장하지 않는다. 신뢰성 있는 잠금 이벤트를 받는 어댑터는 정리를 시도할 수 있으나 iOS의 모든 잠금에서 별도 콜백을 보장하지 않는다.

### 7.2 실패 처리

| 오류 | 처리 |
|---|---|
| 현재 밝기 읽기 실패 | 쓰기 없이 중단. 기준값을 50% 등으로 추측하지 않음 |
| 스냅샷 저장 실패 | OS 쓰기 전 중단 |
| 모드만 바뀌고 밝기 쓰기 실패 | 소유 모드만 보상 복구. 부분 변경을 별도 기록 |
| 쓰기 성공 여부 불명 | 무한 재시도 금지. 재관측 후 판단; 불명 유지 시 RECOVERY_REQUIRED |
| 복구 쓰기 실패 | 스냅샷 유지. 가능할 때 복구 안내. 신규 감광 중단 |
| 프로세스 강제 종료 | 즉시 자동 복구 보장 없음. 다음 실행 시 원장·현재 값·부팅 구간·전경을 검사 |
| 같은 부팅 구간의 안전한 재관측 | 앱 비전경과 소유값이 확인되면 소유 필드만 정리 |
| 재부팅/기기 변경 | 후보 폐기. 오래된 수치 자동 복구 금지. 수동 복구 안내 |
| 자동화 C 삭제/비활성 | 검출 가능한 다음 실행에서 경고. 발견 전까지 정상이라고 확정하지 않음 |
| 삭제/데이터 초기화 | OS 설정 복구를 보장하지 않음. 정상 앱 내 초기화는 먼저 복구하고 수행 |

### 7.3 화면 및 안내

홈에는 “설정 켜짐”, “자동화 준비 상태”, “목표 밝기 15%”, “iPhone 유효시간 45초”, “Instagram 이탈 시 복구”를 분리하여 표시한다. iOS 설명은 “릴스 알림 감지 후 45초 이내 Instagram 진입 시 적용”으로 하고, “릴스 알림 클릭만 정확히 감지”라는 문구는 사용하지 않는다.

테스트 버튼은 원래 밝기 저장→15% 이하 요청→원복까지 명시적 사용자 테스트 흐름으로 실행한다. 이것은 Instagram 알림 통합 테스트와 별개다. 수동 복구 버튼에는 보관된 복구값과 자동 밝기 모드 복구 여부를 표시한다. 기록이 없으면 임의 밝기를 복구하지 않는다. RECOVERY_REQUIRED에서는 "원래 값으로 되돌리기"와 "지금 밝기 유지"를 함께 제공한다. 후자는 복구 쓰기 없이 원장을 닫는 사용자의 명시적 결정이며, 권한이 영구히 사라진 경우에도 신규 감광이 영원히 막히지 않게 한다.

앱 종료/백그라운드에서 안내를 표시할 수 없는 iOS 상황에서는 다음 진입 때 표시한다. 사용자에게 도달하지 않은 알림을 “발송 성공”으로 기록하지 않는다.

## 8. 구현·배포 구성

저장소 구조(v1.0.1 구현):

```text
contracts/                    # 도메인 계약, 시나리오 형식, 공유 시나리오 JSON
fixtures/                     # 합성 알림 템플릿(verified=false)과 분류기 입력
ios/ReelDimCore/              # Swift 패키지: ReelDimCore(reducer·분류기), ReelDimEngine(SQLite·실행기), ReelDimSim(시뮬레이터·퍼저), reeldim-replay
ios/App/                      # SwiftUI 앱 + App Intents (xcodegen project.yml)
android/core/                 # Kotlin reducer·분류기·상태 코덱 (JVM 테스트에 시뮬레이터·퍼저)
android/app/                  # Compose 앱, 알림 리스너, 전경 감시, 밝기 어댑터, 계측 테스트
shortcuts/                    # 자동화 A/B/C 구성 안내
tools/                        # 명세 검사·보고서 생성, 교차 플랫폼 재생 비교
```

React/Capacitor는 쓰지 않았다. 두 플랫폼 모두 네이티브 UI이며 감지·상태·복구도 네이티브에서 수행한다.

지원 범위·정책 점검 없이 스토어 출시 가능으로 판정하지 않는다. iOS 보조 앱의 독립적 기능과 App Review 최소 기능 기준, Android의 실제 FGS 사용 및 선언을 검토한다. 설치 가이드만으로 승인을 보장하지 않는다. [S09][S10][S13]

## 9. 비기능·개인정보 요구사항

| 항목 | 개발 기준 |
|---|---|
| 오프라인 | 설치 후 핵심 판정/밝기/복구에 네트워크 불필요 |
| 민감 정보 | 원문·릴스 링크·알림 이미지·계정 토큰·발신자 key 원문 저장/전송 금지. MVP2에서 동의한 선택 이름·HMAC만 기기 내 선택 설정에 보관(§1.3), 진단/서버에는 제외 |
| 권한 | 목적별 설명 후 시스템에서 사용자가 허용. 미허용 상태를 오인 안내하지 않음 |
| 로그 | 최대 200건/7일, 명시적 익명 진단 내보내기만 |
| 배터리 | 후보 대기 중 전경 폴링 0회. 활성 세션의 관측 비용을 별도 계측 |
| 충돌 복구 | 모든 OS 쓰기에 원장과 결과 확인 연결. 무조건 재시도 금지 |
| 접근성 | 시스템 글꼴 크기, 스크린리더 레이블, 상태를 색만으로 구별하지 않기 |
| 국제화 | 한국어·영어 UI/알림 규칙 분리. 미검증 언어는 UNKNOWN |
| 설정 변경 | 활성 세션은 진입 당시 configRevision 사용. OFF는 즉시 정리. 새 목표값은 다음 세션 |
| 설정 초기화 | 진행 중 소유 설정 복구 먼저. 스냅샷부터 삭제하지 않음 |

## 10. 개발 게이트와 완료 정의

| 단계 | 산출물 | 통과 조건 |
|---|---|---|
| G0 알림 검증 | 실제 Galaxy 클릭/제거 이벤트 로그, iPhone A/B/C 실행 기록 | 특정 OS·Instagram 빌드·언어에서 실제 후보/진입/이탈 확인 |
| G1 순수 로직 | reducer, 시계, 분류기, 설정 스키마, 저널 | P0 단위 테스트와 불변식 전부 통과 |
| G2 OS 어댑터 | 밝기 쓰기/읽기, 권한, 명령 결과, 실행 수명 | 감광과 복구 실제값 확인. 실패 경로에서 상태 은폐 없음 |
| G3 경합/복구 | 종료·재부팅·중복·A/B/C 순서 뒤바뀜 시험 | 상태 오염/낡은 쓰기/스냅샷 덮어쓰기 결함 해결 또는 지원 범위 제한 |
| G4 사용성 | 온보딩, 테스트/복구 버튼, 상태·한계 안내 | 새 사용자 기기에서 설정→검증→복구 흐름 완료 |
| G5 배포 | 지원 환경표, 실제 지표, 개인정보/권한 설명, 정책 점검 | 차단 결함 0개. 검증하지 않은 환경을 지원으로 광고하지 않음 |

v1.0.1 기준 게이트 상태: G1 통과(`reports/verification_report.md`). G2 일부: Android 에뮬레이터에서 밝기 쓰기·복구·권한 회수·프로세스 재시작을 실제 `Settings.System`으로, iPhone 12 Pro(iOS 27.0.1) 실기기에서 화면 밝기 쓰기·되읽기·엔진 감광/복구·토큰 흐름을 확인했다. 두 경우 모두 Instagram 이벤트는 주입한 것이다. Galaxy 실기기, 실제 Instagram 알림, 단축어 자동화(G0), G3–G5는 미실행이다.

중요 P0 게이트는 iPhone에서 실제 Instagram 필터가 실행되는지, 기본 밝기 액션과 App Intent가 앱 화면 전환 없이 연결되는지, C와 B 경합에서 늦은 감광이 남지 않는지, Galaxy에서 클릭 사유·백그라운드 실행·이탈 감지가 실제로 유지되는지다.

**완료라고 부를 수 있는 것은 검증된 환경의 명세 준수다. 두 OS가 실제 알림 탭을 똑같이 판별한다거나, 강제 종료 후에도 항상 자동 복구된다는 주장은 본 명세에 포함하지 않는다.**

## 11. 공식 근거

아래는 API/플랫폼 사실의 근거다. 본 문서의 45초, 15%, 상태 정의, 허용오차, 폴링 간격, 테스트 목표는 사용자 설정 또는 설계 결정이며 플랫폼이 보장하는 수치가 아니다. 모두 2026-10-08에 확인했다.

- [S01] Android Developers, NotificationListenerService: 클릭 사유 제거 이벤트와 REASON_CLICK.
  `https://developer.android.com/reference/android/service/notification/NotificationListenerService`
- [S02] Apple, Event triggers in Shortcuts: Notification의 App/Message/Subtitle/Title 필터.
  `https://support.apple.com/guide/shortcuts/event-triggers-apd932ff833f/ios`
- [S03] Apple, Setting triggers in Shortcuts: App Is Opened / Is Closed.
  `https://support.apple.com/guide/shortcuts/setting-triggers-apde31e9638b/ios`
- [S04] Apple WWDC26, What’s new in Shortcuts: Storage 및 기기 간 동기화.
  `https://developer.apple.com/videos/play/wwdc2026/310/`
- [S05] Android Developers, Settings.System: 밝기 범위·자동 모드·canWrite.
  `https://developer.android.com/reference/android/provider/Settings.System`
- [S06] Android Developers, UsageStatsManager: 사용정보 접근과 이벤트 쿼리.
  `https://developer.android.com/reference/android/app/usage/UsageStatsManager`
- [S07] Android Developers, UsageEvents.Event: Activity/화면/잠금 관련 이벤트.
  `https://developer.android.com/reference/android/app/usage/UsageEvents.Event`
- [S08] Android Developers, Restrictions on starting a foreground service from the background.
  `https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start`
- [S09] Android Developers, Foreground service types: specialUse의 선언·검토.
  `https://developer.android.com/develop/background-work/services/fgs/service-types`
- [S10] Google Play Console Help, Understanding foreground service and full-screen intent requirements.
  `https://support.google.com/googleplay/android-developer/answer/13392821?hl=en`
- [S11] Apple Developer, AppIntent 및 supportedModes. 상세 실행 조합은 실제 SDK·기기 검증 대상.
  `https://developer.apple.com/documentation/appintents/appintent`
  `https://developer.apple.com/documentation/appintents/appintent/supportedmodes`
- [S12] Apple Support, Adjust the brightness and color temperature on your iPhone or iPad.
  `https://support.apple.com/en-us/109351`
- [S13] Apple Developer, App Review Guidelines, Minimum Functionality.
  `https://developer.apple.com/app-store/review/guidelines/#minimum-functionality`

## 12. 변경 내역

### 1.0.1 안전성 보강 (2026-10-11)

- iOS 작업 허가는 별도 시점의 저널 비교가 아니라 **해당 SQLite 트랜잭션에서 발생하고 커밋된 쓰기 명령**만 근거로 한다. 여러 엔진의 동시 검증에서도 토큰 하나가 한 번만 허가된다.
- 앱 화면 경로에도 비동기 밝기 반영의 결과 불명 보호를 적용하고, 잘못된 밝기 관측값을 정상값으로 보정하지 않는다.
- SQLite 질의 실행 오류를 빈 원장으로 취급하지 않는다. Android 진단 저장 실패도 트랜잭션 실패로 전달한다.
- 수동 밝기 테스트가 자동 세션과 겹치지 않게 하고, 복구 되읽기 전에는 테스트 원장을 삭제하지 않는다. 감광·복구가 확인된 테스트만 준비 완료 증거로 기록하며, 외부 설치의 테스트 원장을 적용하지 않는다. 2026-10-11 후속 iPhone 점검에서 iOS 테스트 원장에 installation/epoch/target을 저장하고, 이전 부팅·사용자 변경·구버전 원장의 자동 복구를 막으며 명시적 복구/현재 값 유지 UI를 연결했다. Android의 동등한 부팅 구간 보강은 여전히 남아 있다. iOS 수동 테스트는 관측 허용오차보다 큰 감광과 복구가 모두 확인되어야 성공이다. 이미 목표 이하인 값은 쓰기 능력의 증거가 아니다. 실제 재부팅·Instagram/Shortcuts 전체 실행을 완료했다는 뜻이 아니다(`reports/iphone12_review_2026-10-11.md`).
- 검증 도구에서 건너뜀·과거 실행 결과·빈/불완전/실패 재생을 PASS로 처리하지 않도록 보강했다.
- 재현·자동 회귀 시험과 아직 남은 출시 차단 항목은 `reports/implementation_review_2026-10-11.md`에 기록했다.

### 1.0.1 (2026-10-09)

구현 중 결정적 구현을 막거나 해석이 갈리던 부분을 확정했다.

- 상태 전이 보완: 진입 대기 중 다른 앱 전경은 무시하고 잠금·기한 초과만 취소, 복구 후 제3의 값 관측 시 소유권 반납(TC-REC-019), 결과 대기 15초 초과 시 RECOVERY_REQUIRED, 사용자의 "지금 밝기 유지"로 RECOVERY_REQUIRED 종료.
- 준비 미완료 중의 알림은 후보로 기록하지 않는다(TC-CFG-002 해석 확정).
- 설정 값 범위(0.01–1.00, 정수 0–300000ms)와 필드명 대응, Android 자동 밝기 일시 해제 동의 설정을 명시.
- 정수 밝기 레벨·허용오차·반올림 규칙과 저널 단계(VERIFIED 비저장)를 정의.
- 미정이던 설계값 추가: Android 전경 관측 신선도 2000ms, 명령 결과 대기 15000ms(`03_default_config.json`).
- 이벤트 계약 추가: `TIME_ADVANCED`, `JOURNAL_PERSISTED`/`JOURNAL_PERSIST_FAILED`, `RECOVERY_DISMISSED`, `DATA_RESET_REQUESTED`, 명령 `ISSUE_OPERATION`(쓰기 직전 검증 관문).
- App Intent 계약을 단축어에서 실제로 구성 가능한 토큰 흐름으로 재정의(§6.6).
- iOS에서 ReelDim 앱이 전면에 오면 이탈로 처리(C 누락 시 정리 경로).
- 검증 문구가 없을 때의 Android 준비 조건과 기기 내 문구 등록 절차(§5.3).
- 저장소 구조를 실제 구현으로 갱신(§8), 게이트 상태 기록(§10).
- iPhone 실기기에서 밝기 변경이 비동기로 반영되는 것을 확인하고, 앱 화면 경로의 반영 대기와 단축어 경로의 "되읽기 불변 = 결과 불명" 규칙, 단축어 1초 대기를 추가(§6.3).
