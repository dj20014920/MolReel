# 유료 기능 기술 근거 조사 (iOS·Android) — 2026-11-27

작성: research-tech. 제품 소스·커밋 변경 없음. 모든 주장 뒤에 `[URL, 출처 날짜, 확신도]`를 붙였다. 확신도는 확인됨 / 가능성 높음 / 불확실.

**열람 방식 표기**
- `[A]` 내가 `aside repl`로 직접 열어 본문을 읽음.
- `[E]` `aside exec`로 위임한 Aside 에이전트가 열어 읽고 보고함. 내가 재열람하지 않았으므로 에이전트 보고에 의존.
- `[G]` GitHub API / git clone / 구글 Maven을 CLI로 직접 읽음 (브라우저 아님).
- `[W]` `web-fetch` 서브에이전트(WebFetch)가 읽음. Aside가 아님.
- `[S]` 검색 결과 발췌만 봄. 열지 못함.
- Apple 지원 페이지는 이 Aside에서 항상 한국어(ko-kr)로 리다이렉트된다. 한국어 인용은 그대로 둔다. 한국어판 iOS 27 경로(`/10.0/ios/27`)는 실제로는 iOS 26 내용이 나온다.

---

## 0. 한눈에 보는 표: 기능 → iOS → Android → 위험 → 근거

| 기능 | iOS 가능 여부 / 방법 | Android 가능 여부 / 방법 | 위험 | 근거 |
|---|---|---|---|---|
| **A. 집 밖에서만 디밍** | **가능, 앱 권한 0 유지 가능.** 방법 1: 단축어 자체 로직. "도착/떠날 때/Wi-Fi 연결" 자동화는 묻지 않고 실행 가능하고, iOS 27의 "Shortcuts Storage"(Store Content)로 집 여부 플래그를 저장해 앱별 단축어에서 분기. 방법 2: Focus 필터(집에서만 켜지는 집중 모드에 앱 필터를 붙임) — 권한 불필요하나 백그라운드 실행 버그 있음. 방법 3: 앱이 CLMonitor 지오펜스 — Always 위치 권한 필요. | **제한적.** 위치 없이는 Wi-Fi/셀룰러 transport 구분만 가능(ACCESS_NETWORK_STATE). "집 Wi-Fi인지"(SSID)는 ACCESS_FINE_LOCATION 필요. 지오펜스는 ACCESS_BACKGROUND_LOCATION + Play 승인 필요하며 "편의" 목적은 승인 가능성 낮음. 위치 권한 없이 가려면 Tasker/MacroDroid 등이 앱에 인텐트를 보내는 방식(사용자가 별도 앱 설치). | iOS: Arrive/Leave 지연·누락 보고(iOS 26·27 베타), Focus 필터는 앱이 꺼진 상태에서 호출 안 되는 버그, 단축어는 사용자가 직접 켜야 함. Android: 위치 권한을 넣는 순간 "권한 0" 판매 포인트 소멸 + Play 심사 부담. | §1·§5·§11 |
| **B. 집 밖에서 앱 열면 미디어 볼륨 낮춤/음소거, 종료 시 복원** | **내장 "Set Volume" 단축어 동작으로만 가능**(서드파티 앱은 시스템 볼륨을 못 바꿈). iOS 27은 알람·타이머·시스템 사운드 볼륨까지 지원 추가. 복원하려면 이전 볼륨을 읽어 저장해야 하는데 "현재 볼륨 읽기" 신뢰성은 공식 근거 못 찾음. 단축어 저장소(Storage)로 이전 값 보관 가능성 있음(미검증). | **Android 17에서 사실상 막힘.** 백그라운드(보이는 액티비티·포그라운드 서비스 없음)에서 `setStreamVolume`은 예외 없이 **조용히 무시**된다. 앱 대상이 API 37이면 WIU 포그라운드 서비스까지 요구. Android 14~16은 이 제한 없음. | **Android 17 이상에서 접근성 서비스 단독 호출은 무효 가능성 높음**(접근성 서비스가 "유효한 생명주기"인지 문서에 없음, 실기기 필수 검증). 포그라운드 서비스 추가 시 알림·FGS 선언·권한 0 소멸. | §2·§3·§9 |
| **C. 이어폰 미연결 때만 볼륨 조절** | **불확실.** `AVAudioSession.currentRoute`는 세션 활성화 없이 읽는 구현이 존재(Sindre Actions)하나 AirPlay 미감지. `outputVolume`은 iOS 18+에서 백그라운드 값이 낡음. App Intent 백그라운드에서 `currentRoute` 신선도 직접 근거 없음 → 실기기 실험 필요. | **가능(권한 불필요 추정).** `AudioManager.getDevices`/`AudioDeviceCallback`로 유선·USB·블루투스 출력 감지. 문서에 BLUETOOTH_CONNECT 요구 없음. 단 AudioDeviceInfo 필드 마스킹은 문서 근거 없음(기기 테스트 필요). | iOS: 로직이 App Intent 내부에 있어야 해서 실험 전 보장 불가. Android: B와 같은 Android 17 제한. | §2·§4·§9 |
| **D. 시간 스케줄** | **가능.** "특정 시간" 자동화는 묻지 않고 실행 가능 목록에 있음. iOS 27에서는 한 단축어에 자동화 여러 개를 쌓을 수 있음. | **가능.** 앱 내부 시간 비교만(권한 불필요). 알람 정확도가 필요하면 별도 권한. | iOS: 사용자가 단축어마다 시간 자동화를 직접 켜야 함. | §1·§7 |
| **E. 설정 이전 부담 줄이기(공유)** | **iOS 27에서 해결됨.** 자동화가 단축어 안에 들어가 공유 링크/파일로 배포 가능(수신자가 메인 토글을 켜야 함). 앱이 자동화를 직접 생성하는 API는 여전히 못 찾음. | 해당 없음(앱 내부 설정). | 공유된 자동화는 기본 비활성. 트리거 설정(앱·장소)이 얼마나 보존되는지 미검증. | §7·§8 |
| **F. 결제(Play Billing)** | — | Billing Library 9.1.0(2026-06-18). AAR 자체 권한은 `com.android.vending.BILLING` 하나지만 전이 의존성이 **INTERNET, ACCESS_NETWORK_STATE**를 병합 매니페스트에 추가. | "권한 0" 문구 불가. | §12 |

---

## 1. iOS 개인용 자동화: 도착/떠날 때/Wi-Fi/앱 트리거

### 1-1. "묻지 않고 실행" 가능 여부
- **Apple iOS 26 한국어 가이드(직접 읽음)**: "다음 자동화는 자동으로 실행할 수 있습니다. 특정 시간 / 알람 / 수면 / 도착할 때 / 떠날 때 / CarPlay / 이메일 / 메시지 / 결제 / Wi-Fi / Bluetooth / Apple Watch 운동 / NFC / 앱 / 에어플레인 모드 / 방해금지 모드 / 저전력 모드 / 배터리 잔량 / 충전기 / 소리 인식" 그리고 "다음 자동화는 자동으로 실행할 수 없습니다. 출퇴근 전". 방법: "'실행 전에 묻기'를 끈 다음 '묻지 않음'을 탭". 참고: "자동으로 실행하려면 별도의 동작을 설정해야 할 수도 있습니다." `[A] https://support.apple.com/ko-kr/guide/shortcuts/apd602971e63/ios, 2026 저작권 표기 / 날짜 없음, 확인됨`
- **Apple iOS 27 영문 가이드**(버전 선택기에 iOS 27 포함, 링크가 `/ios/27`): "Some personal automations can run without asking you for confirmation when they're triggered." / "Tap Edit, then the Info button. Tap Privacy then enable Allow Running When Locked. The automation will not notify you when it's triggered." / "Note: You also may need to set individual actions to run automatically." 같은 나열 목록에 Arrive, Leave, Wi-Fi, App 포함. 이 페이지에는 "Run Immediately", "Ask Before Running" 문구가 없다. 이전 보고서의 "출퇴근 전은 불가" 문장도 없다. `[W] https://support.apple.com/en-us/guide/shortcuts/apdfbdbd7123/ios, 날짜 없음(© 2026), 확인됨` (두 번째 에이전트 `[E]`도 같은 인용을 독립적으로 보고. 내 Aside 탭에서는 한국어 iOS 26 판만 열려 재현 못 함.)
- **정리**: iOS 18·26에서는 "실행 전에 묻기" 끄기, iOS 27에서는 단축어 편집 → 정보(ⓘ) → 개인 정보 → "잠금 시 실행 허용"으로 UI가 바뀐 것으로 보임. "Confirm Before Run" 스위치라는 서드파티 설명은 Apple 문서로 확인 못 함 `[E] https://www.fwrdsms.com/blog/shortcuts-automation-not-running-when-locked, 2026-11-04, 불확실`.

