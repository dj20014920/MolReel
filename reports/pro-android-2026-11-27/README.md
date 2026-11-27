# Android Pro 구현과 에뮬레이터 시험 (2026-11-27)

범위: `android/` 와 이 폴더만 건드렸어요. 커밋·푸시는 하지 않았고 변경은 모두 작업 폴더에 남아 있어요. 버전은 그대로(1.1.0, versionCode 10)예요.

## 한눈에 보기

| 항목 | 결과 |
|---|---|
| `./gradlew testDebugUnitTest lintDebug assembleDebug` | PASS. 단위 시험 41개 통과(DimRuleTest 11, ProStateTest 21, WidgetCellsTest 7, InstalledAppsTest 2), 실패 0. 린트 오류 0, 경고 38, 힌트 2 |
| Android 17 볼륨 | 접근성 서비스가 켜져 있으면 PASS, 꺼져 있으면 무시됨 (아래 자세히) |
| 실제 결제 | NOT_RUN (에뮬레이터에 진짜 Play 스토어가 없어요) |
| 진짜 지오펜스 경계 통과 | NOT_RUN (에뮬레이터에서 안 일어났어요. 수신기에 직접 전달해서 시험) |

처음 한 번 `assembleDebug`가 `packageDebug`에서 실패했어요(린트를 동시에 돌리던 중). 같은 명령을 다시 돌리니 통과했고 다시 재현되지 않았어요. 원인은 확인하지 못했어요.

## 시험 환경

- 에뮬레이터: AVD `molreel_pro17`, Android 17(API 37) `google_apis` arm64 이미지, 데이터 2 GB. 이 이미지의 `com.android.vending`은 1.8 버전의 빈 껍데기라 실제 결제가 안 돼요.
- 도구: `adb -s emulator-5554`, `uiautomator dump`, `screencap`. 일부 시험은 `adb root`(userdebug 이미지)로 설정 파일을 직접 고쳤어요.
- 시험 앱: Settings(무료 앱 역할), Calendar(두 번째 앱 역할). Contacts는 이 이미지에서 실행이 안 돼서 뺐어요.

## 항목별 결과

PASS / FAIL / NOT_RUN. 증거는 `shots/`(스크린샷)와 `logs/`(명령 출력)에 있어요.

### 규칙과 단위 시험
- PASS 순수 규칙 `ProState.kt` 는 iOS `Pro.swift` 를 그대로 옮겼고, `ProTests.swift` 의 모든 경우를 `ProStateTest.kt` 로 옮겼어요. 볼륨은 `AudioManager` 의 정수 단계예요.
- PASS 무료 1개 제한은 `DimRule.activeTargets` 안에서 강제해요. 앱 목록이든 위젯이든 스위치를 어떻게 켜든 결과가 같아요. 20개를 모두 켜도 1개만 어두워지는 시험이 있어요.
- PASS 시계를 뒤로 돌려도 끝난 체험이 다시 열리지 않는 규칙(최고 시각 기록)은 단위 시험으로 확인했어요.
- NOT_RUN 기기에서 시계를 실제로 뒤로 돌리는 시험은 하지 않았어요.

### 결제 (Play Billing 9.1.0)
- 코딩 전에 공식 문서와 라이브러리 클래스를 확인했어요. 확인한 것: `enablePendingPurchases(PendingPurchasesParams...)`, `enableAutoServiceReconnection()`, `queryProductDetailsAsync` 결과가 `QueryProductDetailsResult`, 일회성 상품은 `oneTimePurchaseOfferDetailsList` 의 오퍼 토큰.
- 구현: 연결, 가격 조회(Play가 준 문자열 그대로 표시), 구매 시작, 성공, 취소, 승인 대기 안내, 구매 처리 안에서 확인 응답(acknowledge), 앱을 다시 열 때마다 보유 목록 재조회, "구매 복원" 버튼. 조회가 성공한 응답에서만 Pro를 거둬요(인터넷이 없을 때 잠기지 않도록).
- PASS "결제 불가" 경로: 연결 실패 후 문구와 "다시 해 보기" 버튼이 나와요 (`shots/02`, `shots/17`, `logs/60`).
- NOT_RUN 구매 성공, 취소, 승인 대기, 환불, 복원, 다른 기기 구매, 확인 응답. 상품 `pro_lifetime` 이 Play Console에 아직 없어요.
- 참고: 린트가 Billing 9.2.0 이 나왔다고 알려요. 지시대로 9.1.0 을 썼어요.

### 7일 체험과 재설치 방지
- PASS 체험 시작 전 화면에 7일, 끝나면 멈추는 것(앱 1개만 계속, 집 모드 정지), 자동 결제가 없다는 것, 계속하면 Play 가격으로 한 번 결제한다는 것이 모두 보여요 (`shots/02`).
- PASS 시작 → 남은 일수 7 → 두 번째 앱이 어두워짐 → 7일 뒤에는 다시 잠김 (`logs/31`: 체험 중 0.15, 만료 뒤 0.398 그대로).
- PASS 앱 첫 실행과 체험 시작 직전에 Block Store를 먼저 읽고, 있으면 그 값이 이겨요.
- PASS Block Store 읽기·쓰기: 쓰기 `13 bytes stored`, 앱 설정 파일만 지운 뒤 다시 열면 체험이 복원돼요 (`logs/51`).
- NOT_RUN 지우고 다시 깔아도 값이 남는지: 이 에뮬레이터에서는 보여 줄 수 없어요. 구글 계정과 백업이 없어서, Play 서비스가 앱을 지우거나 데이터를 지울 때 값을 같이 지워요(`Removed Blockstore data for app.reeldim upon clearing data`, `logs/50`, `logs/51`). 실기기에서 Google 백업을 켜고 확인이 필요해요.
- Block Store가 넣는 권한: 없음. `play-services-auth-blockstore-16.4.0.aar` 매니페스트에 `uses-permission` 이 없어요.
- 공식 문서 예제의 `StoreBytesData.Builder.setKeys(...)` 는 16.4.0 에 없어요. 실제 메서드는 `setKey(String)` 이에요(컴파일 오류로 확인).
- 알려진 구멍(계획서대로): Google 백업을 끈 사람이 재설치하면 체험을 다시 받을 수 있어요. 또 재설치 뒤에는 "최고 시각" 기록이 비어 있으니, 그때 시계를 뒤로 돌리면 남은 체험이 늘어날 수 있어요(이 부분은 Block Store에 저장하지 않았어요).

