# 알림 자동화 하이브리드 — 커뮤니티·문서 조사 (iPhone 12 Pro / iOS 27.2)

조사일 2026-11-05. 읽기 전용 조사. 소스·설정·기기·계정을 변경하지 않았다. 인용은 원문 그대로, 번역은 괄호로 덧붙였다.

## 0. 결론 먼저

1. **9.1초의 정체는 "트리거가 느리다" 하나가 아니다.** 현재 레벨 그래프는 알림 도착 시각을 넘기지 않아 창 시작이 실행 시각(도착+1.2~1.4초)이 된다. 도착 시각(`Notification.Date`)을 넘기면 목표가 도착+7초로 고정되고, 남는 오차는 복구 파이프라인 지연(관측 약 0.9초)뿐이다. **다음 검증 1개: C의 로컬 알림 실제 발화 시각과 C intent 시작 시각을 같은 syslog에서 재는 것.** 이 값이 0.9초의 정체를 확정한다.
2. **`ScreenBrightness`의 `foregroundActive` 요구는 문서화된 제약이 아니라 자체 제약이다.** Apple 문서에 그런 조건은 없고, 코드도 `guard let screen else { return }`으로 조용히 실패한다. 다만 이 앱에서 실제 밝기 쓰기는 **Shortcuts의 "Set Brightness" 액션**이 하므로, 앱 내부 백그라운드 쓰기는 애초에 시도된 적이 없다(미검증).
3. **6008은 공개 문서가 없다.** 검색 2곳에서 0건. 로그 문자열 자체를 근거로만 다뤄야 하고, `timeout=1`을 "1초 제한"으로 단정하면 안 된다. 공개된 유일한 형제 코드는 `VCVoiceShortcutsErrorDomain Code=1004`(Shortcuts 미설치)다.
4. **알림을 타이머로 쓰는 한 정밀도 상한이 있다.** 이 앱은 `.passive` + provisional(조용한 배달)로 예약한다. Apple 문서상 provisional은 "조용히" 배달되고, HIG 표에서 Passive는 **scheduled delivery를 덮어쓰지 못한다**. 즉 Focus/예약 요약이 켜져 있으면 타이머 자체가 늦어진다. 이건 패딩이 아니라 구조적 지연이다.
5. **1초 미만 5연속에서 1건 누락은 현재 구조로 없앨 수 없다.** 대신 "누락되어도 결과가 같게" 만드는 것이 유일하게 정직한 목표다(창 소유권을 트리거에서 떼어내기). 트리거 팬아웃은 반증 데이터가 있고 회피 성격이라 권장하지 않는다.

## 1. 근거 등급

| 등급 | 의미 |
|---|---|
| A | Apple 1차 문서/영상 |
| B | 재현 가능한 시스템 아티팩트(plist, syslog, 오픈소스 코드) |
| C | 벤더 문서·실측 기반 기술 블로그 |
| D | 커뮤니티 단일 보고(포럼/레딧) |
| E | 검색 스니펫만 확인, 원문 미열람 |

## 2. 현재 구조에서 확인한 사실 (자체 코드)

`ios/App/ReelDim/UI/AppModel.swift:353-372`

```swift
@MainActor
enum ScreenBrightness {
    static var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen
    }
    static func read() -> Double? { screen.map { Double($0.brightness) } }
    static func set(_ value: Double, settleWithin seconds: TimeInterval = 1.5) {
        guard let screen else { return }          // ← 백그라운드면 조용히 no-op
        screen.brightness = CGFloat(value)
        let deadline = ContinuousClock.now + .seconds(seconds)
        while abs(Double(screen.brightness) - value) > 0.005, ContinuousClock.now < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))   // ← 최대 1.5초 블로킹
        }
    }
}
```

- `Actuator.shortcut(observed:)`는 `write: nil`이다(`Engine.swift:22`). 즉 **AppIntent 경로는 밝기를 쓰지 않고 레벨만 돌려준다.** 실제 쓰기는 단축어 그래프의 `_write_levels`가 한다.
- C 그래프는 intent **앞에** 밝기 읽기가 있다: `tools/generate_target_shortcuts.py:167` 직전 `_read_brightness(...)` → `EndBannerBrightnessIntent`. B 그래프도 동일.
- 레벨 그래프의 `BeginBrightnessIntent`에는 `startedAt` 파라미터가 없고 `run(..., startedAt: nil, ...)`로 호출된다. 따라서 `shownAgo = 0`, 창은 **실행 시각부터** 시작한다(`AutomationIntents.swift:389`).
- 타이머 알림은 `.passive` + `requestAuthorization([.provisional])`(`BannerEndTimer`).

## 3. 가정 검증

### A1. "public ScreenBrightness helper가 foregroundActive scene을 요구한다"

| 근거 | 내용 |
|---|---|
| A `UIScreen.brightness` | 요구사항 언급 없음. 유일한 제약 서술은 "Brightness changes remain in effect until the person locks their device, even if the person closes your app before then." |
| A App Intents | "Some app intents require your app to run in the foreground, but many can run quietly in the background." — 인텐트 실행 자체는 백그라운드가 정상 |
| D StackOverflow 32302108 | "Once the app is in the background the `UIScreen.main.brightness` API no longer has any effect." (iOS 5~9 시절 답변, 2025년 갱신 답변은 `sceneWillResignActive` 훅을 권함) |
| B 자체 코드 | `foregroundActive`가 없으면 `return` — **시도조차 하지 않음** |

**판정: 미검증 + 자체 제약 가능성 높음.** 문서가 금지하지 않고, 코드는 실패를 조용히 삼킨다. 다만 커뮤니티의 "백그라운드 쓰기 불가" 보고는 실재하므로 양쪽 다 근거가 있다. 결정적 구분은 **누가 쓰는가**다.

- 현재 앱 흐름: 쓰기 주체 = Shortcuts 프로세스. 앱은 레벨만 반환. 그래서 "백그라운드 쓰기 불가" 보고가 이 앱의 동작과 모순되지 않는다.
- 미검증 질문: **AppIntent 안에서 앱이 직접 쓸 때 land 하는가.** 이걸 재려면 `backboardd ... reason:setDisplayBrightness` 로그가 유일한 판정기다(이미 쓰고 있는 계측).

모순 증거 2건(그대로 기록):
- C expo-brightness: "On iOS, the system brightness setting cannot be changed programmatically; instead, any changes to the screen brightness will persist until the device is locked or powered off."
- C react-native-brightness-manager: "iOS restores brightness automatically when the app backgrounds"

두 문장 모두 **자기 앱이 전경일 때**의 동작을 서술한다. 이 앱은 MolReel이 전경이 아닌 상태에서 Instagram 위에 감광을 얹으므로, 두 서술을 이 앱에 그대로 적용할 수 없다. 실제로 12 Pro 로그에서 Shortcuts 경유 쓰기는 착지했다.

### A2. "백그라운드 UIScreen 읽기는 stale"

자체 관측(0.2312 vs 0.15, 2026-10-30)이 1차 근거. 커뮤니티 서술과 방향 일치. **읽기를 포기하는 것이 맞다.** 특히 C의 복구 판단에 stale 읽기를 쓰면 오판 위험이 있고, 게다가 그 읽기는 rate-limit 대상 액션이라 **가변 지연**까지 더한다(§5-D).

### A3. "B가 즉시 반환하면 flash가 사라진다"

자체 A/B 데이터로 확인됨(8.07초 → 1.09초 재실행, 중간 밝은 구간 소멸). 추가 조사 불필요. 다만 원인 서술은 좁게 유지해야 한다: "같은 자동화가 항상 직렬"이 아니라 **이 구간에서 실제로 지연 실행이 관측됐다**는 것.

반증 성격의 커뮤니티 자료도 있다:
- D lodefinance: "Two alerts within a second: Shortcuts drops a notification that arrives within about a second of the previous run starting. Alerts a few seconds apart all run." (E 수준, 원문 스니펫만 확인)
- 자체 F1/F2: 기기 push 간격 0.929초에서 **둘 다 실행**됨. → "1초 규칙"은 최소한 이 기기·이 버전에서는 성립하지 않는다. 단순 시간창 가설을 버려야 하는 직접 반증.

