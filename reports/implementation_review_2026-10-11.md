# ReelDim 구현 점검 · 2026-10-11

> 이 문서는 당일 앞선 공통 점검 기록이다. 후속 **iPhone 12 Pro 29/29 실기기 검증**, iOS 수동 테스트 부팅 구간/명시적 복구 수정, 남은 차단 항목은 [`iphone12_review_2026-10-11.md`](iphone12_review_2026-10-11.md)를 따른다. 아래의 “새 iPhone 시험 없음”과 iOS 원장 부팅 구간 미구현은 후속 작업 이전 상태이며, Android 쪽 미구현은 계속 유효하다.

## 판정

**안전성 결함 수정과 자동 회귀 검증을 진행했다. 출시 완료/완전무결 판정은 아니다.**

기능명세, 상태 머신 시험 명세, 기본 설정, 도메인 계약, 시나리오 형식, 단축어 안내, 기존 검증 보고서를 대조했다. 기존 테스트의 통과와 실제 기기의 지원 여부를 분리한다. 카탈로그의 INTEGRATION 22건·DEVICE 19건은 전체 절차를 실행하지 않았으므로 NOT_RUN을 유지한다.

## 재현하고 수정한 사항

| 항목 | 수정 전 근거 | 수정·검증 |
|---|---|---|
| iOS 동시 토큰 중복 허가 | 같은 SQLite 원장을 쓰는 엔진 16개가 동시에 검증했을 때 한 토큰에 쓰기 8회 허가 | 트랜잭션 밖의 전후 상태 비교 제거. 해당 트랜잭션이 실제 반환한 커밋된 쓰기 명령만 허가. 1회 허가 확인 및 경합 시험 3회 추가 반복 통과 |
| iOS 앱 화면의 지연된 밝기 반영 | 쓰기 후 관측이 원래 0.6이면 IDLE로 끝나 baseline이 삭제됨 | 단축어와 앱 화면 모두 결과 불명으로 처리. RECOVERY_REQUIRED 및 baseline 6000 보존 확인 |
| 비정상 iOS 밝기 입력 | 기존 변환이 범위 밖 값을 보정하고 비유한값에 대한 안전 가드가 없었음 | NaN, ±Infinity, -0.01, 1.01 입력을 읽기 실패/결과 불명으로 처리. 진입·ACK 각각 매개변수화 시험 |
| SQLite 읽기 실행 오류 | `sqlite3_step` 오류를 정상 조회 종료로 취급하는 코드 | SQLITE_DONE만 정상 종료로 인정. prepare는 성공하고 step에서 실패하는 실제 SQLite 질의로 검증 |
| Android 진단 저장 오류 은폐 | INSERT 실패 트리거에서 진단 저장은 실패했지만 후보 상태가 ARMED로 커밋됨 | `insertOrThrow`로 트랜잭션에 오류 전달. IDLE 유지 및 밝기 153 유지 확인 |
| 수동 밝기 테스트 원장 삭제 | 앱 복귀/예외 경로가 되읽기 없이 테스트 원장을 삭제할 수 있었음 | 엔진에 테스트 시작·복구 경로 통합. 복구 되읽기 실패 시 baseline 보존, 재시도 성공 후 삭제. 원장 덮어쓰기·자동 세션 중첩·외부 설치 원장 적용 차단. 초기화도 미확인 테스트 baseline을 삭제하지 않음 |
| 수동 테스트의 성공 판정 | 감광 확인 없이 복구만 확인해 TEST 성공을 기록할 수 있었음 | 새 테스트 시작 시 이전 TEST 성공 증거 무효화. 감광과 복구를 모두 확인한 경우에만 성공 기록. iOS 오류 안내 한국어·영어 추가 |
| 검증 결과의 거짓 PASS 가능성 | JUnit skipped를 PASS로 처리, 실패한 빌드의 이전 파일 재사용, 빈/실패 재생의 일치만 확인, 일부 종료 코드 무시 | 현재 실행기 성공과 완전한 증거 요구. skipped/누락은 NOT_RUN, 확인된 실패는 누락에 가려지지 않음. 실패 빌드 전에 생성 결과 정리. 재생 시 전체 시나리오·시드·단계 합계·위반 0 검증 |

Android의 runtime/test_snapshot 저장 실패 경로는 새 시험에서 기존에도 정상 차단됨을 확인했다. `insertWithOnConflict`를 실패를 삼키는 API로 오인해 불필요하게 교체하지 않았다. 수정 대상은 실제로 실패를 삼키던 진단 저장의 `insert`다.

## 이번 실행 결과

