# 알림 감광 복구 지연 — Apple 공식 자료 조사

- 작성: 2026-11-05
- 대상: MolReel(ReelDim) 1.1.0(10), iPhone 12 Pro, iOS 27.2
- 시나리오: Instagram 알림 → 15% 감광 → (배너 7초 기준) 복구 50%
- 조사 방식: 읽기 전용. 기기 조작·메시지 전송·계정 변경·소스 수정·빌드/설치 없음.
- 근거 등급:
  - **[A]** Apple 문서/샘플 원문 (developer.apple.com JSON API로 받은 현재 문서 본문)
  - **[B]** Apple WWDC 세션 전사(공식 발화)
  - **[C]** Apple Developer Forums의 Apple 엔지니어 답변
  - **[D]** 서드파티(Stack Overflow, Reddit, 블로그) — 보조 증거로만 사용
  - **[X]** 저장소 코드/기존 기기 계측 — 이 저장소에서 직접 확인

---

> **⚠ 정정 (2026-11-05, 사용자 지적 반영):** 이 문서의 초판은 "Instagram 전경 상태에서 감광이 적용됐다"를 **인앱 `UIScreen.brightness` 쓰기의 증거**로 읽었다. **그것은 틀렸다.** `metrics.json`과 기기 로그의 밝기 쓰기는 전부 **Shortcuts 내장 "Set Brightness" 액션**이 수행한 것이고, 인앱 setter는 이 자동화 경로에서 한 번도 실행되지 않았다. 따라서
> - "백그라운드에서 인앱 setter가 동작한다"는 **미검증**이며 **E10**으로만 판정한다.
> - "`foregroundActive` 헬퍼는 **자체 제한**"이라는 결론은 **유지**된다(그것은 코드 사실이다).
> - "setter가 백그라운드에서 유효한가"는 **별개의 미해결 문제**이고, D1 설계의 **선행 조건**이다.
>
> **추가 정정 (같은 날):** 최초 요청의 "2/5 bursts no flash"는 **2건 버스트와 5건 버스트 테스트에서 플래시가 없었다**는 뜻이었고, "5회 중 2회 성공"이 아니다. 초판이 이를 성공률로 잘못 읽어 §5와 E9에 **있지도 않은 모순**을 만들었다. 해당 행은 1차 자료 그대로(4케이스 모두 무플래시, 5건 버스트에서 push 5 → B 4회, 1회는 `6008`)로 교체했고 **E9는 삭제**했다.

## 1. 질문별 답 (요약)

| # | 질문 | 답 | 근거 | 강도 |
|---|---|---|---|---|
| 1 | `beginBackgroundTask`로 AppIntent 반환 뒤 복구 타이머를 살릴 수 있나 | **공식 보장 없음.** 호출 자체는 어디서든 가능하지만 assertion 부여는 비동기·거부 가능. 문서가 전제하는 상황은 "포그라운드→백그라운드 전환 중 미완료 작업"이다. 백그라운드에서 **론치된** 프로세스에 부여되는지는 문서에 없다 → **측정 항목** | [A] `beginBackgroundTask`, `backgroundTimeRemaining` | 문서=높음 / 백그라운드 론치 사례=**미확인** |
| 2 | 백그라운드 AppIntent에서 `UIScreen.brightness` **쓰기**가 동작하나 | **미검증.** 측정된 감광·복구는 전부 **Shortcuts "Set Brightness"** 액션의 쓰기이고, 인앱 setter는 이 경로에서 쓰이지 않았다. 문서는 "앱을 닫아도 잠글 때까지 유지"라고만 말한다 → **E10으로 판정** | [A] + [X] 정정 | 문서=중간 / 인앱 setter=**미검증** |
| 3 | `foregroundActive` 요구는 Apple 제약인가 자체 헬퍼인가 | **자체 헬퍼.** `ios/App/ReelDim/UI/AppModel.swift:353-357`의 `connectedScenes.first(where: activationState == .foregroundActive)` 필터. AppIntent 경로는 이미 `UIScreen.main`(제한 없음)을 쓴다. 단 `UIScreen.main`은 iOS 26 deprecated | [X] + [A] | 높음 |
| 4 | 타이머 실행·밝기 읽기/쓰기·잠금의 공식 제약 | Intent는 **30초**. 백그라운드 앱은 기본 **정지(no CPU)**. 잠금 해제 시 시스템이 **Settings 값으로 복원**. 잠금 중 자동화 실행은 사용자 토글에 달림 | [A] [B] [C] [D] | 높음(단 잠금 토글은 [D]) |
| 5 | `BGContinuedProcessingTask`(iOS 26+) 사용 가능? | **부적합.** "포그라운드에서, 사람의 조작 결과로 제출"해야 한다. 자동 시작은 시스템이 취소 후보로 본다 | [A] [B] | 높음 |
| 6 | `supportedModes` / `LiveActivityIntent` / `perform()` 반환 후 비동기 작업 | `supportedModes`(iOS 26)로 백그라운드 고정 가능. `perform()`이 반환하면 실행 슬롯은 끝난다(반환 후 작업은 보장 없음). 30초 초과가 필요하면 iOS 27 `LongRunningIntent`지만 진행률+Live Activity가 강제된다 | [A] [B] [C] | 높음 |
| 7 | C(별도 자동화)가 제한 구간을 점유해도 B가 독립 실행되나 | **공개 문서 없음.** 저장소 자체 계측은 "B가 7초 점유 → 다음 B가 8.07초 뒤 실행"이라는 직렬화 증거. 다른 단축어끼리 병렬인지는 **미측정** | [X] | 미확인 |
| 8 | 제3자 알림 도착/배너 소멸을 아는 공개 API | **없다.** `UNUserNotificationCenter`는 자기 앱 알림만. 배너 소멸 콜백은 자기 알림에도 없다 | [A] [B] | 높음 |

한 줄 결론: **"7초를 정확히 맞추는 문제"가 아니라 "복구 코드가 실행될 시점을 누가 소유하느냐"의 문제다.** 지금은 Shortcuts 알림 자동화가 소유하고 있고, 그 경로에 고정 비용 ~1.1초 + 알림 전달 ~1.05초가 붙어 2.08–2.25초가 늦다. 앱이 시계를 소유하면 그 2.1초는 사라지지만 **쓰기 단계는 그대로 남는다**(지금 쓰는 주체는 Shortcuts "Set Brightness"이고, 앱이 직접 쓰려면 **E10으로 먼저 증명**해야 한다). 소유권을 얻는 공개 경로는 `beginBackgroundTask`(보장 없음) 또는 `perform()` 안에서의 대기(30초 예산, 단 실행 슬롯 점유) 둘뿐이다.

---

## 2. 현재 구현이 실제로 하는 일 (코드 근거)

> **스냅샷 주의:** 조사 중 `ios/App/ReelDim/Intents/AutomationIntents.swift`가 **19:41에 다른 작업자에 의해 수정**되었다(555행 → 605행). 아래 행 번호는 **19:44 기준**이며, 6절·9.0절은 그 수정으로 들어온 "C가 기다리는" 하이브리드(`BANNER_WAIT_V1`)를 반영한다. 이 문서는 그 변경을 평가만 하고 수정하지 않았다.