### 집 모드
- PASS 위치 안내 화면 2단계: 1단계(정밀 위치 1회) → 시스템 권한 창 → 2단계(백그라운드, "항상 허용") → 시스템 설정에서 "항상 허용" 선택 (`shots/05`, `07`, `08`, `09`). 상태가 "지켜보는 중"으로 바뀌어요.
- PASS 안내에서 "동의 안 함"을 눌러도 나머지 앱이 그대로 작동하고 한 줄 안내만 나와요 (`shots/06`).
- PASS "지금 있는 곳" 손으로 고치기(집/밖 선택 창, `shots/16`).
- PASS "집 밖에서만 어둡게": 집이면 안 어둡고(0.398) 밖이면 어두워요(0.15) (`logs/32`).
- PASS 무료 사용자는 집 모드 묶음에 잠금이 보이고, 누르면 결제 안내가 열려요 (`shots/13`).
- 지오펜스 등록: 처음에는 `addGeofences` 가 상태 코드 1000(GEOFENCE_NOT_AVAILABLE)으로 실패했어요. 에뮬레이터의 "Location Accuracy"(Google 위치 정확도)를 켜니 등록됐어요. 실기기에서는 보통 켜져 있어요.
- NOT_RUN 진짜 경계 통과: 등록 뒤 `adb emu geo fix` 로 위치를 멀리 옮기고 약 4분 기다렸지만 이벤트가 오지 않았어요(GPS 제공자가 요청이 없어 꺼져 있고 마지막 위치가 안 바뀌어요). 그래서 수신기에 전이를 직접 보냈어요(아래 볼륨 시험). `GeofencingEvent` 파싱과 경계 지연(몇 분 걸리는지)은 시험하지 못했어요.

### Android 17 볼륨 (가장 중요한 결과)
방법: `adb root` 후 `adb shell cmd audio set-hardening enable`(이 빌드의 실제 명령은 `set-hardening`이고, 문서의 `set-enable-hardening`은 이 이미지에 없어요), 로그 태그 `AudioHardening`, 시험 때만 넣은 임시 디버그 입구(시험 뒤 삭제)로 수신기에 EXIT/ENTER를 직접 전달. 볼륨은 `cmd audio set-volume 3 N` / `get-stream-volume 3` 으로 확인. 앱은 화면에 보이지 않게(홈 화면) 두었어요.

| 시험 | 조건 | 결과 |
|---|---|---|
| (a) 수신기에서 `setStreamVolume` | 앱 안 보임, MolReel 접근성 서비스 켜짐, 강화 enable | 9 → 0, 성공. 로그 없음 (`logs/17`) |
| (a) 같은 시험, `throw` 모드 | 같음 | 9 → 0, 예외 없음 (`logs/20`) |
| (a) 대조군 | 앱 안 보임, 접근성 서비스 꺼짐, 강화 enable | 9 → 9, 무시됨. `AudioHardening volume control for api 100 ignored for app.reeldim (10231), level: partial` (`logs/18`) |
| (b) 서비스 안에서 호출 | 서비스 켜짐 | 9 → 0, 성공 (`logs/19`) |
| 도착 시 복원 | 서비스 켜짐, 강화 enable | 0 → 9 복원, 상태 `arrived_restored` (`logs/21`) |
| targetSdk 37 로 다시 빌드 | 서비스 켜짐, enable | (a) (b) 모두 9 → 0 성공 (`logs/22`) |

판정:
- Android 17에서도 **MolReel 접근성 서비스가 켜져 있는 동안은** 앱이 보이지 않아도 음량을 바꿀 수 있어요(접근성 서비스에 묶인 프로세스가 유효한 상태로 쳐지는 것으로 보여요. 이 이유는 로그로 확정하지 못했고, 켜짐/꺼짐 대조 결과만 확실해요).
- 서비스가 꺼져 있으면 조용히 무시돼요. 그래서 두 소리 스위치를 숨기지 않았고, 포그라운드 서비스도 넣지 않았어요.
- 무시되는 경우에 "소리 껐어요"라고 거짓으로 적지 않도록, 바꾼 뒤 실제 음량을 읽어서 다르면 기억해 둔 음량을 만들지 않고 "집을 나감"으로만 기록해요 (`HomeMode.kt`).
- 한계: 에뮬레이터 하나, 화면 켜진 상태에서만 시험했어요. 화면 꺼짐·절전 상태, 실기기, 제조사별 동작은 시험하지 못했어요. 나중에 targetSdk 를 37 이상으로 올릴 때는 이 시험을 다시 해야 해요(지금은 37 로 임시 빌드해서 통과했어요).

