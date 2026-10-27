# MolReel 최신 검토 결과 — 2026-10-27

현재 소스는 아래의 초기 리뷰 후 사용자 요청에 따라 수정했다. **공개 배포·스토어 제출은 아직 NO-GO**다. iPhone 12 Pro에서 일반 인스타그램의 실제 진입/이탈은 성공했지만, Android 기기 종료·전력 시험과 배포 서명 후보 검증이 끝나지 않았다. 아래 초기 리뷰의 결함을 현재 상태로 오독하지 않도록 수정 결과를 먼저 적는다.

## 사용자 설정 흐름

- 앱 선택 → 알림 / 앱을 열 때 / 둘 다 중 하나 선택 → 적용. 기존 세 스위치의 조용한 설정 손실을 단일 모드 선택으로 바꿨다.
- 한국어 앱 이름, 한글·영문·별칭 검색, 인기 SNS·메신저 우선 표시를 적용했다. 정렬은 주요 앱을 앞에 두는 편집 우선순위이며 실시간 순위는 아니다. 내부 Android Instagram 식별자는 호환을 위해 유지하되 iOS 고객 화면에 표시하지 않는다.
- iOS는 완성된 앱별 자동화를 가져와 켜고 권한을 승인한다. 고객에게 문서 저장·동작 블록 조립을 요구하지 않는다. OS 확인은 조용히 생략할 수 없다. 첫 연결 확인은 밝기를 바꾸지 않는다.
- Android 새 설치는 실제 설치 앱에서 선택하고 권한·감시를 연결한다. 진입만 선택하면 알림 접근을 요구하지 않는다. 알림 탭 후 앱 이탈을 관측해야 하므로 알림 모드도 Usage Access가 필요하며 화면에서 이유를 설명한다.

## 초기 발견의 처리

- R1 Android 배너 판정: 다른 앱 채널을 잘못 조회하던 코드를 RankingMap으로 바꿨고 DND/ambient/suspended/PEEK 억제 및 알 수 없는 순위는 제외한다. 실제 SystemUI 배너 표시 자체의 증거는 아니다.
- R2 연속 알림 조기 복구: 앱·키·세대별 알림 창을 추적하도록 양 플랫폼 공유 계약을 수정했다. 먼저 끝난 창이 새 창을 지우지 않는다.
- R3 iOS 조립 가이드: 공통 MolReel 동작과 카탈로그 199개 × 진입/이탈/알림 완성 템플릿을 제공한다. 네이티브 트리거 형식을 실제 iPhone에서 검증했다. 첫 연결 권한 승인과 실제 밝기 동작을 분리하고 빈 토큰의 재귀 호출을 막았다.
- R4 Android 감시: 사용자 시작 FGS가 전경 감시를 소유하고 START_STICKY로 재시작을 시도한다. 서비스/리스너/Usage 권한 상실 때 보유 필드를 복구한다. 사용자의 Active apps Stop 또는 force-stop에는 콜백이 없으므로 즉시 복구 보장은 해결되지 않았다.
- R5 홈 문구: 기존 릴스 프리셋과 일반 모드를 구분하고, 배너 실제 소멸 감지로 표현하지 않는다.
- R6 UI: 기존 미리보기 선택자와 현재 홈 문구를 맞췄고 앱→모드 선택 유지·취소·검색·알림 전용 연결 회귀 시험을 추가했다.
- 추가 공유 코어: 늦은 A Exit가 현재 B foreground를 지우던 경합과 감시 상실 뒤 밝기가 남던 경로를 수정했다.
- 추가 iOS: 외부 단축어가 늦게 완료될 때 앱의 연결/복구 상태가 갱신되지 않던 화면을 활성화 직후와 밝기 작업 완료 대기 중에 갱신한다. 앱별 파일이 누락된 후보를 차단하는 빌드 검사를 추가했다.

## 실행 근거