### 1-2. 잠금 해제 필요 여부
- Apple 문서에 "잠금 해제 필요" 서술은 없다. iOS 27에 "잠금 시 실행 허용"이 명시적 스위치로 존재한다는 사실만 확인(위 `[W]`).
- 서드파티 주장: 재부팅 후 첫 잠금 해제 전에는 일부 동작이 멈춘다. Apple 근거 없음 `[E] fwrdsms 위 글, 2026-11-04, 불확실`.
- iOS 18 사용자 보고: "Run immediately"와 "Allow running while locked"를 켜도 일부 시간 트리거 단축어가 잠금 상태에서 실행 안 됨. "I know iOS18 introduced more restrictions over shortcuts running while locked but I can't find any info on what should / shouldn't work." `[E] https://talk.automators.fm/t/why-do-some-time-triggered-shortcuts-run-on-a-locked-iphone-and-others-fail/18608, 2025-06-14, 가능성 높음`(시간 트리거 기준, Arrive/Leave 전용 근거 아님)
- **추론**: 앱이 App Intent로 화면 없이 도는 동작이면 잠금 상태에서도 돌 가능성이 높지만, "화면이 필요한 동작은 잠금 해제까지 대기"라는 보고가 있어 **실기기(잠금 + 앱 열기) 검증이 필수**.

### 1-3. Wi-Fi 트리거: 연결만 문서화
- Apple: "Wi-Fi 트리거에는 하나의 옵션이 있습니다. 네트워크: … 선택한 네트워크에 연결할 때 자동화가 트리거됩니다. '네트워크 중 아무거나'도 가능". **"연결 해제/떠날 때" 옵션은 Apple 문서에 없다.** `[A] https://support.apple.com/ko-kr/guide/shortcuts/apde31e9638b/ios, 날짜 없음, 확인됨`
- How-To Geek(2025-01-18)은 "Network Joined/Network Left" 선택지를 설명 `[E] 검색 발췌, 가능성 높음`. Apple 사용자 보고도 "join or leave a specific Wi-Fi" 표현. 연결 해제 트리거 유무는 실기기 UI 확인 필요.
- 설정 트리거 목록에는 집중 모드(켤 때/끌 때), 앱(열릴 때/닫힐 때), Bluetooth, 충전기, 에어플레인 모드, 저전력 모드 등이 있다 `[A]` 같은 페이지.

### 1-4. 도착/떠날 때 트리거
- Apple: 장소 선택 + 지도에서 파란 원 반경 조절 + 시간 옵션(언제든지/시간 범위). "출퇴근 전"(집/직장으로)은 별도 트리거이며 자동 실행 불가(iOS 26 문서). `[A] https://support.apple.com/ko-kr/guide/shortcuts/apd8ebfc4e8e/ios, 날짜 없음, 확인됨`
- Apple은 지연 시간 수치를 공개하지 않음(찾지 못함, 확인됨).

### 1-5. 지연·누락 보고(2025~2026)
- r/shortcuts "Automations are delayed / not working ?!" 발췌: "When I leave home the notification is showing up hours later… working flawlessly before ios 26." 본문 삭제됨 `[E] https://www.reddit.com/r/shortcuts/comments/1rq8s6i/ , 검색 발췌 날짜 2026-03-10, 불확실`
- Apple Community 256239940 "iOS 26 WiFi shortcut automatics are not triggering" (2026-02-06): "No commands are executed when I join or leave a specific Wi-Fi. This has worked for years without problems and suddenly no longer." 다른 사용자는 iOS 26.2.1에서 정상 동작 → 재현 엇갈림. 작성자는 "My workaround now is by location". `[S] 발췌만, 가능성 높음`
- r/shortcuts "shortcuts not working (ios 27 2)": "Location based triggers aren't working even in stable ios27" / "CarPlay automations seem real spotty on this beta version. I'd say 1/10 times…" `[E] https://www.reddit.com/r/shortcuts/comments/1uojo1h/ , 2026-07-06, 가능성 높음`
- r/shortcuts "iOS 27.2 beta automations broken?" (실제 27.0 beta 2): "many of my automation triggers that worked before the latest update have stopped working including app open/close." / "I deleted mine and rebuilt them but they all still stop working after 24 hours." `[E] https://www.reddit.com/r/shortcuts/comments/1uh3mv1/ , 2026-06-27, 가능성 높음(베타 한정)`
- r/shortcuts "iOS 26.2 – Multiple automations for same 'App Opened' trigger not firing reliably": "The second only triggers about once every ~2 minutes, regardless of how many times the app is opened". 댓글 3개뿐 `[E] https://www.reddit.com/r/shortcuts/comments/1qqa58t/ , 2026-01-29, 가능성 높음`. **같은 앱을 트리거로 쓰는 자동화를 둘 이상 만들면 위험**하다는 시사점(앱당 단축어 1개 설계는 이를 피함).
- r/iOS27 "Location automation triggering in wrong location since iOS 27" `[S] 2026-09-16, 불확실`.
- one sec(개발사) 지원 문서: 앱 열기 자동화 지연이 iOS 26부터 회복되었다고 서술 `[S] https://feedback.one-sec.app/help/articles/7569907-shortcut-automations-are-slow-ios, 2026-03-16, 불확실(개발사 주장)`.
- MacStories·RoutineHub·Hacker News에서 Arrive/Leave 지연 정량 보고는 **찾지 못함**.
- **종합(추론)**: Arrive/Leave는 "도착·출발 후 수 분 지연 가능, 가끔 누락"을 전제로 설계해야 하고, 지연이 그대로 "집 밖인데 디밍 안 됨/집 안인데 디밍됨" 오류로 나타난다. 이 위험은 위치 방식(A)이 가장 큼.

---

## 2. iOS 내장 "볼륨 설정"(Set Volume)

- 미디어/벨소리 선택: "Set Volume can now adjust either the Media volume or the Ringtone volume" `[E] https://support.apple.com/en-us/111098 (iOS 17 새 기능), 날짜 미확인, 확인됨`. 반면 iOS 14 시절엔 벨소리/미디어가 뒤섞였다는 오래된 보고 `[E] r/shortcuts/comments/iut9xz, 약 2020, 불확실`.
- **iOS 27 신규**: "“Set Volume” can now set volume for Alarms and Timers and System Sounds (iOS and iPadOS)". 같은 페이지에 "Get Network Details now supports Ethernet interfaces", "“Location” can now reference a user’s home and work locations", "Get Current VPN", Shortcuts Storage(Get/Store/Delete Stored Content) 추가. `[A] https://support.apple.com/en-us/149045, 2026-10-26, 확인됨`
- 값은 0~1 소수(변수 사용 시). 상대 증감은 근거 못 찾음 `[E] https://macnative.com/list-of-default-control-actions-for-ios-shortcuts/, 2025-10-24, 확인됨(해당 글 기준)`.
- 자동화 안에서 조용히 실행되는지: iOS 26에서 블루투스 연결 자동화가 알림센터 기록만 남기고 조용히 실행된다는 개인 블로그 `[E] https://iphonefilez.com/shortcuts-personal-automation-bluetooth-iphone.html, 2026-06-09, 불확실`.
- **볼륨 HUD는 뜬다**: "On iPhone the volume changes briefly (see below), which shows the volume HUD and is audible if media is playing." `[E] https://www.reddit.com/r/shortcuts/comments/1xkazif/ , 2026-10-31, 가능성 높음`(작성자 1인).
- 블루투스/AirPods 연결 시: "the volume is either set to 30% or really loud" (미해결) `[S] https://talk.automators.fm/t/set-volume-shortcut-sets-random-volume/13790, 2022-05-16, 불확실`. Actions 저장소 이슈 #208: 블루투스 스피커/AirPlay 재생 중 Set Volume은 폰 볼륨만 바꾸고 스피커 볼륨은 안 바뀐다는 제보, 작성자(Sindre) 답: "This is unfortunately not possible." `[G] https://github.com/sindresorhus/Actions/issues/208, 2023-12-22, 확인됨(보고 존재)`.
- 속도 제한: Set Volume / Get Device Details 반복 호출 제한에 대한 문서·보고를 **찾지 못함**(불확실, 부재 증거).
- **현재 볼륨 읽기**: 내장 "Get Device Details → Current Volume"의 존재는 Apple 릴리스 노트가 "now rounds numbers, including the current battery level, volume, and brightness"라고 언급 `[E] https://support.apple.com/en-us/101583, 2024-01-10(검색 날짜), 가능성 높음`. 읽기 정확도 보고는 상충: "It shows me 81.25 whether I have the volume set to 0 or 100", "the Get Volume captured the ringer volume and not the media volume" `[E] https://www.reddit.com/r/shortcuts/comments/j54pa2/ , 약 2020, 불확실`. 사용자 스크립트가 현재 볼륨을 읽어 자동화에 쓰는 사례 `[E] https://www.reddit.com/r/shortcuts/comments/16ie9zg/ , 2023-09-14, 가능성 높음`. **현재 iOS 27에서의 정확도·변경 트리거는 확인 못 함 → 복원 기능의 핵심 불확실점.** "볼륨이 변했을 때" 트리거는 없다 `[E] https://www.reddit.com/r/shortcuts/comments/1ghminl/ , 2024-11-02, 가능성 높음`.
- 음소거·재생 제어: Play/Pause, Set Playback Destination, 소음 제어 모드 액션 존재 `[E] https://macnative.com/list-of-default-media-actions-for-ios-shortcuts , 2025-07-31 기준, 가능성 높음`. "무음 모드 설정"은 하드웨어 무음 스위치가 없는 기기 전용: "This action is only available on iOS devices that don't have a hardware silent mode switch." `[E] macnative, 2025-10-24, 확인됨`. 무음 모드 읽기 내장 액션 없음(Sindre 가이드) `[E] https://sindresorhus.com/guides/check-silent-mode-shortcuts-iphone, 2026-11-24, 확인됨`.
- "Set Playback Destination"은 현재 연결된 기기만 목록에 표시 `[S] https://matthewcassinelli.com/actions/change-playback-destination-2/, 2020-08-31, 불확실`. 단축어에서 "현재 출력이 헤드폰인가" 조건 분기하는 내장 방법은 근거 못 찾음.