| 위치 | 동작 | 의미 |
|---|---|---|
| `ios/App/ReelDim/Intents/AutomationIntents.swift:29` | `screenBrightness()` = `Double(UIScreen.main.brightness)` | Intent 경로는 **포그라운드 제한 없음**. iOS 26부터 `UIScreen.main` deprecated |
| `AutomationIntents.swift:326` | B 진입 시 `currentBrightness` 파라미터가 있으면 그 값, 없으면 `screenBrightness()` | 실측상 Shortcuts 값을 쓰는 이유가 "백그라운드 읽기가 낡음" |
| `AutomationIntents.swift:288-407` (`HandleConfiguredAppIntent.run`) | 알림 이벤트 → `beginNotificationWindow`(:390) → `BannerEndTimer.schedule` 후 즉시 반환 | B는 **여전히 슬롯을 잡지 않는다** |
| `AutomationIntents.swift:396-400` | `wakeEarly: runs[BannerEndTimer.hybridRunKey] != nil` | 하이브리드 그래프가 설치된 경우에만 조기 기상 알림을 무장 |
| `AutomationIntents.swift:539-605` (`BannerEndTimer`) | `identifier`(마감 알림) + `wakeIdentifier`(1초 뒤 기상 알림), `interruptionLevel = .passive` | 복구 트리거가 **2종** |
| `AutomationIntents.swift:575-592` (`waitForLatestDeadline`) | 최대 12초, 100ms 이하 슬립으로 최신 deadline까지 **C 안에서 대기** | 정밀도를 위해 **실행 슬롯을 점유**하는 쪽으로 이동 |
| `AutomationIntents.swift:480-489` (`WaitForBannerRestoreIntent`) | C 1단계: 기다린 뒤 0/-1 반환, 다음 단계가 밝기를 새로 읽음 | "기다림"과 "읽기"를 분리 |
| `AutomationIntents.swift:410-437` (`HandleBannerEndIntent.run`) | deadline 전이면 재예약 후 종료, 지났으면 복구 | **구형 그래프 호환 경로**로 남음 |
| `ios/App/ReelDim/UI/AppModel.swift:353-368` (`ScreenBrightness`) | `foregroundActive` scene만 사용, `set()`은 `RunLoop.main.run`으로 최대 1.5초 폴링 | **UI 경로 한정** 자체 제한 + 바쁜 대기 |
| `ios/App/project.yml` | 앱 타깃만 `Intents/AutomationIntents.swift` 포함, 위젯 확장은 토글 인텐트만 | 자동화 Intent는 **앱 프로세스**에서 실행(확장 아님) → `UIApplication`/`UIBackgroundTask` 사용 가능 |
| `ios/App/Config/ReelDim-Info.plist` | `UIBackgroundModes` 없음 | 오디오/위치 등 상시 백그라운드 모드 미사용(정상) |
| `ios/App/Config/ReelDim.entitlements` | `group.app.reeldim.ios` | 공유 컨테이너 사용 중 |

---

## 3. 1차 자료 원문

### 3.1 AppIntent 실행 시간은 30초

- **[A]** `LongRunningIntent` (iOS 27.0+)
  <https://developer.apple.com/documentation/appintents/longrunningintent>
  > "When a task runs in the background, the system traditionally gives it up to **30 seconds** to finish its task."
  > (Note) "In macOS, the system allows background tasks to run without time limits. In iOS, iPadOS, tvOS, visionOS, and watchOS, the system gives tasks **30 seconds** to run in the background unless you use the methods of this protocol to extend that runtime."

- **[B]** WWDC26 session 345 「Discover new capabilities in the App Intents framework」
  <https://developer.apple.com/videos/play/wwdc2026/345/>
  > "When your intent runs — from Siri, Shortcuts, or any system surface — it only has **30 seconds** to finish."

- **[C]** Apple Developer Forums, Frameworks Engineer(Apple) 답변
  <https://developer.apple.com/forums/thread/832257>
  > "App intents generally have **30 seconds** to run on most Apple platforms (macOS has no fixed time limit). However, **Siri may also enforce its own time limits** on how long it'll wait for an intent's result."

**해석:** 7초 대기는 30초 예산 안이다. 즉 "7초를 기다릴 수 있나"라는 질문의 답은 **예산상 가능**이고, 막는 것은 예산이 아니라 **실행 슬롯 점유(직렬화)**다.

### 3.2 `perform()` 반환 이후의 작업

- **[A]** `AppIntent.perform()` — 반환값으로 후속 동작을 표현하는 문서만 있고, "반환 후 계속 실행"을 보장하는 문구는 없다.
  <https://developer.apple.com/documentation/appintents/appintent/perform()>
  > "Implement this method in your custom type to perform the action in your app. **Return a result or throw error** to indicate the success or failure of the action."

- **[A]** `beginBackgroundTask`의 취지 자체가 "전환 중 미완료 작업"이다(3.3 참조).
- **[A]** `LongRunningIntent.performBackgroundTask`조차 **`perform()` 안에서 감싸는** 형태다.
  > "Use this method to wrap long-running code in your app intent's `perform()` method."

**해석:** 공식적으로 지원되는 "반환 후 실행" 수단은 **없다.** 반환은 실행 슬롯 종료를 뜻하며, 그 뒤 코드의 생존은 프로세스 생존(=정지 여부)에 달렸다.

### 3.3 `beginBackgroundTask`가 보장하는 것 / 보장하지 않는 것

- **[A]** <https://developer.apple.com/documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:)>
  > "Call this method **as early as possible before starting your task, preferably before your app actually enters the background.** The method requests the task assertion for your app **asynchronously**. If you call this method shortly before your app is due to be suspended, there's a chance that the system might suspend your app before that task assertion is granted."
  > "**If the system is unable to grant the task assertion, it calls your expiration handler.**"
  > "Apps running background tasks have a **finite amount of time** in which to run them."
  > "**You can call this method at any point in your app's execution.** You may also call this method multiple times to mark the beginning of several background tasks that run in parallel."
  > "To extend the execution time of an **app extension**, use the `ProcessInfo.performExpiringActivity(withReason:using:)` method … instead."

- **[A]** `backgroundTimeRemaining`
  <https://developer.apple.com/documentation/uikit/uiapplication/backgroundtimeremaining>
  > "The value is valid only after the app enters the background and has **started at least one task using `beginBackgroundTask(expirationHandler:)` in the foreground.**"
  > "**System conditions may end background execution earlier**, either by calling the expiration handler, or by terminating the app."

- **[A]** `Choosing Background Strategies for Your App`
  <https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app>
  > "The system grants your app a **limited amount of time** to perform its work once it enters the background."

- **[B]** WWDC25 session 227 「Finish tasks in the background」
  <https://developer.apple.com/videos/play/wwdc2025/227/>
  > "By default, backgrounded apps are **suspended. They don't get CPU time.**"
  > "That means **background execution isn't guaranteed.** Instead, it's **opportunistic, often discretionary, and tightly managed.**"
  > "The begin and end background task APIs allow your app to finish work that may be **irrecoverable should it be interrupted** and left incomplete."