- Swift/Kotlin 공유 시나리오 **150개 일치**, 시드 이력 **10,000개 / 642,174 reducer 단계 / 위반 0**, digest `a7572ef3d2a57612`. `../release-fix-2026-10-27/cross-replay-final.log`.
- Swift 공유 코어 21개 테스트 선언과 엔진 45개 통과. `swift-final-core-engine.log`.
- Android host core 31 + app 28 테스트, 실패/오류/skip 0. lint, debug APK, instrumented-test Kotlin 컴파일 성공. `android-complete-final-build.log`. Galaxy 실기기 통과로 취급하지 않는다.
- Python 카탈로그·단축어 생성·누락 리소스 검사 **53개 PASS**. `python-final-resource-tests.log`.
- iOS 기존 최종 acceptance: AppModel 23개, 리소스 검증 1개, UI 3개 PASS. 마지막 활성 화면 갱신 변경 후 재검증에서 모델 23개·리소스 1개·미리보기 UI는 통과했으나 검색 입력의 포커스 오류가 발생했다. 갱신을 활성화 직후 및 작업 대기 중으로 제한한 뒤 해당 UI를 재시도했으나 소유 시뮬레이터가 스크린샷 요청에도 응답하지 않아 중단했다. 이 결과는 PASS가 아니다. 최신 후보의 실제 12 Pro에서 ‘카톡’ 검색→카카오톡 선택→3가지 모드 화면→취소를 완료했다. 최종 AppModel 23개와 리소스 1개는 실제 iPhone 12 Pro에서 24/24 PASS했다. `iphone-physical-final-models.log/.xcresult`를 참조한다. 자동 UI 스위트 전체를 PASS로 보고하지 않는다. 시뮬레이터의 실제 UIScreen 밝기 시험 실패를 기기 통과로 승격하지 않는다.
- 실제 iPhone 12 Pro / iOS 27.0.1 / 개발 서명 1.1.0(5): 공통·Exit·Entry 최초 연결 중 밝기 쓰기 없음. 실제 Instagram 실행으로 75%→15% DIM COMMITTED(o74), 실제 Home 이탈로 75% RESTORE COMMITTED(o75), 세션 제거. 원본은 `iphone-candidate-real-entry` / `iphone-candidate-real-exit` 로컬 DB다. 개인정보를 포함한 원장·백업은 게시하지 않는다.

- 실제 Instagram DM 배너: 추가 권한 창 없이 DIM o78 / RESTORE o79 모두 COMMITTED, 75%→15%→75%, 발행 시각 차이 약 3.056초, 세션/알림 창 제거. `iphone-final-real-dm-notification`.
- 실제 릴스 공유+앱 진입: 이 실행에서는 Entry가 알림보다 먼저 도착했다. DIM o81 이후 알림 창이 8초에 끝나도 entry hold로 DIMMED를 유지하고, 실제 Home 이탈에서 RESTORE o83 COMMITTED 및 세션 제거. `iphone-final-reel-entry-held`, `iphone-final-reel-window-ended-held`, `iphone-final-reel-exit`. 알림이 먼저 시작된 세션의 진입 승격을 이 실행으로 증명하지 않는다.
- 승인된 전체 전송량은 DM 2회·릴스 2회이며, 이전 검토 1+1과 이번 1+1을 합산했다. 수신자는 승인된 테스트 계정 한 명뿐이다.
- 서명 리소스 602/602를 소스와 실제 기기 후보 번들에서 바이트 일치 확인했다. 누락 검사와 생성 회귀 53개 PASS. `signed-template-hashes.json`, `installed-final-ios-sha256.json`.

## 남은 공개 배포 게이트