### A4. 9.1초의 분해 (계산)

| 성분 | 값 | 근거 |
|---|---|---|
| 설정된 배너 창 | 7.0초 | 자체 설정 |
| 창 시작 지연(도착→B begin) | 1.2~1.4초 | 자체 F/G/H/K 실측 |
| ⇒ 현재 deadline | 도착+8.2~8.4초 | 계산 |
| 관측 복구 | 도착+9.08~9.25초 | 자체 실측 |
| **잔여** | **약 0.85~1.05초** | 차 |

잔여의 후보 원인 3개(모두 분리 측정 가능):
1. **C 그래프 선두의 밝기 읽기** — rate-limit 액션이라 지연이 가변(§5-D).
2. **조용한 배달** — `.passive` + provisional. HIG 표에서 Passive는 "Overrides scheduled delivery: No".
3. 로컬 알림 트리거 자체의 발화 정밀도.

**중요:** 1번은 코드에서 제거 가능하고, 2번은 설정 변경으로 측정 가능하다. 둘 다 "랜덤 패딩"이 아니다.

## 4. VCVoiceShortcutsErrorDomain 6008

공개 근거: **없음.**

- 웹 검색(1차) 결과는 `Code=1004`("Shortcuts app is not installed")만 반환.
- DuckDuckGo HTML 검색 `"VCVoiceShortcutsErrorDomain" 6008` → "No results found".

로그 문자열(자체 12 Pro, 2026-11-05 19:20:04.304643):

```text
VCVoiceShortcutsErrorDomain Code=6008
Not running trigger ... due to rate-limiting with timeout=1
and root cause: timing (no actual failures)
```

읽을 때 지켜야 할 경계:
- `rate-limiting`은 시스템이 붙인 원인 서술이고, `timeout=1`의 단위(초/회/큐 슬롯)는 **비공개**다. "1초에 1회"로 읽는 것은 해석이지 사실이 아니다.
- `root cause: timing (no actual failures)`는 **액션 실패가 아니라 실행 자체를 건너뛰었다**는 뜻으로 읽는 것이 가장 잘 맞는다. 즉 재시도로 해결되는 종류가 아니다.
- 같은 계열에서 공개된 유일한 대조군은 `WFActionRateLimiter`(액션 단위)와 `WFTriggerEventQueue`(트리거 단위)라는 **이름의 구분**이다. 자체 보고서가 이미 둘을 구분했고, 그 구분은 유지하는 것이 옳다.

실무 결론: 6008을 없애려 하지 말고, **6008이 나도 결과가 같은 구조**로 옮겨야 한다. 이를테면 마지막 알림이 누락되면 복구 시각이 앞당겨질 뿐(짧은 감광)이고, 중간 알림이 누락되면 창이 연장되지 않아 **중간에 밝아졌다 다시 어두워진다**. 후자가 실제 사용자 증상이므로, "누락 시 동작"을 명시적으로 설계해야 한다.

## 5. 대안 (근거·기대효과·한계)

### D1. 도착 시각을 넘겨 창을 절대 시간으로 고정 — 최우선

- 근거: C notikeep(실기 테스트) — Notification 변수의 `Date`는 "When the notification arrived." / 자체 코드에 `startedAt` 경로가 이미 있음(`HandleConfiguredAppIntent`).
- 변경: `BeginBrightnessIntent`에 `startedAt: Date?` 추가 → 그래프에서 `Notification.Date` 연결 → `shownAgo`가 실제 경과 시간이 됨.
- 기대: deadline = **도착+7초**. 현재 8.2~8.4 → 7.0. 복구는 9.1 → 약 7.9초로 이동.
- 한계: 그래프 변경 = 재서명·재가져오기 필요. `Notification.Date`가 실제 도착 시각인지 1회 확인 필요(§7-E4).

### D2. C 그래프 선두의 밝기 읽기 제거

- 근거: B — `WFActions.plist`의 `RateLimit` 항목(글루바이트 실측)과 자체 코드 주석의 "Get Device Details is rate-limited after 5 quick runs: 1, 2, 4, 8, 16, then 30 s". 게다가 이 값은 백그라운드에서 stale이라 판단에 쓸 수 없다.
- 변경: C/B 그래프에서 `_read_brightness` 삭제, `currentBrightness` 미전달(인텐트 내부 `screenBrightness()` 폴백 사용).
- 기대: 복구 경로에서 **가변 지연 제거**. 잔여 0.9초의 최대 후보.
- 한계: 사용자가 직접 밝기를 바꾼 경우 감지 정확도가 떨어짐 → 엔진의 `shortcutBrightness(0)=NaN` 규칙과 함께 재검증 필요.
- 주의: "Set Brightness" 액션 자체는 글루바이트 목록에 없다. 즉 쓰기 액션에는 문서화된 액션 rate-limit이 없다(그래서 쓰기 지연과 읽기 지연을 구분해야 한다).

### D3. 조용한 배달을 측정 가능한 형태로 바꾸기

- 근거: A provisional — "The system delivers provisional notifications quietly … they only appear in the notification center’s history." / A HIG 표 — `Passive | No | No | No`, 즉 scheduled delivery를 덮어쓰지 못함.
- 실험: `.passive` vs `.active` vs 정식 알림 권한 승인 후, **예약 시각 대비 실제 배달 시각**을 앱이 스스로 기록(자기 알림은 `deliveredNotifications()`의 `date`로 공개 API 관측 가능).
- 기대: 잔여 지연이 배달 정책 때문인지 확정. Focus/예약 요약이 켜진 상태에서 특히 중요.
- 한계: `.timeSensitive`는 entitlement + 사용자 설정이 필요하고, 사용자에게 배너가 보이는 부작용이 있다. **제품 결정 사항**이지 기술 결정이 아니다.

### D4. 앱 내 백그라운드 타이머 + 로컬 알림 폴백 (진짜 하이브리드)

- 개념: B가 반환하기 직전 `beginBackgroundTask`로 실행 연장을 잡고, 앱 내부 타이머가 deadline에 **직접** 복구를 쓴다. 앱이 죽거나 연장이 만료되면 기존 C 알림이 폴백.
- 기대: 흔한 경우(앱 생존) 복구 오차가 수십 ms 수준. 알림→트리거→단축어 사슬이 임계 경로에서 사라짐.
- **전제 미검증**: 앱이 백그라운드에서 `UIScreen.main.brightness`를 써서 land 하는지. A1과 같은 실험으로 판정된다. 안 되면 이 대안은 즉시 폐기.
- 한계: `beginBackgroundTask`의 유예는 짧고(관측상 수십 초) 보장이 아니다. 잠금 상태에서는 Apple 문서상 밝기가 복원되므로 의미가 달라진다.

### D5. 대기(Wait)·도우미 단축어·C 타이머 대안 검토

| 방식 | 근거 | 판정 |
|---|---|---|
| B 안에서 Wait | 자체 실측: B가 6.9초 점유 → 다음 B 8.07초 지연 | **기각**(이미 측정으로 반증) |
| 도우미 단축어 호출로 Wait | D: "The second shortcut counts as part of the first shortcut so it still times out when run in the background." + D: "Shortcuts has a 240 seconds (4 minutes) limit on automations." | **기각**(같은 실행 예산 소모) |
| 시계 앱 타이머 | 공개 API 아님, 단축어에서 제어 불가 | 기각 |
| 로컬 알림 = 현재 C | A/B: 공개 API, 최소 1초 간격 | **유지**(유일한 sub-minute 공개 타이머) |

### D6. 트리거 팬아웃(같은 알림에 자동화 2개) 평가

- 기대: 자동화별 rate 상태가 독립이면 누락 확률이 줄어든다.
- 반증: D r/shortcuts(iOS 26.2) — "The second only triggers **about once every ~2 minutes** … it only appears when multiple automations share the same trigger." 즉 공유 트리거는 **더 강하게 조여진다**는 보고가 있다. iOS 27.2에서 재확인된 자료는 없다.
- 성격: 목적이 "제한 우회"이므로 권장하지 않는다. 진단 목적으로 1회 측정(자동화 2개를 켜고 드롭이 줄어드는지만 확인)은 가능하나, **제품 설계로 채택하지 않는다.**
- 결론: 권장하지 않음. 근거는 "효과 없음"이 아니라 "효과가 있다면 그것은 우회이고, 공개 근거는 오히려 악화를 말한다".

