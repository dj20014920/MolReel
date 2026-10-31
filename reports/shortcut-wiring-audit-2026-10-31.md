# 단축어 전수 접속 감사 (shortcuts wiring audit)

감사일: 2026-10-31 · HEAD `77152ea` + 작업 트리(10/31 기기 수정) · 대상: iOS 단축어 전체 연결 구조, Android 대응 경계.

## 1. 감사 범위와 방법

- **정적 전수 확인**: 번들 단축어 402개 파일 목록 → 각 파일의 트리거·액션 체인·호출 App Intent·증거 키·UI 표시·게이팅을 대응시켰다.
  - 레거시 4개: `ReelDim-A-Notification`, `ReelDim-A-Notification-English`, `ReelDim-B-Entry`, `ReelDim-C-Restore`
  - 앱별 2개 × 199개 앱 = 398개: `Target-<bundleId>-App`(열기+나가기 통합) / `Target-<bundleId>-Notification`
  - 공유 헬퍼 `MolReel.shortcut`은 제거됨(`be0b198`): 각 템플릿이 트리거·쓰기·검증·연결 확인을 셀프 컨테인드로 품음.
- **데이터 전수 검사**(인라인 스크립트): 카탈로그 앱 199개 ↔ 번들 템플릿 398개, 이름 충돌 0(`name`/`nameKo`/로케일 교차 모두), 아이콘 맵 199/199.
- **테스트 실행**: swift `swift test` 26 suites/156 scenarios/10k histories OK, python 도구 테스트 37개 OK, iOS `build-for-testing` 성공, `app_icons.json` 체크 OK.
- Android는 단축어가 없다(알림 리스너·전경 감지). 대응 경계는 `Requirement.TARGETS`→픽커 직결 등 현재 정렬 상태를 확인했다.

## 2. 단축어별 접속 표 (전수)

| 단축어(파일) | 트리거 | 액션 체인 | App Intent | 기록 증거 키 | UI 완료 표시 | 게이팅 |
|---|---|---|---|---|---|---|
| `Target-<id>-App` (398) | 앱 포그라운드 열기+나가기(WFAppInFocusTrigger state=both; `Get Current App` 결과로 방향 판정) | 밝기 읽기 1회 → `Get Current App` → intent → 토큰 조건부 → 검증·켜기·Ack(inline) → 연결 완료 | `HandleConfiguredAppIntent(event: .app)` | 첫 실행 `C:<targetId>:APP` (CompleteAutomationConnectionIntent) | Home 앱 행 "1개 남음"·추가 버튼 사라짐 (`T:<id>:APP` isSatisfied = ENTRY&&EXIT) | entry 조명 전 본인 연결 증거·EXIT 증거 필요 (isSatisfied APP 양 방향 통과) |
| `Target-<id>-Notification` (398) | 대상 앱+MolReel 알림 트리거 | (알림만) 시작 시각 기록 → 밝기 읽기 → intent → op 토큰 조건부 → 검증·켜기·Ack → 연결 완료 | `HandleConfiguredAppIntent(event: .notification)` · 배너 끝 복구는 동일 intent의 `.end` 분류 | 첫 실행 `C:<targetId>:NOTIFICATION`; 배너 끝 실행은 op 토큰 경로로 복구 | Home "알림이 올 때" 행 | 배너 알림 권한 + 앱 받기 확인 필요; 복구는 `BannerEndTimer.classifyRun` .end |
| `ReelDim-B-Entry` 레거시 | 인스타 앱 열기 | 인라인 검증 | 레거시 Instagram intent (`instagramTargetId`) | `B` | Setup.missing 기반 (instagram verifiedWording 경로만) | 레거시 UI는 현재 없음, 기존 사용자 자동화는 유효 |
| `ReelDim-C-Restore` 레거시 | 인스타 앱 나가기 | 인라인 검증 | 레거시 | `C` | 同上 | 同上 |
| `ReelDim-A-Notification(+eng)` 레거시 | 인스타 알림(릴스) | 인라인 | 레거시 | `A` | 同上 | 同上 |
| MolReel 조용 알림(단축어 아님) | `BannerEndTimer.schedule` UNTimeInterval — 모든 앱 알림 자동화를 함께 깨움 | 동일 | 同(앱 자동화의 복구 사본) | — | — | 아래 4항: `.duplicate`/`.end` 분류가 정확히 대응 필요 |