### 화면과 위젯
- PASS 홈: 체험 중 "Pro 체험 N일", 체험 끝 후 "Pro 체험이 끝났어요 / 지금은 앱 1개만 어두워져요", 안 써 본 사람은 "MolReel Pro" 줄 (`shots/03`, `11`, `43`).
- PASS 앱 목록: 무료일 때 앱 1개만 어두워지고, 나머지는 자물쇠가 붙고 꺼진 것처럼 읽혀요. 두 번째 앱을 추가하거나 켜면 결제 안내가 열려요 (`shots/12`, `13`). "무료로 이 앱 하나만 어둡게 하기"로 무료 앱이 바뀌고, 이전 앱은 잠겨요 (`shots/14`).
- PASS 기존 어둡게 하기: 무료 앱을 열면 0.15로 어두워지고 나가면 원래대로. 잠긴 앱은 켜져 있어도 어두워지지 않아요 (`logs/30-dim-free-app-settings.txt`).
- PASS 위젯: 잠긴 칸은 자물쇠로 보이고 누르면 그 앱의 결제 안내가 열려요. 마스터 칸에 "Pro 5d"처럼 남은 날이 보여요 (`shots/41`, `42`, `44`).
- PASS 17개 언어 문구: 모든 로케일에 모든 키가 있고 자리표시자가 같아요(생성 때 자동 검사, 린트 MissingTranslation 없음). 한국어·러시아어·아랍어(오른쪽에서 왼쪽) 화면을 직접 봤어요 (`shots/19`~`22`).
- NOT_RUN 나머지 13개 언어의 화면 확인, 큰 글씨, 어두운 모드.
- 20개 한도: Android 코드에는 원래 한도가 없었어요. `Prefs.MAX_APPS = 20` 을 새로 만들고 앱 고르기 창에서 남은 자리만큼만 고를 수 있게 했어요.

## 합쳐진 권한 (빌드한 APK, `aapt2 dump permissions`, `logs/70`)

| 권한 | 출처 |
|---|---|
| `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `ACCESS_BACKGROUND_LOCATION` | MolReel 매니페스트 (집 모드) |
| `com.android.vending.BILLING` | Billing 라이브러리 |
| `ACCESS_NETWORK_STATE`, `INTERNET` | Billing이 끌어오는 transport 라이브러리 |
| `app.reeldim.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | androidx.core 가 자기 앱 안에서만 쓰는 서명 권한 (바깥에 노출되지 않음) |

Block Store와 위치 라이브러리는 권한을 더하지 않아요. 매니페스트의 "권한 없음" 주석은 바꿨어요. 문구(strings)에는 "권한 없음"이라고 쓴 곳이 없었어요. 스토어 소개글과 개인정보 안내 페이지는 `android/` 밖이라 건드리지 않았어요(고쳐야 해요).

## 바꾼 것 (설치한 것, 시작한 프로세스)

- SDK에 설치한 것: 없음. 이미 있던 `emulator` 와 `system-images;android-37.0;google_apis;arm64-v8a` 만 썼어요. sdkmanager는 쓰지 않았어요.
- Gradle이 받은 라이브러리: billing 9.1.0, play-services-auth-blockstore 16.4.0, play-services-location 21.4.0, androidx.fragment 1.8.9(권한 요청 방식이 Fragment 1.3 이상을 요구해서 린트 오류가 났어요), 시험용 org.json 20250517.
- `android/local.properties`: `sdk.dir` 이 없어진 경로를 가리켜서 `/opt/homebrew/share/android-commandlinetools` 로 고쳤어요(git이 무시하는 파일이에요).
- AVD 하나 만듦: `~/.android/avd/molreel_pro17.avd` (약 1.5 GB). 다시 쓸 수 있게 남겨 뒀어요. 지우려면 `avdmanager delete avd -n molreel_pro17`.
- 시작한 프로세스: 에뮬레이터 PID 84813(`qemu-system-aarch64-headless`), 같이 뜬 `netsimd` 85126, `crashpad_handler` 84979, Gradle 데몬(PID 84007로 보임). 에뮬레이터는 `adb emu kill`, Gradle은 `./gradlew --stop`("1 Daemon stopped")으로 끝냈고, 이후 `ps` 에서 emulator·qemu·Gradle 관련 프로세스가 없는 것을 확인했어요. `ps` 첫 목록에 있던 java PID 74509 는 제가 PID로 끈 것은 아니고 나중에 사라졌어요. 원래 떠 있던 `adb -L tcp:5037`(PID 50722)은 제 것이 아니라 그대로 뒀어요.

## 못 끝낸 것, 남은 문제

1. 실제 결제 전부(위 NOT_RUN). Play Console에 `pro_lifetime` 상품을 만들고 내부 테스트 트랙에 올린 뒤 라이선스 테스터로 시험해야 해요. 백그라운드 위치 선언과 시연 영상도 필요해요.
2. 지우고 다시 깔았을 때 Block Store 값이 남는지: 실기기 + Google 백업 켜기로 확인해야 해요.
3. 진짜 지오펜스 경계 통과와 지연 시간, 그리고 Android 17 음량의 화면 꺼짐·절전 상태 시험.
4. 체험은 앱 안 타이머라서, Block Store가 없는 환경(Google 백업 끔, Google 서비스 없음)에서는 앱을 지우고 다시 깔아 체험을 다시 받을 수 있어요(계획서에 적힌 구멍).
5. 앱의 `owned` 값(구매함)은 기기에 저장돼요. 루팅한 기기에서는 고칠 수 있어요(서버가 없어서 감수하는 부분).
6. 위젯의 남은 날짜는 앱이 열릴 때, 설정이 바뀔 때, 그리고 접근성 서비스가 일수가 바뀐 것을 알아챈 때 갱신돼요(`updatePeriodMillis` 는 0 그대로).
7. 린트 경고 38개 대부분은 원래 있던 종류(UseKtx 등)예요. 새로 생긴 것: 위젯 글자 9sp(SmallSp).

## 바뀐 파일