### D7. 복구 안전망을 알림이 아니라 "앱 이탈 트리거"로

- 관찰: 앱 열기/나가기 트리거는 알림 트리거보다 훨씬 안정적이다(자체 A/B/C 그래프에서 이미 사용 중).
- 제안: 배너 창 만료 복구는 "최선 노력"으로 두고, **Instagram 이탈 시 복구**를 1차 안전망으로 승격. 사용자가 앱을 나가면 감광이 남지 않는다는 사용자 기대를 직접 만족시킨다.
- 한계: 사용자가 Instagram에 머무는 동안 배너가 사라진 뒤에도 감광이 남는 문제는 해결하지 못한다.

### D8. Shortcuts Storage로 중복 실행 억제 (보조)

- 근거: A WWDC26-310 — Storage 액션(Get/Set/global) 신설.
- 용도: B 첫 액션이 "마지막 실행 < 1.5초면 중단". 큐에 쌓인 중복 실행이 만드는 flash를 줄인다.
- 한계: **누락된 트리거는 되살리지 못한다.** iCloud 동기화 의존. 우선순위 낮음.

## 6. 관측 가능성: 놓친 알림 / 배너 소멸

### 6.1 서드파티 알림 관측 — 공개 API 없음

| 근거 | 인용 |
|---|---|
| D SO 28271854 | "No, Apple does not provide access to the Notifications of other apps, nor does it provide access to any listener service, or notification queue." |
| D SO 48815547 | "No there is no such feature on iOS. Apple goes to great lengths to prevent 3rd party apps from altering the behavior of the system or of other apps." |
| A `getDeliveredNotifications` | "Fetches all of **your app’s** delivered notifications that are still present in Notification Center." |

즉 **앱 안에서는 불가능**하다. 유일하게 허용된 관측기가 Shortcuts 알림 트리거 자신이고, 그 트리거가 바로 누락되는 대상이라 자기 보고가 불가능하다.

**재현 가능한 대체 관측기(연구용, 앱 기능 아님):**

| 방법 | 성격 | 판정 |
|---|---|---|
| USB syslog(`idevicesyslog`)로 `apsd` push 수신 + SpringBoard 알림 게시 + `backboardd setDisplayBrightness` + `MolReelTrace` 타임스탬프 정렬 | 개발 도구(오픈소스 libimobiledevice). 비탈옥 기기에서 신뢰 페어링만 필요. 사설 API를 앱에 넣는 것이 아님 | **현실적 최선.** 이미 쓰는 방식 |
| 화면 녹화(QuickTime/카메라 240fps)로 배너 첫/마지막 프레임 측정 | 소비자 도구 | 배너 소멸 시각의 유일한 직접 측정 |
| 다른 기기에서 같은 계정으로 수신 시각 비교 | 교차 검증용 | push 지연 분리 가능 |

**앱이 스스로 계측 가능한 것(공개 API, 배포 가능):** 자기 알림의 `deliveredNotifications().date`(예약 vs 실제 배달), 그리고 트리거가 넘겨준 `Notification.Date` 대비 `perform()` 시작 시각. 이 둘로 "복구 파이프라인 지연"과 "배달 지연"을 배포 빌드에서도 분리 기록할 수 있다. **놓친 알림 자체는 여전히 관측 불가**(그 알림의 Date를 받을 트리거가 없으므로).

### 6.2 배너 소멸 관측 — 공개 API 없음

배너가 화면에서 사라지는 시점을 알려주는 공개 API는 없다. 가능한 것은 ①알림 제거(`removeDeliveredNotifications`)로 **자기** 알림만, ②화면 캡처 기반 오프라인 측정. 따라서 "배너 7초"는 **추정치**이며, 이 앱의 복구는 본질적으로 근사다. 이 점을 제품 문구에 반영해야 한다.

## 7. 실험 목록 (실행 가능한 형태)

모든 판정은 **`backboardd ... reason:setDisplayBrightness` + `MolReelTrace`** 두 로그의 타임스탬프로 한다. UI 표시·토스트·앱 내부 read-back은 판정 근거로 쓰지 않는다.

| # | 목적 | 절차 | 판정 | 예상 |
|---|---|---|---|---|
| E1 | A1 확정: 백그라운드 쓰기 가능? | 디버그 전용 probe 인텐트가 백그라운드에서 0.15 쓰고 2초 뒤 0.50 쓰게 함. 다른 앱 전경 상태에서 실행 | `setDisplayBrightness` 2건 착지 여부 | 20분(빌드 포함) |
| E2 | D1 효과 | 레벨 그래프에 `startedAt=Notification.Date` 연결 후 단일 알림 10회 | `복구 - Notification.Date` 분포 | 40분 |
| E3 | D2 효과 | C 그래프에서 선두 밝기 읽기 제거 후 5연속 버스트 5회 | `C begin - 로컬알림 발화` 및 마지막push→복구 | 40분 |
| E4 | 배달 지연 | 예약 시각(`bannerEnd fireIn`) vs `deliveredNotifications().date` vs C begin | 3단 지연 분해 | 20분 |
| E5 | 조용한 배달 영향 | `.passive` vs `.active`(권한 승인 후), Focus ON/OFF 4조합 | E4의 배달 지연 차 | 30분 |
| E6 | 6008 경계 | Δ=0.5/0.7/1.0/1.5/2.0초 각 5회, 드롭 건수와 직전 실행 소요시간 기록 | 드롭이 Δ에 의존? 직전 실행 길이에 의존? | 60분 |
| E7 | D4 가능성 | E1 성공 시: `beginBackgroundTask` + 내부 타이머로 복구 | 복구 오차 ms, 알림 폴백 발동률 | 60분 |
| E8 | D7 측정 | Instagram 이탈 트리거만으로 복구가 도는 비율(알림 복구 OFF 상태) | 커버리지 % | 30분 |

실험 윤리 경계: E6은 **측정**이지 우회 설계가 아니다. E6 결과로 팬아웃을 채택하지 않는다. 탈옥·사설 API·프로파일 조작은 어떤 실험에도 넣지 않는다.

## 8. 논문 참조 — 얻을 것과 얻지 못할 것

- Gray & Cheriton, *Leases: An Efficient Fault-Tolerant Mechanism for Distributed File Cache Consistency*, SOSP '89. https://doi.org/10.1145/74850.74870
  - 인용: "Leases are proposed as a time-based mechanism that provides efficient consistent access to cached data in distributed systems. Non-Byzantine failures affect performance, not correctness, with their effect minimized by short leases."
  - **주는 것:** 어휘와 규율. 리스는 유한 기간을 갖고, 갱신은 권위 있는 쪽만 할 수 있으며, 만료는 반드시 안전한 쪽(복구)으로 떨어져야 한다. 현재 구조를 이 틀로 다시 쓰면 "누락된 알림 = 갱신 실패"이고, 갱신 실패 시 동작은 만료(복구)뿐이다. 즉 **누락은 정상 경로**로 취급해야 한다.
  - **주지 못하는 것:** 실행 시간, 알림 권한, 스케줄링 정밀도. 리스 이론은 OS가 코드를 언제 깨워주는지에 대해 아무 힘도 없다.
- 디바운스/이벤트 병합(하드웨어 스위치 채터링에서 유래한 표준 기법): "마지막 이벤트 + 고정 창" 규칙은 **트리거가 왔을 때만** 적용 가능하다. 트리거 자체가 누락되는 계층에는 적용되지 않는다. 따라서 디바운스는 D8(중복 억제)에만 유효하고, 누락 문제의 해법이 아니다.

## 9. 모순·반증 증거 모음