**해석(질문 1에 대한 정확한 답):** 
- 호출은 백그라운드에서도 가능하다(문서가 시점을 제한하지 않는다).
- 그러나 문서가 상정한 사용처는 **포그라운드에서 시작해 백그라운드로 넘어가는 작업**이고, 시간 조회조차 "포그라운드에서 최소 1개를 시작한 뒤"를 전제로 한다.
- 따라서 "백그라운드 론치된 Intent 프로세스가 7초짜리 assertion을 받는다"는 것은 **문서가 보장하지 않는 영역**이다. 받으면 이득, 못 받으면 `expirationHandler`가 즉시 불린다.
- 좋은 점: 실패가 **조용하지 않다**(핸들러 호출·만료). 즉 측정으로 판정 가능하고, 실패 시 기존 알림 경로로 되돌리면 된다.
- 중요: `beginBackgroundTask`는 **Shortcuts 러너를 붙잡지 않는다.** `perform()`이 반환하면 러너는 풀리고, 남는 것은 앱 프로세스의 assertion뿐이다. 즉 질문의 "without keeping Shortcuts runner busy"는 구조적으로 성립한다(성립 조건은 assertion 부여).

### 3.4 `UIScreen.brightness` — 쓰기와 잠금

- **[A]** <https://developer.apple.com/documentation/uikit/uiscreen/brightness>
  > "This property is only **supported on the main screen.** The value of this property is a number between `0.0` and `1.0` …"
  > "**Brightness changes remain in effect until the person locks their device, even if the person closes your app before then.** The next time the person unlocks the device, **the system restores the brightness setting to the original value in Settings or Control Center.**"
  > "In visionOS, setting this property has no effect."

- **[A]** `UIScreen.main` — **iOS 26에서 deprecated**
  <https://developer.apple.com/documentation/uikit/uiscreen/main>
  > "Apple discourages the use of this symbol. Use a `UIScreen` instance found through context instead. For example, reference the screen that displays a view through the `UIWindowScene/screen` property …"

- **[A]** `UIScreen.brightnessDidChangeNotification` (외부/시스템 변경 통지)
  <https://developer.apple.com/documentation/uikit/uiscreen/brightnessdidchangenotification>
  > "A notification that posts when a screen's brightness changes."

**해석:**
1. "앱을 닫아도 유지된다"는 문장은 **쓰기가 포그라운드에 묶여 있지 않다**는 현행 문서의 진술이다. 2015년 이전 문서는 "remain in effect only while the app is active"였고, 그 문장은 지금 삭제됐다. **그러나 이것은 문서 문면일 뿐이고, 이 앱의 계측은 인앱 쓰기를 한 번도 관측하지 않았다**(감광·복구는 Shortcuts "Set Brightness"가 쓴다). 따라서 "백그라운드 인앱 쓰기 = 미검증"이 정확한 상태다.
2. **읽기**는 문서에 아무 보장이 없고, 이건 인앱 관측으로 확인됐다: "백그라운드에서 마지막 전경 시점 값(0.2312)을 돌려줬다"(코드 주석, 2026-10-30), 잠금 상태에서 0(2026-10-31). **읽기 신뢰 불가**는 실측 근거가 있다.
3. 잠금은 복구를 **대신 해준다**(시스템이 Settings 값으로 되돌림). 이 성질은 **인앱 쓰기든 Shortcuts 쓰기든 동일하게 적용**된다. 즉 최악의 실패 모드는 "잠금 해제 전까지 어둡다"가 아니라 "잠금 해제 시 자동 해소"다.

### 3.5 `BGContinuedProcessingTask` (iOS 26+) — 이 시나리오에는 부적합

- **[A]** <https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest>
  > "**The app submits this request from the foreground. Submission needs to occur as a result of a person's action, such as tapping a button.**"
- **[A]** `BGContinuedProcessingTask`
  > "The system can terminate a continuous background task abruptly depending on run-time conditions… Your implementation needs to **report progress** … The system prioritizes the termination of tasks that reflect minimal or no progress."
- **[B]** WWDC25 227
  > "Continue processing tasks **always start with an explicit action** that someone performs in your app, like a button tap or gesture."
  > "**People don't expect tasks to start automatically**, even if they've set a preference in your app before. Avoid automatic workloads like maintenance, backups, or photo syncing. … **Doing this unexpected work may lead to your app's task being canceled.**"
- **[A]** `Performing long-running tasks on iOS and iPadOS`
  > "Unlike other `BGTask` subclasses, `BGContinuedProcessingTask` **starts in the foreground.** In addition, your app needs to run the task **only in response to someone's action**…"

**판정:** 알림 수신으로 자동 시작되는 7초 감광에는 **쓸 수 없다.** 쓰면 (a) 포그라운드 제출 요건 위반, (b) 진행률 Live Activity가 매 알림마다 뜨는 사용자 UI 오염, (c) 사용자가 취소 가능한 작업이 된다.

### 3.6 `supportedModes` · `LiveActivityIntent` · `ExecutionTargets`

- **[A]** `AppIntent.supportedModes` (iOS 26)
  <https://developer.apple.com/documentation/appintents/appintent/supportedmodes>
  > "Specify `.background` to run the action entirely in the background." / "Specify the `.foreground(.immediate)` foreground mode to bring the app to the foreground before the action runs." / …
- **[A]** `IntentModes` — "At runtime, an app intent's `systemContext` property also contains information about whether the process is currently running in the foreground or background."
- **[A]** `openAppWhenRun` — **deprecated**
  > "This property is deprecated. Use `supportedModes` instead. Setting this property to `true` generates an error if the app intent runs in an app extension."
- **[A]** `LiveActivityIntent` (iOS 17+)
  > "When the system performs the intent, **the system launches your app process without opening the app**, performs the intent, and starts the Live Activity."
- **[A]** `AppIntent.ExecutionTargets` (iOS 27.0+, `typealias ExecutionTargets = IntentExecutionTargets`)
  <https://developer.apple.com/documentation/appintents/appintent/executiontargets>
- **[B]** WWDC26 345
  > "It **picks a target based on heuristics** like if the app is already running, it prefers the app. and if not, **it launches the extension.**"
  > "**ExecutionTargets** lets you tell the system exactly which process should run your intent. … You can target the main app, an `appIntentsExtension`, a `widgetKitExtension`, or any combination."

**해석:**
- `supportedModes`에 `.background`를 **명시**하는 것은 지금 코드(`openAppWhenRun = false`)보다 계약이 분명하다. iOS 26+에서는 이쪽이 정답이고, `openAppWhenRun`은 deprecated다.
- `ExecutionTargets`는 **콜드 스타트 비용 실험**의 핵심 도구다. 다만 이 앱은 자동화 Intent가 앱 타깃에만 있으므로(project.yml) 현재는 "앱 프로세스"가 유일한 타깃이다.
- `LiveActivityIntent`는 "앱을 열지 않고 프로세스를 띄운다"는 문서화된 성질이 있으나, **지연 작업을 예약해 주지는 않는다.** 예열(pre-warm) 실험 이상의 용도는 없다.

### 3.7 알림 관련 공개 API의 경계 (질문 8)

- **[A]** `UNUserNotificationCenter`: "The central object for managing notification-related activities **for your app or app extension**." / "Schedule the delivery of notifications **from your app**."
  <https://developer.apple.com/documentation/usernotifications/unusernotificationcenter>
- **[A]** `UNNotificationServiceExtension`: "modifies the content of a **remote** notification before it's delivered" (조건: alert 표시 + `mutable-content: 1`).
  <https://developer.apple.com/documentation/usernotifications/unnotificationserviceextension>