---

## 3. 서드파티 앱이 시스템/미디어 볼륨을 바꿀 수 있나 (iOS)

- Apple: "Only the user can directly set the system volume. Provide a volume control in your app, using MPVolumeView" `[E] https://developer.apple.com/documentation/avfaudio/avaudiosession/outputvolume, 날짜 없음(© 2026), 확인됨`. AVPlayer 문서: "There is no programmatic way to control the system volume in iOS" `[S] 확인됨(발췌)`.
- Sindre(Actions 작성자): "iOS is quite locked down and there's unfortunately no way for a third-party app to do this. Only Apple could make an action for this." `[G] https://github.com/sindresorhus/Actions/issues/147, 2023-09-09, 확인됨(작성자 주장)`. 공식 사이트 "Impossible actions" 목록: "Media volume", "All audio playback destinations" `[E] https://sindresorhus.com/actions, 2026-11-27 열람, 확인됨(작성자 주장)`.
- MPVolumeView 슬라이더 조작 우회: Stack Overflow가 iOS 11.4+에서 동작 보고, Qiita가 iOS 17.3 동작 보고 `[E] https://stackoverflow.com/questions/33168497 ; https://qiita.com/sekibouya/items/990bf2ab9e3e57ed9f81, 2024-03-22, 가능성 높음`. 반면 "Does not work anymore" 댓글 `[E] https://stackoverflow.com/questions/10286744, 2024-03-05, 불확실`.
- **백그라운드 동작**: 슬라이더는 뷰 계층에 있어야 하므로 UI 없는 백그라운드 App Intent에서는 성립하지 않는다(추론, 근거 없음, 불확실). 포럼에 "MPVolumeView를 화면에 넣지 않으면 항상 0" 보고 `[A] https://developer.apple.com/forums/thread/813242, 2026-03 답글, 가능성 높음`.
- **App Review**: Stack Overflow "is completely unsupported, is likely to break in the future… and can potentially get your app removed from AppStore" `[E] https://stackoverflow.com/questions/72509073, 2022-06-05, 가능성 높음`(작성자는 출시했다고 주장). App Review 가이드라인 2.5.9: "Apps that alter or disable the functions of standard switches, such as the Volume Up/Down and Ring/Silent switches… will be rejected."(하드웨어 버튼 조항, 프로그램 볼륨 조절 자체 금지 여부는 문서에서 확인 못 함) `[E] https://developer.apple.com/app-store/review/guidelines/, 날짜 없음, 확인됨(문구)`. 실제 반려/통과 사례 문서화된 건 못 찾음.
- **결론**: iOS에서 볼륨은 **앱이 아니라 사용자의 단축어 안 "볼륨 설정" 액션**이 하는 것만이 정공법. 앱 쪽 해법은 사실상 없음.

---

## 4. 백그라운드 App Intent에서 헤드폰/오디오 경로·볼륨 읽기

### 4-1. Sindre Sorhus "Actions" 소스 (요청 항목)
- **전제 정정**: 공개 저장소 `sindresorhus/Actions`의 `main`은 커밋 **1개**("Init", 2025-02-18/2025-02-17 푸시)이고 태그·릴리스가 없다. README: "The app is no longer open-source. … the project received minimal contributions while facing challenges with App Store clones." 즉 **공식 저장소 히스토리에는 소스가 없다.** `[G] https://github.com/sindresorhus/Actions, 2026-11-27 열람, 확인됨`
- **소스는 오래된 포크에 남아 있다.** 내가 직접 클론: `dockercore/Actions` 커밋 `aece8fe` "3.1.0"(2024-01-23). 에이전트는 `lublak/Actions` 커밋 `9e47db4` "3.3.0"(2024-06-28)에서도 같은 3개 파일을 확인했다고 보고. 라이선스 MIT(`license` 파일). `[G] https://github.com/dockercore/Actions/tree/aece8fe… , 확인됨`
- **Get Audio Playback Destination** (`Intents Extension/Actions/GetAudioPlaybackDestination.swift`):
```swift
func perform() async throws -> some IntentResult & ReturnsValue<String?> {
    guard let outputDevice = AVAudioSession.sharedInstance().currentRoute.outputs.first else {
        return .result(value: nil)
    }
    let result = await outputDevice.portType == .builtInSpeaker
        ? UIDevice.current.model
        : outputDevice.portName
    return .result(value: result)
}
```
  설명문: "Known limitation: It will not be able to detect when the output is an AirPlay device because of a system bug." → 세션 `setActive`/`setCategory` 없이 `currentRoute`만 읽는다(저장소 전체 grep에서 `setActive` 호출 없음). **인텐트 확장(백그라운드) 프로세스에서 동작하는 상용 앱의 구현**이라는 점이 핵심 근거. 단, 이 코드가 현재 iOS 27에서도 신선한 값을 주는지는 이 소스로 증명되지 않음(2024년 코드). 확인됨(코드), 불확실(현재 동작).
- **Is Audio Playing** (`IsAudioPlaying.swift`): `.result(value: AVAudioSession.sharedInstance().isOtherAudioPlaying)`. 주석 `// https://github.com/feedback-assistant/reports/issues/438`. 알려진 문제: 마이크 활성이면 true, 소리 인식 켜면 true, AirPlay 재생이면 false, 통화 종료 후 한동안 true. 확인됨(코드).
- **Is Silent Mode On** (`IsSilentModeOn.swift` → `Shared/Utilities.swift` `Device.isSilentModeEnabled`): 가장 작은 무음 MP3를 `SystemSound`로 재생하고 소요 시간을 잰다.
```swift
// When silent mode is enabled, the system skips playing the audio file and the function takes less than a millisecond to execute.
let duration = await ContinuousClock().measure { await silentAudio.play() }
return duration < .milliseconds(50) // 10ms works on modern phones, but 50ms is required for older phones like iPhone 8.
```
  주석: Voice Memos 녹음 중에는 무음이 아니어도 true. 확인됨(코드).
- Actions 앱 안에 볼륨 설정 구현은 없음(`outputVolume`, `MPVolumeView` 사용 없음; Debug 액션이 `currentRoute.outputs`와 `isOtherAudioPlaying`, `secondaryAudioShouldBeSilencedHint`만 출력). 확인됨(grep).