추가: `app/src/main/kotlin/app/reeldim/ProState.kt`, `ProBilling.kt`, `TrialStore.kt`, `HomeMode.kt`, `ui/ProScreens.kt`, `app/src/test/kotlin/app/reeldim/ProStateTest.kt`.
수정: `app/build.gradle.kts`, `AndroidManifest.xml`, `DimRule.kt`, `DimService.kt`, `DimWidget.kt`, `Prefs.kt`, `WidgetCells.kt`, `ui/MainActivity.kt`, `ui/Screens.kt`, 위젯 레이아웃 2개, `values*/strings.xml` 17개, 시험 2개(`DimRuleTest.kt`, `WidgetCellsTest.kt`).

## Play Console 작업 (2026-11-27, 구현 에이전트가 아닌 메인 세션이 수행)

- 버전을 1.2.0 (versionCode 11)로 올리고 업로드 키(SHA-256 `D6:F8:C9:12 … 6F:A2`, 기존 기록과 일치)로 서명한 번들을 만들었어요: `release/builds/MolReel-1.2.0-11.aab`.
- 내부 테스트 트랙에 "1.2.0 (11) Pro internal"로 게시했고 "내부 테스터에게 제공됨" 상태예요. 프로덕션과 비공개 트랙은 건드리지 않았어요.
- 게시 전 경고 3개(오류 없음): 이전에 지원하던 기기 7대가 빠짐, 가독화 파일 없음, 네이티브 디버그 기호 없음. 기기 7대는 위치 기능 요구 때문으로 보이지만 원인은 확인하지 않았어요.
- 이 단계에서 백그라운드 위치 선언을 요구하는 화면은 나오지 않았어요. 프로덕션 제출 때는 요구될 수 있어요.
- 일회성 제품 `pro_lifetime`(이름 MolReel Pro, 구매 옵션 `lifetime`)을 만들어 활성화했어요. 대한민국 KRW 2,900을 기준으로 174개 국가에 자동 환산됐어요(미국 USD 2.19, 일본 JPY 380, 독일 EUR 2.29, 영국 GBP 1.99).
- 제품 이름과 설명은 영어(미국)만 넣었어요. 한국어 등 번역은 아직이에요.
- 실제 결제 시험은 여전히 NOT_RUN이에요. 시험할 Android 폰이 없어요.


---

## 외출 모드 2차 변경

범위는 같아요(`android/` 와 이 폴더만, 커밋 없음, 버전 그대로). 이름을 "집 모드"에서 "외출 모드"로 바꾸고, 외출할 때 조용해지는 방식을 4가지 중에 고르게 했어요.

### 결과 요약

| 항목 | 결과 |
|---|---|
| `./gradlew testDebugUnitTest lintDebug assembleDebug` | PASS. 단위 시험 53개 통과(DimRuleTest 11, LeaveModeTest 10, ProStateTest 21, WidgetCellsTest 9, InstalledAppsTest 2), 실패 0. 린트 오류 0, 경고 39, 힌트 2 |
| 방식 4가지의 나감·도착 동작 (Android 17 에뮬레이터) | PASS (접근성 서비스 켜짐 + 권한 있음) |
| 권한 없을 때 | PASS. 무음·방해금지는 못 바꾸고 기록은 "외출했어요/소리를 껐어요"로만 남음 |
| 위젯 칸 켜고 끄기, Pro 아닐 때 칸 없음 | PASS |
| 처음 끌 때 알림창 | PASS (한 번만) |
| 진짜 지오펜스, 갤럭시(One UI) 실기기 | NOT_RUN |

### 만든 것
- 규칙(`ProState.kt`, 순수): `LeaveMode`(소리만 / 무음 / 진동 / 방해금지), `leavePhone`, `arrivePhone`, 상태에 `leaveMode`·`appliedMode`·`savedRinger` 추가. 시험 10개(`LeaveModeTest`).
  - 나갈 때: Pro이고 스위치가 켜져 있을 때만. 이미 그 상태(이미 무음 등)면 건드리지도 기억하지도 않아요. 두 번 "나감"이 와도 처음 벨소리 모드를 기억해요.
  - 집에 오면: 나갈 때 MolReel이 바꾼 것만, 지금 상태가 MolReel이 만든 상태일 때만 되돌려요(밖에서 직접 바꿨으면 그대로). "집에 오면 원래대로"가 꺼져 있으면 되돌리지 않고, Pro가 끝났어도 되돌려요.
- 적용(`HomeMode.kt`): 바꾼 뒤 실제 상태를 읽어서 같을 때만 기억하고 기록해요. 안 바뀌었으면 기억도 기록도 하지 않아요.
- 화면(`ProScreens.kt`): 문구는 지시한 한국어 그대로(외출 모드 / 밖에서만 화면 어둡게 / 외출할 때 조용히 / 어떻게 할까요? / 집에 오면 원래대로). 4가지 선택 아래에 각각 설명. 방해금지 접근 권한이 필요한 방식(무음, 방해금지)을 고른 순간 그 설정 화면이 열리고, 권한이 없는 동안은 빨간 안내와 "설정 열기" 버튼이 보여요. 꺼 있을 때 설명 문구, 그룹 아래에 "완전히 끄는 방법" 안내와 "설정 열기" 버튼, 처음 스위치를 끌 때 같은 내용의 알림창.
- 위젯: Pro(체험 포함)일 때만 마지막 칸이 "외출" 칸(앱 칸 하나 줄어듦). 누르면 스위치만 바뀌고 고른 방식은 그대로. 그림은 방식에 맞춰 소리 끔 / 종 끔 / 진동 / 달(`ic_away_*.xml`). 설명(content description)에 켜짐/꺼짐.
- 문구: 28개를 17개 언어에 모두 넣었어요(바뀐 9개 + 새 19개). 모든 로케일의 키와 자리표시자는 생성할 때 자동 검사해요.
- 매니페스트: `ACCESS_NOTIFICATION_POLICY` 하나 추가(일반 권한이라 팝업은 없고, 사용자가 설정에서 "방해금지 접근"을 직접 허용해야 해요).