- **[A]** `UNTimeIntervalNotificationTrigger`: "…deliver a notification after the number of seconds you specify elapses. You use this type of trigger to implement timers." (전달 시각의 정확도에 대한 보장 문구는 없다.)
- **[B]** WWDC26 session 310 「What's new in Shortcuts」
  <https://developer.apple.com/videos/play/wwdc2026/310/>
  > "…the **notification automation**, which runs when a notification is received from a specific app. … I don't want it running for every notification from the app so I've added a **filter** for the word 'arriving.'"

**판정:** 
- 제3자 앱 알림의 **내용/도착/배너 소멸**을 읽는 공개 API는 없다. 그 기능은 **Shortcuts 앱의 사용자 기능**(알림 자동화)이고, 개발자 API가 아니다. 따라서 "언제 도착했는지"를 앱이 직접 알 방법은 없고, Shortcuts가 인텐트를 호출해 주는 시점이 유일한 신호다.
- 배너 **소멸**은 자기 알림에도 콜백이 없다(사용자가 밀어서 닫을 때의 dismiss 액션은 사용자 조작이 있어야 발생).
- 결과적으로 "마지막 알림 후 N초"는 **관측이 아니라 추정**이며, 그래서 lease(임대) 모델이 맞는 접근이다.

### 3.8 잠금 상태

- **[A]** `About the Background Execution Sequence` — 백그라운드 론치 후 "**The app may be suspended again.**"
  <https://developer.apple.com/documentation/uikit/about-the-background-execution-sequence>
- **[A]** `Preparing Your UI to Run in the Background` — "When your app is in the background, it should do **as little as possible, and preferably nothing**."
- **[D]** 서드파티 정리(Fwrd, 2026-10-18 작성 / 2026-11-01 갱신) — <https://www.fwrdsms.com/blog/shortcuts-automation-not-running>
  > "On iOS 27, tap the arrow beside the trigger and check that Automation is on and Confirm Before Run is off, then under **ⓘ, then Privacy, that Allow Running When Locked is on.** On iOS 26, open the automation and choose Run Immediately."
  — **공식 문서로 확인하지 못했다.** 기기에서 Shortcuts 자동화 상세 → ⓘ → Privacy에서 직접 확인해야 하는 항목(E6).
- **[A]** 잠금 시 밝기 복원(3.4) — 잠금은 복구의 **시스템 대행 경로**다.

---

## 4. 기존 계측값 재해석 (`reports/burst-latency-12pro-2026-11-05/metrics.json`)

| 구간 | 값 | 출처 |
|---|---|---|
| push → Intent 진입(B) | **1.089 / 1.089 / 1.105 / 1.110 / 1.299 s** | `second_push_to_begin_s`, begin−push |
| Intent 진입 → 밝기 쓰기 | **0.123 – 0.130 s** (수정 후 4회) | write − begin |
| push → 감광 완료 | 1.218 – 1.428 s | `first_push_to_dim_s` |
| deadline(=마지막 push+7s) → 복구 쓰기 | **2.082 / 2.153 / 2.174 / 2.246 s** | write − (push+7) |

**분해 결론**
1. 감광 1.2–1.4초 중 **앱 코드가 밝기를 쓰는 시간은 계측된 적이 없다.** 0.13초는 인텐트가 레벨을 반환한 뒤 **Shortcuts "Set Brightness" 액션이 적용되기까지**이고, ~1.1초는 트리거→인텐트 진입(프로세스 론치 포함)이다. 이 파이프라인에서 앱은 **밝기를 쓰지 않고 레벨만 돌려준다.**
2. 복구 지연 2.1–2.25초는 **같은 1.1초 트리거 비용 + 알림 전달 ~1.0초**로 설명된다. 즉 복구 경로에서 앱이 직접 줄일 수 있는 몫은 없다(쓰기 주체가 Shortcuts다). **2.0초는 "누가 시계를 소유하는가"를, 0.13초는 "누가 쓰는가"를 바꿔야 줄어든다.**
3. 4회 측정의 편차가 0.16초로 작다. 이는 "무작위 지터"가 아니라 **고정 오프셋**이라는 뜻이고, 따라서 (i) 보정이 가능하고 (ii) 보정을 해도 **분포의 꼬리**는 남는다는 뜻이다. 어느 쪽이든 **원인을 없애는 해법이 먼저**다.

---

## 5. 증거 강도와 모순되는 증거

| 쟁점 | 찬성 | 반대/모순 | 판정 |
|---|---|---|---|
| 백그라운드 인앱 `UIScreen.brightness` **쓰기** 가능 | [A] 현행 문서 "앱을 닫아도 잠글 때까지 유지"(= 포그라운드 한정이 아님) | [X] **이 앱 경로에서 인앱 쓰기는 관측된 적이 없다** — 측정값은 전부 Shortcuts "Set Brightness". [D] 2015–2019 "백그라운드에서는 효과 없음" | **미검증.** 문서 문면은 부정하지 않지만 **실측 근거가 없다** → E10. (확인된 것은 Shortcuts 쓰기가 동작한다는 것뿐) |
| 백그라운드에서 밝기 **읽기** 신뢰 가능 | — | [X] 인앱 읽기 0.2312(실제 0.15), 잠금 시 0.0 | **불가.** 읽기는 인앱 관측으로 직접 확인됐다 → Shortcuts 전달값을 1차 소스로 유지 |
| `beginBackgroundTask`가 백그라운드 론치에서 유효 | [A] "어디서든 호출 가능", assertion은 병렬 다수 가능 | [A] 사용처가 "전환 중 작업", `backgroundTimeRemaining`은 "포그라운드에서 시작한 태스크" 전제 | **미확인.** 문서는 부정하지도 긍정하지도 않는다 → E1 실험으로만 판정 |
| 앱 내부 7초 대기(30초 예산) | [A][B][C] 30초 | [X] 7초 점유 시 다음 실행이 8.07초 지연 | **예산은 통과, 스케줄링이 실패.** 대기 자체가 문제가 아니라 **점유**가 문제 |
| 버스트별 플래시 유무(1차 자료) | [X] 4케이스 **모두 무플래시**: 2건 버스트, 5건 버스트, 6초 간격 2건, 단일 | 5건 버스트에서 push 5건 대비 B 실행 **4회**(1회는 OS 트리거 거부 `6008`) | **플래시는 재현되지 않았다.** 남은 결함은 지연(복구 +2.1초)과 1회 누락이고, 누락이 **마지막** 알림에 걸릴 때만 플래시가 된다 |
| 트리거 1/5 누락의 원인 | [X] 로그 원문: `VCVoiceShortcutsErrorDomain Code=6008 / Not running trigger … due to rate-limiting with timeout=1 / root cause: timing (no actual failures)` | 공개 문서 없음 | **OS 트리거 스로틀.** 앱이 설정할 수 없다 → 설계로 흡수해야 함 |

---

## 6. 공개 / 개발 전용 / 비공개 경계