| # | 주장 | 반증/모순 | 처리 |
|---|---|---|---|
| 1 | "1초 안에 온 알림은 드롭된다" (E, 블로그) | 자체 F1/F2: 0.929초 간격 2건 모두 실행 | 시간창 단일 규칙 폐기. 실행 점유/큐 상태 가설로 이동 |
| 2 | "백그라운드에서 밝기 변경 불가" (D, SO) | 자체 로그: Instagram 전경 상태에서 Shortcuts 경유 쓰기 착지 | 작성 주체 구분(Shortcuts vs 앱). 앱 내부 쓰기는 미검증으로 남김 |
| 3 | "iOS는 앱이 백그라운드로 가면 밝기를 자동 복원" (C, RN 라이브러리) | 자체: 감광이 7초간 유지됨 | 그 서술은 자기 앱 전경 시나리오 한정 |
| 4 | Apple 자동 실행 목록에 Notification 없음 (A) | 현장 보고 다수 + 자체 운용 중 동작 | 미해결. `Allow Running When Locked`와의 관계를 기기에서 확인해야 함(문서만으로 단정 금지) |
| 5 | "여러 자동화가 같은 트리거를 공유하면 2분에 1회로 조인다" (D) | iOS 27.2 자료 없음 | 팬아웃 반대 근거로만 사용, 단정 금지 |
| 6 | `Skip Runs Within Minutes` 기본값 | Due 문서는 "1 이상 유지" 권장, 기본값 명시 없음 | 기본값 미확인. 기기에서 직접 읽어야 함 |

## 10. 공개 API / 개발 전용 / 사설 구분

| 구분 | 항목 |
|---|---|
| **App Store 공개 API** | `UIScreen.brightness`, App Intents, `UNUserNotificationCenter`(+`UNTimeIntervalNotificationTrigger`, `deliveredNotifications`), Shortcuts 알림 트리거와 `Notification` 변수, `beginBackgroundTask` |
| **개발/연구 전용(배포 불가, 측정용)** | USB syslog(`idevicesync`/`idevicesyslog`), Xcode Instruments, 화면 캡처, `WFActions.plist` 열람, 단축어 그래프 재서명·수동 재가져오기 |
| **사설/탈옥(사용하지 않음)** | SpringBoard 알림 훅, NotificationCenter DB 직접 열람, ANCS 이외의 알림 중계, 사설 entitlement로 트리거 우회 |

## 11. 출처

1. Apple, *UIScreen.brightness* — https://developer.apple.com/documentation/uikit/uiscreen/brightness
2. Apple, *Adding automations (iOS 27)* — https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios/27
3. Apple, *Event triggers* — https://support.apple.com/guide/shortcuts/event-triggers-apd932ff833f/ios
4. Apple, *UNNotificationInterruptionLevel* — https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel
5. Apple, *Asking permission to use notifications* — https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications
6. Apple HIG, *Managing notifications* — https://developer.apple.com/design/human-interface-guidelines/managing-notifications
7. Apple, *getDeliveredNotifications* — https://developer.apple.com/documentation/usernotifications/unusernotificationcenter/getdeliverednotifications(completionhandler:)
8. Apple, *Getting started with App Intents* — https://developer.apple.com/documentation/AppIntents/getting-started-with-the-app-intents-framework
9. Apple, *What’s new in Shortcuts (WWDC26-310)* — https://developer.apple.com/videos/play/wwdc2026/310/
10. NotiKeep, *iOS 27 Notification Automation* — https://notikeep.app/en/ios-27-notification-automation/
11. Due, *Keeping Due in sync with Shortcuts Automations* — https://dueapp.zendesk.com/hc/en-us/articles/56486627034777-Keeping-Due-in-sync-across-your-devices-with-Shortcuts-Automations
12. Automators Talk, *Actions with rate limits* (WFActions.plist 실측) — https://talk.automators.fm/t/tip-actions-with-rate-limits-take-screenshot-set-wallpaper-send-message-show-notification/17908
13. StackOverflow, *Can a 3rd party app access other apps' notifications?* — https://stackoverflow.com/questions/28271854/can-a-3rd-party-app-access-other-apps-notifications
14. StackOverflow, *Swift: Detect and Cancel Another App's Notification* — https://stackoverflow.com/questions/48815547/swift-detect-and-cancel-another-apps-notification
15. StackOverflow, *Reset user's default app brightness in applicationDidEnterBackground* — https://stackoverflow.com/questions/32302108/reset-users-default-app-brightness-in-applicationdidenterbackground
16. StackOverflow, *iOS: set screen brightness whilst app is in background* — https://stackoverflow.com/questions/40861340/ios-set-screen-brightness-whilst-app-is-in-background
17. r/shortcuts, *iOS 26.2 multiple automations for same "App Opened" trigger* — https://www.reddit.com/r/shortcuts/comments/1qqa58t/ios_262_multiple_automations_for_same_app_opened
18. r/shortcuts, *How to get around new timeout limit?* — https://www.reddit.com/r/shortcuts/comments/1v89u4c/how_to_get_around_new_timeout_limit/
19. r/shortcuts, *iOS27 is a huge step forward* (E: 스니펫만) — https://www.reddit.com/r/shortcuts/comments/1u3fyg0/ios27_is_a_huge_step_forward_for_shortcuts_and/
20. lodefinance, *iOS 27 Automations Not Working?* (E: 스니펫만) — https://lodefinance.com/journal/ios-27-automations-not-running
21. Expo, *Brightness* — https://docs.expo.dev/versions/latest/sdk/brightness/
22. react-native-brightness-manager — https://github.com/ajayrajtiwari/react-native-brightness-manager
23. capacitor-community/screen-brightness — https://github.com/capacitor-community/screen-brightness
24. michalkonturek/ScreenBrightness — https://github.com/michalkonturek/ScreenBrightness
25. Gray & Cheriton, SOSP '89 — https://doi.org/10.1145/74850.74870
26. r/shortcuts, *consensus on default Shortcut queuing* — https://www.reddit.com/r/shortcuts/comments/18499uo/so_whats_the_consensus_on_default_shortcut_queuing/

## 12. 확인하지 못한 것

- `VCVoiceShortcutsErrorDomain 6008`의 정의, `timeout=1`의 단위. 공개 문서·포럼·버그리포트에서 0건(검색 2곳).
- 알림 자동화가 잠금 상태에서 `Allow Running When Locked` 없이 실행되는지. Apple 자동 실행 목록에 Notification 항목이 없는데 현장에서는 동작한다는 보고가 우세 — 기기 확인 필요.
- `Skip Runs Within Minutes`의 기본값과 알림 트리거에 적용되는지.
- 앱이 백그라운드에서 직접 `UIScreen.main.brightness`를 쓸 때 착지하는지(이 앱 기준). 문서·커뮤니티 모두 상충.
- 로컬 알림 예약 시각 대비 실제 배달 지연의 분포(iOS 27.2, 12 Pro).
- iOS 27.2에서 트리거 팬아웃이 실제로 드롭을 줄이는지. 공개 근거는 반대 방향(iOS 26.2 보고)뿐.
- `Notification.Date`가 push 수신 시각인지 Shortcuts 전달 시각인지.

## 13. 이 보고서가 주장하지 않는 것

- 6008의 원인이나 `timeout=1`의 의미를 확정하지 않는다.
- 백그라운드 밝기 쓰기가 가능/불가능하다고 단정하지 않는다(E1로만 판정).
- 7초 복구가 정확히 달성된다고 주장하지 않는다. 목표는 **오차를 설명 가능한 성분으로 분해**하는 것이다.
- 논문이 OS 권한을 우회한다고 주장하지 않는다. 리스 이론은 설계 규율만 준다.

---

# 14. 후속 조사 (2026-11-05 추가): 전용 C 타이머 하이브리드 평가

§5-D5의 "Wait 기각" 결론은 **동일 워크플로 안에서의 Wait**에 한정해야 한다. 아래는 B와 C를 서로 다른 워크플로로 분리한 전용 C 타이머 안을 별도로 평가한 결과다. 앞 절의 결론을 뒤집는 것이 아니라, 적용 범위를 좁혀 다시 판정한 것이다.

## 14.1 검토 대상 구조

