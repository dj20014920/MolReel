# 멀티앱·아이콘·단축어 실기기 QA — iPhone 12 Pro

> 2026-10-28 후속: helper를 앱별 단축어에 인라인해 helper 가져오기/실행 단계는 제거되었다. 아래 helper 관련 QA는 인라인 이전 버전의 기록이다.

## 환경

- iPhone 12 Pro, iOS 27.0.1.
- QA 기준: `5e5487d` (깨끗한 worktree에서 빌드). 앱 1.0.1 (9), Debug.
- Simulator: iPhone 18 Pro, iOS 27.0.
- 설치·실행: `xcrun devicectl device install/launch`. 앱 데이터는 비어 있었고(앱 0), UI 테스트는 임시 저장소를 사용했다.

## 결과 요약

| 항목 | 결과 |
|---|---|
| 정적 검사 (커밋 스냅샷) | Python 58 tests PASS, 아이콘 맵 199개 `--check` OK, 서명 리소스 602개 확인 |
| iOS 실기기 빌드·설치·실행 | **PASS** |
| 기기 단위 테스트 | 51개 실행. 49 PASS + `testMissingShortcutTokensFailClosed`의 이중 옵셔널 단언 2건 실패 → 단언 수정 후 **PASS** |
| 실기기 핵심 UI | 앱 선택→모드→연결, 열기/나가기 행·helper 잠금 안내, 명시적 밝기 확인 진입 **PASS** |
| 실기기 `ReelDimUITests` 전체 | 5 PASS, LaunchServices 재실행 1건, 오래된 테스트 2건 실패 → 테스트 수정 |
| 실기기 밝기/복구 | 실제 감광·복구·백그라운드·앱 종료 복구 PASS |
| 시뮬레이터 레이아웃 | 큰 글씨·RTL 5개 언어 PASS, 빈 상태 44pt PASS, 설정 링크 PASS |
| 시뮬레이터 스토어 스크린샷 | en/ko PASS |
| 아이콘 | 스레드·인스타그램 실제 아이콘 표시 확인 |
| 단축어 가져오기 | 서명 파일 인식 → Shortcuts 가져오기 시트 → `단축어 추가` → 편집기 동작 그래프 확인 **PASS** |
| 단축어 첫 실행 | iOS 개인정보 보호 프롬프트 확인·`항상 허용` 부여. 보관함에서의 실행·체크 표시는 **미완료(수동 게이트)** |

## 실기기 단위·UI 테스트

- `ReelDimDeviceTests`: 51개 중 49개 통과. 유일한 실패는 `AcknowledgeOperationIntent`가 빈 토큰에 `nil`을 돌려주는지 확인하는 테스트가 **이중 옵셔널**을 `XCTAssertNil`로 비교해 생긴 오탐이었다. `result.value ?? nil`로 고친 뒤 해당 테스트가 통과했고, 실제 동작은 fail-closed가 맞다.
- `ReelDimUITests` 실기기 전체:
  - 통과: 밝기 확인 진입, 백그라운드 생존, 앱 종료 후 복구, 엔트리 행/helper 잠금, 복구 선택.
  - `testChooseAppThenMode...` 1회: 이전 테스트의 재실행 중 `LaunchServicesDataMismatch`로 앱 실행 실패. 같은 테스트를 단독 재실행하면 통과.
  - `testConfiguredHomeAndSettingsLayout`: READY 픽스처가 시드하는 상태와 기대 문구가 달라 실패. 현재 홈은 **준비됐어요**이며, 테스트를 실제 상태에 맞게 수정.
  - `testFreshSetupAndBrightnessButtonOnDevice`: 앱에 존재하지 않는 성공 문구를 기다려 실패. 실제 성공 표시인 **완료 체크**를 기다리도록 수정.
- `LayoutSafetyTests`는 실기기에서 의도적으로 skip된다("소유한 시뮬레이터에서 실행"). 그래서 큰 글씨/RTL은 시뮬레이터에서 검증했다.

## 단축어 연결 QA

1. 연결 화면의 **MolReel 단축어**에서 `추가`를 누르면 iOS 공유 시트가 열리고, 서명된 파일이 **단축어 · 23KB**로 인식된다. (`share-sheet.png`)
2. `단축어`를 누르면 Shortcuts 가져오기 미리보기가 열리고 **단축어 추가**가 동작한다. 이미 같은 이름이 있으면 **대치**로 교체된다.
3. 가져온 편집기에 helper 동작이 그대로 보인다.
   - `Shortcut Input`을 `Operation` 변수로 설정
   - `Operation`이 값을 가지고 있는 경우
   - `밝기 바꾸기 전에 확인` → `다음보다 크거나 같음 0`
   - `밝기 바꾸기`, 대기, 현재 밝기 읽기, 결과 알리기
   (`helper-editor.png`)
4. ▶를 실행하면 iOS **개인정보 보호** 프롬프트가 뜬다. `항상 허용`을 눌러 권한을 부여했다. (`privacy-prompt.png`)
5. 보관함 검색에서 helper 타일을 여는 단계는 Shortcuts 접근성 트리에서 타일이 버튼/셀로 노출되지 않아 자동화로 완료하지 못했다. **helper 실행 후 CONNECTION_V1 체크 표시는 수동 확인이 필요하다.** 가져오기·권한·동작 그래프까지는 실기기에서 확인했다.

## 화면 증거 (로컬 QA 산출물)

저장소는 `/reports/**` 이미지를 추적하지 않는다. 아래 PNG는 이번 QA 세션의 로컬 산출물이며, 저장소에는 이 README만 커밋된다.

- `setup-icons-and-rows.png`: 스레드·인스타그램 아이콘, `앱을 열 때`/`앱을 나갈 때` 잠금, helper 선행 안내.
- `share-sheet.png`: 서명된 helper를 Shortcuts가 인식하는 공유 시트.
- `helper-editor.png`: 가져온 helper의 실제 동작 그래프.
- `privacy-prompt.png`: 첫 실행의 iOS 개인정보 보호 프롬프트.
- `simulator-ready.png`: READY 픽스처의 홈(준비됐어요, 앱 1, 밝기 컨트롤).

## 테스트 수정

- `DeviceTests/DeviceBrightnessTests.swift`: 이중 옵셔널 단언 수정.
- `UITests/LayoutSafetyTests.swift`: 삭제된 `settings.preview`·확인 알림 대신 현재의 `settings.setup`→`preview.request` 경로, 홈의 밝기 슬라이더로 이동.
- `UITests/ScreenshotCaptureTests.swift`: 설정 화면에서 사라진 밝기 슬라이더 대신 `settings.setup` 확인.
- `UITests/ReelDimUITests.swift`: READY 픽스처의 실제 홈 상태, 밝기 성공 체크, 앱 선택 픽커/연결 경로에 맞춤.

## 남은 수동 게이트

- 보관함에서 helper를 실행해 `CONNECTION_V1` 체크가 생기는지.
- 앱별(예: Threads) `앱을 열 때`/`앱을 나갈 때`/`알림이 올 때` 단축어를 가져오고 자동화를 켠 뒤 실제 감광·복구가 되는지.
- 알림 배너 시간 경과 후 복구, 알림 탭 승격.
- 서드파티 앱의 TeamIdentifier를 빌드 시점에 알 수 없어, 가져온 자동화의 앱 결합이 비어 있으면 사용자가 앱을 다시 골라야 한다.
