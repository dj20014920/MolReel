# iPhone·Galaxy 실제 Instagram 재검증 — 2026-10-13 저녁

## 후속 배포 — 23:24 KST

이 실기기 검사 후 사용자 요청으로 수정 코드와 본 보고서를 `9d07beb`에 커밋·푸시하고, 1.0.1(4)를 Google Play **내부 테스트에만** 게시했다. `내부 테스터에게 제공됨` 확인. [배포 기록](../../release/android-internal-build4.md). 아래 ‘스토어 미제출’은 실기기 검사 종료 시점의 기록이며, Alpha와 iOS 제출물은 후속 배포에서도 유지했다.

## 결과

- **Galaxy Z Flip 5G SM-F707N / Android 13:** 기존 릴스 문구 등록 오류를 실기기에서 재현하고 수정. 1.0.1 빌드 **4**에서 실제 한국어 릴스 알림 탭 → 감광 → 홈 이탈 복원 **1회 성공**. 원본 빌드2/중간 빌드3의 실패는 별도 보존했다.
- **iPhone 12 Pro / iOS 27.0.1:** 제출 빌드2 아카이브 개발용 재서명 앱 그대로, 실제 릴스 알림 뒤 앱 진입 → **95→15→95% 두 차례** 성공. 설정 앱으로 나갔으며 MolReel 전경 복구에 의존하지 않았다.
- 동일한 일반 DM **1회**를 두 기기에서 확인: Galaxy 실제 알림 탭, iPhone 앱 활성화 모두 새 감광 없음.
- 이 요청에서 Aside cdj_studio9 → ongi89324로 릴스3회, 일반 DM1회만 전송했다. 다른 수신자에게 보내지 않았다.
- 스토어 제출은 바꾸지 않았다. Galaxy는 로컬 APK 업데이트 설치이며 Play 설치가 아니다. iPhone도 App Store/TestFlight 설치가 아니다.

## 수정 1: 제목과 본문이 분리된 릴스 알림

사용자 사진 및 새 실제 알림: 제목 `제이`, 본문 `회원님에게 릴스를 보냈습니다`.

기존 `RecentNotifications.template`은 본문에 제목의 이름이 포함되지 않으면 null을 반환했다. 빌드2에서 새 실제 알림 본문 바로 아래에 “보낸 사람 이름을 찾을 수 없어 등록할 수 없습니다”가 나타나는 것을 재현했다.

- Kotlin 코어 `Classifier.registrationPattern`에서 관찰한 한국어 본문을 **문자 그대로** 등록하도록 제안. 자동으로 verified 템플릿을 추가하지 않으며, 사용자가 실제 알림에서 등록 버튼을 눌러야 한다.
- 제목의 이름은 저장하지 않고 감지 조건으로 사용하지 않는다. 이름이 본문에 있는 기존 형식은 이름을 와일드카드로 치환한다.
- 다른 앱/다른 프로필/그룹 요약/혼합 메시지/빈 본문/와일드카드 문구는 등록하지 않는다. 알려지지 않은 이름 없는 본문을 무조건 수집·등록하도록 넓히지 않았다.
- MessagingStyle의 마지막 메시지를 등록·분류·화면 표시에서 일관되게 사용한다.
- 영어/한국어 안내 수정. 새 한국어 문구를 실제 등록했고 빌드4 업데이트 후에도 준비됨을 확인했다. 발신자 지정(MVP2)은 구현하지 않았다.

## 수정 2: 과거 잠금 기록을 새 진입에 재실행

문구 수정 빌드3에서는 22:26:22 후보 기록 → 22:26:49 실제 탭 기록까지 됐으나 시스템 밝기는119/AUTO 그대로였다. 이를 성공으로 처리하지 않았다.

`ForegroundWatcher`의 10분 lookback은 현재 전경을 재구성하는 용도인데, 과거 `KEYGUARD_SHOWN`도 새 `ScreenLockObserved`로 dispatch하고 있었다. 실제 UsageEvents에 22:22:07 잠금, 22:22:28 해제, 22:26:51 Instagram 전경 기록이 있었으며 이 과거 잠금이 lookback에 포함됐다.

빌드4는 감시 시작 이전 잠금 이벤트를 재실행하지 않는다. 현재 `KeyguardManager.isKeyguardLocked`와 감시 시작 이후 잠금 이벤트/화면 꺼짐 수신은 유지한다. 과거 잠금 경계값의 JVM 회귀 테스트2개 추가. 수정 후 새 실제 알림에서 감광·복원 성공. **새 잠금/해제·재부팅 전체 경로의 실기기 회귀를 완료했다는 의미는 아니다.**

## Galaxy 증거