### Android 17 에뮬레이터 시험 (`logs/80`~`82`)
방법은 1차와 같아요. `adb root`, `cmd audio set-hardening enable`, 시험 때만 넣은 임시 입구로 수신기에 나감(2)/도착(1)을 직접 전달(시험 뒤 삭제, `grep TEMP-DEBUG` 결과 0). 상태는 `settings get global mode_ringer`(2 보통, 1 진동, 0 무음), `zen_mode`(0 꺼짐, 1 켜짐), 미디어 음량으로 읽었어요.

| 방식 | 권한 | 접근성 서비스 | 나갈 때 | 도착할 때 |
|---|---|---|---|---|
| 무음 | 없음 | 켜짐 | 변화 없음(무시). 기록은 "소리를 껐어요" (`logs/80`) | 음량만 복원 |
| 진동 | 없음 | 켜짐 | 진동으로 바뀜 (진동은 권한 없이 됨) | 보통으로 복원 |
| 방해금지 | 없음 | 켜짐 | 변화 없음(무시). 기록은 "소리를 껐어요" | 음량만 복원 |
| 무음 | 있음 | 켜짐 | 벨소리 무음 + 음량 0, 기록 "무음 모드로 바꿨어요" (`logs/81`) | 보통 + 음량 복원, "원래대로 되돌렸어요" |
| 진동 | 있음 | 켜짐 | 진동 + 음량 0 | 복원 |
| 방해금지 | 있음 | 켜짐 | 방해금지 켜짐(`zen_mode=1`) + 음량 0 | 꺼짐 + 음량 복원 |
| 무음 | 있음 | 꺼짐 | 음량·벨소리 모두 무시됨. `AudioHardening ... api 100 / api 200 ignored ... level: partial`. 기록은 "외출했어요"만 (`logs/82`) | 변화 없음 |
| 진동 | 있음 | 꺼짐 | 같음 | 변화 없음 |
| 방해금지 | 있음 | 꺼짐 | 방해금지는 켜짐(알림 관리자는 음량 제한 대상이 아니에요). 음량은 무시됨. 기록은 "방해금지를 켰어요" | 꺼짐 |

판정:
- 권한이 필요한 방식은 **무음과 방해금지**예요. 진동은 필요 없어요. 무음을 켜면 시스템이 방해금지(zen)도 같이 켜는 것이 보여요.
- Android 17에서 **접근성 서비스가 켜져 있으면 네 가지 모두 됩니다**. 서비스가 꺼져 있으면 미디어 음량과 벨소리 모드(무음·진동)는 조용히 무시되고, 방해금지만 돼요. 서비스가 꺼져 있으면 MolReel의 어둡게 하기도 안 되는 상태라(홈 화면에 켜라는 카드가 떠요), 방식을 숨기지는 않았어요. 대신 안 바뀐 것을 "바꿨어요"로 적지 않아요.
- 방해금지(Android 15 이상, targetSdk 36): 앱이 전역 필터를 직접 못 바꾸고 MolReel 전용 규칙을 켜고 꺼요(`setInterruptionFilter` 문서). 도착할 때는 MolReel의 규칙만 꺼서, 사용자가 따로 켠 방해금지는 남아요. 그리고 이미 방해금지가 켜진 채 나가면 건드리지 않아요.

### 위젯, 화면, 알림창
- PASS 위젯 칸을 두 번 누르면 켜짐→꺼짐→켜짐, 고른 방식(`silent`)은 그대로 (`logs/84`, `shots/53`, `54`). Pro가 끝난 뒤에는 칸이 없어요 (`logs/85`, `shots/55`).
- PASS 처음 끌 때 알림창이 한 번 뜨고(`shots/51`), 다시 끌 때는 안 떠요 (`logs/83`). 그룹 아래의 안내는 Pro인 동안 항상 보여요 (`shots/52`).
- PASS 무음을 골랐을 때 방해금지 접근 설정 화면(`ZenAccessSettingsActivity`)이 열려요 (`logs/86`).
- PASS 한국어(`shots/50`~`52`), 러시아어(`shots/56`) 화면에서 문구가 잘리지 않아요.
- NOT_RUN 위젯의 소리 끔·진동·달 그림을 눈으로 보는 것(종 끔만 확인), "설정 열기"(앱 정보) 버튼으로 실제 이동, 나머지 14개 언어 화면, 큰 글씨, 어두운 모드.

### 합쳐진 권한 (`logs/90`)
이전 목록에 `android.permission.ACCESS_NOTIFICATION_POLICY` 하나가 더해졌어요. 나머지는 같아요(위치 3개, `BILLING`, `ACCESS_NETWORK_STATE`, `INTERNET`, androidx 내부 서명 권한).