```text
[Instagram 알림] → B (대상 앱 트리거 전용 워크플로)
                    ├─ 리스 판단/기록 (앱 Intent)
                    ├─ 즉시 반환 (점유 없음)
                    └─ 조용한 즉시 wake 알림 발행  ← C를 deadline이 아니라 "지금" 깨움

[즉시 wake]     → C (MolReel 알림 트리거 전용 워크플로, B와 다른 워크플로)
                    ├─ 최신 리스 보유 (deadline까지 hold)
                    ├─ hold 반환 → 새 Get Brightness → 최종 deadline 가드 → Set Brightness
                    └─ (실패 대비) deadline 예약 조용한 알림 = 폴백
```

현재 생성기 기준 B와 C는 이미 별개 파일이다(`ReelDim-C-Banner`는 `_notification_trigger(uid, [MOLREEL])`만 구독). 즉 **"C가 B와 같은 워크플로"라는 전제는 현재 그래프에서 이미 해소**되어 있고, 남은 질문은 "다른 워크플로의 보유가 새 B 실행을 막는가" 하나다.

## 14.2 동시 실행 근거 — 이 안의 성립 조건

| 근거 | 등급 | 인용 |
|---|---|---|
| r/shortcuts 팁 글(URL 스킴 vs Run Shortcut) | **E**(스니펫만, 2022년경 iOS 16 시절 보고) | "When you manually run a shortcut in the Shortcuts app, it runs on a special process. Let's call it the app process. You cannot have more than one app process at a time." / "When you run a shortcut from elsewhere, such as an automation, home screen, widget, it runs on a background process. **Multiple background processes can run at the same time. I have tried up to 10.**" |
| 같은 글, 동시성의 불안정성 | E | "In short, you can make multiple shortcuts run at the same time but **about half of them will stop early**, and which ones survive depends on where you run the first shortcut." |
| MacStories MultiButton | C | "you cannot press the Action button a second time while the first shortcut is still running… On iOS, Shortcuts doesn't support running two shortcuts **from the Action button** at the same time." — **호출 표면이 액션 버튼일 때의 제약**. 자동화 백그라운드 실행과 같은 계층이 아니다 |
| r/shortcuts 큐 논의 | D | "background shortcuts definitely queue - around 4 before Shortcuts starts to ignore the listener (a Personal Automation)" — 다만 작성자 본인이 "do actually run in parallel - does anyone know?"라고 되묻는다. **병렬 여부는 이 글에서 확정되지 않음** |
| r/shortcuts(통화 감지) | D | 위젯에서 실행하면 "prevents blocking you from running other shortcuts in the Shortcuts app or other widgets" — **앱 내 실행만 막고, 백그라운드/위젯 실행은 막지 않는다**는 방향 |
| Run Shortcut 액션 | A(Apple) | "The Run Shortcut action allows you to run one shortcut inside of another." — 호출된 쪽이 끝날 때까지 호출자가 대기한다(r/shortcuts 요약: "A pauses while B runs"). **C를 B 안에서 Run Shortcut으로 부르면 그 즉시 직렬화된다.** 전용 트리거로 띄우는 것과 다르다 |

**종합 판정:** "자동화가 띄운 실행은 별도 background process이며 동시에 돌 수 있다"는 방향의 근거가 3건(등급 C~E)이고, 반대(전역 직렬)를 직접 뒷받침하는 근거는 없다. 다만 **동시성이 보장이 아니라 "관측된 적 있음"** 수준이고, "절반은 일찍 죽는다"는 보고가 같은 글에 있으므로 **보유 중인 C가 살아남는다는 보장도 없다.** iOS 27.2 / 12 Pro 검증은 없음 → **E9로 직접 측정해야 하는 항목**.

## 14.3 10월 30일 간섭의 재해석 — 같은 워크플로였다

저장소 자체 기록이 이를 뒷받침한다.

- `reports/root-cause-analysis-2026-10-30/ANALYSIS.ko.md` F4: "각 앱 알림 자동화가 대상 앱과 MolReel 알림을 함께 구독한다(`generate_target_shortcuts.py:80–84`)."
- 같은 절: "`classifyRun()` 이후 `waitForExit()`가 같은 자동화 실행을 수 초 붙잡는 구조도 남아 있다. 대화에서 관측된 **동일 자동화 직렬 실행**과 결합하면 이때 새 배너 처리가 밀릴 가능성이 있다."
- 2026-11-05 보고서: B1의 `SettleBrightness`가 19:08:23.499→30.169까지 점유, B2는 31.090에야 시작(8.072초 지연).

즉 그때의 "대기는 다음 실행을 막았다"는 **한 워크플로가 두 알림 소스(대상 앱 + MolReel)로 재진입한 사례**다. MolReel 알림이 같은 워크플로를 다시 깨웠고, 그 실행이 앞 실행의 점유 뒤에 줄을 섰다. **다른 워크플로가 차단됐다는 증거는 아니다.** 따라서 "Wait는 항상 다음 실행을 막는다"를 일반 규칙으로 유지할 근거는 없고, "**같은 워크플로 안에서는 막는다**"로 좁혀야 한다. 이 구분이 전용 C 타이머 안의 존재 이유다.

## 14.4 이 안의 실제 위험 — 4개

### 위험 1. 즉시 wake가 6008 창에 가장 노출된다

B 반환(≈T) → 즉시 알림 발행 → 배달 → C 트리거 → C 시작. 이 간격이 대략 0.1~1.2초면, 12 Pro에서 관측된 "약 1초 간격 트리거에서 5건 중 1건 거부" 구간에 정확히 들어간다.

- 완화: wake를 `UNTimeIntervalNotificationTrigger(0.3~0.5)`로 살짝 늦춰 첫 1초 창을 비켜 간다. **이것은 제한 회피가 아니라 같은 앱의 두 실행을 서로 다른 시점으로 분리하는 것**이다(트리거 총량은 늘지 않는다).
- 성질: wake가 드롭되면 deadline 폴백이 그대로 동작하므로 **퇴화는 안전한 쪽(현재 동작)으로 떨어진다.** 즉 이 안은 가산적(additive)이다. 대신 이득도 같이 사라지므로 **wake 배달률을 측정하지 않으면 "개선"이라 부를 수 없다**(E10).

### 위험 2. Wait 정밀도 — 단일 Wait 금지

- B(글루바이트 실측 팁): "Shortcut execution becomes slow if the screen is off for more than 10 seconds and the device is not connected to power. **'Wait 1' can take up to 5 minutes**, for example."
- B: "Shortcuts do not slow down when the device is locked if it's **charging over cable**."
- D(오디오 워크어라운드 글): "if you play the empty audio with one second length for 100 times, the actual time may be **130-150 seconds**." → 요청 시간의 30~50% 초과가 실제로 보고된다.

따라서 `Wait 7` 한 번은 그대로 9~10.5초가 될 수 있고, 그것은 지금의 9.1초 문제를 위치만 옮겨 재현한다. **반드시 짧은 루프 + deadline 재확인**이어야 한다.

```text
Repeat (상한 N회)
  Wait 0.25
  If (지금 ≥ deadline) → Exit Loop
End Repeat
```

주의: 위 조건은 "화면이 켜져 있는 7초"에서는 대체로 성립하지만, 배너가 뜬 채 화면이 꺼지는 경우(자동 잠금 30초 이전이라도 사용자가 전원 버튼을 누르는 경우)에는 성립하지 않는다. 이 조건은 실험 E11에서 상태별로 분리해야 한다.

### 위험 3. 읽기 위치 — 제안안에서 가장 약한 고리

제안은 "hold 반환 **후** 새 Get Brightness → 가드 → 쓰기"다. 그런데 그 읽기가 바로 rate-limit 대상 액션이고, 자체 코드 주석이 그 지연을 1·2·4·8·16·30초로 기록하고 있다. **deadline 직전에 가변 지연 액션을 두는 것은 복구 경로에 지터를 다시 넣는 일**이다.

권장 순서(택1):
1. **읽기 제거**(§5-D2). 복구는 "내가 쓴 값 vs 지금 값" 비교가 목적이므로, 엔진이 이미 아는 쓰기 레벨을 기준으로 가드하고 되읽기는 사후 확인용으로만.
2. 읽기를 **C 시작 시점**(rate limiter가 신선할 때)으로 이동하고, deadline에는 앱측 가드(빠름) + 쓰기만.