- Swift: 코어 14개 테스트 함수(공유 시나리오 122개 포함), SQLite 엔진 21개 테스트 함수 통과.
- Kotlin: 코어 테스트 통과. Swift와 공유 시나리오 122개 및 시드 10,000개 재생 일치. 리듀서 506,574단계, 불변식 위반 0.
- 검증 도구 Python: 20개 회귀 테스트 통과.
- Android 16 기존 AVD `pripic36`: 계측 시험 **13/13**, skipped 0, failure 0. Instagram 이벤트는 주입했고 실제 알림 판별 시험이 아니다.
- Android debug APK 빌드와 lintDebug 통과. 린트 경고(의존성 업데이트 안내 및 Cursor 관리)는 별도 검토 대상으로 남긴다.
- iOS: `generic/platform=iOS Simulator`, `CODE_SIGNING_ALLOWED=NO` 빌드 성공. 배포 서명 및 새로운 iPhone 실기기 시험을 뜻하지 않는다.
- iPhone 12 Pro 5개 시험은 **2026-10-09 기존 xcresult**다. 이번 코드 변경 후 iPhone에서 재실행했다고 주장하지 않는다.

생성 보고서와 카탈로그의 최종 상태는 `reports/verification_report.md`, `04_test_case_catalog.json`을 따른다.

### 재실행 명령

```sh
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
python3 tools/spec_check.py --run
python3 -m unittest -v tools.test_spec_check tools.test_compare_replay
(cd android && ./gradlew --no-daemon :app:assembleDebug :app:lintDebug)
# 별도로 준비된 대상 기기를 확인한 뒤 실행
(cd android && ./gradlew --no-daemon :app:connectedDebugAndroidTest)
xcodebuild -project ios/App/ReelDim.xcodeproj -scheme ReelDim \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## 남은 출시 차단 항목과 다음 작업

### 1. 수동 테스트 원장에 부팅 구간을 별도로 보존해야 함 — 코드 보강 필요

`test_snapshot`은 아직 테스트 당시의 부팅 구간을 저장하지 않는다. 따라서 정상 자동 세션과 달리 재부팅 전의 테스트 baseline을 앱 복귀 경로가 자동 복구하지 않도록 확실히 구분할 수 없다. 이번 수정으로 저장 실패·중복 테스트·복구 실패 시 삭제·다른 설치 적용은 보호했지만, **재부팅 안전성을 해결했다고 간주하지 않는다.**

다음 구현은 두 Store의 테스트 원장에 installation/epoch 정보를 함께 저장하고, 기존 원장의 불명 상태를 보수적으로 마이그레이션하며, 재부팅·결과 불명 테스트에 대해 저장값을 보여주는 명시적 복구/현재값 유지 UI를 연결해야 한다. 시험: 동일 부팅 정상 복구, 재부팅 자동 쓰기 0회, 구버전 원장 보존, 사용자 승인 후 복구, 승인 없이 초기화 시 baseline 보존.

관련 파일: `ios/ReelDimCore/Sources/ReelDimEngine/{Engine,Store}.swift`, `ios/App/ReelDim/UI/AppModel.swift`, `android/app/src/main/kotlin/app/reeldim/engine/{Engine,Store}.kt`, `android/app/src/main/kotlin/app/reeldim/ui/MainActivity.kt`.

### 2. 실제 Instagram·단축어 게이트 G0

- 동의한 계정의 한국어·영어 릴스/일반 DM 알림과 실제 Android 클릭 제거 사유.
- iPhone A/B/C의 무인 실행, 밝기 입력·출력 단위, 앱 화면을 빼앗지 않는 App Intent 경로.
- 삭제·그룹 알림·아이콘 진입·일반 DM 진입을 구분한 실제 사용자 행동 정답표.

합성 fixture는 그대로 `verified=false`다. 실제 알림을 확보한 것처럼 바꾸지 않았다.

### 3. 수명·경합 게이트 G2/G3

- 수동 테스트 중 홈 이동·잠금·Activity 재생성·Task 취소, iOS 화면 반영 대기 중 재진입.
- B/C의 실제 지연·역순 실행, 프로세스 종료 후 늦은 쓰기, 권한 회수와 재부팅.
- Galaxy의 UsageStats 이탈 감지·리스너 유지·자동 밝기 OEM 동작.
- 알려지지 않은 부팅 식별값/클록 조회 실패 시 후보를 확실히 무효화하는 어댑터 보강 검토.

SQLite 다중 엔진 시험은 실제 여러 App Intent 프로세스와 OS 밝기 쓰기의 원자성을 증명하지 않는다.

### 4. 사용성·배포 게이트 G4/G5

이번 UI 변경은 테스트 제어·실패 안내 경로이며 레이아웃 재설계는 하지 않았다. 실제 화면의 접근성·큰 글꼴·화면 회전/백그라운드·전체 온보딩은 별도 검증이 필요하다. 배포 서명, 권한 설명, 지원 환경표, 스토어 정책 심사도 미완료다.

## 작업 환경 정리

- 새 브라우저 설치·브라우저 우회 없음. 브라우저 작업을 하지 않았다.
- 기존 AVD만 사용했고, 이번 작업에서 실행한 emulator-5580 프로세스(PID 16879, 이후 재실행 PID 41646)는 모두 종료 확인했다.
- 이번 작업에서 시작한 adb 서버도 연결 기기가 없음을 확인한 후 종료했다. Gradle은 `--no-daemon`으로 실행했다.
- 이 폴더는 Git 저장소가 아니므로 커밋이나 브랜치를 생성하지 않았다.