### 4-2. `outputVolume` 신선도
- Apple 포럼 813242(2026-01, iOS 18.1/18.6.2): "outputVolume only seems to update when the system volume is changed while the app is in the foreground." 답글(2026-03): "Apple made things more restrictive since iOS 18 (it was working on iOS 17.6)" / MPVolumeView를 화면에 넣어야 하며 아니면 항상 0. 다른 답글: 백그라운드 오디오 기능을 켜면 해결. `[A] https://developer.apple.com/forums/thread/813242, 2026-01~03, 확인됨(보고 존재)/가능성 높음(실제 stale)`
- Apple 포럼 799104(2025-09, iOS 18.0.1~18.6.2): `setActive(false)` 후 볼륨 변경, 재활성화해도 이전 값. DTS: "there is no known workaround." iOS 17.6.1·16.0.3은 정상. `[A] https://developer.apple.com/forums/thread/799104, 2025-09, 확인됨`
- **결론(추론)**: App Intent(백그라운드)에서 `outputVolume`으로 "복원용 이전 볼륨"을 읽는 방식은 iOS 18+에서 신뢰 불가. 볼륨은 앱이 아니라 **단축어의 "현재 볼륨 가져오기"류로 읽고 단축어 Storage에 저장**해야 하는데 이 경로는 미검증.
- `currentRoute`에 대해서는 신선도 관련 포럼 보고를 **찾지 못했다**(불확실). Apple 문서는 "A description of the current audio route's input and output ports."만 서술 `[E] https://developer.apple.com/documentation/avfaudio/avaudiosession/currentroute, 확인됨`.
- App Intent 백그라운드 한도: "the system gives tasks 30 seconds to run in the background unless you use the methods of this protocol to extend that runtime." `[E] https://developer.apple.com/documentation/AppIntents/LongRunningIntent, 날짜 없음, 확인됨`. App Intents extension 안의 인텐트는 항상 백그라운드 실행 `[S] https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents, 가능성 높음`.

---

## 5. iOS 지오펜싱과 "집" 판별

### 5-1. CLMonitor / CLCircularRegion (Always)
- 재실행: "The app will indeed be relaunched using Region Monitoring even if force quit." / "the minimum radius could vary between 100 to 500 meters (and sometimes more, in rural areas)" / "there is a throttle of once launch every 3-5 minutes" / 진입 시 "certain amount, and then stay there for a while" / Wi-Fi·모바일 신호 기반이라 좌표가 어긋날 수 있음 `[E] https://developer.apple.com/forums/thread/818908, 2026-03(Apple 직원 답변), 확인됨`.
- Apple 문서: "Core Location prevents any single app from monitoring more than 20 conditions", 앱이 꺼져 있으면 시스템이 실행을 시도하고 모니터를 같은 식별자로 재생성해야 함, 재부팅 후 잠금 해제 전에는 모니터링 불가 `[E] https://developer.apple.com/documentation/corelocation/monitoring-the-user-s-proximity-to-geographic-regions, 확인됨`. 권한 표: 종료된 앱 자동 실행 "Yes for significant location change, visits, and region monitoring" (When In Use는 No) `[E] https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services, 확인됨`.
- 지연: "an app can expect to receive the appropriate region entered or region exited notification within 3 to 5 minutes on average, if not sooner." (구형 API 문서, iOS 6 시절 서술) `[E] https://developer.apple.com/documentation/corelocation/cllocationmanager/startmonitoring(for:), 확인됨(문구)/현재 보장 아님`.
- **iOS 18+ CLServiceSession**: "Always authorization will only be effective when you hold one of these [sessions], and you can only start holding one when your app is in the foreground." / 앱 종료 시 "you must recreate the CLServiceSession immediately upon launch in the background." `[E] https://developer.apple.com/videos/play/wwdc2024/10212/, 2024-06-12 ; https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background, 확인됨`.
- **신뢰도 불만**: 포럼 768373(2024-11~2025-11): "Most of the times, events are missed entirely." / 포럼 806783(2025-11): CLMonitor 이벤트가 레거시 CLCircularRegion의 약 1/5(122 vs 617) "not reliable… in iOS 26 at least" / r/iOSProgramming 1nnhfvs(2025-09): 150m 집 지오펜스로 집중 차단 앱을 만든 개발자 "unfortunately it is very unreliable" / 포럼 826964(2026-05): iOS 26.4.2에서 강제 종료 앱이 재실행 안 됨(단일 보고, Apple 3월 답변과 상충) `[E] 각 URL, 가능성 높음`.
- **App Review**: 거절 문구 사례(일반 위치 요청 UI 가이드) `[E] https://developer.apple.com/forums/thread/757532, 2024경, 확인됨(문구)`. "Always 위치 요청 유틸리티 앱이 거절됐다"는 1차 사례는 **찾지 못했다**(불확실). 서드파티 요약: "Apple is particularly strict about 'Always' location — you must demonstrate a continuous background location need" `[E] https://appstorereject.com/rejections/apple/5/guideline-515-privacy-requesting-location-access-without-relevant-feature, 불확실`. 목적 문자열 규칙(5.1.1): 리소스 이름만 반복하거나 막연한 이점을 약속하는 문구는 불충족 `[S] 가능성 높음`. 필요 키: NSLocationWhenInUseUsageDescription + NSLocationAlwaysAndWhenInUseUsageDescription.
- **권고(추론)**: 위치 권한을 앱이 가지면 "권한 0" 포지션이 깨지고 심사·신뢰 비용이 생기며 신뢰도도 낮다. 도착/떠남은 **단축어 자체 트리거(OS가 위치를 처리)**에 맡기는 편이 낫다.

### 5-2. 위치 권한 없이 "집"을 아는 방법
- **Focus 필터(SetFocusFilterIntent)** — 진지하게 평가한 결과:
  - 권한: Apple 샘플 문서에 별도 권한 프롬프트 없음. 사용자가 설정 → 집중 모드 → 필터 추가에서 앱 필터를 수동 추가. "Turn on the modified Focus to receive those parameters in the sample app's App Intents extension. The system calls the perform function…" / 끌 때는 기본값(nil) 전달 `[E] https://developer.apple.com/documentation/appintents/defining-your-app-s-focus-filter, 확인됨`. WWDC22: "If the app is not running, you can implement an extension that will get spun up." `[E] https://developer.apple.com/videos/play/wwdc2022/10121/, 2022-06-07, 확인됨`.
  - 집중 모드는 시간·위치·앱 사용 중에 자동 켜짐 설정 가능: "특정 시간, 위치 또는 특정 앱을 사용하는 동안 집중 모드가 자동으로 켜지도록 설정하기" `[E] https://support.apple.com/ko-kr/guide/iphone/iphd6288a67f/ios, 확인됨`.
  - 읽을 수 있는 것: 필터의 자체 @Parameter 값뿐. 어떤 집중 모드인지는 사용자가 파라미터로 이름을 고르게 해야 알 수 있다. Home Assistant 소스 주석(내가 `gh api`로 재확인): "iOS performs it with that name when the Focus turns on, and with none when it ends. That, and asking iOS for its current values, are the only ways iOS tells an app _which_ Focus is on." `[G] https://github.com/home-assistant/iOS/blob/master/Sources/App/Settings/Focus/FocusNameFocusFilterAppIntent.swift, 최신 커밋 2026-10-25, 확인됨`.
  - **중대 버그**: 같은 파일 주석: "a plain `SetFocusFilterIntent` is only reliably performed while the app is in the foreground, and silently skipped when iOS would have to launch the app to run it … The conformance [LiveActivityIntent] opts the intent into being run in the app's process in the background." `[G] 위 파일, 확인됨(앱 개발자 주장, Apple 진술 아님)`. 포럼 826766(2026-05)도 동일 증언 `[E] https://developer.apple.com/forums/thread/826766, 가능성 높음`. → **필터 구현은 `LiveActivityIntent`를 같이 채택하고 앱을 종료한 상태에서 실기기 테스트해야 한다.** iOS 27 릴리스 노트: "Fixed: Focus automations migrated from iOS 26 to iOS 27 do not work." `[E] 가능성 높음`.
  - 대안 INFocusStatusCenter는 권한 필요, 어떤 집중 모드인지 모름(알림 수신 가능 여부만) `[E] https://developer.apple.com/documentation/intents/infocusstatuscenter, 확인됨`.
  - **평가**: 사용자가 (1) "집" 집중 모드 만들고 위치 자동화 설정 (2) 앱 필터 추가를 직접 해야 해서 설정 단계가 많지만, 앱은 위치·모션·Wi-Fi 권한을 일절 받지 않는다. 또한 사용자가 이미 쓰는 "집/직장" 집중 모드에 필터만 붙이면 된다. **권한 0 유지**가 최우선이면 가장 유력하지만 백그라운드 호출 버그 때문에 실기기 검증 전 약속 불가.