어느 쪽이든 deadline 경로에는 **앱 호출 + 쓰기**만 남겨야 한다.

### 위험 4. 가드는 웨이크 시점 스냅샷이 아니라 deadline 시점 재조회여야 한다

C가 보유하는 동안 사용자가 배너를 탭해 Instagram으로 들어가면 앱 진입 자동화가 리스를 소비한다(§5 F1의 `promoteNotificationSession`). C가 웨이크 때 읽은 deadline을 그대로 믿으면, 사용자가 앱 안에 있는데 복구를 써 버린다. **deadline 시점에 SQLite에서 최신 상태를 다시 읽고, 창이 소비/연장됐으면 쓰지 않고 반환**해야 한다. 이 가드가 없으면 이 안은 F1 회귀를 만든다.

## 14.5 판정

**조건부 채택.** 우선순위는 다음과 같다.

1. **E1(앱이 백그라운드에서 직접 밝기 쓰기)이 통과하면 이 안은 불필요하다.** 앱이 `beginBackgroundTask`로 스스로 보유·기록하면 Shortcuts 실행기 자체를 임계 경로에서 뺄 수 있다(§5-D4). C 홀드는 그게 안 될 때의 차선책이다.
2. E1이 실패하고 **E9(동시성)가 통과**하면, 전용 C 타이머는 현재 구조보다 낫다. 복구 경로에서 알림 배달 지연 + 트리거 기동 지연(합계 약 1.2초)이 사라지기 때문이다.
3. E9가 실패(보유 중 C가 B를 막음)하면 이 안은 **기각**이고, 현행(deadline 예약 알림)이 최선으로 남는다.

비용 회계: 이벤트당 실행 수가 1(B) → 2(B + C wake)로 늘고, 폴백까지 쓰면 3이 된다. 6008이 트리거별인지 전역인지 아직 모르므로(§4), **실행 수 증가가 곧 위험 증가**라고 단정할 수는 없지만, 늘어난 만큼 E10에서 드롭률을 봐야 한다.

## 14.6 추가 실험

| # | 목적 | 절차 | 판정 지표 | 예상 |
|---|---|---|---|---|
| E9 | **동시성 확정** (이 안의 생사) | C가 7초 보유 중, 1초 뒤 두 번째 Instagram 알림 발생. 10회 | C 보유 구간 안에 두 번째 `MolReelTrace begin`이 찍히는가. 찍히면 동시 실행, 안 찍히면 직렬 | 40분 |
| E10 | 즉시 wake 배달률 | 버스트 5연속 × 4회. `bannerEnd fireIn`(예약) / `deliveredNotifications().date`(배달) / C begin(기동) 3단 기록 | wake 예약 대비 C 시작 비율, 6008 동반 여부 | 40분 |
| E11 | Wait 정밀도 | 7초 홀드 20회 × 3조건(화면 켜짐 / 화면 꺼짐+배터리 / 화면 꺼짐+유선충전) | 실제 경과 − 요청값 분포 | 50분 |
| E12 | 읽기 위치 A/B | (a) hold 후 읽기 (b) C 시작 시 읽기 (c) 읽기 없음 | 마지막push→쓰기 p50/p95, 쓰기 후 되읽기 불일치율 | 60분 |

E9의 판정은 로그 하나로 끝난다: 두 번째 B의 `begin` 타임스탬프가 C의 hold 구간(첫 wake 시작 ~ deadline) 안에 있는지. 있으면 동시 실행 확정.

## 14.7 이 안이 바꾸지 않는 것

- 배너가 실제로 사라지는 시각은 여전히 관측 불가(§6.2). deadline은 끝까지 추정치다.
- 6008 자체는 해소되지 않는다. 이 안은 "누락되어도 결과가 같게" 만드는 쪽에 가깝다.
- 잠금/화면 꺼짐 시 Apple 문서상 밝기 복원 정책은 그대로 적용된다.
- 폴백 알림은 계속 필요하다. 보유 중인 C가 메모리 압박으로 사라질 수 있다는 보고가 있다: "iOS may decide to purge the Shortcuts app from memory"(idownloadblog, D).

## 14.8 추가 출처

27. r/shortcuts, *How the shortcuts://run-shortcut URL scheme [differs from Run Shortcut]* — https://www.reddit.com/r/shortcuts/comments/y31gix/ios_tip_how_the_shortcutsrunshortcut_url_scheme (E: 스니펫만)
28. Automators Talk(gluebyte), *Running shortcuts consistently for a long time* — https://talk.automators.fm/t/tip-running-shortcuts-consistently-for-a-long-time/19013 (B: 실측 팁, 원문 열람)
29. MacStories, *MultiButton* — https://www.macstories.net/ios/introducing-multibutton-assign-two-shortcuts-to-the-same-action-button-press-on-iphone-15-pro/ (C)
30. r/shortcuts, *simple workaround to pause/wait/delay* — https://www.reddit.com/r/shortcuts/comments/r45g7k/ (E: 스니펫만. "During the running of the 'long shortcut', other shortcuts from the automation will works well." + "when you run a 5 minutes shortcut with playing empty audio in the automation, the shortcuts will still be killed after 2-3 minutes.")
31. r/shortcuts, *shortcut based automation to detect incoming calls* — https://www.reddit.com/r/shortcuts/comments/1f350dn/ (D: 위젯 실행이 다른 단축어를 막지 않는다는 서술)
32. iDownloadblog, *How to schedule iOS shortcuts to run in the background* — https://www.idownloadblog.com/2019/05/27/how-to-schedule-shortcuts (D: 메모리 압박 시 purge)
33. Apple, *Use Repeat actions* — https://support.apple.com/guide/shortcuts/use-repeat-actions-apdc11deb2c1/ios (A: 루프 구성 근거)

## 14.9 14절의 증거 등급 요약

| 주장 | 등급 | 비고 |
|---|---|---|
| 자동화 실행은 별도 background process이며 여러 개 동시 실행 가능 | E | 2022년 보고, iOS 27.2 미검증. E9로 확정 필요 |
| 동시 실행 시 절반가량이 조기 종료 | E | 같은 글. "보유가 살아남는다"는 보장 없음 |
| 같은 워크플로는 직렬화된다 | **B**(자체 기기 로그 8.072초 지연 + F4 코드 확인) | 이번 재해석의 핵심 |
| 다른 워크플로가 차단된다 | **근거 없음** | 반증도 없음. 미측정 |
| Wait는 전원/화면 상태에 따라 크게 초과 | B | 글루바이트 실측 팁(원문 열람) |
| 자동화 실행 상한 4분(인라인 액션 기준) | B | 같은 글. 7초 홀드에는 무관, 루프 연장 시 주의 |

---

# 15. 정정 및 추가 검증 (2026-11-05, 2차 후속)

## 15.0 요약

1. **NotiKeep 원문 전문을 읽었다.** 표는 정확히 7행이고, Date 행은 "When the notification arrived."다. **본문에 스크린샷은 0장**(`article img` 2개는 사이트 아이콘과 App Store 배지), `.shortcut` 배포 링크도 없다. 즉 이 문서는 저자 관측 기반(C등급)이며, 속성 픽커의 실제 표기를 그림으로 증명하지 않는다.
2. **`Notification.Date`의 정체를 시스템 데이터로 좁혔다.** Shortcuts의 Notification 변수는 `com.apple.usernotificationsd.UserNotificationEntity`이고, 그 안의 `date` 속성은 표시명 **"Notification date"**, 타입 `WFDateContentItem`, **optional: true**다. Apple의 `UNNotification.date` 정의는 "**The delivery date of the notification.**" — 실행 시각이 아니라 배달(도착) 시각이다.
3. **직전 제안 2건을 철회한다.** "C 대기 전으로 읽기 이동"과 "읽기 제거"는 사용자가 대기 중 바꾼 밝기를 덮어쓸 수 있으므로 **거부**한다. 저장소가 이미 같은 규칙을 코드 주석으로 못박고 있다.
4. **6008의 `timeout=1`은 단위 미상의 기기 로그**로만 표기한다. 문서화된 1초 규칙이 아니다.

