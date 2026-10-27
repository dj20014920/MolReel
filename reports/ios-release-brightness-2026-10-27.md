# iOS 배포 후 릴스 감광 미동작 분석 — 2026-10-27

## 결론

배포된 **1.0.1 (9)** 로 업데이트하면서 준비 상태(READY)가 `NEEDS_SETUP`으로 떨어졌고,
그 상태에서는 릴스 알림과 Instagram 진입 이벤트가 모두 무시된다. 앱은 이를
"하지 않았어요" 한 줄로만 표시해 원인을 알 수 없게 했다.

핵심 원인은 `AutomationEnvironment`의 환경 서명에 **앱 빌드 번호**가 들어간 것이다.

```swift
// 수정 전
"ios=...|app=\(version)(\(build))|adapter=2|shortcuts=1"
```

`Engine.reconcileEnvironment`는 이 서명이 바뀌면 A/B/C/TEST 증거를 전부 삭제하고
`NEEDS_SETUP`으로 낮춘다. 따라서 build 8 → build 9 스토어 업데이트만으로
자동화 증거가 사라졌다. 사용자는 자동화를 그대로 등록해 두었지만, 앱은
"준비 미완료"로 판정해 감광하지 않았다.

## 실기기 증거 (iPhone 16 Pro, App Store 1.0.1(9))

개발 서명 빌드를 설치한 뒤 16 Pro의 실제 데이터 컨테이너를 읽었다.

- `readiness = NEEDS_SETUP`, `readinessReason = TEST`
- `automation_runs`: `A`(21:49:48), `B`(22:11:08), `C`(22:12:09) 모두 존재
- 진단 이력의 21:48:46 / 21:49:20 / 21:49:33 / 21:49:48 네 건이 모두
  `CANDIDATE_IGNORED_NOT_READY` — 사용자가 보낸 스크린샷의 9:48~9:49 "하지 않았어요" 네 줄과 정확히 일치
- 16:19:23 / 16:19:35의 두 건도 같은 코드

즉 **A/B/C 자동화는 정상 실행 중이고, 유일하게 빠진 것은 앱 안의 밝기 확인(TEST)** 이다.
`BeginInstagramEntryIntent`는 `Setup.missing(runs:)`에 TEST가 포함되므로 TEST가 없으면
`dispatch` 전에 빈 값을 반환한다. 그래서 B는 기록만 남기고 상태머신에 도달하지 않아
진입 관련 진단조차 남지 않았다. 사용자가 본 "하지 않았어요"는 전부 A의 후보 거부였다.

## 실기기 증거 (iPhone 12 Pro, 1.0.1(8))

`devicectl`로 앱 데이터 컨테이너를 읽어 확인했다.

- `environment_signatures`: `ios=27.0.1(24A446)|app=1.0.1(8)|adapter=2|shortcuts=1`
- `automation_runs`: `TEST`, `A`, `B`, `C` 모두 존재, readiness `READY`
- 진단 이력:
  - `16:46:50 READINESS_READY` + 같은 시각 `ENTRY_WITHOUT_CANDIDATE`
  - `16:47:04 ENTRY_WITHOUT_CANDIDATE`
  - `16:48:04 CANDIDATE_RECORDED` → `16:48:23 DIM_APPLIED` → `16:48:29 RESTORED`

즉 **READY이고 A가 후보를 기록한 경우에만** 정상 동작했다. 후보 없이 진입한 두 번은
`ENTRY_WITHOUT_CANDIDATE`로 감광하지 않았다. 사용자가 본 "하지 않았어요"와 같은 계열이다.

## 재현

실기기 DB 사본에 build 8/9 서명을 각각 넣어 엔진을 초기화했다.

| 서명 | 결과 | automation_runs |
|---|---|---|
| `app=1.0.1(8)` | `READY` | 4 |
| `app=1.0.1(9)` (수정 전) | `NEEDS_SETUP / ENVIRONMENT_CHANGED` | 0 |
| `app=1.0.1(9)` (수정 후) | `READY` | 4 |
| `app=1.0.1` (빌드 접미사 제거, 수정 후) | `READY` | 4 |
| `app=1.0.2(1)` (마케팅 버전 변경, 수정 후) | `NEEDS_SETUP / ENVIRONMENT_CHANGED` | 0 |

## 수정

1. `ios/App/ReelDim/Engine/DeviceIdentity.swift`
   - 환경 서명에서 빌드 번호 제거: `app=\(version)`.
   - 같은 마케팅 버전의 스토어 빌드 업데이트는 준비 증거를 보존한다.