### 남은 문제
1. 갤럭시(One UI) 실기기는 시험하지 못했어요. 삼성은 무음/방해금지 동작과 "방해금지 접근" 화면이 다를 수 있어요. 바꾼 뒤 실제 상태를 읽어서 확인하는 방식이라 거짓 기록은 남지 않지만, 실기기 확인이 필요해요.
2. 진짜 지오펜스 경계 통과는 여전히 시험하지 못했어요(수신기에 직접 전달).
3. 위치 안내 문구 `loc2_why`("나갈 때 소리를 끄려고요")는 그대로 뒀어요. 무음·진동·방해금지까지 포함하도록 고치는 것이 좋아요(17개 언어 수정이 필요해서 이번에는 하지 않았어요).
4. 접근성 서비스가 꺼진 Android 17에서 무음·진동이 안 된다는 안내 줄은 화면에 넣지 않았어요(기록 줄이 사실대로 남아요).
5. 시험하다 겪은 일: 제가 AVD의 userdata(1.5 GB)를 지웠는데 디스크가 거의 찼고(한때 154 MB), 에뮬레이터가 다시 만들려면 7.4 GB 여유가 필요해서 한동안 못 켰어요. 여유가 생긴 뒤 빈 userdata를 `qemu-img`로 만들어 켰어요. 그래서 AVD 안의 이전 상태(접근성 동의, 앱 목록)는 사라졌어요. 다른 작업의 폴더나 캐시는 건드리지 않았어요(지우기 명령 몇 개는 권한 요청에서 거절돼서 실행하지 않았어요).
6. 프로세스: 이번에 켠 에뮬레이터(PID 11811)는 `adb emu kill`로, Gradle은 `./gradlew --stop`으로 끝냈고 남은 프로세스가 없는 것을 확인했어요. 디스크 여유가 부족하면 AVD `molreel_pro17`(`avdmanager delete avd -n molreel_pro17`)을 지워도 돼요. 그러면 다시 켤 때 7.4 GB 여유가 필요해요.

### 바뀐 파일 (이번 변경)
수정: `ProState.kt`, `HomeMode.kt`, `Prefs.kt`, `WidgetCells.kt`, `DimWidget.kt`, `ui/MainActivity.kt`, `ui/ProScreens.kt`, `AndroidManifest.xml`, `values*/strings.xml` 17개, `ProStateTest.kt`(LeaveModeTest 추가), `WidgetCellsTest.kt`.
추가: `res/drawable/ic_away_sound.xml`, `ic_away_silent.xml`, `ic_away_vibrate.xml`, `ic_away_dnd.xml`.

## 빌드 12 (2026-11-27 오후)

- 위치 안내 문구 `loc2_why`를 17개 언어에서 고쳤어요. "나갈 때 소리를 끈다" → "외출할 때 휴대폰을 조용하게(소리 끄기·무음·진동·방해금지) 한다".
- versionCode 11 → 12 (versionName 1.2.0 그대로). 단위 시험 53개 통과, `bundleRelease` 성공.
- 번들: `release/builds/MolReel-1.2.0-12.aab`, 업로드 키 지문 `D6:F8:C9:12 … 6F:A2`로 서명 확인.
- Play Console 내부 테스트에 "1.2.0 (12) Pro away mode"로 게시했어요. 화면 상태: "내부 테스터에게 제공됨", 최신 출시 버전 1.2.0 (12).
- 게시 전 경고 2개(가독화 파일 없음, 네이티브 디버그 기호 없음)는 빌드 11 때와 같고 출시를 막지 않아요.
- 출시 노트는 비워 뒀어요(내부 테스트).
- NOT_RUN: 실기기 설치, 실제 결제, 진짜 위치 경계 통과, 삼성 기기 동작. Android 폰이 없어요.

---

## 위젯 꾸미기

설계 `docs/superpowers/specs/2026-11-27-widget-slots-design.md`, 계획 Task 6·7. 범위는 `android/` 와 이 폴더만이에요. 커밋·AAB·Play Console은 하지 않았고 versionCode는 12 그대로예요.

### 결과 요약

| 항목 | 결과 |
|---|---|
| `./gradlew testDebugUnitTest lintDebug assembleDebug` | PASS. 단위 시험 63개 통과(DimRuleTest 11, LeaveModeTest 10, ProStateTest 21, WidgetCellsTest 11, WidgetLayoutTest 8, InstalledAppsTest 2), 실패 0. 린트 오류 0, 경고 39, 힌트 2 |
| 기존 `WidgetCellsTest` 단언 | PASS. 고치지 않고 그대로 통과 (전부 자동 = 지금 위젯) |
| Android 17 에뮬레이터 확인 | 아래 표 |
| 삼성 실기기 | NOT_RUN (폰 없음) |

### 만든 것
- 규칙 `WidgetLayout.kt` (순수): 칸 코드 `auto / all / quiet / add / empty / app:<id>`, 위젯별 덮어쓰기에 `follow`. `clean`(깨진 값은 기본값), `overlaid`, `items`(직접 고른 칸 먼저 → 남은 자동 칸을 전체 스위치 → 고르지 않은 앱 순서대로 → 추가 칸, Pro이고 외출 칸을 안 골랐으면 마지막 자동 칸이 외출), `encode/decode`. 시험은 iOS `WidgetLayoutTests.swift`의 단언을 그대로 옮겼어요(`WidgetLayoutTest`).
- `WidgetCells.of(..., layout)` 가 `WidgetLayout.items` 를 써요. `WidgetCell.Empty` 추가, `Away` 에 `locked`(Pro 없이 손으로 둔 외출 칸은 자물쇠).
- `Prefs`: `widgetLayout`(앱 안 배치), `widgetOverride(id)`/`setWidgetOverride(id, codes)`(위젯 ID별), 값이 깨지면 기본값.
- `DimWidget`: 위젯 ID별로 그려요(자기 덮어쓰기를 앱 배치 위에 얹음). 빈 칸은 아무것도 안 그리고 눌러도 아무 일 없음. 위젯을 지우면 그 덮어쓰기도 지워요(`onDeleted`). 첫 칸도 다른 칸과 같은 모양이 되도록 위젯 XML의 첫 칸을 바꿨어요(어느 칸에든 "전체 스위치"나 앱이 올 수 있어서). "ALL" 글자 모양은 같게 맞췄어요.
- 화면 `WidgetLayoutScreen`: 위젯 모양 그대로 미리보기(앱 안은 8칸, 앞 4칸은 테두리로 "작은 위젯"), 칸을 누르면 선택 목록(자동 / 전체 스위치 / 외출 모드 / 앱 추가 / 비워 두기 / 앱들, 위젯 설정에서는 "앱 설정 따르기"가 맨 위), 기본 배치로 되돌리기, 완료. 앱 설정 화면 맨 아래 그룹에 "위젯 꾸미기" 줄.
- 위젯 설정 `WidgetConfigActivity`: 위젯 XML에 `configure` 와 `reconfigurable|configuration_optional`. 처음부터 결과가 OK라서, 뒤로 가기를 해도 위젯 올리기가 취소되지 않아요.
- 위젯의 잠긴 외출 칸을 누르면 결제 안내가 열려요(`EXTRA_PAYWALL`).
- 문구: 11개(위젯 꾸미기 / 칸을 눌러… / 작은 위젯은… / 길게 눌러… / 자동 / 전체 스위치 / 비워 두기 / 앱 설정 따르기 / 기본 배치로 되돌리기 / 칸 N / 앱)를 17개 언어에 모두 넣었어요. "외출 모드"와 "앱 추가"는 있던 문구를 썼어요. 안드로이드는 위젯 편집 메뉴 이름이 "설정"이라 안내 문장도 그에 맞게 바꿨어요.