## 15.1 NotiKeep 문서 정독 결과 (등급 C)

열람: Aside 기존 브라우저로 `https://notikeep.app/en/ios-27-notification-automation/` (문서 갱신일 2026-10-24). 표는 DOM에서 그대로 추출했다.

| Property | What it contains |
|---|---|
| Title | In chats, the sender's name. |
| Subtitle | In WhatsApp groups, the group name. |
| Body | The message text, as plain text. Bold and italics don't come through. |
| **Date** | **When the notification arrived.** |
| App | The source app. In our tests, the name was empty for third-party apps. Use App › Bundle Identifier (for example, net.whatsapp.WhatsApp) and App › Icon, which come through correctly. |
| Sender and Recipients | Name and contact (phone number or email), without a photo. |
| Associated Content | Items the source app itself publishes to Shortcuts. They aren't attachments, and WhatsApp doesn't publish any. |

추가로 문서가 명시하는 것:
- "map each one to the property with the same name: Title, Subtitle, Body, and **Date**."
- "The trigger only receives the notification's identifier and looks up the rest in a system record that has no image field."
- 편집 메시지: "An edited message arrives as a new notification with the full text and **the edit date**".

**한계 3개**
- **스크린샷 없음.** 본문 이미지는 2개뿐이고 둘 다 `icon-192.webp` / `app-store-badge-en.svg`. 속성 픽커 화면을 보여주는 그림이 없다. 따라서 "픽커에 'Date'로 보인다"는 이 문서로 증명되지 않는다(저자의 'Date'는 자기 앱 필드 이름과 같은 표기를 쓴 것일 수 있다).
- **네이티브 export 없음.** 페이지 내 `.shortcut`/iCloud 배포 링크는 없고, Apple 지원 문서와 자사 가이드로만 연결된다.
- **1차 문서 아님.** Apple 문서가 아니라 WhatsApp 실측에 기반한 벤더 서술이다.

## 15.2 `Notification.Date`의 실제 정체

### 15.2.1 변수 뒤의 시스템 타입

Shortcuts 엔티티 카탈로그(WorkflowKit `+allProperties`, macOS 27 추출물)에 알림 엔티티가 그대로 있다.

```text
com.apple.usernotificationsd.UserNotificationEntity   ("User Notification Type", app: usernotificationsd)
  application             → "Application"                             WFAppContentItem
  title                   → "Title"                                   WFStringContentItem  (optional)
  subtitle                → "Notification sub-title"                  WFStringContentItem  (optional)
  body                    → "Notification body"                       WFStringContentItem  (optional)
  date                    → "Notification date"                       WFDateContentItem    (optional)  ← 이것
  summary                 → "Notification summary"                    WFStringContentItem  (optional)
  threadIdentifier        → "Notification thread identifier"          WFStringContentItem  (optional)
  threadSummary           → "Notification thread summary"             WFStringContentItem  (optional)
  sender                  → "Notification sender"                     WFContactContentItem (optional)
  recipients              → "Notification recipients"                 WFContactContentItem[]
  interruptionLevel       → "Interruption level of the notification"   enum UserNotificationEntityInterruptionLevel
  priorityStatus          → "Notification Priority status"             enum UserNotificationEntityPriorityStatus
  sourceFeed              → "Source of the notification"               enum UserNotificationEntitySourceFeed
  isDirectMessage         → "Is direct communication"                 WFBooleanContentItem
  isPreviewRestricted     → "Notification is preview restricted"       WFBooleanContentItem
  containsOneTimePasscode → "Notification contains one-time passcode"  WFBooleanContentItem
```

NotiKeep의 7개 항목(Title/Subtitle/Body/Date/App/Sender·Recipients)이 이 타입과 1:1로 대응한다. **이 엔티티가 그 변수의 실체라는 것은 강한 추정이며, Apple이 문서로 명시한 것은 아니다**(등급 B).

부수적으로 쓸 만한 것이 있다: `interruptionLevel`, `sourceFeed`, `isPreviewRestricted`. C가 자기 조용한 알림을 받았을 때 **그 알림이 어떤 피드/중단 수준으로 배달됐는지** 단축어 쪽에서 읽을 수 있다는 뜻이다. §3-D3의 "조용한 배달 지연" 가설을 앱 코드 수정 없이 그래프에서 분리 측정할 수 있는 경로다. (해당 enum의 케이스 이름은 이 데이터셋에 없어 값 목록은 미확인.)

### 15.2.2 도착 시각인가, 실행 시각인가

- Apple `UNNotification.date`: "The delivery date of the notification." / Discussion: "The system displays this date to the user in Notification Center."
- NotiKeep: "When the notification arrived."

→ **실행 시각이 아니라 배달 시각**이다. 최소한 "값 자체는 실행 시점과 무관"이라는 결론은 두 출처가 일치한다. 따라서 `BeginBrightnessIntent`에 이 값을 넘기면 §5-D1(절대 deadline)이 의도대로 동작한다.

**남는 위험 2개(폰에서만 판정 가능)**
1. **배달 시각 vs 배너 등장 시각.** 배달과 배너 렌더 사이 간격만큼 deadline이 이르다. 관측된 "push 수신 → B begin 1.2~1.4초"와 "push 수신 → 배너 표시"는 다른 사건이다.
2. **갱신 알림의 date.** NotiKeep은 편집 메시지가 "the edit date"를 달고 새 알림처럼 온다고 적었다. 즉 `date`는 **그 배달의 시각이 아니라 알림 내용의 시각**일 수 있다. Instagram이 같은 스레드 알림을 갱신·재게시하면 `date`가 배너 등장보다 **이르게** 나올 수 있고, 그러면 deadline이 앞당겨져 **배너가 떠 있는데 복구(플래시)** 된다. 이 위험이 실재하는지가 V1의 핵심 질문이다.

### 15.2.3 생성기에서 쓸 정확한 인코딩

`.shortcut` 포맷 문서(WorkflowKit serializer로 macOS 27 검증) 기준:

> "or a property aggrandizement to read a field of it: `{"Type": "WFPropertyVariableAggrandizement", "PropertyName": "body"}` … **For an App Intents entity, `PropertyName` is the property's identifier** … The editor also writes the property's `PropertyUserInfo` (`… {"WFLinkEntityContentPropertyUserInfoPropertyIdentifier": "body"}` for an entity); the engine resolves by `PropertyName` alone."

따라서 알림 날짜 참조는 다음 형태다.

```json
{ "Type": "WFPropertyVariableAggrandizement", "PropertyName": "date",
  "PropertyUserInfo": { "WFLinkEntityContentPropertyUserInfoPropertyIdentifier": "date" } }
```

- **identifier는 `date`**(소문자)다. 표시명 "Notification date"가 아니다.
- `PropertyUserInfo`는 편집기가 덧붙이는 것이고 엔진은 `PropertyName`만으로 해석한다(문서 명시). 생성기에서 생략 가능하나 실제 export와 형태를 맞추려면 넣는 편이 안전하다.

**주의 — 이름공간이 두 개다.** 네이티브 export(저장소 `shortcuts/seeds/instagram-notification.wflow`)의 트리거 필터는 **짧은 표기**를 쓴다.

```xml
<key>WFTriggerIdentifier</key><string>WFNotificationTrigger</string>
<key>WFTriggerSerializedParameters</key><dict>
  <key>Conditions</key><dict><key>Value</key><dict>
    <key>WFActionParameterFilterPrefix</key><integer>1</integer>
    <key>WFActionParameterFilterTemplates</key><array><dict>
      <key>Operator</key><integer>0</integer>
      <key>Property</key><string>Body</string>       <!-- 필터 쪽 표기 -->
```

즉 **필터 predicate는 `Body`/`Title`/`Subtitle`, 엔티티 속성 참조는 `date`/`subtitle`/`body`** 다. 둘을 섞으면 필터는 붙지만 값 참조가 빈다. (참고: 이 seed는 `SelectedApps`가 단일 dict이고, 생성기는 이를 배열로 바꿔 쓴다.)

### 15.2.4 `optional: true`의 실무 의미