- **NWPathMonitor**: Wi-Fi vs 셀룰러 구분만 가능, 어느 Wi-Fi인지 모름 `[E] https://developer.apple.com/documentation/network/nwpath/usesinterfacetype(_:), 확인됨`. SSID는 `NEHotspotNetwork.fetchCurrent`가 위치 권한(정밀) 또는 VPN 구성 + Wi-Fi 정보 entitlement를 요구 `[E] https://developer.apple.com/documentation/networkextension/nehotspotnetwork/fetchcurrent(completionhandler:), 확인됨`. → 권한 0과 양립 불가.
- **HomeKit**: 첫 사용 시 홈 데이터 권한 프롬프트 `[E] https://developer.apple.com/documentation/homekit/hmhomemanager/authorizationstatus, 확인됨`. "집에 있는지" 직접 API는 못 찾음.
- **단축어 내장 Wi-Fi 트리거**: 앱 권한 없이 "집 Wi-Fi에 연결" 이벤트 제공(위 §1-3). 단축어 "네트워크 세부정보 가져오기"로 SSID를 읽어 분기하는 사례 `[S] https://vpnadvisor.net/blog/ios-vpn-shortcuts-automation, 2026-05-30 / https://www.intuitibits.com/2023/09/21/yet-another-wi-fi-details-shortcut-for-ios, 2023-09-21, 가능성 높음`. 갱신 안 됨 주의: 단축어를 다시 실행해야 값 갱신 `[S] 불확실`. 이 액션이 필요로 하는 사용자 권한(위치 허용 프롬프트 여부)은 Apple 문서로 확인 못 함.
- **iOS 27 신규**: "Location" 액션이 사용자의 집/직장 위치를 참조 가능 `[A] https://support.apple.com/en-us/149045, 2026-10-26, 확인됨`.

---

## 6. iOS CMMotionActivityManager (걷기/차량/정지)

- 권한: `NSMotionUsageDescription` 필수(없으면 앱 크래시). 사용자는 "동작 및 피트니스" 권한 프롬프트를 받음 `[E] https://developer.apple.com/documentation/coremotion/cmmotionactivitymanager, 확인됨`.
- 핸들러: 앱이 정지된 동안 업데이트는 전달되지 않고 "best effort", 놓친 구간은 `queryActivityStarting`으로 조회 `[E] …/startactivityupdates(to:withhandler:), 확인됨`. 조회는 "A delay of up to several minutes in reported activities is expected. … only the last seven days" `[E] …/queryactivitystarting(from:to:to:withhandler:), 확인됨`.
- 상태 불확정: 차가 신호에서 서면 automotive와 stationary 동시 true, 모두 false도 가능 `[E] https://developer.apple.com/documentation/coremotion/cmmotionactivity, 확인됨`.
- **백그라운드 App Intent에서 동작 여부**: Apple·개발자 근거 **없음**(불확실). 권한 프롬프트는 화면 없이 띄울 수 없으므로 사전에 앱에서 허용해야 한다(추론). 지연이 수 분이라 "지금 상태"가 아닌 "최근 과거"만 알 수 있고, 위치(집/밖)와는 무관하다. **집 판별에는 부적합**.

---

## 7. iOS 27 / WWDC26 변화

- **자동화가 단축어 안으로 통합되고 공유 가능.** Apple: "Automations are now built directly into shortcuts, including shared shortcuts" / "Automations now sync between devices" / 새 자동화 트리거: 알림("When I receive a notification from News"), 키보드, 스크린샷. `[A] https://support.apple.com/en-us/149045, 2026-10-26, 확인됨`
- WWDC26 세션 310 "What's new in Shortcuts": "Automations now live directly in the Shortcuts editor, alongside the actions that run in a shortcut and they're easier to set up than ever." 알림 트리거 예: 앱이 "soup delivery is close" 알림을 보내고 "arriving" 단어 필터로 단축어 실행. 권고: "If you follow the best practices for designing notifications…" `[A] https://developer.apple.com/videos/play/wwdc2026/310/, 2026-06-08, 확인됨`(트랜스크립트 직접 읽음)
- **Shortcuts Storage**(세션 310): "With Storage, you can now save content within a shortcut, to persist it between runs." 값은 기기 간 동기화, "You can also create a global value which is shared across multiple shortcuts." 액션: Get/Store/Delete Stored Content, Add Item to List `[A] 같은 세션 트랜스크립트·Apple 신기능 페이지, 확인됨`. → **"집 여부" 플래그를 전역 값으로 두고 앱별 단축어에서 읽는 설계 가능성(추론, 미검증).**
- MacStories iOS 27 리뷰: "they're no longer a separate section of the app, but instead appear as 'special actions' at the very top of a shortcut, which means that you can also share shortcuts that contain automations with other users. Finally." / "automations will be disabled by default (and visibly grayed out) on the receiver's end upon installation. To enable an automation, you'll have to flip its main toggle at the top of a shortcut, and then it'll be able to run with configuration options previously set by the creator of the shortcut." / 한 단축어에 여러 자동화(트리거) 스택 가능 / 알림 트리거는 발신 앱·제목/부제/본문 필터 `[A] https://www.macstories.net/stories/ios-and-ipados-27-review/13/, 2026-09-14, 확인됨`.
- iOS 27.2 신규: 장치 열림/닫힘 자동화(iPhone Duo), **App 트리거가 닫힌 앱 이름 제공** `[A] https://support.apple.com/en-us/149045, 확인됨`.
- **앱이 자동화를 프로그램으로 생성/활성화하는 API**: 찾지 못함. 세션 310·345, App Intents 업데이트 페이지, iOS 27 릴리스 노트에서 언급 없음 `[E] https://developer.apple.com/documentation/Updates/AppIntents 외, 부재 증거이므로 가능성 높음`. 내가 직접 확인한 범위: 세션 310 전문(자동화 API 언급 없음). 세션 345 전문은 에이전트 확인.
- 대체 경로: 알림 트리거로 앱이 단축어를 실행시키는 패턴(예: Deflector 앱이 "shareable automation" 포함 단축어를 안내) `[S] https://www.macstories.net/ios/deflector-turns-ios-27-notification-triggers-into-a-shortcut-launcher/, 2026-10-06, 가능성 높음`. (알림 사용은 앱에 알림 권한이 필요하므로 "권한 0"과 충돌.)
- 문서 불일치 주의: Apple 자동화 소개 문서는 "자동화는 한 기기에만 적용"(iOS 26 한국어) 반면 iOS 27 요약은 "sync between devices" `[A]/[E]`. 서드파티 블로그가 이 불일치를 지적 `[S] https://cupertinoos.com/iphone-automation-triggers-list, 2026-10-14, 불확실`.

## 8. 자동화 공유 / 사전 입력된 생성 화면 딥링크

- iOS 26 이하: 공유는 단축어 단위(iCloud 링크·파일)만, 자동화 제외 `[A] https://support.apple.com/ko-kr/guide/shortcuts/apdf01f8c054/ios, 확인됨`.
- **iOS 27: 가능.** 자동화가 단축어에 포함되어 iCloud 링크/파일로 배포(위 MacStories). iCloud 링크가 트리거 자체를 싣는다는 서드파티 서술 `[S] https://gadgetsnow.indiatimes.com/tech-news/how-to-build-an-ios-27-shortcut-by-describing-it/articleshow/132894451.cms, 2026-08-05, 가능성 높음`.
- 수신자 몫: 최상단 메인 토글 켜기(확인됨). **앱 선택·장소·"잠금 시 실행 허용" 같은 설정이 공유 링크에서 얼마나 보존되는지는 문서로 확인 못 함**(불확실). 위치·앱 선택은 기기별 이해가 필요할 수 있음(추론).
- URL 스킴: Apple 문서는 `shortcuts://`, `shortcuts://create-shortcut`, `shortcuts://open-shortcut?name=`, run-shortcut만 서술 — 자동화 생성 매개변수 없음 `[A] https://support.apple.com/ko-kr/guide/shortcuts/apda283236d7/ios, 확인됨`. `shortcuts://import-shortcut?url=…&name=…`는 Apple 문서에는 없고 서드파티 문서에만 존재 `[E] https://swiftrocks.com/running-other-apps-siri-shortcuts-through-deep-links-in-swift, 2018-10-26, 가능성 높음`. 로컬/HTTP 파일은 "Import failed"이고 iCloud 링크만 받는 것 같다는 개인 시도 `[S] https://dev.to/eugeniya_ivanova_4a58eadc/…, 2026-07-27, 불확실`. iOS 27에서 자동화가 든 단축어를 import-shortcut으로 가져오는 동작은 **미검증**.
- 결론: "앱이 자동화를 만들어 준다"는 여전히 불가(찾지 못함). "사용자가 자동화가 내장된 단축어 링크를 받아 가져오고 토글을 켠다"는 iOS 27 한정으로 가능성 높음(앱 배포 타깃이 iOS 27이므로 해당 경로 사용 가능).

---

## 9. Android 볼륨과 헤드폰 감지