### Android 17 에뮬레이터 확인 (AVD `molreel_pro17`)

| 확인 | 결과 | 증거 |
|---|---|---|
| 업데이트 전에 올려 둔 위젯(8칸)이 새 앱에서도 그대로 그려짐 | PASS | `shots/60` |
| 작은 위젯 새로 올림 → 기본 배치(ALL, +, +, 외출) | PASS. 설정 화면이 따로 뜨지 않음(`configuration_optional`) | `shots/61` |
| 앱 → 위젯 꾸미기 화면(미리보기, 선택 목록) | PASS | `shots/62`, `63`, `64` |
| 칸 2를 "비워 두기" → 두 위젯 모두 칸 2가 빔, 작은 위젯은 남은 칸이 당겨짐 | PASS | `logs/100`, `shots/65` |
| 비운 칸을 눌러도 아무 일 없음(앱 고르기가 열리지 않음) | PASS | `logs/103` |
| 위젯 길게 누르기 → "설정" → 그 위젯만의 화면(모든 칸 "앱 설정 따르기") | PASS | `shots/66`, `67` |
| 그 위젯의 칸 2를 "외출 모드"로 → 그 위젯만 달라지고 작은 위젯은 그대로 | PASS. 저장값 `widgetOverride.3 = [follow, quiet, follow, ...]` | `logs/101`, `102`, `shots/68`, `69` |
| 재부팅 뒤에도 앱 배치와 위젯별 배치가 그대로 | PASS | `logs/104`, `shots/70` |
| 위젯을 지우면 그 위젯의 덮어쓰기 키가 사라짐 | PASS (`widgetOverride` 0개) | `logs/105` |
| 저장된 배치가 깨진 값("not json at all") | PASS. 빈 위젯이 아니라 기본 배치로 그려짐 | `logs/106`, `shots/71` |
| Pro가 없고 외출 칸을 손으로 둠 | PASS. 자물쇠 칸, 누르면 결제 안내 | `logs/107`, `shots/72` |

### NOT_RUN과 알게 된 것
- NOT_RUN: 삼성 실기기. 앱 목록에 앱이 있을 때 앱 칸을 고르는 흐름과, 지운 앱을 가리키는 칸이 자동이 되는 것은 단위 시험으로만 확인했어요(에뮬레이터 AVD에 고른 앱이 없었어요). 나머지 14개 언어의 화면 확인, 큰 글씨, 어두운 모드.
- 마지막 빌드에서 체험 일수 줄("Pro 7d")의 글자 색·굵기를 작게 회색으로 바꿨는데, 이 마지막 모양은 에뮬레이터로 다시 확인하지 못했어요(빌드·시험만 통과). 직전 확인에서는 "ALL" 아래에 검게 굵게 보였어요(`shots/60`).
- 위젯의 첫 칸 XML을 바꿨기 때문에, 위젯 선택 화면의 미리보기는 "ALL" 한 칸이 전과 거의 같지만 완전히 같은지는 눈으로 비교하지 않았어요.
- 디스크: 이번 작업 중 에뮬레이터를 켠 동안 여유가 한때 0.65 GB까지 내려가 에뮬레이터를 끄고 보고했어요. 여유가 생긴 뒤 이어서 했어요. 지금은 여유가 약 17 GB예요.
- 프로세스: 에뮬레이터(PID 16457)는 `adb emu kill`, Gradle은 `./gradlew --stop`으로 끝냈고 남은 프로세스가 없어요.

### 바뀐 파일
추가: `android/app/src/main/kotlin/app/reeldim/WidgetLayout.kt`, `ui/WidgetLayoutScreen.kt`, `ui/WidgetConfigActivity.kt`, `android/app/src/test/kotlin/app/reeldim/WidgetLayoutTest.kt`.
수정: `WidgetCells.kt`, `Prefs.kt`, `DimWidget.kt`, `ui/MainActivity.kt`, `ui/Screens.kt`, `AndroidManifest.xml`, `res/layout/widget_small.xml`, `widget_medium.xml`, `res/xml/widget_small.xml`, `widget_medium.xml`, `values*/strings.xml` 17개, `WidgetCellsTest.kt`.

---

## 전체 스위치 꺼짐 통일

아이폰과 같은 규칙으로 맞췄어요. 전체 스위치와 앱별 스위치는 서로 독립이고(동작 로직은 그대로), 전체가 꺼져 있어도 앱 스위치는 누를 수 있고 값은 기억돼요.

### 결과 요약

