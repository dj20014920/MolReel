# iOS build 2 — 심사·화면 점검 (2026-10-12)

## 결과

- **1.0.0 (2) 정식 App Store 심사 제출 완료**, 콘솔 `심사 대기 중` 및 `1개의 항목 제출됨` 확인. 승인 후 **자동 출시**. 승인/공개 출시는 아직 아님.
- Apple Developer 계정에 등록된 실제 연락처로 심사 정보를 저장했다. 번호를 추측하지 않았으며 이 보고서에는 기록하지 않는다.
- 확인한 누락: 앱 내 개인정보처리방침 링크. 설정에 개인정보/지원 링크, 저장소 오류 화면에 개인정보 링크를 추가했다. 기존 빌드 1은 보존하고 빌드 2를 별도로 아카이브·업로드했다.

## Apple 공식 기준과 대조

공식 문서를 Aside에서 확인했다:
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) — 원문 `evidence/apple-review-guidelines-20261012.txt`
- [HIG Layout](https://developer.apple.com/design/human-interface-guidelines/layout) — `evidence/apple-hig-layout-20261012.txt`
- [HIG Navigation and search](https://developer.apple.com/design/human-interface-guidelines/navigation-and-search) — 저장된 navigation 원문 참조

| 기준 | 확인/조치 |
|---|---|
| 2.1 완성도·심사 접근 | 연락처/메모 저장, 앱 자체 로그인 불필요. 수동 Shortcuts 설정 및 Instagram 의존성을 설명. 실제 한국어 흐름과 미검증 영어 E2E를 구분 |
| 2.3 메타데이터 정확성 | 실제 UI 기반 EN/KO 이미지. READY는 격리 예시. 45초 근사·삭제한 알림 뒤 직접 진입도 적용 가능·발신자 선택 없음 명시 |
| 2.4.1 iPad 실행 | iPhone 전용 바이너리를 iPad mini 호환 모드에서 실행·검사. 네이티브 iPad 앱이라고 주장하지 않음 |
| 2.5 공개 API·실행 방식 | UIKit/App Intents 및 사용자가 가져오는 서명된 Shortcuts. 임의 백그라운드 실행/비공개 알림 API로 우회한다고 주장하지 않음 |
| 4.2 유용성 | 단순 웹 래퍼가 아닌 목표 밝기·복구 기록·명시적 미리보기·자동화 인텐트 구현. 최종 충분성 판단은 Apple에 있음 |
| 5.1.1 개인정보 | 앱 내 정책 링크 누락 수정. 사이트/ASC 정책과 데이터 수집 없음 신고, 번들 privacy manifest 확인 |
| HIG 레이아웃 | 네이티브 스크롤/내비게이션, 작은 iPhone과 iPad 호환 창에서 주요 컨트롤 접근, 링크/주요 버튼 44pt 행 검사. 모든 접근성 기준을 통과했다는 의미는 아님 |

## 실제 지원 설정

빌드 2 아카이브 `Info.plist` 확인:
- `UIDeviceFamily = [1]`: iPhone 전용. iPad에서는 시스템의 iPhone 호환 창 사용.
- 최소 iOS **27.0**, 지원 방향 **portrait**.
- Mac/Vision 제공 제외는 별도 스토어 설정이며 iPad 지원의 증거로 사용하지 않음.

## 실행 증거

| 환경 | 결과 | 증거 |
|---|---|---|
| iPhone SE 3세대 / iOS 27 시뮬레이터 | 최종 **13/13** (모델 11, UI 2), 실패/건너뜀 0 | `evidence/layout-20261012/compact-final-summary.json` |
| iPad mini A17 Pro / iOS 27 시뮬레이터 | 최종 **4/4** (UI 2, EN/KO 캡처 2), 실패/건너뜀 0 | `evidence/layout-20261012/ipad-confirm-summary.json` |
| 큰 iPhone 18 Pro Max / iOS 27 시뮬레이터 | 앞선 빌드 1 시점 모델 11+캡처 2 통과. 빌드 2 재실행은 아님 | `evidence/ios-safe-capture-2-summary.json` |

새 UI 검사는 최초 연결/설정 접근, 가져오기 버튼 접근, 슬라이더 노출, 미리보기 확인창 및 취소, 개인정보/지원 링크 접근을 확인한다. **자동화 가져오기나 밝기 변경은 승인하지 않는다.** READY 데이터는 UUID 격리 테스트 저장소만 사용한다.

- 최종 전체 화면 캡처: `captures/layout-compact-final/`, `captures/layout-ipad-confirm/`.
- iPad의 이전 `app.screenshot()` 이미지들은 창 위치를 잘못 잘라낸 744px 너비 캡처다. 앱 자체 잘림의 증거나 스토어 이미지로 쓰지 않는다. `XCUIScreen.main.screenshot()`으로 교체한 1488×2266 전체 화면에서 확인했다.
- 초기 실패도 보존: 네이티브 슬라이더의 AX 높이 31pt를 44pt 행과 혼동한 검사, 확인창 버튼 식별/즉시 hit-test 검사. 실제 확인창은 영상에 표시됐고, 버튼 존재 대기와 취소 동작으로 최종 재검증했다.
- 새 테스트는 소유 시뮬레이터만 사용했다. 물리 기기 밝기·글자 크기·테마를 변경하지 않았다. 사용한 시뮬레이터는 종료·삭제했다.

## 남은 범위와 위험

- iPad 실제 Instagram/Shortcuts 연동, 가로 방향·창 크기 조절·분할 화면, 모든 기종, 큰 글자/VoiceOver 전수 검증은 하지 않았다.
- 영어 알림 실기기 E2E, 전체 잠금/재부팅/백업 복구는 미검증. 과거 한국어 iPhone 12 Pro 실제 연동 증거와 이번 레이아웃 검사를 혼합하지 않는다.
- 포트레이트 iPhone 전용 구성 및 수동 설정 의존성을 유지했다. 불필요한 네이티브 iPad 전환·새 UI 프레임워크·의존성 추가는 생략했다.
- 심사 접수는 승인 보장이 아니다. 새 버전/심사 대응 변경은 제출된 빌드 2와 구분해서 진행한다.

콘솔 제출 증거: `evidence/app-store-submission-build2-redacted.txt`.
