# 공통 B로 A/B/C 3개 구성 — 진행 기록

2026-11-05 · 대상: 연결된 iPhone 12 Pro만 사용

## 현재 상태

**11/7 후속: 두 앱 공통 B만 켜고 Instagram 2연속 감광·복원 통과(0.818초/7.932초), 활성 A/B/C 총3개. X 실제 알림·교차·필터 E2E는 미검증이다. [최신 결과·최종 기기 상태](../common-b-12pro-2026-11-07/REPORT.ko.md).**

이하의 준비/단절 상태는 11/5~11/6 당시 기록이다. 199개 앱 구성은 약25초 지연으로 실패했으며 일반 배포판을 통과시킨 것은 아니다.

사용자가 X 로그인을 완료했다고 알려준 뒤 화면 관찰을 재개했고 로그인된 계정을 확인했다. 앱 설치·공통 B 연결 후 Instagram 실제 DM 두 건으로 아래 결과를 얻었다. 이어 대상만 Instagram/X로 줄인 비교용 B를 준비했으나, 2026-11-05 23:32:44 무렵 USB 로그가 끊겼다. 2026-11-06 08:59 재개 시 `idevice_id -l`은 비었고 doctor는 12 Pro를 네트워크에서만 확인했다. 도구의 USB 전용 제약에 따라 네트워크 우회하지 않고 케이블 재연결을 요청했다.

## 구성

- 공통 A: 기존 카탈로그 199개 앱 열기/나가기 트리거 유지.
- 새 공통 B `ReelDim-B-Notifications`: 카탈로그 199개 앱을 하나의 notification trigger에 등록.
  - 알림 `App`을 `TriggerOutput/WFNotificationTrigger` 속성으로 전달한다. 실제 두 번 모두 `source=Instagram accepted=true`로 전달됐다.
  - `CheckNotificationTargetIntent`로 선택/알림 ON인 앱인지 먼저 검사. 선택되지 않은 앱은 Shortcuts 밝기 읽기·쓰기를 하지 않는다.
  - 선택된 앱만 현재 밝기 읽기 → `BeginBrightness(appId="*", event=notification, triggerApp=Notification.App, notificationDate=Notification.Date)` → 기존 guarded write/settle.
  - 알림 출처를 전경 앱으로 추정하지 않는다. 알 수 없거나 이름이 모호한 앱은 거절한다. 본문·제목은 전달하지 않는다.
- 공통 C: 기존 독립 대기 + 최신 deadline + 1초 유예 + fallback 그대로 유지.
- 앱 UI는 최대 공통 A/B/C 3개만 설치하도록 변경. 대상 추가/알림 모드 변경은 기존 카탈로그 안에서 공통 B를 다시 가져오지 않도록 설계했다. 새 카탈로그 앱·임의 앱 전체 지원을 보장하는 것은 아니다.
- 레거시 앱별 B 파일/실행 증거는 호환용으로 보존. 공통 B 실행 증거 `NOTIFICATIONS`는 알림 연결만 만족시키며 앱 진입 증거를 대신하지 않는다.

## 완료한 검증

- Python **69 PASS**: 전체 카탈로그 binding, App/Date wiring, 필터 → 밝기 읽기 순서, 조건부 쓰기/settle, C 별도 대기, 전역 A 유지.
- Swift 엔진 **63 PASS**, 코어 **26 PASS**. 공통 알림 증거가 새 대상의 알림 연결을 만족하지만 ENTRY/APP 증거가 되지 않는 회귀 포함.
- **206 서명 리소스 검증**.
- `build-for-testing` 성공(`build-retry.log`, exit 0). 첫 빌드의 테스트 initializer 인자 순서 오류는 고쳤고 실패 로그도 보존.
- native UI detector: `[]`. 기기 UI screenshot 검수 완료를 뜻하지 않는다.
- 기기 선택 회귀와 실제 두 앱 교차 알림: **NOT_RUN**. USB 연결 복구 후 진행.

## 실제 199개 앱 구성 시험 — 실패

기존 앱별 Instagram B를 OFF, 공통 B를 ON, A/C 유지. 목록의 작은 스위치를 직접 눌러 상태를 확인할 수 있어 편집기의 수천 픽셀 앱 목록을 스크롤할 필요는 없었다.