## 3. 작업 트리(이번 감사 + 10/31) 수정

### 수정됨 (커밋 안 됨, 검증 완료)
1. **연결 토큰에 앱 번들 ID 포함** (`AutomationIntents.swift`, 본 감사에서 수정): `"<bundle>|<EVENT>|<이름> · <언제> · MolReel"` —
   현재 카탈로그는 이름 충돌이 없지만, 미래 차트 병합 충돌 시 name 기반 decode가 fail-safe(`apps.count == 1` 위배)로
   그대로 **연결 증거를 영구히 누락**시킨다. 이제 번들 기반 decode가 먼저 맞추고, 레거시(기존 설치) 이름 토큰도 하위 호환으로 지원.
2. **`DUPLICATE_BANNER_RUN` 라이드얼롱 첫 실행도 연결 확인으로 인정** (10/31 기기 세션): 알림이 드문 앱의 자동화가
   다른 앱 배너 끝 푸시에 4번 실행돼도 "단축어 1개 남음"이던 것을 해제 (`카카오스토리` 셋로그 재현).
3. **화면 꺼짐 동안 읽은 밝기 0을 "실패한 읽기"로 처리** (10/31): 잠긴 기기 복구 실행이 0을 읽어 원래 밝기 기록을 버리던 회귀 방지 (`RECOVERY_REQUIRED`로 유지 후 다음 실제 읽기로 정산).
4. **실행이 배너보다 늦게 도착하면 새 감광을 열지 않음** (`NOTIFICATION_BANNER_ALREADY_GONE`, 10/31 rate-limiter 재현).

### 기존 커밋으로 이미 정렬된 결함 (ANALYSIS F1–F10 대조)
- F1 빠른 열기→나가기 즉시 복구, F2 요청값-관측값 구분, F5/복구 자동 결정, F10 복구 포기 금지 등: `be0b198`, `77152ea`와 10/31 리듀서 테스트(`aRunHeldBackPastItsBannerDoesNotDim`, `bannerEndWithoutAReadingKeepsTheSavedLevel`)로 흡수됨.
- F4 복구/신규 분류·F5 위젯 선택 보존·F9 설치 버전 증명·전용 복구 자동화: **장기 과제**로 남음(기기 검증 필요). 본 감사 새 범위 아님.

## 4. 설치 → 증거 흐름 (원인 누락 방지)

1. 앱 고르기 → "언제 어둡게 할까요?"(알림/열기 체크) → target 추가 (`addCatalogTargets` → 재추가 시 `forgetAutomationRuns`로 증거 리셋 → `setTargets`).
2. Home/연결 상태 둘 다 `TargetsSections`를 한 출처로 쓰며, 남은 슬롯 `Target-<id>-(App|Notification)` 설치행만 노출.
3. `추가` → UIDocumentInteractionController로 단축어 열기 → 사용자가 '단축어 추가' + 자동화 ON + ▶ 1회 실행(guide 1–6).
4. 첫 트리거 실행 → intent가 연결 토큰을 전달 → `CompleteAutomationConnectionIntent` → store 기록 → 다음 UI 진입 시 슬롯 "연결됨".
5. 슬롯 완료 전 사이드 이펙트 게이팅(`FIRST_RUN_CONNECTION`, `EXIT_SHORTCUT_NOT_PROVEN`)이 감광을 열지 않는다 — 연결 없이 복구 불능이 되는 상태를 방지.

## 5. 수용 증거 요약

- swift: 26 suites / 156 scenarios / 10k histories 통과 (host 재현 포함).
- python: 37 tests OK; `--check` 템플릿·아이콘 명세 OK; 카탈로그 이름 충돌 0; 앱 199 ↔ 템플릿 398 가득.
- iOS: `build-for-testing` 성공 (`** TEST BUILD SUCCEEDED **`).
- iOS UI 테스트(시뮬레이터): `ReelDimUITests` 전수 재실행 결과는 본 감사 말미에 기록.
- Android: 단축어 개념 없음(알림 리스너·전경 감지). `5e5487d`에서 반영된 픽커 직결 UI 포함, JVM 테스트 31+28 통과 기록(2026-10-27, 이후 Android 소스 불변).