| 구분 | 항목 | 이 작업에서의 취급 |
|---|---|---|
| **공개 API** | `AppIntent`/`supportedModes`/`LongRunningIntent`/`ExecutionTargets`, `UIApplication.beginBackgroundTask`, `UIScreen.brightness`, `UNUserNotificationCenter`, `BGTaskScheduler` | 사용 가능. 단 "보장"과 "가능"을 구분해 설계 |
| **deprecated(공개)** | `UIScreen.main`(iOS 26), `openAppWhenRun`(→`supportedModes`) | 계속 동작하지만 대체 경로를 준비해야 함 |
| **개발/진단 전용** | `os_log`(MolReelTrace), `idevicesyslog`, `backgroundTimeRemaining` 계측, `AppIntentsTesting` | 실험 판정용. 제품 동작 아님 |
| **사용자 기능(개발자 API 아님)** | Shortcuts "알림을 받을 때" 자동화, "잠금 상태에서도 실행" 토글, 배너 스타일 | 우리가 제어할 수 없는 외부 조건. **가정으로만 사용** |
| **비공개/우회(사용 금지)** | BackBoard/HID 밝기 제어, 사설 프레임워크, 무음 오디오·가짜 위치로 상시 생존, 탈옥 데몬 | 앱 심사·안정성 위반. 이 보고서 어디에서도 해법으로 제시하지 않는다 |

---

## 7. 전제 재검토 (지금 코드가 믿고 있는 것)

1. **"포그라운드에서만 밝기를 쓸 수 있다"** → 자체 헬퍼의 필터다(`AppModel.swift:353-357`). Apple 문서는 그런 제한을 말하지 않는다. **그러나 "그래서 백그라운드에서도 인앱 쓰기가 된다"는 별개의 문제이고 아직 증명되지 않았다.** 지금 감광·복구를 쓰는 주체는 Shortcuts "Set Brightness"이며, 인앱 setter는 전경(기기 테스트)에서만 확인됐다. 필터는 **자체 제한**이지만 **setter의 백그라운드 유효성은 E10의 몫**이다. 
   - 남는 진짜 문제는 `UIScreen.main` deprecated + 백그라운드 론치 시 `connectedScenes`가 비어 있을 수 있다는 점 → **액세서 하나로 통합하고, 어떤 경로로 얻었는지 로그로 남기는 것**이 맞다.
2. **"7초 홀드는 위험하다"** → 정확히는 **"실행 슬롯을 7초 점유하는 것이 위험하다"**다. 30초 예산은 문제가 아니다.
3. **"배너는 7초다"** → 배너 스타일은 **앱별 Temporary/Persistent 설정**이다(Instagram이 Persistent면 7초 lease는 틀린다). 6초 간격 시험에서 lease 연장은 정상 동작했지만, Persistent로 바뀌면 감광이 배너보다 먼저 풀린다. **가정 검증 항목(E7).**
4. **"알림 1건이 곧 복구 트리거"** → 전달 지연(~1.0초)과 트리거 스로틀(6008)이 붙는다. 알림은 **정밀 타이머가 아니라 우편**이다.
5. **"복구가 늦는 것은 나쁘다"** → 배너가 사라진 뒤 0.2초 더 어두운 것과, 배너가 떠 있는 동안 밝아지는(플래시) 것은 **비대칭**이다. 전자를 허용하고 후자를 줄이는 것이 제품 기준으로 옳다. 정밀도를 위해 슬롯을 점유하는 설계는 이 비대칭과 반대 방향이다.

---

## 8. 실험 설계 (실행은 사용자 승인 후, 모두 개발 빌드·계측 전용)

공통: 기존 `automationTrace`(MolReelTrace) + `idevicesyslog`로 (a) push 수신, (b) 인텐트 진입, (c) 상태 판정, (d) `backboardd … setDisplayBrightness` 쓰기를 같은 기기 시계로 남긴다. 표본은 각 조건 8–10회.

| ID | 목적 | 방법 | 합격 기준 | 해석 |
|---|---|---|---|---|
| **E1** | `beginBackgroundTask`가 백그라운드 론치에서 부여되는가 | B의 `perform()`에서: 진입 시 `applicationState`, `connectedScenes.count`, `backgroundTimeRemaining` → `beginBackgroundTask(name:"restore")` → 부여값/`backgroundTimeRemaining` 재조회 → **deadline까지 대기하는 detached Task** 시작 → 즉시 `perform()` 반환. 대기 종료 시 lease 재확인 후 복구 쓰기(쓰기 주체는 E10 결과에 따름), `endBackgroundTask` | 8/10회에서 (i) assertion 부여, (ii) 복구 쓰기가 **deadline ±150ms**, (iii) 시스템이 프로세스를 죽이지 않음 | 통과 시 **최우선 채택**. 실패 시 E1b(30초 예산 내 hold)로 후퇴 |
| **E1b** | hold를 하면 어떤 비용이 생기는가(정량) | B가 deadline까지 hold, 단 **lease 재확인 후에만 쓰기**. 연속 2건을 1초 간격으로 주입 | 2건 버스트에서 (i) 플래시 0, (ii) 2번째 감광 지연 ≤ 1.3초 유지 | "플래시 0"이면 hold도 후보. 단 2번째 감광이 늦어지면 기각 |
| **E10** | **백그라운드에서 인앱 `UIScreen.brightness` 쓰기가 실제로 적용되는가** | 알림으로 론치된 인텐트에서 (i) `UIScreen.main.brightness`, (ii) scene이 있으면 `UIWindowScene.screen.brightness`에 서로 다른 값을 쓰고, 직후 인앱 읽기 + 다음 전경 시 독립 읽기(Shortcuts 기기 세부사항 또는 앱 UI) + syslog `setDisplayBrightness`로 교차 확인. 반환 2초 뒤에도 유지되는지 확인 | 10/10회에서 syslog·독립 읽기가 쓴 값과 ±0.02 일치 | 실패하면 **D1은 성립 불가**(쓰기를 Shortcuts에 돌려주면 러너가 다시 필요해진다) → hold는 실행 슬롯 안(C 대기)에서만 가능 |
| **E2** | C가 슬롯을 점유하면 B가 실제로 막히는가 | C가 인위적으로 1.5초/4초 sleep. 그 사이 1초 간격 2건 주입 | B의 2번째 진입 지연이 sleep 시간만큼 증가하는가 | 증가하면 **전역 직렬화** → C hold 금지. 증가하지 않으면 C에 한해 소폭 hold 허용 |
| **E3** | 백그라운드 읽기 오염도 정량화 | 같은 순간에 (i) 인텐트 내부 `UIScreen.main.brightness`, (ii) `connectedScenes` 각 scene의 `screen.brightness`, (iii) Shortcuts "기기 세부사항" 값, (iv) syslog 적용값을 모두 기록 | 내부 읽기와 (iv)의 오차 분포 | 내부 읽기가 신뢰 가능하면 Shortcuts 읽기 단계를 **제거**해 감광 지연을 줄일 수 있다 |
| **E4** | 알림 전달 지연의 분포 | deadline→C 인텐트 진입 시각만 10회 수집(현재 2.08–2.25는 "deadline→쓰기") | 표준편차와 꼬리(p95) | σ가 작으면 보정 후보, 꼬리가 길면 **보정 금지**(플래시 위험) |
| **E5** | `ExecutionTargets`/확장 타깃이 진입 지연을 줄이는가 | (개발 브랜치) 자동화 인텐트를 `appIntentsExtension`으로 옮기고 `ExecutionTargets`로 고정, 진입 시각 비교 | 진입 지연 −0.3초 이상 | 이득이 크면 감광 지연 개선. 단 확장에서는 `UIApplication`/`beginBackgroundTask` 불가 → E1과 **택일** |
| **E6** | 잠금 상태에서 경로가 살아있는가 | 잠금 상태에서 (i) 자동화 실행 여부, (ii) 쓰기 적용, (iii) 잠금 해제 시 시스템 복원 | 잠금 중 복구가 안 되어도 해제 시 50% 복귀 | 실패해도 **치명 아님**(시스템 대행). 단 "잠금 상태에서도 실행" 토글 상태를 기록 |
| **E7** | 배너 실 지속시간 | 240fps 화면 기록으로 배너 첫/마지막 프레임, Instagram 배너 스타일(Temporary/Persistent) 확인 | 7초 가정의 오차 | Persistent면 lease 모델 재설계 필요 |
| **E8** | 트리거 스로틀 곡선 | push 간격 0.5 / 1.0 / 1.5 / 2.0초 × 각 5회, 누락률 측정 | 누락률 vs 간격 | 임계 이하 구간에서는 "마지막 알림 누락"이 구조적 → **백스톱 필수** |

