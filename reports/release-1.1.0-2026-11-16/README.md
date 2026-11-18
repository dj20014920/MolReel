# MolReel 1.1.0 (11) 출시 전 최종 점검 — 2026-11-16 저녁

상태: **스토어 제출은 하지 못했다.** iOS 아카이브까지 만들었고, 업로드는 로그인 문제로 멈췄다. Android는 서명 키를 찾지 못해 빌드하지 않았다.

- 대상 소스: `main`의 `bc312c1` + 커밋하지 않은 변경(위젯 새 모양, 빌드 번호 11, 스토어 문구). 커밋·푸시는 하지 않았다.
- 기기: iPhone 12 Pro, iOS 27.2. 설치된 빌드는 출시 설정(Release)으로 만든 1.1.0 (11), 개발 서명.

## 1. 기능 단위와 결과 (12 Pro)

근거: `reports/launcher-latency-2026-11-15/final-qa/` (`syslog.log`, `cold.log`, `cold2.log`, `marks.txt`, `sends.jsonl`).

| 기능 | 결과 | 수치 |
|---|---|---|
| 홈 화면 아이콘으로 열기 | 어두워진 뒤 앱이 열림 | 어두워짐이 앱 열기보다 29~40ms 먼저 (3회) |
| 앱을 직접 열기 | 열린 뒤 어두워짐 | 1.14 / 1.25 / 1.33초 뒤 |
| DM 알림 배너를 눌러 들어가기 (홈 화면에서) | 열린 뒤 어두워짐 | 1.10 / 1.16 / 2.15초 뒤 (3회) |
| DM 알림 배너를 눌러 들어가기 (사파리 사용 중) | 열린 뒤 어두워짐 | 1.16초 뒤 |
| DM 알림 배너를 눌러 들어가기 (X 사용 중, 이미 어두움) | 어두운 채로 넘어감 | 밝아진 시간 0.06초 |
| 앱에서 나가기 | 원래대로 돌아옴 | 1.5~1.6초 뒤 (13회 모두) |
| 앱 안에서 제어 센터·알림 센터 내리기 | 어두움 유지 | 단축어가 실행되지 않음 |
| 위젯에서 인스타그램 끄기 → 아이콘으로 열기 | 어두워지지 않고 앱은 열림 | 답 0 |
| 위젯에서 다시 켜기 → 아이콘으로 열기 | 다시 어두워짐 | 답 1 |
| MolReel이 꺼져 있다가 깨어나서 답하기 | 정상 | 0.3~0.5초 더 걸림 |

- 배너를 누른 뒤 어두워지기까지의 시간은 대부분 iOS가 단축어를 시작하는 데 걸리는 시간(0.7~1.2초)이다. MolReel이 답하는 코드 자체는 0.016초였다.
- 확인하지 못한 것: 알림 센터 목록에 남은 알림 누르기(자동 터치가 먹지 않음), 잠금 화면에서 들어가기, 앱을 연 채 잠갔다 풀기(자동 잠금 명령이 Siri 안내를 띄워 중단), 1.0.1에서 업데이트한 사용자의 화면.

## 2. 자동 테스트

| 묶음 | 결과 | 기록 |
|---|---|---|
| 도구 (Python) | 76개 통과 | `tools-tests.log` |
| 핵심 로직 (`swift test`) | 27개 통과 | `swift-test.log` |
| 시뮬레이터: 앱 동작 27, 화면 5, 배치 3 | 35개 통과 | `sim-test.log` |
| Android 단위 테스트 + 디버그 빌드 | 94개 실패 0, 빌드 성공 (Gradle이 이전 실행 결과를 그대로 인정) | `android-test.log` |
| 스토어 문구 검사 | 17개 언어 문제 0 | `tools/store_copy.py check` |

## 3. 바꾼 것

- 빌드 번호 10 → 11 (`ios/App/project.yml`).
- App Store 문구(한국어·영어): 부제, 홍보 문구, 키워드, 소개, 심사 메모를 지금 기능에 맞게 다시 썼다. 원본 `i18n/store-ko.json`, `i18n/store-en-US.json`, `i18n/store-shared.json`, 조립본 `release/store-copy.json`, 작성 스크립트 `write_copy.py`.
- 업데이트 안내(새로운 기능): `whats-new.json` (한국어·영어).
- 앱 코드는 바꾸지 않았다. 점검에서 고칠 결함이 나오지 않았다.

## 4. 만든 것

- `release/builds/MolReel-1.1.0-11.xcarchive` — 1.1.0 (11), 위젯 포함, 서명된 단축어 199개 포함. 개발 서명 상태다.
- 기록: `ios-archive-11.log`, `ios-export-11.log`(실패), `device-release-build.log`.

## 5. 막힌 곳