- A1 push 23:19:05.694793 → preflight 23:19:33.081787, `source=Instagram accepted=true`. Date age 29,273ms로 이미 지난 배너를 감광하지 않고 `NOTIFICATION_BANNER_ALREADY_GONE` 처리.
- A2 push 23:25:01.087718 → preflight 23:25:26.399361, `source=Instagram accepted=true`. Date age 26,813ms, 역시 감광 없음.
- 두 번 모두 트리거는 발화했다. 두 번째 전체 로그에서 runner 로딩/준비 23:25:01.837~01.899 이후 실제 workflow 시작이 23:25:26.298로 늦었다. `CheckNotificationTargetIntent.perform()` 자체는 수 ms였다. **앱 수가 원인이라고 아직 확정하지 않는다.**
- 가져온 199개 앱 중 미설치/일부 항목이 iTunes/Siri 등 다른 이름으로 표시되는 현상도 관측했다. 출처 필터가 선택되지 않은 앱을 거르더라도, 모든 앱 사전 결합의 성능/정확성을 검증 없이 권장하지 않는다.
- 수동 ▶ 실행은 실제 알림 입력이 없는 별도 시험으로, 실측 성공에 포함하지 않는다. 정체된 자체 수동 실행은 중단했다.

## 두 앱 비교용 준비 상태

- `common-b-two-apps.unsigned.shortcut` / `.shortcut`: 동일 공통 B 본문·source/Date wiring, trigger 대상만 Instagram/X.
- 비교를 위해 빌드 산출물의 공통 B 리소스만 이 파일로 교체·재서명해 설치했다(`install-two-app-prototype.log`). **저장소의 기본 생성기/서명 리소스는 여전히 199개 구성이다.** 이 비교용 앱을 최종 배포 산출물로 간주하지 않는다.
- 앱의 Instagram 메뉴에서 공통 B 다시 추가를 진행하려던 단계에서 USB 연결이 끊겼다. 두 앱 B의 재가져오기/ON·실제 알림은 아직 확인하지 못했다.
- 따라서 현재 기기에는 시험용 공통 B(199개) ON, 기존 앱별 B OFF 상태가 남아 있을 수 있다. 케이블 복구 후 우선 실제 상태를 확인하고, 비교 실패 시 공통 B OFF/기존 B ON으로 되돌린다.

## 이어서 할 기기 시험

1. 12 Pro USB 재연결·잠금 해제 후 setup/start/READY로 재개. X 로그인은 완료됐지만, 연결 복구 뒤 실제 현재 화면을 다시 확인한다.
2. 현재 설정/밝기와 자동화 상태를 확인. 설치 시 초기화·삭제·재설치하지 않는다.
3. 새 공통 B를 가져와 ON. 기존 앱별 B는 삭제하지 않고 OFF. A/C는 유지한다.
4. Instagram 실제 알림의 source app/Date 전달 및 감광·복구 확인.
5. 두 번째 앱 실제 알림, 두 앱 교차 연속, 빠른 반복, 선택되지 않은 앱의 무동작, 앱 선택 변경 후 단축어 추가 없이 동작 확인.
6. 실패 시 새 공통 B OFF/기존 B ON으로 복구. 성공 여부·지연·누락·실제 필요한 사용자 단계 수를 보고한다.

## 보존·소유 범위

- 변경 전 소스/manifest: `before/`. 작업 전 extensively dirty checkout은 초기화하거나 되돌리지 않았다.
- 작업 시작 시 앱 UI: X 앱 열 때, Instagram 알림·앱 열 때, 감광 15%, 배너 7초, 현재 밝기 **55%**였다(앞선 세션의 50%를 현재 사용자 값으로 가정하지 않는다).
- 소유 WDA job `b43bc5bf22204a339c17bcb819d6c77f`, worker PID 2836은 USB 단절 확인 후 2026-11-06 08:59 stop했다. 네트워크에 보이는 16 Pro는 조작하지 않았다.
- 빌드 PID 12713/21060, Swift 테스트 PID 23701 완료. 소유 logger PID 38569/40888은 연결 단절 뒤 대기 상태여서 2026-11-06 08:59 SIGTERM하고 사라짐 확인.
- Aside로 기존 본인 테스트 대화에 Instagram DM A1/A2 두 건 전송했고 생성한 탭은 닫았다. X 메시지는 아직 전송하지 않았다.
- 11/5에는 실제 기기 성립·누락률·속도 개선을 주장하지 않았다. 11/7의 제한된 실제 통과 범위는 후속 보고서에 분리했다. App Store 제출·커밋·푸시 없음.