**실행 순서(제안):** **E2 → E10 → E1 → E3 → E4/E8 → 나머지.**
- E2가 지금 트리에 들어오는 C-대기 설계의 유효성을 결정한다(가장 먼저 알아야 하는 값).
- 기준선은 이미 있다: **4케이스 모두 무플래시**, 5건 버스트에서 push 5 → B 실행 4(1회 `6008`). 재측정으로 모순을 찾을 필요가 없다.
- E1이 통과하면 복구 지연 문제는 설계 변경으로 끝난다.
- **E10은 D1의 선행 조건**이다(인앱 setter가 백그라운드에서 안 먹히면 D1은 무효).

**하지 말아야 할 실험:** 딜레이 상수를 늘려가며 "맞춰보기". E4의 분포와 E8의 스로틀 곡선 없이 상수를 만지면, 플래시와 늦은 복구를 번갈아 얻을 뿐이다.

---

## 9. 설계안 (우선순위)

### 9.0 지금 트리에 들어오고 있는 설계(C 대기형)에 대한 평가 — 먼저 판정할 것

조사 중(19:41) 들어온 변경은 **B는 즉시 반환하고 C가 deadline까지 기다리는** 구조다(`WaitForBannerRestoreIntent` + `waitForLatestDeadline(maxWaitMs: 12_000)` + 1초 뒤 `wakeIdentifier` 알림 + 마감 알림을 폴백으로 유지). 방향은 타당하다: 시계를 앱이 아니라 **C 실행 안에서** 소유하므로 정밀도가 올라가고, 알림 전달 오프셋(~2.1초)을 기다림으로 흡수한다.

그러나 **공식 자료 기준으로 두 가지가 검증되지 않은 전제**다.

1. **"C가 기다려도 B는 돈다"** — 공개 문서에 근거가 없다. 이 저장소의 기존 계측은 반대 증거를 갖고 있다: B가 7초 점유했을 때 다음 B가 **8.07초 뒤** 실행됐다. 대기 위치를 B→C로 옮겼을 뿐 **점유 시간은 오히려 길어질 수 있다**(wake가 +1초에 오면 마감까지 약 6–7초, 상한 12초).
   → 만약 직렬화가 전역이면 이 설계는 **이미 제거한 플래시를 더 긴 형태로 되살린다.** 판정은 **E2 하나로 끝난다.**
2. **트리거 수가 늘어난다** — 배너 1건당 자동화 실행이 최대 2회(wake + 마감). `6008 rate-limiting with timeout=1`이 관측된 환경에서 실행 수를 늘리는 것은 누락 위험을 키우는 방향이다.

지금 상태에서 바로 적용할 수 있는 보수적 조정(측정 전 안전판):
- `maxWaitMs`를 **1.2–1.5초**로 낮춘다. 전달 오프셋 ~1.0초를 흡수할 만큼만 기다리고, 점유의 파급을 그 크기로 제한한다.
- wake 알림은 E2 통과 전까지 기본 OFF, 마감 알림 단독으로도 오늘과 동일하게 동작하게 유지(무회귀).
- 대기 진입/종료/잔여시간을 기존 `MolReelTrace`에 남겨 E2가 별도 계측 없이 판정되게 한다(`bannerWait start`, `bannerWait ready elapsed=` 는 이미 있다).

### 9.1 이후 우선순위

### D1 — 프로세스가 시계를 소유한다 (1순위, E1 통과 조건)
- **선행 조건: E10.** 백그라운드에서 인앱 setter가 실제로 적용되지 않으면 이 설계는 성립하지 않는다(쓰기를 Shortcuts에 되돌려주면 러너 점유가 다시 필요해진다).
- B: 창 등록 → **`beginBackgroundTask` + deadline까지 대기하는 detached Task** → 즉시 반환. Task는 deadline에 lease를 재확인하고, 최신 창이 있으면 재예약, 없으면 복구 쓰기 → `endBackgroundTask`.
- 동시에 **조용한 알림은 백스톱으로 유지**(deadline + 1.5초). assertion이 거부되거나 프로세스가 죽으면 오늘과 똑같이 동작한다(무회귀).
- 기대: 복구 오프셋 **2.1초 → 0.1–0.2초**, 6008 스로틀과 무관해짐.
- 리스크: **문서 보장 없음**. iOS 업데이트마다 재검증 필요. 백스톱이 반드시 있어야 한다.
- 부수 효과: 복구 경로에서 Shortcuts 알림 자동화 의존이 줄어 C 누락의 영향도 감소.

### D2 — E1 실패 시: 알림 경로 유지 + 실패 모드 흡수 (2순위)
- 복구 지연은 **허용하되 상한을 둔다**: deadline + 2.5초에 백스톱 알림 1건 추가(동일 식별자 재사용, 도착 시 lease 재확인). 6008로 1건이 누락돼도 복구가 사라지지 않는다.
- 복구를 **앞당기는 보정은 E4에서 σ·꼬리가 작을 때만** 하고, 보정값은 "deadline − 측정된 전달 오프셋"으로 **명시적 상수 + 로그**로 남긴다(무작위 패딩 금지).
- 트리거 스로틀(E8)로 **마지막 알림이 누락되는 구간**은 구조적으로 남는다 → 플래시 방지는 "복구를 조금 늦게"로 흡수한다.

### D3 — 정밀도 포기, 비대칭 최적화 (D1·D2 모두 불충분할 때)
- 목표를 "7.0초 복구"에서 "**배너가 떠 있는 동안 절대 밝아지지 않고, 배너가 사라진 뒤 3초 안에 복구**"로 재정의.
- 남는 2.1초는 결함이 아니라 **비용**으로 문서화하고, 대신 (i) 6008 누락 시 백스톱, (ii) 잠금 해제 시 시스템 복원, (iii) 앱 전경 진입 시 독립 읽기로 상태 확정 — 3중 안전망을 명시.