| 항목 | 결과 |
|---|---|
| `./gradlew testDebugUnitTest lintDebug assembleDebug` | PASS. 단위 시험 66개(DimRuleTest 14 = 새 3개 포함, LeaveModeTest 10, ProStateTest 21, WidgetCellsTest 11, WidgetLayoutTest 8, InstalledAppsTest 2), 실패 0. 린트 오류 0, 경고 39, 힌트 2. versionCode 12 그대로 |
| (a) 전체 꺼짐 + 앱 화면 | PASS |
| (b) 전체 켜짐 + 앱 전부 꺼짐 문구 | PASS |
| (c) 전체 꺼진 위젯: 앱 칸 흐림, 외출 칸 그대로 | PASS |
| (d) 전체 꺼진 채 앱 스위치를 바꾸고 전체를 다시 켬 | PASS |

### 바꾼 것
- 순수 함수 `DimRule.masterNote(enabled, appIds, off)` → `MasterNote.OFF / NO_APP_ON / NORMAL`. 전체 꺼짐이 우선, 목록에 앱이 있는데 전부 꺼짐이면 `NO_APP_ON`, 목록이 비어 있으면 `NORMAL`. 목록에 없는 앱의 꺼짐 기록은 세지 않아요. Pro 대기 중인 앱은 켜 둔 것으로 봐요(`offIds` 기준). 시험 3개(`DimRuleTest`: 전체 꺼짐 우선 / 전부 꺼짐 / 일부 켜짐·앱 없음). 시험과 구현을 같은 단계에서 썼고, 시험만 먼저 돌려서 실패를 확인하는 단계는 하지 않았어요.
- 앱 화면 순서: (설정 카드·Pro 줄) → 자동으로 어둡게 → 앱 목록 → 세기 → 외출 모드 → 나머지.
- 전체가 꺼져 있으면 앱 목록의 스위치만 `alpha 0.22`로 흐리게(여전히 누를 수 있음). 이름·아이콘·지우기 버튼은 그대로.
- 전체 스위치 아래 설명이 상태에 따라 바뀜: 꺼짐 `enabled_footer_off`, 켜 둔 앱 없음 `enabled_footer_none`, 그 밖에는 기존 `enabled_footer`. 새 문구 2개를 17개 언어에 넣었어요(한국어·영어는 지시한 문장 그대로).
- 위젯: 외출 칸은 전체가 꺼져도 항상 1f. 앱 칸(잠긴 칸 포함)은 22% 그대로.

### 에뮬레이터 확인 (AVD `molreel_pro17`, 앱 목록은 Settings와 Calendar를 넣어서)

| 확인 | 결과 | 증거 |
|---|---|---|
| (a) 전체 꺼짐: 전체 스위치가 앱 목록 위, 설명 "꺼져 있어요…", 켜진 Settings와 꺼진 Calendar의 스위치가 흐림 | PASS | `shots/80` |
| (c) 같은 상태의 위젯: Settings·Calendar 칸 흐림, 외출 칸과 그림은 그대로 선명 | PASS | `shots/81` |
| (d) 전체 꺼짐 상태에서 앱 스위치가 눌리고 저장됨 → 전체를 다시 켜도 앱의 켜고 끈 값이 그대로 | PASS (`offApps = [Settings]` 유지) | `shots/82`~`85`, `logs/110` |
| (b) 전체 켜짐 + 앱 둘 다 꺼짐: "켜 둔 앱이 없어요…"(영어 "No app is switched on…") | PASS | `shots/86`, `logs/111` |
| 한국어 문구 | PASS (`logs/112`) | |

- (d)는 첫 시도에서 두 번 연속으로 누른 탭 하나가 에뮬레이터가 느려서 먹지 않았어요. 대기 시간을 두고 다시 해서 통과한 기록이 `logs/110`에 둘 다 남아 있어요.
- NOT_RUN: 나머지 15개 언어 화면, 큰 글씨, 어두운 모드, 삼성 실기기.
- 마지막 위젯의 체험 일수 줄(작은 회색 글씨)은 이번에 눈으로 확인했어요(`shots/81`).
- 프로세스: 에뮬레이터(PID 62866)는 `adb emu kill`, Gradle은 `./gradlew --stop`으로 끝냈고 남은 프로세스가 없어요. 디스크 여유는 약 16 GB예요.

### 바뀐 파일
`android/app/src/main/kotlin/app/reeldim/DimRule.kt`, `DimWidget.kt`, `ui/Screens.kt`, `values*/strings.xml` 17개, `android/app/src/test/kotlin/app/reeldim/DimRuleTest.kt`.

## 빌드 13 (2026-11-27 밤)

- 들어간 것: 위젯 꾸미기(앱 안 화면 + 위젯별 설정), 전체 스위치 꺼짐 통일.
- versionCode 12 → 13 (versionName 1.2.0 그대로). `testDebugUnitTest lintDebug bundleRelease` 성공, 단위 시험 66개 통과.
- 번들: `release/builds/MolReel-1.2.0-13.aab`, 업로드 키 지문 `D6:F8:C9:12 … 6F:A2` 확인.
- Play Console 내부 테스트에 "1.2.0 (13) Pro widget tiles"로 게시. 화면 상태: 최신 출시 버전 1.2.0 (13), "내부 테스터에게 제공됨". 게시 전 오류 0, 경고 2(가독화 파일·디버그 기호 없음, 이전과 같음).
- 사용자 결정: 실기기가 없어 에뮬레이터 확인만으로 내부 테스트에 올림. 정식 출시 전 실기기 확인 필요: 실제 결제(구매·취소·복원), 실제 위치 경계 통과, 재설치 뒤 체험 유지, 삼성 기기의 위젯·소리·방해금지.