1. Galaxy의 실제 진입/헤즈업/권한 회수/프로세스 kill/사용자 Stop/재실행 복구. 기존 앱은 서명이 달라 debug 업데이트 설치가 불가해 원본을 보존하고 별도 QA 패키지만 설치했다. 기기가 잠겨 사용자 해제를 기다리는 중이다.
2. 화면 켜짐 1시간 배터리·지연 실측. 연결된 Galaxy는 충전 중이므로 소비율을 실측했다고 보고할 수 없다.
3. Android 사용자 강제 중지 시 전역 밝기가 남을 수 있는 플랫폼 경계에 대한 제품 결정과 복구 검증. FGS만으로 전부 해결했다고 주장하지 않는다. Play specialUse 용도 심사도 미완료다.
4. iPhone 저전력/잠금 및 다른 앱 조합 전체 매트릭스. 개별 수동 실행 증거는 OS 자동화 ON 상태의 보장이 아니다.
5. 정확한 Release 서명 archive/IPA/AAB·스토어 메타데이터와 최종 산출물 검증. Debug 설치·host PASS와 스토어 제출/승인은 구분한다. 신규 다국어는 en/ko 외 영어 fallback이다.

iPhone 시험 종료 정리: 선택 대상 1개, 알림 3초, session 없음, 알림 창 0, 열린 작업 0을 확인했다. 밝기는 시험 전 0%로 되돌렸다. 시험용 카카오톡 선택은 취소해 추가 저장하지 않았다. 원래 3개 단축어와 의도한 MolReel 공통·진입·이탈·알림 연결을 보존했다.

최종 테스트 빌드는 같은 소스에서 test host로 다시 서명되어 앞선 UI 확인 빌드와 바이트 해시가 다르다. `iphone-ui-tested-build-sha256.json`과 `installed-final-ios-sha256.json`을 구분해 보존한다. Release 산출물 검증으로 승격하지 않는다.

커밋·push·스토어 업로드·공개 배포는 수행하지 않았다. 기존 main의 공유 미커밋 작업과 사용자 데이터를 보존했다.

---

# 초기 리뷰 기록 — 아래 내용은 수정 전 상태

# MolReel 배포 준비 검토 — 2026-10-27

## 1. 판단

**현재 다중 앱 후보의 공개 배포·스토어 심사 제출은 보류(NO-GO).** 빌드 및 공유 코어의 기존 검증은 재현됐고, iPhone 12 Pro의 기존 릴스 흐름은 실제 알림으로 감광·복구됐다. 그러나 새 일반 알림의 중첩 처리, Android 배너 판정, iOS 일반 앱 자동화 안내에는 출시를 막는 결함이 남아 있다. Android 프로세스 종료·전력·OEM 동작과 iOS 일반 앱 자동화 전체 흐름도 완료 증거가 없다.

요청 도중 추가된 iPhone 내부 ID 노출, 한국어 앱 이름, 검색, SNS 우선·주요 앱 우선 정렬은 수정하고 최종 개발 빌드를 12 Pro에 설치했다. 이 수정이 아래 감광 엔진의 결함을 해결한 것은 아니다.

## 2. 검토 대상과 변경 보존

- 기존 checkout의 `main`, HEAD `61c5af378fce95c3579dafd00307501c618fe6f8` 및 시작 시점의 미커밋 작업 트리를 검토했다. 새 branch/worktree/clone은 만들지 않았다.
- 시작 상태의 파일 해시 `input-hashes.json`과 후속 변경 해시 `review-owned-final-hashes.json`을 보존했다. Android·공유 코어와 다른 작업자의 변경은 수정하지 않았다.
- 본 검토의 소스 수정은 사용자가 후속으로 요청한 iOS 표시·검색·정렬 및 그 데이터 생성·회귀 검증에 한정했다. 커밋·push·스토어 업로드·배포는 하지 않았다.
- 최종 설치물은 **iOS 1.1.0(4), 개발 서명 Debug**다. 최종 실행파일 SHA-256은 `installed-executable-sha256.txt`에 있다. 스토어 제출용 Release archive/IPA의 검증으로 취급하지 않는다.

## 3. 중요한 코드리뷰 발견