### D4 — 함께 정리할 저위험 항목
- `openAppWhenRun` → `supportedModes = [.background]`(iOS 26+)로 계약 명시.
- `ScreenBrightness` 액세서 통합: `foregroundActive` 필터를 **"선호"**로 바꾸고, 없으면 `connectedScenes`의 아무 scene → `UIScreen.main` 순으로 폴백, **어느 경로였는지 로그**. `UIScreen.main` deprecated 대응 지점을 한 곳으로 모은다.
- 인텐트 진입 로그에 `applicationState`, `systemContext.currentMode`, `backgroundTimeRemaining`을 상시 포함(제품에는 무해, 진단에는 결정적).
- `set()`의 `RunLoop.main.run` 폴링은 1.5초 바쁜 대기다. 인텐트 경로에서는 쓰기 후 **읽기 검증을 생략**하거나 짧은 async sleep으로 바꾸는 편이 낫다(현재 계측상 쓰기→적용 0.12–0.13초).

---

## 10. 공개 자료로 확정할 수 없는 것

1. 백그라운드 론치 프로세스에 `beginBackgroundTask` assertion이 부여되는지 — **문서 없음, 실험만 가능**(E1).
2. 백그라운드에서 `UIScreen.brightness` **읽기**의 정확도 — 문서 없음(E3).
3. 서로 다른 단축어/자동화의 실행이 병렬인지 — **문서 없음**(E2). 같은 자동화가 직렬이라는 것만 이 저장소 계측으로 확인됨.
4. 알림 전달 지연의 분포와 꼬리 — Apple은 전달 시각을 보장하지 않는다(E4).
5. `VCVoiceShortcutsErrorDomain 6008`의 정확한 임계(로그 문면은 "rate-limiting with timeout=1") — 공개 문서 없음(E8).
6. `LongRunningIntent`의 Live Activity가 7초 작업에 실제로 어떤 UI를 띄우는지 — 문서상 "진행률+중지 버튼"이며, 이 시나리오에서는 **사용자에게 보이는 비용**으로 판단해 채택하지 않는다.
7. iOS 27.2에서 자동화의 "잠금 상태에서도 실행" 기본값 — 기기 UI 확인 필요(E6).

---

## 11. 참고 링크 (모두 2026-11-05 확인)

- UIScreen.brightness — https://developer.apple.com/documentation/uikit/uiscreen/brightness
- UIScreen.main (deprecated) — https://developer.apple.com/documentation/uikit/uiscreen/main
- UIScreen.brightnessDidChangeNotification — https://developer.apple.com/documentation/uikit/uiscreen/brightnessdidchangenotification
- UIApplication.beginBackgroundTask(withName:expirationHandler:) — https://developer.apple.com/documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:)
- UIApplication.backgroundTimeRemaining — https://developer.apple.com/documentation/uikit/uiapplication/backgroundtimeremaining
- About the Background Execution Sequence — https://developer.apple.com/documentation/uikit/about-the-background-execution-sequence
- Preparing Your UI to Run in the Background — https://developer.apple.com/documentation/uikit/preparing-your-ui-to-run-in-the-background
- Choosing Background Strategies for Your App — https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app
- BGContinuedProcessingTask — https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask
- BGContinuedProcessingTaskRequest — https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest
- Performing long-running tasks on iOS and iPadOS — https://developer.apple.com/documentation/backgroundtasks/performing-long-running-tasks-on-ios-and-ipados
- AppIntent / perform() — https://developer.apple.com/documentation/appintents/appintent / https://developer.apple.com/documentation/appintents/appintent/perform()
- AppIntent.supportedModes — https://developer.apple.com/documentation/appintents/appintent/supportedmodes
- IntentModes — https://developer.apple.com/documentation/appintents/intentmodes
- AppIntent.openAppWhenRun (deprecated) — https://developer.apple.com/documentation/appintents/appintent/openappwhenrun
- LiveActivityIntent — https://developer.apple.com/documentation/appintents/liveactivityintent
- LongRunningIntent — https://developer.apple.com/documentation/appintents/longrunningintent
- performBackgroundTask(options:operation:) — https://developer.apple.com/documentation/appintents/longrunningintent/performbackgroundtask(options:operation:)
- AppIntent.ExecutionTargets (iOS 27) — https://developer.apple.com/documentation/appintents/appintent/executiontargets
- IntentSystemContext.currentMode — https://developer.apple.com/documentation/appintents/intentsystemcontext/currentmode
- UNUserNotificationCenter — https://developer.apple.com/documentation/usernotifications/unusernotificationcenter
- UNNotificationServiceExtension — https://developer.apple.com/documentation/usernotifications/unnotificationserviceextension
- UNTimeIntervalNotificationTrigger — https://developer.apple.com/documentation/usernotifications/untimeintervalnotificationtrigger
- WWDC25 227 「Finish tasks in the background」 — https://developer.apple.com/videos/play/wwdc2025/227/
- WWDC25 260 「Develop for Shortcuts and Spotlight with App Intents」 — https://developer.apple.com/videos/play/wwdc2025/260/
- WWDC26 310 「What's new in Shortcuts」 — https://developer.apple.com/videos/play/wwdc2026/310/
- WWDC26 345 「Discover new capabilities in the App Intents framework」 — https://developer.apple.com/videos/play/wwdc2026/345/
- Apple Developer Forums 832257 (Frameworks Engineer, 30초) — https://developer.apple.com/forums/thread/832257

### 서드파티(보조 증거)
- Stack Overflow 32302108 「Reset user's default app brightness in applicationDidEnterBackground」 — 옛 문서 문구("only while the app is active") 인용 및 백그라운드 쓰기 부정 — https://stackoverflow.com/questions/32302108
- Stack Overflow 40861340 「iOS: set screen brightness whilst app is in background」 — 반대 관측(백그라운드 설정 후 잠금 시에만 복원) — https://stackoverflow.com/questions/40861340
- Reddit r/shortcuts 「Scheduled Shortcuts Automation not running at the set time on iOS 26.5」 — "Last attempt to run your Shortcut failed. Please wait before trying again." (자동화 실행 스로틀 정황) — https://www.reddit.com/r/shortcuts/comments/1u6bed5/

---

## 12. 후속 검토 — "B 즉시 반환 + 즉시 조용한 wake + C가 lease를 잡고 마감에 끝남" (2026-11-05 추가)

검토 대상 설계: ① B는 즉시 반환하며 **즉시 조용한 wake 알림**을 하나 더 던진다 ② **MolReel 알림 전용 C**가 최대 12초 최신 lease를 붙잡는다 ③ 마감 시점에 **새로 읽은 Get Brightness → EndBannerBrightness 최종 가드 → Set Brightness** ④ C가 죽으면 **deadline+2s 조용한 알림**이 폴백 ⑤ B는 별도로 계속 실행 가능.

### 12.1 10월 30일 반대 근거의 유효 범위 — 지적은 타당하다

- 그때 문제는 **구형 2앱 B가 MolReel 자기 알림까지 받던 것**이었다. 현재 B(`BeginBrightnessIntent`)는 **대상 앱만** 선택하므로 MolReel 알림을 받지 않는다. 오늘 코드에도 구형 그래프용 호환 가드(`quietNotificationJustDelivered()`)만 남아 있다. → **"C가 자기 알림에 반응해 대기하면 B가 오작동한다"는 옛 반대는 현재 구조에 그대로 적용되지 않는다.** 이 지적은 받아들인다.
- 다만 그 실패의 **원인은 수신 주체가 아니라 점유**였다: B1이 7초 잡고 있을 때 B2가 8.07초 뒤 실행됐고 그 사이 0.964초 밝은 구간이 생겼다. **"누가 대기하느냐"를 B→C로 바꿔도 "대기가 다른 실행을 막는가"라는 질문은 그대로 남는다.** 따라서 옛 근거의 무효화는 R1(아래)을 없애지 않는다.