- `galaxy-build2-wording.xml/.png`: 실제 본문이 있으나 등록 거부.
- `galaxy-build3-wording.xml`: 본문 그대로 저장할 문구와 등록 버튼 노출.
- 미리 보기: **raw121/AUTO(1) →38/MANUAL(0) →121/AUTO(1)**. 그 뒤 자동 밝기 값119로 변화. `galaxy-preview-readings.json`.
- 빌드3 실패: `galaxy-real-entry2-readings.json`, `galaxy-history-after-entry2.xml`, `galaxy-relevant-usage-events.txt`.
- 빌드4 실제 양성: 알림22:36:16 → 탭22:36:36 → “어둡게 함”22:36:38 → “원래 밝기로 되돌림”22:37:10.
- 시스템 값: **raw119/AUTO →38/MANUAL →119/AUTO**. 255단계 기준 약46.7→14.9→46.7%. 복원 뒤 자동 밝기로118(약46.3%)이 됐다. 마지막 화면은 “지금46% / 준비됨”. 예전 기준값으로 강제 덮어쓰지 않았다.
- 알림 패널을 약3초 열고 닫아도38/MANUAL 유지. 홈 버튼으로 나간 뒤 MolReel을 열기 전에119/AUTO 복원 확인.
- `galaxy-real-entry3-readings.json`, `galaxy-shade-and-home-restore3.json`, `galaxy-final-history.xml/.png`, `galaxy-final-home.xml/.png`.
- 일반 DM `MolReel 확인: 일반 메시지입니다.` 실제 탭 시119/AUTO 유지, 최근 기록 “릴스 공유 알림이 아님”. `galaxy-normal-entry-readings.json`.
- APK 업데이트는 동일 서명키로 `install -r`. 기존 firstInstallTime 유지, 삭제/초기화 안 함. 기존 시스템 권한은 이미 허용돼 있었다. 테스트를 위해 앱의 `자동 밝기 잠시 끄기 허용`만 켰으며 현재도 켜져 있다. 시스템 자동 밝기는 복원됐다.
- 앱 원장 DB를 우회해서 추출하지 않았다. Galaxy 성공 근거는 **시스템 설정 readback + 앱의 실제 결과 기록 + 전경 확인**이다.

## iPhone 증거

- s40: DIM o41 COMMITTED 9500→1500, RESTORE o42 COMMITTED 1500→9500.
- s44: DIM o45 COMMITTED 9500→1500, RESTORE o46 COMMITTED 1500→9500.
- 실제 쓰기 직전 baseline이95%였다. 이를 낮 시간의25%로 임의 변경하지 않았다.
- 일반 DM 진입은 `ENTRY_WITHOUT_CANDIDATE`, seq46/원장 불변, 감광0회.
- 세 번째 릴스는 iPhone이 Instagram 안에 있는 동안 전송했으며 새 dim 없음. 마지막 MolReel 활성화 후 세션/후보/preview 없음, Instagram foreground=false.
- `iphone-checkpoints.json`과 개별 UI 캡처. 최종 앱 화면은 사용자가 열어 둔 **밝기·연결 설정**이며 Home 화면이라고 부르지 않는다.
- 배너 직접 탭이 아닌 실제 알림 뒤 앱 활성화 검사. 45초 추정 제한과 제어센터 이탈 복원 제한은 그대로다.

## 빌드·회귀·보존

- 빌드3: 1.0.1(3), 문구 수정만. `release/builds/MolReel-1.0.1-3.apk` 보존.
- 최종 빌드4: **1.0.1(4)**, 문구+과거 잠금 수정. `release/builds/MolReel-1.0.1-4.apk` 설치.
- core19개 + app JVM2개 = **21개 PASS, 실패/오류/skip0**. `tests-summary.json`. 빌드4의 변경 없는 core 결과는 up-to-date 재사용, adapter 테스트는 실행됐다.
- 빌드4 `:core:test :app:testReleaseUnitTest :app:lintRelease :app:assembleRelease` 성공. Lint0오류/기존8경고. 서명 검증 성공, 빌드2와 인증서 SHA256 일치. APK 해시 보존.
- UI detector `[]`; 실제 Galaxy 화면 확인. 영어 UI·글꼴/테마/확대·VoiceOver/TalkBack 전체 검사는 하지 않았다.
- 최초 빌드3 명령은120초 관찰 timeout으로 중단됐고 종료 상태124를 남겼다. 잔류 Gradle 없음 확인 후 별도 background job으로 재실행해 성공. 실패 로그 삭제 안 함.
- 제출된 iOS2/Android2 바이너리·아카이브 해시 모두 불변 확인. 새 빌드4를 스토어에 업로드/제출하지 않음.
- WDA job139dcfd7eaf14cd7ae820cd85ec3b4aa/PID43103, 무선 중계PID49360 종료 확인. 자체 빌드PID49919/72019 완료 및 잔류 없음. 기존 adb 서버·연결 및 다른 기기는 유지.
- 원본 로그·캡처·DB 사본은 로컬 비공개로 보존, Git 제외. 이 보고서 문서만 버전 관리 대상이다.

## 남은 범위

다른 Galaxy/OEM/Android 버전, 영어 실제 알림, 그룹·혼합 알림의 실제 서비스 동작, 새 잠금/해제·재부팅·프로세스 종료·수동 밝기 변경 전체 안전성 목록, 스토어 설치는 미검증이다. 화면 캡처가 물리 패널 광량의 직접 측정은 아니다. 이번 결과를 모든 기기/모든 알림/즉시 감광으로 일반화하지 않는다.