`date`는 optional이므로 런타임에 nil일 수 있다. `startedAt: Date?`가 nil로 오면 현재 코드는 `shownAgo = 0`으로 떨어져 **"지금부터 7초"** 가 된다(§3-A4 문제로 회귀). nil을 "정보 없음"으로 구분해 기록하고, 폴백 시 도착 시각을 쓰지 못했다는 사실을 로그에 남겨야 한다. nil 발생률 자체가 V2의 측정 대상이다.

## 15.3 직전 제안 철회 (명시)

| 이전 제안 | 위치 | 판정 | 이유 |
|---|---|---|---|
| "C 그래프에서 밝기 읽기 제거" | §5-D2, §14.4 위험 3-(1) | **철회 · 거부** | 대기 후 신선한 읽기가 없으면, 대기 중 사용자가 바꾼 밝기를 복구가 덮어쓴다 |
| "읽기를 C 대기 **전**으로 이동" | §14.4 위험 3-(2) | **철회 · 거부** | 같은 이유. 대기 전 값은 대기 구간의 사용자 변경을 반영하지 못한다 |
| "읽기 지연을 관측해 deadline에 여유를 둔다" | §14.4 대안 | 유지 | 읽기 **위치**를 건드리지 않고 지연만 보정하므로 안전 |

근거는 저장소 자신의 규칙이다.

`tools/generate_target_shortcuts.py:167`

```python
# Read after C's wait, not before it: a user change during the wait must never be overwritten.
```

`AutomationIntents.swift:471` (`WaitForBannerRestoreIntent` 문서 주석)

```swift
/// Only C waits. Its next action reads the real brightness afresh before deciding whether to restore.
```

**재검토 조건은 하나뿐이다**: "대기 이후의 신선한 읽기"를 독립적이고 신뢰 가능한 경로로 확보했을 때. 예를 들어 앱이 백그라운드에서 실제 값을 신뢰성 있게 읽을 수 있음이 E1/E7로 증명되면 Shortcuts 액션 읽기를 빼도 사용자 변경을 보존할 수 있다. **그 증명이 없으면 읽기는 대기 뒤에 그대로 남아야 한다.**

## 15.4 6008 표기 정정

- `VCVoiceShortcutsErrorDomain Code=6008` + `"Not running trigger ... due to rate-limiting with timeout=1 and root cause: timing (no actual failures)"`는 **기기 syslog 원문**이다. `timeout=1`의 단위(초/회/큐 슬롯)는 **미상**이며, 이 코드를 설명하는 공개 자료는 Apple 문서·포럼·버그리포트에서 0건(검색 2곳, §4).
- 따라서 §14.4 위험 1의 "약 1초 간격 트리거에서 5건 중 1건 거부"는 다음처럼 한정한다: **"12 Pro 로그에서 기기 push 간격 0.929~1.0초 구간에 5건 중 1건이 6008로 실행되지 않았다"**. 이것은 그 표본의 관측이지 1초 규칙의 확립이 아니다.
- 같은 이유로 "1초 창을 비켜 간다"는 완화책도 **관측 기반 추정**으로만 표기한다. wake를 0.3~0.5초 늦추는 것은 그 추정 위에서만 정당화된다.

## 15.5 현재 트리 상태 반영 (14절 전제 수정)

14절을 쓸 때와 달리 작업 트리의 C는 **이미 앱 내 대기 구조**다. `tools/generate_target_shortcuts.py:161-172`

```text
WaitForBannerRestoreIntent → 조건(복구 시각 ≥ 0) → 새 밝기 읽기 → EndBannerBrightnessIntent → 조건
```

- 대기는 Shortcuts `Wait` 액션이 아니라 **앱 인텐트 내부 대기**(`BannerEndTimer.waitForLatestDeadline`)다. 따라서 §14.4 위험 2에서 인용한 "Wait 1이 최대 5분" 문제는 **직접 적용되지 않는다**(그건 Shortcuts Wait 액션의 관측). 다만 앱이 서스펜드되면 `Task.sleep` 정확도도 달라지므로 E11은 "앱 내 대기" 기준으로 다시 정의해야 한다.
- 14.1의 "제안 구조"는 이제 **현재 구조 설명**으로 읽어야 한다. 남은 미결은 두 개다: ①보유 중인 C가 새 B 실행을 막는가(E9), ②즉시 wake가 6008 구간에서 살아남는가(E10).
- 14.5의 판정 순서는 그대로 유효하다. E1(앱 백그라운드 쓰기)이 통과하면 C 홀드는 불필요해지고, E9가 실패하면 현재의 대기 구조가 오히려 위험해진다.

## 15.6 폰에서 할 최소 검증 3개 (계측만)

| # | 무엇을 | 어떻게 | 판정 |
|---|---|---|---|
| V1 | `Notification.Date`가 배너 등장 시각과 같은가 | ①일반 DM 1건 ②같은 스레드 연속 2건 ③1분 뒤 재알림 — 각 10회. `Notification.Date`(인텐트 파라미터로 기록) vs syslog push 수신 vs `begin` 시각을 나란히 | `Date`가 push 수신보다 **이르면** 갱신 알림 위험 확정 → deadline 앞당김 금지, `min(Date, begin − 측정지연)` 같은 보수 규칙 필요 |
| V2 | `Date`가 nil인 경우가 있는가 | `startedAt`이 nil로 들어온 횟수 기록(이미 `shownAgo=0` 분기 존재) | nil률 > 0이면 "절대 deadline" 설계에 폴백 명시 필요 |
| V3 | C 보유가 B를 막는가 | C가 대기 중일 때 1초 뒤 두 번째 Instagram 알림 | C 대기 구간 안에 두 번째 `MolReelTrace begin`이 찍히면 동시 실행, 안 찍히면 직렬 |

V1이 이번 라운드에서 가장 값어치 있는 한 건이다. §5-D1(도착 시각 기준 deadline)이 성립하는지 자체가 여기에 달려 있고, 결과에 따라 "9.1초 → 7.9초" 예측이 유지되거나 폐기된다.

## 15.7 15절 증거 등급

| 주장 | 등급 | 근거 |
|---|---|---|
| NotiKeep: Date = "When the notification arrived", 스크린샷 없음 | C | 원문·DOM 직접 열람 |
| Notification 변수 = `UserNotificationEntity` | B(강한 추정) | WorkflowKit 속성 카탈로그와 NotiKeep 표의 1:1 대응. Apple 문서 명시 아님 |
| `date` 속성 = 표시명 "Notification date", `WFDateContentItem`, optional | B | 동일 카탈로그 |
| `UNNotification.date` = 배달 시각 | A | Apple 문서 원문 |
| 엔티티 속성 참조 = identifier `date` + `WFPropertyVariableAggrandizement` | B | `.shortcut` 포맷 문서(WorkflowKit serializer 검증) |
| 트리거 필터는 `Body`/`Title`/`Subtitle` 표기 | B | 저장소 내 네이티브 export seed |
| `date`가 갱신 알림에서 배너 등장보다 이를 수 있음 | **미검증 가설** | NotiKeep의 "edit date" 서술에서 유도. V1로만 판정 |
| 6008 `timeout=1`의 단위 | **미상** | 기기 로그에만 존재, 공개 자료 0건 |

## 15.8 추가 출처

34. NotiKeep, *iOS 27 Notification Automation* (원문 열람, 스크린샷 0장 확인) — https://notikeep.app/en/ios-27-notification-automation/
35. Apple, *UNNotification.date* — https://developer.apple.com/documentation/usernotifications/unnotification/date ("The delivery date of the notification.")
36. shortcutkit, *The .shortcut file format* (엔티티 속성 인코딩 절) — https://github.com/frontboat/shortcutkit/blob/main/docs/shortcut-file-format.md
37. shortcutkit, `data/apple-entities.json` (WorkflowKit `+allProperties` 추출물) — https://github.com/frontboat/shortcutkit/blob/main/data/apple-entities.json
38. 저장소 네이티브 export — `shortcuts/seeds/instagram-notification.wflow` (`WFNotificationTrigger` / `Conditions` / `Property: "Body"`)