### R1 · P1 · Android의 채널 중요도 필터가 다른 앱을 조회하지 못함

위치: `android/app/src/main/kotlin/app/reeldim/notify/TargetNotificationListener.kt:156-163`.

`showsHeadsUp()`은 다른 앱의 알림 `channelId`를 MolReel 컨텍스트의 `NotificationManager.getNotificationChannel()`로 조회한다. 이 API는 호출 패키지 또는 승인된 알림 대리자의 채널만 돌려준다. 일반 타사 앱의 채널은 조회되지 않으며, 현재 코드는 `channel == null`을 감광 허용으로 처리한다. 따라서 보고서의 “HIGH 채널만 감광” 주장은 실제 어댑터에서 성립하지 않는다. 조용한 일반 알림도 감광될 수 있다.

공식 근거: [NotificationManager.getNotificationChannel](https://developer.android.com/reference/android/app/NotificationManager#getNotificationChannel(java.lang.String)). 표시 가능성 판단에는 콜백의 [Ranking](https://developer.android.com/reference/android/service/notification/NotificationListenerService.Ranking) 중요도·채널·중단 필터·시각 효과 억제 정보를 사용해야 한다. 이 정보도 실제 SystemUI 배너 표시 시점 자체의 증거는 아니다. `NotificationListenerService.getNotificationChannels()`는 별도 권한 조건이 있으므로 무조건 대체하면 안 된다.

최소 수정: RankingMap이 포함된 게시 콜백을 사용하고, 정보를 얻지 못하는 경우의 정책을 명시한다. UNKNOWN을 무조건 HIGH로 간주하지 않는다.

수용 시험: 다른 앱의 LOW/DEFAULT/HIGH 채널, DND, 배너 표시 비활성화, 채널 ID 충돌을 시험해 배너 없는 알림의 불필요한 밝기 쓰기를 막는다.

### R2 · P1 · 두 플랫폼 모두 연속 알림을 버려 두 번째 배너 도중 복구

위치: `android/core/src/main/kotlin/app/reeldim/core/Reducer.kt:174-188`, `ios/ReelDimCore/Sources/ReelDimCore/Reducer.swift:324-339`.

일반 알림 세션이 있으면 후속 알림을 `NOTIFICATION_DURING_SESSION`으로 버린다. 첫 알림 0초, 두 번째 알림 2초, 배너 시간 3초에서 두 번째 창은 5초까지 필요하지만 첫 타이머가 끝나는 3초에 복구한다. Android는 첫 키만 추적하므로 다른 알림 탭의 승격도 누락될 수 있다.

**추가 재현 시험에서 Android와 iOS 모두 실패했다.** `repro-scenarios/overlap.json`, `repro-scenarios/ios-overlap.json`과 `repro-final-results.log`를 참조한다. 3001ms의 기대 `DIMMED`에 실제 `IDLE`이 반환된다. 기존 136개 시나리오에는 이 중첩 입력이 없다.

최소 수정: 단일 밝기 소유권을 유지하면서 후속 알림의 유효 창·키/세대를 합치고, 먼저 끝난 자동화 토큰이 새 창을 조기에 종료하지 않게 한다.

수용 시험: 같은 앱의 서로 다른 키, 다른 대상 앱, 같은 키 재게시, 첫 알림 제거, 두 번째 알림 탭, iOS 두 자동화 완료 순서 역전을 함께 시험한다.

### R3 · P1 · iOS 앱 안의 일반 대상 연결 안내만으로 완성 자동화를 만들 수 없음

위치: `ios/App/ReelDim/UI/SetupView.swift:164-167`, `ios/App/ReelDim/Intents/AutomationIntents.swift:177-225`, `shortcuts/MULTI_TARGET.md:27`.

화면은 일반 앱 열림/닫힘 자동화에 `앱 진입 처리`/`앱 이탈 처리`를 추가하라고 안내한다. 이 동작은 직접 밝기를 쓰는 완성 동작이 아니다. 현재 밝기 전달, 작업 토큰 검증, 시스템 밝기 설정, 대기, 되읽기, 결과 보고를 연결해야 한다. 앱 안의 진입/이탈 안내에는 이 필수 흐름이 빠져 있다.

외부 문서에는 한 번의 작업 처리가 설명돼 있으나, 결과 보고가 반환하는 후속 토큰 처리까지 안내하지 않는다. A 복구 후 B 감광처럼 작업이 이어지는 경우 첫 복구만 수행하고 B 감광 토큰을 남길 수 있다. 테스트 Rig는 토큰이 없어질 때까지 루프를 돌므로 이 가이드 결함을 감추고 있다.

최소 수정: 사용자가 가져와 실행할 수 있는 공통 동작 단축어를 제공하거나, 모든 매개변수와 후속 토큰 처리까지 포함하는 완성 절차를 제공한다. 트리거 자동화의 생성 제한과 동작 템플릿의 제공 가능성을 구분한다.

수용 시험: 기존 설정 없는 12 Pro에서 앱 안의 안내만 보고 일반 앱 2개를 연결한 뒤 A→B→다른 앱, 빠른 이탈, 알림→진입→이탈을 수행한다. 주입 이벤트나 수동 Intent 실행으로 대신하지 않는다. **이번 실행에서 일반 대상의 완성 자동화 E2E는 미실행이다.**

### R4 · 출시 안전성 게이트 · Android 프로세스 사망과 전력

위치: `android/app/src/main/kotlin/app/reeldim/engine/ForegroundWatcher.kt:26-30`, `android/app/src/main/AndroidManifest.xml`.

감시는 알림 리스너의 앱 프로세스에 있고 일반 화면에서 1초, 활성 세션에서 250ms마다 폴링한다. 밝기는 전역 설정이므로 프로세스 종료가 밝기를 자동 복구시키지 않는다. 다음 앱 실행·리스너 재바인딩 전까지 어두운 상태가 남을 수 있다. 명세가 즉시 복구를 보장하지 않는다고 적었다는 이유로 사용자 위험이나 기기 시험 필요성이 없어지지 않는다.

최소 조치: 복구를 다시 실행할 수 있는 기동·예약 정책과 복구 불확실성 안내를 정하고 실제 종료 시험을 완료한다. FGS나 알람도 사용자의 force-stop 등 모든 종료를 보장하는 해결책은 아니다.

수용 시험: Galaxy에서 일반 프로세스 kill/force-stop/리스너 회수/재바인딩/잠금/재부팅을 구분하고 원장·밝기·자동 밝기 모드 결과를 기록한다. 스크린온 1시간의 대기·활성 전력과 진입 감지 지연을 측정한다. 초기 Android 기기 목록은 비어 있었다. 종료 직전 무선 Galaxy SM-F707N이 연결됐고 설치 버전 1.1.0(7)만 읽기 확인했다. 해당 기기의 kill·배너·전력 시험은 실행하지 않았다.

### R5 · P2 · 기본 프리셋과 홈 문구의 동작이 다름

위치: `ios/App/ReelDim/UI/HomeView.swift:57-63` 및 홈 상태 설명.

마이그레이션된 기본 대상은 인스타그램 `verifiedWording=true`, `entry=false`, `notification=false`다. 그런데 홈은 선택 앱을 열거나 알림이 오면 낮추고 배너가 사라지면 복구한다고 포괄적으로 설명한다. 이 설정에서는 릴스 후보 뒤 진입할 때만 감광한다. 실제 12 Pro의 기본 설정과 홈 문구에서 확인했다.

최소 수정: 활성 정책에 따라 프리셋/일반 진입/알림을 정확히 설명한다. 시간 추정을 실제 배너 소멸 감지처럼 표현하지 않는다.

### R6 · P2 · UI 시험 및 최신 기기 증거가 출시 준비 수준에 못 미침

기존 시뮬레이터 UI 시험에서 `preview.confirm` 버튼이 중첩 노출되어 `alerts.buttons["어둡게 해보기"]`가 여러 요소에 일치했다. 해당 시험은 실패한 뒤 실행이 멈췄고, 소유한 실행을 종료해 로그를 보존했다. `ios-simulator-tests.log` 참조. `home.readiness`를 기대하는 기존 UI 시험도 실제 홈 소스와 맞지 않아 정비가 필요하다. 이 둘을 앱의 밝기 코어 오류와 혼동하지 않는다.

별도로 새 카탈로그 회귀 시험은 정상적인 새 실행에서 **1/1 PASS**했다. 실패한 넓은 UI 시험 전체를 이 한 시험으로 통과 처리하지 않았다.

## 4. 원 보고의 주장 대조

| 주장 | 이번 확인 |
|---|---|
| 공유 시나리오 136개 | Swift와 Kotlin 모두 136 PASS, 교차 재생 MATCH 재확인 |
| 10,000 이력 / 506,574 단계 / 위반 0 | 같은 수치와 digest 재확인. 생성기는 기존 인스타그램 중심이며 일반 대상 중첩·전환 스트레스까지 증명하지 않음 |
| Android 호스트 통과 | core 24, app 26, 총 50 테스트 실패·skip 0. lint 오류 0/경고 24. debug APK와 계측 테스트 컴파일 성공 |
| Swift 패키지 17 + 38 | 코어 17, 엔진 38 통과 |
| iOS 빌드 | 초기 simulator build-for-testing 성공. 후속 표시 수정의 최종 개발 서명 기기 빌드 성공 |
| UNIT 71 / INTEGRATION 24 / DEVICE 19 | 카탈로그 분류 수치이며 실제 XCTest/JUnit 개수와 단위가 다름. 전체 INTEGRATION/DEVICE를 이번에 실행한 것은 아님 |
| 카탈로그 199 | SNS 142, 소개팅 39, 메신저 18 확인. 정체성과 원본 이름·출처를 보존하며 한국어 표시 필드 추가 |
| 기존 서비스 이름 유지 | 실제 배포 `MolReel-1.0.1-4.apk`의 매니페스트는 `ReelListener`. 현재와 같음. HEAD만 비교한 이름 변경 의혹은 배포 회귀 발견에서 제외 |

추가 리듀서 시험의 `USAGE_ACCESS` 상실 도중 쓰기 순서는 코어에서 실패했으나, 현재 Android `Engine.dispatch()`는 동기화된 쓰기·결과 처리를 끝낸 뒤 다른 dispatch를 받는다. **현재 앱에서 도달하는 출시 결함으로 세지 않았다.** 비동기 어댑터로 바꾸면 다시 확인할 계약 공백이다.

## 5. iPhone 12 Pro 실제 실행

- iOS 27.0.1, 네트워크 연결의 기존 12 Pro를 사용했다. USB 포워딩은 장치를 찾지 못했으나, 같은 기기의 실행 중인 WDA 네트워크 서비스를 loopback으로 중계해 기존 PUA 구현과 공유 잠금을 사용했다. 다른 폰 제어 세션을 별도로 만들지 않았다.
- 처음 설치된 1.1.0(4)은 다중 대상 화면이 없는 이전 코드였다. 사용자 승인 후 최신 개발 후보를 업데이트 설치했다. 먼저 기존 `Library` 사본을 로컬에 보존했다.
- 실제 v1 설정에 `targets`/`bannerVisibleMs`가 없음을 확인했다. 업데이트 후 인스타그램 프리셋과 3000ms 기본값으로 마이그레이션됐고, 설정 revision 11·75% 현재 밝기·자동화 실행 기록이 유지됐다.
- 사용자 승인 범위의 본인 테스트 계정으로 Aside에서 **일반 DM 1회와 릴스 공유 1회** 전송했다. 다른 계정에는 전송하지 않았다.
- 일반 DM 후 진입: 세션·후보 없음, `ENTRY_WITHOUT_CANDIDATE`; 새 감광 쓰기 없음.
- 실제 릴스 후 진입: `s58`의 DIM 원장에 7500→1500, `observed=1500`, `COMMITTED` 확인. 이탈 뒤 RESTORE 원장에 1500→7500, `observed=7500`, `COMMITTED`, 최종 세션 없음 확인. 즉 **75%→15%→75%**를 실제 자동화와 되읽기 원장으로 확인했다.
- 위 양성 시험은 기존 릴스 프리셋이다. 일반 앱 알림 감광·다중 앱 전환·배너 직접 탭·잠금·저전력·재부팅 전체 성공으로 확장하지 않는다. 순간 배너 캡처를 놓쳤으므로 배너 노출 시간 실측 성공으로도 취급하지 않는다.
- 원본 기기 사본과 축약 근거는 `device-state-summary.json`, `device-reel-entry/`, `device-reel-exit/`에 로컬 보존했다.

## 6. 사용자가 추가 요청한 수정

1. 대상 목록과 AppEntity 선택 자막의 내부 `com.instagram.android` 노출을 제거했다. 내부 식별자는 기존 설정·토큰·자동화·복구 원장 호환을 위해 유지한다.
2. 카탈로그 199개에 한국어 표시 이름을 추가했다. 통용명 또는 브랜드 음역이며 공식 스토어 제목은 원래 `name` 필드에 보존한다. 언어가 한국어일 때 한국어 이름, 영어일 때 기존 이름을 표시한다. 설치된 대상을 다시 추가하지 않아도 표시가 바뀐다.
3. SNS→메신저→소개팅 순서로 정리했다. 주요 앱의 `displayPriority`를 데이터로 관리해 SNS는 인스타그램·스레드·틱톡·엑스·페이스북 등을, 메신저는 카카오톡·텔레그램·라인·디스코드 등을 앞에 표시한다. **실시간 스토어 랭킹으로 광고하지 않는다.** 나머지는 표시 이름으로 정렬한다.
4. 검색창을 화면 상단에 고정했다. 한국어·원래 영문·인스타/쓰레드/카톡 같은 통용명으로 검색한다. 기존 검색 선택 집합은 유지한다.
5. 대상·단축어 엔티티·일반 대상 연결 안내에 현지화된 이름을 사용하고, 한국어 번역의 Instagram 표기 36곳도 인스타그램으로 정리했다.
6. 카탈로그 생성기가 후속 차트 갱신 때 한국어 이름·우선순위를 다시 적용하도록 했다. 원본 카탈로그와 iOS 리소스의 전체 메타데이터 동등성도 검사한다.

직접 수정한 경로: `catalog/app_names.ko.json`, `catalog/apps.json`, iOS 번들 카탈로그, `TargetCatalog.swift`, `TargetsView.swift`, `SetupView.swift`, `AutomationIntents.swift`, `Localizable.xcstrings`, 생성기·카탈로그 테스트·`AppModelBehaviorTests.swift`.

## 7. 추가 검증 결과

| 검사 | 결과와 범위 |
|---|---|
| Python 전체 관련 도구 | **47 PASS** (`python-final-tests.log`) |
| 카탈로그 집중 | **11 PASS** (`catalog-ko-tests.log`) |
| 새 iOS 카탈로그 회귀 | **1/1 PASS**, 실패·skip 0 (`catalog-final-test-summary.json`) |
| 기존 앱 모델 | 표시 수정 전 시뮬레이터 **17 PASS**. 이후 전체 UI suite는 실패/중단과 구분 |
| 최종 iPhone 개발 빌드 | **BUILD SUCCEEDED** (`ios-final-build.log`), 업데이트 설치 성공 |
| 12 Pro 화면 | 내부 ID 없음, 인스타그램 한국어 표시, SNS 첫 섹션·주요 앱 우선·상단 검색 확인. 이미 선택된 인스타그램은 추가 피커에서 제외되어 첫 행은 스레드 |
| 12 Pro 검색 | `쓰레드`와 영문 `Threads`가 스레드를 찾음. 카톡 별칭의 카카오톡 결과도 확인 |
| 문서/계약 구조 | 쓰기 없는 `structure_checks()`로 PASS |
| 본인 변경 whitespace | 대상 소스 diff 검사 통과. 전체 기존 Markdown의 강제 줄바꿈 공백은 출시 결함으로 세지 않음 |

사진: `iphone-final-catalog.jpg`, `iphone-final-search-kakao.jpg`, `iphone-label-fix-targets.jpg`.

## 8. 보안·개인정보·배포 자료

- Android 일반 대상 경로는 본문을 분류하지 않으며, 인스타그램 프리셋의 본문/발신자 경로와 분리돼 있다. 새 네트워크·광고·분석 의존성은 추가하지 않았다.
- iOS 개인정보 manifest와 개발 서명 빌드 포함을 확인했다. 스토어가 승인한 개인정보 표시와 최신 기능의 일치 여부는 별도 출시 게이트다.
- Aside의 Play 등록정보는 여전히 인스타그램 릴스 중심 설명이었다. 다중 앱 기능·권한 사용·배너 시간 추정·언어 상태에 맞게 제출 자료를 갱신해야 한다. 게시 개요에는 최근 게시일 2026-10-12가 보였다. 이 관찰만으로 공개 출시·최신 트랙·프로덕션 자격을 확정하지 않는다.
- App Store Connect는 로그인 화면이어서 이번에 최신 심사 상태를 확인하지 않았다. 과거 보고의 심사 상태를 현재 사실로 반복하지 않는다.
- 앱 버전 문서에는 Android 6, 실제 코드에는 7이 혼재한다. 최종 출시 후보는 버전·소스 해시·서명 산출물을 함께 고정해야 한다.

## 9. 제출 전 최소 완료 조건

1. R1·R2를 수정하고 중첩 알림·낮은 중요도·DND·토큰 역순 회귀를 두 플랫폼과 실제 어댑터에서 검증한다.
2. iOS 일반 대상 설정을 완성 단축어 또는 완전한 안내로 만들고 12 Pro에서 앱 2개의 실제 자동화 설정→진입→전환→이탈·알림 감광→복구를 완주한다.
3. Galaxy에서 프로세스 종료·권한 회수·배너·자동 밝기 복구를 확인하고 전력·진입 지연을 측정한다.
4. 실제 정책과 홈·설정·스토어 설명을 맞추고, 실패한 UI 시험을 복구한다. 새 표시 수정은 이미 완료했다.
5. 동일 소스의 최종 버전 번호·서명 Release 산출물을 고정하고 TestFlight/Play 테스트 설치 후 같은 안전성 목록을 확인한다.

## 10. 종료 시 상태

최신 한국어·검색·주요 앱 정렬 개발 후보를 12 Pro에 남겼다. 최종 홈의 현재 밝기는 75%, 목표 15%, 설정 revision 11, 기존 프리셋 대상 1개, 세션 없음, seq 60으로 확인했다. 사용자 자동화 및 복구 데이터는 유지한다. 검사 중 임시로 카탈로그를 검색했으며 새 대상 앱을 영구 추가하지 않았다. 공개 배포는 하지 않았다.

소유 WDA 작업 `655f9c99f5464474b7ca45ed82e2f3da`는 도구의 소유권 검사를 거쳐 stop했다. loopback 중계 PID 22414도 종료했고 시뮬레이터는 Shutdown이다. 기존 사용자 브라우저 탭·다른 작업의 프로세스는 종료하지 않았다. 검사 때 시작된 adb는 종료 직전 Galaxy 무선 연결이 생겨 연결을 끊지 않고 유지했다.