- **Android 17 백그라운드 오디오 강화(가장 큰 발견)**: "Starting in Android 17, the audio framework enforces restrictions on background audio interactions including audio playback, audio focus requests, and volume change APIs … All apps running on Android 17 that have these background audio interactions must have a visible activity or must be running a foreground service that is not of type SHORT_SERVICE. This applies whether or not the app targets API level 37. If an app targets Android 17 (API level 37), there is an additional restriction … the app must be running a foreground service that has while-in-use (WIU) capabilities." / "If the app tries to call audio APIs while the app is not in a valid lifecycle, the audio playback and volume change APIs fail silently without throwing an exception or providing a failure message." 영향 API: `setStreamVolume`, `setStreamMute`, `adjustStreamVolume`, `adjustVolume`, `adjustSuggestedStreamVolume`, `setRingerMode`(전체 목록은 에이전트 보고). `[A] https://developer.android.com/about/versions/17/changes/bg-audio?hl=en, 2026-10-28, 확인됨`. 진단: `adb shell cmd audio set-enable-hardening <enable|disable|throw>`, `AudioHardening` 로그(level: full = FGS는 있으나 WIU 없음, level: partial = FGS 없음).
  - 실제 보고: BOOT_COMPLETED에서 시작한 FGS는 WIU가 없어 `setStreamVolume`/`adjustStreamVolume`이 조용히 무시됨 `[E] https://issuetracker.google.com/issues/531171104, 2026-07-05, 확인됨`; "Since Android 17, volume and ringer mode APIs are silently ignored when called from the background." `[E] https://issuetracker.google.com/issues/558321034, 확인됨`.
  - **접근성 서비스가 "유효한 생명주기"인지 문서에 언급 없음**(문서는 접근성 서비스를 다루지 않음). 접근성 서비스는 시스템이 바인딩한 서비스라 "보이는 액티비티도 FGS도 아님" 상태일 가능성이 높다(추론, 가능성 높음). **Android 17 실기기에서 `setStreamVolume`을 접근성 서비스 콜백에서 호출해 `AudioHardening` 로그를 보는 실험 필수.**
- DND: "From N onward, volume adjustments that would toggle Do Not Disturb are not allowed unless the app has been granted Notification Policy Access." → 벨/알림 스트림에 해당. `STREAM_MUSIC`은 해당 없을 것으로 추정(문서 직접 근거 아님) `[E] https://developer.android.com/reference/android/media/AudioManager, 확인됨(문구)/가능성 높음(적용 범위)`. `setStreamVolume` 항목에 MODIFY_AUDIO_SETTINGS 요구 서술 없음.
- 헤드폰 감지: `AudioManager.getDevices` / `AudioDeviceCallback`. 문서에 권한 요구·BLUETOOTH_CONNECT 언급 없음 `[E] https://developer.android.com/reference/android/media/AudioDeviceCallback (2026-08-03), https://developer.android.com/reference/android/media/AudioDeviceInfo, 확인됨`. BLUETOOTH_CONNECT는 페어링된 블루투스 기기와의 통신용 `[E] https://developer.android.com/develop/connectivity/bluetooth/bt-permissions, 확인됨`. AudioDeviceInfo 이름·주소 필드 마스킹 여부는 근거 없음(불확실, 기기 테스트).
- 안전 볼륨/기기별 볼륨 인덱스(스피커 vs 헤드폰 별도 저장)는 이번 조사에서 문서 근거를 확보하지 못함(불확실, AOSP 지식 기반 추정이라 확정 금지).
- **오픈소스 앱 (라이선스)**:
  - AppMixer `github.com/0NLyM/AppMixer` — Shizuku + 접근성 서비스, `getActivePlaybackConfigurations` + `IPlayer.setVolume` — GPL-2.0 `[E] 확인됨`
  - Tune `github.com/PremPoddar/Tune` — 접근성 서비스 + DynamicsProcessing, 스피커·유선·블루투스 기기별 레벨 — Apache-2.0. README: "Do Not Disturb access: Required by Android to change ring and notification volume. Tune never toggles DND." `[E] 확인됨`
  - mixer-1 `github.com/farizanjum/mixer-1` — Shizuku, LICENSE 없음 / multiAPPaudio `github.com/channelramble/multiAPPaudio` — ADB 1회 부여, 라이선스 못 찾음 / IndividualAppVolumeControl — 루트·Magisk, 라이선스 못 찾음 / Easer `github.com/renyuneyun/Easer` — GPLv3+ 자동화 `[E] 확인됨/불확실`
  - Khamosh(MIT, 지오펜스로 스트림별 음소거·감소·DND), GeoSound "fencer"(지오펜스 소리 모드, 공개 저장소) `[E] 가능성 높음`. 앱별 볼륨은 대부분 Shizuku/루트/ADB 의존이라 Play 배포용 참고로는 부적합. 이들의 `setStreamVolume` 동작은 Android 17에서 재검증되지 않음.

## 10. Google Play 접근성 서비스 정책

현재 정책 텍스트(내가 직접 열어 인용):
- "Google Play restricts the use of the AccessibilityAPI and isAccessibilityTool flag. Only services that are designed to help people with disabilities access their device or otherwise overcome challenges stemming from their disabilities are eligible to declare that they are accessibility tools." `[A] https://support.google.com/googleplay/android-developer/answer/10964491?hl=en, 날짜 없음, 확인됨`
- "Other examples of apps that are not accessibility tools are: antivirus software, automation tools, assistants, monitoring apps, cleaners, password managers, and launchers." (같은 페이지) → **디밍·볼륨 유틸리티는 접근성 도구 플래그 사용 불가, 즉 공개 고지 + 선언 경로.**
- 공개 고지 요건: 앱 안, 일반 사용 흐름에서 표시, 접근하는 데이터와 사용 방식 설명, 적극적 동의, 별도 고지. "If you change how your app uses this API, you must submit the form again with updated and accurate information. Deceptive and non-declared uses of these APIs may result in a suspension of your app and/or termination of your developer account." (같은 페이지)
- 자동화: "This does not prohibit deterministic, rule-based automation, where behavior follows a static, human-defined script (for example, "If Trigger X occurs, perform Action Y")." / "Any use of the Accessibility API that enables an app to autonomously initiate, plan, and execute actions or decisions is strictly prohibited." (같은 페이지)
- 최신 요약(민감 권한 정책 페이지): "All other apps using the API must explicitly document usage on their Google Play listing, provide prominent in-app disclosures, and secure affirmative user consent. Developers must use more narrowly scoped APIs whenever possible." / "The Accessibility API cannot be used to: Change user settings without their permission or prevent the ability for users to disable or uninstall any app or service unless authorized by a parent or guardian…" / "The use of the Accessibility API must be documented in the Google Play listing." / "Apps must use more narrowly scoped APIs and permissions in lieu of the Accessibility API when possible to achieve the desired functionality." `[A] https://support.google.com/googleplay/android-developer/answer/16558241?hl=en, 날짜 없음(2026-10-29 공지가 요약을 명확화), 확인됨`. 구버전 페이지(10964491)에는 "must be documented in the listing" 문장이 없고 최신 페이지에만 있음.
- 2026-10-29 정책 공지: "AccessibilityAPI: Clarified the policy summary on the isAccessibilityTool flag usage and disclosure requirements based on app designation." `[E] https://support.google.com/googleplay/android-developer/answer/18100766?hl=en, 2026-10-29, 확인됨`. 2025-12 안드로이드 블로그: "If an app is not an accessibility tool but requests accessibility permissions and sets isAccessibilityTool=true, Play will reject it and Google Play Protect will block it on user devices." `[E] https://android-developers.googleblog.com/2025/12/enhancing-android-security-stop-malware.html, 2025-12, 확인됨`.
- 거절 사례: r/androiddev 2026-10경 "The app description on the Google Play Store does not reflect the use of AccessibilityService API"(런처의 선택 기능) — 원인은 의견 분분 `[E] https://www.reddit.com/r/androiddev/comments/1xix5g6/google_play_keeps_rejecting_my/, 확인됨(보고)/불확실(원인)`.
- **볼륨 추가의 정책 위험 평가(추론, 정책 직접 문구 아님)**:
  1. 볼륨 조절은 `AudioManager` 호출이라 접근성 API가 아니다. 접근성 서비스는 "앱이 열렸다"를 감지하는 용도에만 두고, 볼륨은 서비스 외 코드에서 호출하면 선언 목적이 달라지지 않는다.
  2. 다만 최신 정책의 "Change user settings without their permission"은 접근성 API로 사용자 설정을 사용자 허락 없이 바꾸는 것을 금지한다. 볼륨 변경을 접근성 서비스 이벤트가 직접 일으키는 구조라면 **사용자에게 명시적으로 켜게 하고(기능 토글 + 고지) 전용 기능 설명을 공개 고지·스토어 설명·선언 영상에 포함**해야 한다.
  3. "If you change how your app uses this API, you must submit the form again" → 볼륨/위치 기능을 추가하는 업데이트 때 선언 재제출 가능성. 스토어 설명에 볼륨 기능이 접근성 서비스와 연동된다는 점을 문서화해야 한다.
  4. "더 좁은 API를 대신 써라" 조항은 디밍에도 이미 걸려 있다: 앞 앱 감지에 UsageStats(PACKAGE_USAGE_STATS)가 대안으로 거론될 수 있음(추론).