2. `ios/ReelDimCore/Sources/ReelDimEngine/Engine.swift`
   - 비교 시 `app=x.y.z(build)`의 `(build)`를 정규화해 무시한다.
   - 기존 build 8/9 사용자가 다음 빌드로 올라갈 때 한 번 더 초기화되는 일을 막는다.
3. `ios/App/ReelDim/UI/HistoryView.swift`
   - `CANDIDATE_IGNORED_NOT_READY` / `ENTRY_IGNORED_NOT_READY`:
     "준비가 끝나지 않아 아직 동작하지 않습니다. 준비 상태에서 남은 단계를 확인하세요."
   - `ENTRY_WITHOUT_CANDIDATE` / `CANDIDATE_EXPIRED`:
     "최근 릴스 알림이 있을 때만 밝기를 낮춥니다."
   - 두 문구 모두 기존 17개 로케일 번역을 그대로 사용한다.
4. `ios/App/ReelDim/UI/HomeView.swift`
   - A/B/C만 끝나고 TEST만 남은 상태(`readinessReason == "TEST"`)에서는 홈에
     **밝기 확인 → 해보기** 버튼을 직접 표시한다. 연결 화면 깊숙이 들어가지 않아도 된다.
5. `ios/ReelDimCore/Tests/ReelDimEngineTests/EngineTests.swift`
   - 빌드만 바뀐 업데이트: 준비 증거 유지
   - 빌드 접미사 제거 마이그레이션: 준비 증거 유지
   - 마케팅 버전 변경: `NEEDS_SETUP`으로 재검증

## 검증 결과

| 항목 | 결과 |
|---|---|
| Swift 패키지 테스트 | **69개 통과** (Engine 48 + Core 21), 실패 0 |
| 공유 시나리오 재생 | **150개 통과**, 실패 0 |
| Python 도구 테스트 | **28개 통과** |
| iOS 시뮬레이터 빌드 (`xcodebuild`) | **BUILD SUCCEEDED** |
| 실기기 DB 재현 | 위 표와 같이 확인 |
| 문서 구조 검사 | **FAIL** — `TC-BURST-001..009`가 `04_test_case_catalog.json`에 없음(기존 누락, 이번 수정과 무관) |

추가로 작업 트리에서 추적 중인 `AutomationTemplates/*.shortcut` 598개가 삭제된 상태여서
iOS 빌드가 실패했다. HEAD 상태로 복원한 뒤 빌드가 통과했다. 빌드 9 아카이브에는
템플릿이 정상 포함되어 있으므로 배포본 자체의 문제는 아니다.

## 사용자 즉시 조치

1. MolReel 홈이 **"연결만 하면 끝나요"** 또는 **"연결하기"** 를 보여주는지 확인한다.
2. **연결 → 밝기 확인 → 해보기**를 누른다. 화면 밝기를 15%보다 충분히 높여야 한다
   (이미 15% 이하면 "이미 어두워서 확인할 수 없어요"로 실패한다).
3. **"확인했어요"** 와 홈의 **"준비됐어요"** 를 확인한다.
4. **새 릴스 알림**을 받은 뒤 45초 안에 눌러 Instagram으로 들어간다.
   이미 지나간 알림은 후보가 아니다.
5. Instagram이 15%로 어두워지고, 나가면 원래 밝기로 돌아오는지 확인한다.

이후에도 "최근 릴스 알림이 있을 때만..."이 보이면 A(릴스 알림 기록) 자동화가
실행되지 않는 것이다. 단축어 → 자동화에서 해당 자동화가 **켜져 있는지**, 알림 본문
필터가 실제 Instagram 문구(`릴스를 보냈습니다`)와 맞는지, MolReel 정보 공유가
**항상 허용**인지 확인해야 한다.

## 남은 확인

- 16 Pro에는 수정본을 **개발 서명**으로 설치해 두었다. App Store 빌드 9에는 이 수정이
  아직 포함되지 않았으므로, 다음 배포는 빌드 번호를 올려(예: 1.0.1 (10)) 제출해야 한다.
- 앱은 iOS에서 단축어 자동화의 현재 ON/OFF 상태를 읽을 수 없다. READY는 마지막 실행
  증거일 뿐이므로, A 자동화가 켜져 있는지는 기기에서 직접 확인해야 한다.
- 16 Pro의 TEST는 아직 미완료다. 홈의 **밝기 확인 → 해보기**를 눌러 READY로 만든 뒤,
  **새** 릴스 알림으로 감광/복구를 확인해야 한다.
