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