## 11. Android "집 밖" 판별

- **Wi-Fi vs 셀룰러**: `NetworkCapabilities.hasTransport(TRANSPORT_WIFI/TRANSPORT_CELLULAR)` + `ConnectivityManager.NetworkCallback`. 문서에 위치 권한 요구 없음(일반적으로 ACCESS_NETWORK_STATE만). 접근성 서비스 프로세스에서 `registerDefaultNetworkCallback`이 ACCESS_NETWORK_STATE만 요구하는지 직접 서술은 못 찾음(가능성 높음). `[E] https://developer.android.com/reference/android/net/NetworkCapabilities, 확인됨/가능성 높음`
- **SSID**: "In the connected state, access to location sensitive fields requires the same permissions as WifiManager.getScanResults. If such access is not allowed, getSSID() will return WifiManager.UNKNOWN_SSID" `[A] https://developer.android.com/reference/android/net/wifi/WifiInfo, 확인됨`. `getScanResults()`: "Requires Manifest.permission.ACCESS_WIFI_STATE and Manifest.permission.ACCESS_FINE_LOCATION" `[A] https://developer.android.com/reference/android/net/wifi/WifiManager, 확인됨`. NEARBY_WIFI_DEVICES는 P2P·Aware·RTT·핫스팟 API용이며 getScanResults/startScan은 여전히 FINE_LOCATION `[E] https://developer.android.com/develop/connectivity/wifi/wifi-permissions (2026-11-16 갱신), 확인됨`. `NetworkCallback.FLAG_INCLUDE_LOCATION_INFO`: "The app will be blamed for location access if this field is included." `[E] NetworkCapabilities 문서, 확인됨`. → SSID는 위치 권한이 사실상 필수(가능성 높음). 백그라운드 전용 규칙은 못 찾음.
- **지오펜싱**: ACCESS_FINE_LOCATION + ACCESS_BACKGROUND_LOCATION(API 29+). "Android 8.0 이상에서 … 앱이 백그라운드에서 실행되고 있다면 기기에서 2분마다 지오펜싱 이벤트에 응답" `[E] https://developer.android.com/develop/sensors-and-location/location/geofencing, 확인됨`.
- **Play 백그라운드 위치 승인 기준(직접 읽음)**: "Background location may only be used when it provides a significant benefit to users and is relevant to the core functionality of the app." / "Significant user benefits include physical safety, perceived safety, and health/fitness. Minimal user benefits may include ads or offerings, analytics, personalization, entertainment, and convenience." / "Could the app deliver the same experience without accessing the location in the background?" / 필요 서류: 선언 양식, 시연 영상, 앱 내 공개 고지, 개인정보처리방침. `[A] https://support.google.com/googleplay/android-developer/answer/9799150?hl=en, 날짜 없음, 확인됨`. 가이드: "Adopting these best practices doesn't guarantee Google Play approves…" `[E] https://developer.android.com/develop/sensors-and-location/location/background, 확인됨`.
  - 2025~2026 비내비게이션 유틸리티의 승인·거절 1차 경험담은 **찾지 못함**. 벤더 가이드는 "Unable to verify background feature in the app… The video does not clearly demonstrate the declared feature" 유형 거절을 소개 `[E] https://www.appsubmitter.io/app-rejection-guides/google-play-background-location-policy/, 2026, 가능성 높음`. 2021년 사례 2건(영상·고지 때문에 반려 반복) `[S] 불확실`.
  - **정책 변경**: 2027-01-27부터 위치 최소 범위 규칙 의무화·위치 선언 `[A] https://support.google.com/googleplay/android-developer/answer/16558241 상단 "Effective January 27, 2027", 확인됨`.
  - **평가(추론)**: "편의" 목적 → 승인 가능성 낮음.
- **위치 없이 연결하는 다른 신호**:
  - Tasker Send Intent: "Tasker allows you to send arbitrary intents using the Send Intent action… This allows you to provoke behaviour in other apps." → 앱이 수신 가능한 브로드캐스트 리시버를 내놓으면 사용자의 Tasker/MacroDroid가 위치 조건으로 호출 가능(추론) `[E] https://tasker.joaoapps.com/userguide/en/intents.html, 확인됨(문구)`. 단 앱은 외부 인텐트 수신을 인증해야 하며 악용 가능성(다른 앱이 디밍 해제 인텐트) 고려 필요.
  - 삼성 Modes and Routines: 제3자 앱의 루틴 제어는 막히는 중. MacroDroid 위키: "On One UI 8.0 (Samsung Routines 4.9) Samsung has blocked routine control for third party apps entirely." / "Since the One UI 8.5 release of Samsung Routines, only a toggle is possible - Samsung has restricted explicit start/stop control to system apps." `[S] https://wiki.macrodroid.com/wiki/index.php/Action:_Samsung_Routines, 날짜 없음, 가능성 높음`. 삼성 루틴이 서드파티 앱 인텐트를 호출할 수 있는지 공식 목록은 못 찾음(삼성 지원 페이지 404).
  - Quick Settings 타일: 수동 토글, 자동 트리거 아님 `[E] https://developer.android.com/develop/ui/views/quicksettings-tiles, 확인됨`.
  - Google 어시스턴트 루틴: 제3자 앱 호출 방법 문서 못 찾음.
- **Android 16·17의 접근성 서비스 제한**: Advanced Protection Mode 문서에 접근성 앱 언급 없음 `[E] https://developer.android.com/privacy-and-security/advanced-protection-mode?hl=ko, 2026-07-29, 확인됨(부재)`. Android 16/17 동작 변경 페이지에 접근성 서비스 제한 없음(읽은 범위). 사이드로딩 차단은 AAPM 항목.

## 12. Google Play Billing Library

- 최신: 9.1.0, 2026-06-18(그 아래 9.0.0 2026-05-19) `[E] https://developer.android.com/google/play/billing/release-notes?hl=en, 확인됨`. 구글 Maven 메타데이터 `<latest>9.1.0</latest>`, `lastUpdated 20261119190937`(메타데이터 갱신) `[G] https://dl.google.com/android/maven2/com/android/billingclient/billing/maven-metadata.xml, 확인됨`.
- **매니페스트(내가 AAR 직접 해제)**: `billing-9.1.0.aar`의 `AndroidManifest.xml`에는 `<uses-permission android:name="com.android.vending.BILLING" />` 하나뿐, `minSdkVersion=23`, `targetSdkVersion=35`, `<queries>`로 `com.android.vending.billing.InAppBillingService.BIND` 등 선언, `ProxyBillingActivity` 2개(exported=false) `[G] https://dl.google.com/android/maven2/com/android/billingclient/billing/9.1.0/billing-9.1.0.aar, 확인됨`.
- **전이 의존성(POM, compile 스코프)**: androidx.activity 1.2.3, androidx.core 1.15.0, transport-api 3.0.0, **transport-backend-cct 3.1.8**, **transport-runtime 3.1.8**, play-services-base 18.5.0, play-services-basement 18.9.0, **play-services-location 19.0.0**, play-services-tasks 18.2.0 `[G] …/billing-9.1.0.pom, 확인됨`.
  - `transport-backend-cct-3.1.8.aar` 매니페스트: `ACCESS_NETWORK_STATE`, `INTERNET` `[G] 확인됨`. `transport-runtime-3.1.8.aar`: `ACCESS_NETWORK_STATE` + 서비스·리시버 선언 `[G] 확인됨`. play-services-location/base/basement AAR 매니페스트에는 `uses-permission` 없음(위치 권한을 추가하지는 않음) `[G] 확인됨`.
  - **결론**: 병합 매니페스트에는 `BILLING`, `INTERNET`, `ACCESS_NETWORK_STATE`가 들어간다(Gradle 병합 결과를 직접 빌드로 관찰하진 않아 "가능성 높음"). **"권한 0 앱"은 Billing 도입 시 불가능**하며, 이를 막으려면 `tools:node="remove"`를 쓸 수 있으나 transport가 동작하지 않을 수 있어 비권장(추론).
- Play 최소 버전: "By Aug 31, 2026, all new apps and updates to existing apps must use Billing Library version 8 or later. If you need more time … extension until Nov 1, 2026." 표: v7 마감 2026-08-31(연장 2026-11-01), v8 2027-08-31(연장 2027-11-01), v9 2028-08-31. `[E] https://developer.android.com/google/play/billing/deprecation-faq?hl=en, "Last updated 2026-11-13 UTC", 확인됨`. → 현재(2026-11-27) 신규 업로드 최소 v8, v9.x 사용 가능.

---

## 13. 선행 사례 (iOS·Android, 오픈소스 포함)