### 12.2 문서로 성립하는 부분

| 요소 | 판정 | 근거 |
|---|---|---|
| C 안에서 마감까지 대기 | **성립.** Intent는 30초 예산 안에서 계속 실행 가능 | [A] `LongRunningIntent` 30초, [C] Apple Frameworks Engineer |
| 조용한 wake 알림 / deadline+2s 폴백 | **성립.** 로컬 알림 + `UNTimeIntervalNotificationTrigger`(최소 1초) | [A] `UNTimeIntervalNotificationTrigger` |
| wake 알림이 C를 깨우는 경로 | **비공개 계약.** Shortcuts 알림 자동화는 사용자 기능이고 개발자 API가 아니다 | [B] WWDC26-310, [A] `UNUserNotificationCenter` 경계 |
| 최종 가드의 "새로 읽은 밝기" | **개발자 API 아님.** Shortcuts "기기 세부사항" 액션이며 자체 레이트리미터가 붙는다 | [X] 코드 주석 + [D] |
| B가 C와 독립적으로 실행 | **문서 없음** = R1 | — |

### 12.3 남는 리스크

| ID | 리스크 | 근거 | 완화 / 판정 |
|---|---|---|---|
| **R1** | **C의 대기가 B를 막으면, 배너가 떠 있는데 감광이 안 된다.** wake가 즉시면 점유가 약 6–7초로, 이미 제거한 7초 점유와 같은 크기다 | [X] 7초 점유 → 8.07초 지연 측정 | 판정: `bannerWait start`~`bannerWait ready` 구간 안에 다른 실행의 `MolReelTrace begin`이 들어오는가. 들어오면 병렬, 안 들어오고 늦게 몰리면 직렬 |
| **R2** | 점유 구간이 불필요하게 길다. **즉시 wake는 정밀도 이득이 0**이다(대기만 길어짐) | 산술 | wake를 `deadline − 2.2초`로. 그러면 진입이 마감 −1.1초, 대기 ≤1.1초, `maxWaitMs`도 12초→2초 |
| **R3** | 배너당 밝기 조회가 **2회**(B 시작 + C 종료)로 늘어난다 | [X] 코드 주석: "Get Device Details is rate-limited after 5 quick runs"; [D] `WFActionRateLimiter` 고정 ~1.000초 지연 | 버스트에서 조회가 먼저 막힌다. 완화: C는 **저장된 baseline**을 쓰고, fresh read는 "대기가 늦게 끝났을 때"만 |
| **R4** | 대기는 화면 꺼짐·배터리에서 **늘어난다** | [D] 대기 1초가 수 분으로 늘어난 관측 | 대기 상한을 짧게(R2) + 최종 가드에서 deadline 재확인 |
| **R5** | wake가 `.passive`면 Focus/요약에 걸려 늦거나 약해진다 | [D] `.passive`는 Focus/Summary를 뚫지 못함 | wake만 `.timeSensitive`(배너 없이 전달)로 두는 실험. 단 사용자에게 보이는 비용 증가 |
| **R6** | C가 유일 소비자라 **C가 꺼지면 폴백도 같이 죽는다**(폴백도 MolReel 알림 → 같은 C) | [X] 트리거 설계 | 앱 전경 진입/이탈 경로의 복구는 이미 있음. "C OFF" 상태를 앱이 탐지해 설정 화면에서 경고 |
| **R7** | 마감 직전 폴백 알림과 C의 정상 종료가 겹쳐 **중복 실행** 가능 | [A] 트리거는 도착 시점에 발생 | C가 성공하면 **쓰기 전에** 폴백 알림을 취소(현재 `cancelIfFinished`는 사후) |

### 12.4 이 설계를 살린다면 즉시 적용할 3가지

1. **wake 시각 = `deadline − 2.2초`**(측정된 복구 오프셋 2.08–2.25초). 즉시 wake는 점유만 늘린다.
2. **`maxWaitMs` 12초 → 2초.** 폭주 시 폭발 반경을 1/6로.
3. **최종 가드의 조회 중복 제거**(R3). fresh read는 "늦게 끝난 경우"의 예외 경로로.

### 12.5 공개 대체 수단과의 비교

| 수단 | 시각 정밀도 | 조용한가 | 문서 보장 | 판정 |
|---|---|---|---|---|
| `perform()` 안에서 대기 | **높음**(수십 ms) | 예 | **있음**(30초) | 채택 가능. 대신 실행 슬롯 점유(R1). **쓰기는 여전히 Shortcuts 액션**이거나, 인앱 setter를 쓴다면 E10 선행 |
| 로컬 알림 → Shortcuts 자동화 (현재 경로) | 낮음(+2.1초, 편차 0.16초) | 예 | 사용자 기능(개발자 API 아님) | 폴백으로 적합 |
| `beginBackgroundTask` + 반환 후 타이머 | 높음(가설) | 예 | **없음** | E1로만 판정 |
| `BGContinuedProcessingTask` | 높음 | **아니오**(Live Activity) | 있음 | 포그라운드 제출 요건으로 **불가** |
| `LongRunningIntent` | 높음 | **아니오**(Live Activity) | 있음(30초 초과용) | 7초에는 과잉 |
| **AlarmKit**(iOS 26+) | **정확한 시각에 앱 코드 실행** | **아니오**(알람 UI + 소리 필수) | 있음 | 7초 복구에는 부적합 — "정확한 공개 타이머"의 유일한 대안이지만 비용이 크다 |
| `BGTaskScheduler` | 낮음(분 단위, 시스템 재량) | 예 | 있음 | 부적합 |

**결론: "조용하게 정확한 시각에 앱 코드를 돌리는" 공개 API는 없다.** 그래서 선택지는 (a) 30초 예산 안에서 C가 기다린다(현 설계, R1 리스크) (b) 알림 폴백을 받아들인다(현재) (c) `beginBackgroundTask`가 된다면 프로세스가 시계를 쥔다(D1) — 셋뿐이다.

### 12.6 정정

본문 3.7의 "사용자가 밀어서 닫을 때의 dismiss 액션" 문구는 부정확하다. `UNNotificationDismissActionIdentifier`는 **무시하거나 밀어서 지우는 경우에는 발생하지 않고**, `customDismissAction` 카테고리가 필요하다. "배너 소멸을 알 수 없다"는 결론 자체는 그대로 유효하다.

### 12.7 이 설계의 판정 실험 (E2의 구체 형태, 30분)

1. C의 대기를 그대로 두고(단 `maxWaitMs`는 2초로) 1초 간격 2건 + 6초 간격 2건을 주입.
2. 로그에서 `bannerWait start` / `bannerWait ready elapsed=` / 각 실행의 `begin` 시각을 같은 기기 시계로 정렬.
3. **합격:** 두 번째 배너의 `begin`이 C의 대기 구간 **안에서** 발생하고 감광 지연이 1.3초 이내 유지 → 병렬 확인, 설계 유지.
4. **불합격:** `begin`이 `ready` **뒤에** 몰리고 그 사이 밝기 쓰기 순서가 뒤집힘 → 직렬화. 이 경우 C 대기는 폐기하고 폴백 알림 경로(D3)로 돌아간다.