| 스토어 | 막힌 이유 | 필요한 것 |
|---|---|---|
| App Store | Xcode에 Apple 계정이 없고 배포 인증서가 없다(`exportArchive No Accounts`). Aside의 App Store Connect도 로그아웃 상태다. | Xcode → 설정 → 계정에 Apple 계정 로그인, 그리고 Aside에서 App Store Connect 로그인 |
| Play 스토어 | 서명 키 위치와 암호가 저장소 문서에 없다. Java는 `/opt/homebrew/opt/openjdk@17`로 해결했다. | `MOLREEL_KEYSTORE_PATH` 등 환경 변수 4개 |
| Play 스토어 | 정식(프로덕션) 트랙이 아직 없다. 내부 테스트 1.0.1 (9), 비공개 Alpha는 1.0.0 (2) 공개·1.0.1 (9) 임시 저장. | 비공개 테스트 12명·14일 조건, 전경 서비스 신고(시연 영상) |
| Play 스토어 | 연결된 Android 기기가 없어 실기기 확인을 못 했다. | Android 기기 |

## 6. 제출 때 알아둘 것

- App Store에는 1.0.1이 공개돼 있다(2026-10-27). 등록 문구는 영어·한국어 두 개뿐이다.
- 스크린샷 3장은 옛 화면이다. 바꾸지 않았다.
- 지원 사이트(molreel.pages.dev) 설명도 옛 방식(밝기·알림 시간) 기준이다.
- 나머지 15개 언어의 iOS 문구(`i18n/store-*.json`)는 옛 내용 그대로다. App Store에는 올라가 있지 않다.
- 1.0.1 사용자가 업데이트하면 옛 단축어가 남는다. 업데이트 안내에 "옛 단축어를 지우고 새로 만들어 달라"고 적었다. 앱 안 안내는 없다.

## 7. 업데이트 안내 문구 (새로운 기능)

한국어:

```
더 간단하고 더 빨라졌어요.
• 앱마다 홈 화면 아이콘 하나면 돼요. 이 아이콘으로 열면 처음부터 어두운 화면으로 열려요.
• 알림을 눌러 들어가도 어두워지고, 나오면 원래대로 돌아와요.
• 아이콘 이름과 그림을 원하는 대로 바꿀 수 있어요.
• 위젯과 앱 안의 스위치로 전체 또는 앱별로 잠시 꺼 둘 수 있어요.
• 어두운 정도는 iPhone 설정의 ‘화이트 포인트 줄이기’에서 정해요.
이전 버전에서 만든 단축어는 지우고, 앱에서 새로 만들어 주세요.
```

영어:

```
Simpler and faster.
• One Home Screen icon per app. Open the app with it and it starts already dimmed.
• Tapping a notification dims the screen too, and leaving puts it back.
• Change the icon's name and picture any way you like.
• Pause everything, or just one app, with the widget or the switches in the app.
• Set how dark it gets with Reduce White Point in iPhone Settings.
If you made shortcuts with the previous version, delete them and create new ones in the app.
```

## 8. 추가: "어두운 정도 정하기" 안내 (2026-11-17, 커밋 전)

- 홈 화면에 카드 추가(앱을 아직 안 골랐으면 앱 고르기 카드 위, 골랐으면 목록 아래). 4단계 안내 + "설정 열기" 버튼. 한 번 누르면 한 줄짜리 "어두운 정도 바꾸기"로 줄어든다(`dimStrengthOpened`). 문구 8개 × 17개 언어(`strength_strings.py`).
- **앱에서 설정의 해당 화면(화이트 포인트 줄이기)으로 바로 여는 방법은 없다.** 2026-11-17 재조사·시험 결과(12 Pro, iOS 27.2):
  - 시스템이 직접 실행하면 된다: `settings-navigation://com.apple.Settings.Accessibility/DISPLAY_AND_TEXT/WHITE_POINT`를 개발 도구(`devicectl --payload-url`)로 설정 앱에 넘기면 디스플레이 및 텍스트 크기가 열리고 화이트 포인트 줄이기 슬라이더까지 스크롤된다. `settings-navigation://com.apple.Settings.Accessibility`는 손쉬운 사용 첫 화면, `…Settings.Search`는 설정의 "검색"(Siri 및 검색) 설정 화면이 열린다(검색창이 아님).
  - 같은 주소를 **앱 안에서 열면(`UIApplication.open`/`openURL`) 아무 일도 일어나지 않는다**(폴백 없이 시험, 앱이 그대로 남음). `prefs:` 형식은 거부되어 앱 설정 페이지로 갔다. `App-Prefs:…` 형식은 받아들여지지만 설정 > 앱 목록 화면에 도착한다(`App-Prefs:ACCESSIBILITY`도 동일).
  - Safari 주소창에서는 "‘설정’에서 이 페이지를 열겠습니까?"가 뜨지만 "열기" 뒤 "주소가 유효하지 않기 때문에 Safari가 해당 페이지를 열 수 없습니다"가 나온다. 단축어 앱의 "URL 열기" 동작은 실행되지만 설정 > 앱 목록 화면에 도착한다(시험용 단축어는 삭제함).
  - 공개 SDK: 설정 앱을 여는 상수는 `openSettingsURLString`(앱 자신의 설정 페이지), 알림 설정, 기본 앱 설정 셋뿐이다. 공식 손쉬운 사용 API `AccessibilitySettings.openSettings(for:)`(iOS 18+)가 여는 화면은 Personal Voice, 통화 오디오 추가, AssistiveTouch(+기기), 응시 제어, 자막 스타일뿐이다(SDK `AXSettings.h`).
  - Apple 개발자 포럼: iOS 18부터 이 주소들이 "설정은 열리지만 이동하지 않는다"는 보고와 Apple의 버그 신고 요청만 있고, 손쉬운 사용 화면 링크 질문에 대한 Apple 답은 위 API 안내뿐이다. 비공개 주소라 심사 지침 2.5.1 거절 사례도 있다. 다른 앱이 이동시킨다면 iOS 17 이하이거나 시스템 앱·시스템 경로에서만 가능한 것으로 보인다.