| # | 앱 | 방식 | 가격/모델 | 평점 | 불만·비고 | 근거 |
|---|---|---|---|---|---|---|
| 1 | AutoSilent (iOS) | GPS 장소·일정·캘린더·Wi-Fi로 음소거. 기본 반경 500 m | 무료 + 7일 체험 후 구독($1.99/월 보고) | 3.6 (184개), 내가 열람 | "I needed to have location active always… extreme battery drain."(2017-11-04) / "I don't think I can pay $2 every month for it."(2023-07-13) | `[A] https://apps.apple.com/us/app/autosilent/id474777148, 2026-11-27, 확인됨` 리뷰는 `[E]` |
| 2 | Sound Profile (Android) | 시간·위치·캘린더·블루투스·Wi-Fi 프로필 | 무료+구독, 100만+ | 3.4 (1.53만 리뷰) | S26 DND 설정 충돌 리뷰(2026-09-13) | `[E] https://play.google.com/store/apps/details?id=Orion.Soft, 2026-05-26 업데이트` |
| 3 | Auto Do Not Disturb (Android) | 시간·캘린더·위치·Wi-Fi·블루투스 | 광고+프리미엄, 5만+ | 평점 미표시 | OnePlus 무음 스위치 기기에서 일부 기능 미동작, 배터리 소모 인식 | `[E] https://play.google.com/store/apps/details?id=org.stormdev.autodonotdisturb` |
| 4 | **MuteAll – Silent Camera Mute (Android, 한국)** | **선택 앱이 열리면 자동 음소거, 닫으면 복원**, 앱 감지는 Usage Access, 스케줄, Tasker 연동 | 48시간 체험 후 ₩6,900 1회 구매 | 2.7 (549개, 내가 재열람; 에이전트 시점 533), 10만+ | "Earlier versions drew many 'shutter sound not muted' reviews"; 필요 권한: Usage Access, Modify Audio Settings, 다른 앱 위에 표시, 알람; "Battery optimization may shut down the background service on some devices" | `[A] https://play.google.com/store/apps/details?hl=en_US&id=com.hanamarusha.muteall.free, 2026-11-23 업데이트, 확인됨` |
| 5 | Khamosh (GitHub, MIT) | 지오펜스로 스트림별 음소거/감소/DND | 무료 OSS, 별 0 | — | README: 타 앱은 "all need location access all the time, which is bad for privacy" | `[E] 가능성 높음` |
| 6 | GeoSound "fencer" (GitHub) | OSM 지오펜스 100 m–5 km, 진입·이탈 소리 모드 | 무료 OSS | — | 취미 프로젝트 | `[E]` |
| 7 | multiAPPaudio (GitHub) | 앱별 볼륨 0–100%, ADB 1회 | 무료 OSS, ★16 | — | Pixel/스톡 Android 12+ | `[E]` |
| 8 | iOS 단축어 자동화(Apple) | 도착/떠날 때/앱 열림 + Set Volume | 내장 | — | §1·§2 참조 | `[A]` |
| 9 | Privacy Display – Shade (Android) | 오버레이 필터, Pro에서 앱별 자동 활성, 접근성 서비스로 앞 앱 감지 | 광고+일회성 Pro, 1만+ | 2.5(50개, 검색 발췌) | — | `[E]/[S]` |
| 10 | Privacy Display: Anti Peek (Android) | 오버레이 패턴+디밍, 앱별 보호, 접근성 사용 | 광고+인앱, 5만+ | 2.5 (393개) | "it overrided my entire phone blacked out the screen… I had to look up… how to… uninstall."(2026-03-23) / 설정 후 작동 안 함(2026-03-27) | `[E] https://play.google.com/store/apps/details?id=com.syslab.privacydisplay, 2026-09-11` |
| 11 | Screen Guard – Privacy Screen (Android) | 오버레이 패턴·색 필터, 불투명도 조절 | 광고+인앱, 10만+ | 3.3 (1.66K) | "accidentally set the opacity to 100%. Since then, my screen has gone completely black."(2024-12-29) | `[E] https://play.google.com/store/apps/details?id=forinnovation.screenprotector` |
| 12 | Brightness Control per app (Galaxy Studio) | 앱별 밝기 프리셋, 오버레이 권한 | 광고+인앱, 10만+ | 4.9 (1.46K) | "you can't ask for such permissions when all you do is darken my screen… Too risky."(2025-06-03) / 주 $15 구독 "seems like a scam app"(2025-05-14) | `[E] https://play.google.com/store/apps/details?id=com.bhanu.brightnesscontrolfree` |
| 13 | Samsung Privacy Display (S26 Ultra, 하드웨어) | 시야각 제한, 앱 열릴 때·PIN 입력·알림 팝업 시 자동 켜짐 | 내장 | — | "Maximum privacy protection… may slightly blur the screen or alter colors" | `[E] https://www.samsung.com/us/support/answer/ANS10010349, 2026-07-20` |
| 14 | Tideo Auto Brightness (F-Droid, MIT) | 앞 앱·시간·위치·충전·Wi-Fi 규칙으로 밝기 프로필, Usage Access, Shizuku 옵션 | 무료 OSS, ★61 | — | 흔들면 최대 밝기(너무 어두울 때 복구) | `[E]` |

- **iOS에서 앱별 화면 디밍/프라이버시 서드파티 앱은 찾지 못했다**(부재 증거). iOS 앱은 다른 앱 위에 그릴 수 없다는 점이 배경(추론, iOS 전용 출처 없음).
- 수요 신호: 위치·앱별 자동 음소거는 Sound Profile 100만+, MuteAll 10만+. 삼성이 앱별 프라이버시 디스플레이를 하드웨어로 내장.
- 반복되는 불만: 항상 켜진 위치와 배터리 소모, 구독 피로, 오버레이로 화면이 검게 막히고 복구 방법 불명, 간단한 디머가 과도한 권한을 요구, OEM별 무음 실패. 표본은 스토어 페이지의 대표 리뷰뿐이라 전체 분포는 아님.

---

## 14. 미검증·권장 실기기 실험 목록

1. **Android 17에서 접근성 서비스 콜백이 `setStreamVolume(STREAM_MUSIC)`를 성공시키는가** (`adb shell cmd audio set-enable-hardening throw` + `AudioHardening` 로그). 실패 시 FGS(WIU) 도입 필요 → 알림·FGS 유형 Play 선언·권한 0 소멸.
2. Android 14~16 동일 호출 성공 여부와 스피커/헤드폰별 볼륨 인덱스 동작.
3. AudioDeviceInfo의 이름/주소가 BLUETOOTH_CONNECT 없이 가려지는지, `getType()`만으로 헤드폰 판별이 충분한지.
4. iOS 27: 단축어 "현재 볼륨 가져오기" 정확도, Set Volume을 잠금 상태 자동화에서 실행할 때 HUD·소리·성공 여부, 블루투스/AirPods 연결 시 어느 볼륨이 바뀌는지.
5. iOS: App Intent(백그라운드, 앱 종료 상태, 잠금 상태)에서 `currentRoute`가 헤드폰을 정확히 반영하는지.
6. iOS: Focus 필터가 앱 종료 상태에서 호출되는지(`LiveActivityIntent` 채택 유/무 비교).
7. iOS 27: 자동화 포함 단축어를 iCloud 링크로 공유했을 때 보존되는 항목(앱 선택, 장소, "잠금 시 실행 허용", 실행 전 확인 여부)과 `shortcuts://import-shortcut` 동작.
8. iOS: Arrive/Leave/Wi-Fi 자동화의 실제 지연 분포(이 조사에서 정량 근거 없음).
9. iOS 단축어 "네트워크 세부정보 가져오기"가 요구하는 권한 프롬프트 종류.
10. Play: 접근성 서비스 선언 후 볼륨 기능 추가 시 재제출·심사 반응(문서 해석 외 실례 없음).

## 15. 열람 한계

- Apple 지원 페이지는 Aside 탭에서 항상 한국어로 열려 iOS 27 영문 판은 `web-fetch`(WebFetch)로만 읽었다(`[W]`).
- Apple Community 스레드(256239940, 256349766, 255148412, 254057023), r/shortcuts 일부, Samsung 지원 페이지, MacStories Club·RoutineHub·Hacker News 관련 글은 열지 못했거나 찾지 못했다.
- `aside exec` 에이전트 보고의 수치·인용은 상당수를 내가 재열람하지 못했다(`[E]` 표기). 재열람한 것: Apple 단축어 가이드 4개, Apple iOS 27 새 기능, WWDC26 세션 310, MacStories 리뷰 p13, Apple 포럼 2건, Play 정책 3페이지, Android 17 bg-audio, WifiInfo/WifiManager, MuteAll·AutoSilent 스토어 페이지, Billing AAR/POM, Sindre Actions 소스, Home Assistant 소스.