- 그래서 버튼은 공개 방식으로 설정 앱을 열고(MolReel 설정 페이지가 뜸), 안내는 "왼쪽 위 '<'로 설정 첫 화면 → '화이트 포인트' 검색"으로 쓴다. 12 Pro에서 '<'를 두 번 누르면 설정 첫 화면이고, 검색 결과 1개(손쉬운 사용 → 디스플레이 및 텍스트 크기)가 해당 화면으로 바로 들어간다.
- 강도는 설정의 슬라이더 25~100%(추정)이며 스위치를 꺼도 값은 유지된다(같은 값 0.8로 반복 켜짐을 로그로 확인).
- 테스트: `AppModelBehaviorTests` 27, `ReelDimUITests` 5, `LayoutSafetyTests` 3 통과. 가장 큰 글자 크기에서 앱 고르기 카드가 화면 밖에서 시작하게 되어 `LayoutSafetyTests`의 찾는 방식을 스크롤하도록 고쳤다.

출처: [prefs:root= non-public URL scheme](https://developer.apple.com/forums/thread/111324), [iOS 18 - Link to VoiceOver & Display settings](https://developer.apple.com/forums/thread/770077), [iOS 18 open settings URLs](https://developer.apple.com/forums/thread/759900), [Opening specific Accessibility settings with a deeplink?](https://developer.apple.com/forums/thread/838119).

## 9. 추가: 쉬운 말 문구·번역 점검·언어별 사진 (2026-11-18, 커밋 `717fac8`~`0771f4c`)

- 안내 카드와 아이콘 만들기 흐름 문구를 쉬운 말로 다시 썼다(17개 언어). 제목은 "앱을 열 때 얼마나 어둡게 만들까요?".
- 번역 점검: 사용 중인 문구 139개 × 17개 언어 빈 값·한글 잔재·서식 불일치 0건. 사진 권한 안내(`InfoPlist.xcstrings`)가 한국어뿐이어서 17개 언어로 추가. 위젯 이름·설명을 앱과 같은 "자동으로 어둡게"로 맞춤. 힌디어 설정 이름을 Apple 문서 기준 "ह्वाइट पॉइंट घटाएँ"로 수정(문서 요약 기준, 폰 미확인).
- 안내 카드의 설정 화면 사진 2장을 ChatGPT Images(Aside `repl`, 공식 도움말: 바꿀 부분을 프롬프트에 명시)로 16개 언어로 번역했다. 글자를 정해 둔 문자열과 하나씩 대조했고, 첫 줄이 영어로 남은 es·pt-BR·de·id는 문장을 명시해 다시 만들었다. 요청문은 `screenshot-i18n/PROMPT.md`.
- 앱은 `Bundle.main.preferredLocalizations`로 사진 이름(`strengthSearch_<언어>`)을 직접 고른다. 에셋 카탈로그 언어 매칭은 중국어 간체·번체를 구분하지 못했다. 사진이 없는 언어는 영어.
- 실기기(12 Pro) 확인: 일본어·한국어·중국어 번체·아랍어. 나머지 12개 언어는 시뮬레이터.
- 아직 남음: 단축어 앱에 보이는 옛 동작 이름(한국어뿐, `AutomationIntents.swift`), 쓰지 않는 옛 문구 196개, 15개 언어 스토어 문구·스크린샷·지원 사이트.
