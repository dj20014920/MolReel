# iPhone 12 Pro 재검증 · 2026-10-11

> 설치기 추가 **이전**의 29/29 기록이다. 이후 완성 단축어 설치와 실제 릴스 감광·복구, 삭제 후 수동 진입 제한, 최신 네이티브 27개 통과 및 UI Automation 승인 차단은 [`qa-live-2026-10-11/README.md`](qa-live-2026-10-11/README.md)를 따른다. 아래의 연동 미검증·생산 원장 초기 상태는 당시 기록이며 현재 상태가 아니다.

## 판정

**연결된 iPhone 12 Pro에서 재현·수정·재검증했다. 최종 ReelDim 시험은 29/29 통과했다. 그러나 Instagram/단축어 전체 연동 및 출시 완료 판정은 아니다.**

- 대상: iPhone 12 Pro, iOS **27.0.1 (24A446)**, arm64. 함께 연결된 iPhone 16 Pro는 사용하지 않았다.
- 최종 원본: [`device-2026-10-11/final.xcresult`](device-2026-10-11/final.xcresult), [`final-summary.json`](device-2026-10-11/final-summary.json), [`final.log`](device-2026-10-11/final.log).
- 네이티브 25개 + UI 4개, 실패 **0**, 건너뜀 **0**. 탐색용 Shortcuts 스크립트의 성공 수는 이 29개에 포함하지 않았다.
- 카탈로그: UNIT 57 PASS, INTEGRATION 22 NOT_RUN, DEVICE 19 NOT_RUN. 부분 실기기 증거만으로 전체 요구사항을 PASS로 올리지 않았다.

## 1. 실기기에서 실패를 먼저 확인한 결함

| 문제 | 수정 전 증거 | 수정 및 재검증 |
|---|---|---|
| 이전 부팅의 수동 테스트 밝기를 자동 복구 | `regressions-before.xcresult`: 부팅 epoch를 바꾼 엔진이 원래 값을 적용 | 테스트 원장에 installation/epoch/target 저장. 다른 epoch는 자동 쓰기 금지, 저장값을 보여주고 명시적 승인으로만 복구. **epoch 주입 시험이지 실제 재부팅은 아님** |
| 수동 테스트 중 외부에서 바뀐 밝기를 덮어씀 | 같은 결과 번들의 외부 변경 회귀 시험 실패. 위 두 시험 합계 6개 assertion 실패 | 같은 설치·부팅이고 관측값이 테스트 목표 또는 baseline 근처일 때만 자동 복구. 외부 값이면 원장 유지, 사용자가 복구/현재 값 유지 선택. 외부 변경은 실제 UIScreen에 시험 코드로 주입 |
| 이미 낮은 밝기로 쓰기 능력을 검증했다고 표시 | `low-test-before.xcresult`: 10%에서 테스트 후 TEST 성공 기록 및 오류 없음, assertion 2개 실패 | 허용오차보다 큰 감광과 복구가 모두 확인되어야 TEST 성공. 이미 목표 이하/너무 가까운 값은 밝기를 높여 재시험하도록 안내 |

수정 전 실패 기록은 삭제하거나 PASS로 덮어쓰지 않았다. 세 회귀 시험은 최종 번들에서 모두 통과한다.

## 2. 추가로 수정한 부분

- **구버전 원장:** baseline을 보존하며 컬럼을 마이그레이션한다. 알 수 없는 epoch/target에는 자동 복구 권한을 주지 않는다. 기존 runtime에서 설치 식별을 확인할 수 있어야 명시적 복구가 가능하다.
- **복구 UI:** 미해결 수동 테스트도 복구 섹션에 표시. 저장값 복구/현재 밝기 유지 제공. 미해결 상태에서 초기화 및 새 테스트 차단.
- **잘못된 안내:** 복구 대기인데 밝기 눈금이 “나가면 복구”라고 약속하던 문구를 “보관값”으로 수정. 테스트 복구 대기 시 신규 감광 차단 안내.
- **재진입:** 실제 밝기 반영을 기다리는 run loop에서 같은 스레드가 엔진으로 재진입할 수 있어 recursive lock 및 UI 실행 가드 적용. 실제 화면 쓰기를 포함한 재진입 회귀 시험 통과.
- **App Intents:** 1의 의미를 추측하지 않도록 밝기 단위 `0–1` / `0–100 (%)`를 명시. 기본값은 `0–1`; 기존 단축어도 파라미터 확인 필요. 비유한값/범위 밖 값은 읽기 실패로 처리.
- **저장 실패:** 후보·진입·이탈·결과 보고에서 커밋 실패를 정상 완료로 반환하지 않음. 테스트에서 실제 SQLite INSERT 거부 시 밝기 쓰기 0, `didCommit=false` 확인.
- **설정 설명:** 결과 보고가 다음 복구 토큰을 반환할 때 한 번 더 처리하는 단계와 밝기 단위 안내를 앱/문서에 추가.
- **Keychain:** 저장 실패를 무시하고 저장되지 않은 설치 UUID를 반환하지 않음. 생성 경합의 duplicate는 저장된 ID를 재조회. 실제 기기에서 반복 조회 안정성과 `AfterFirstUnlockThisDeviceOnly` 속성 확인. 실제 Keychain 오류/동시 생성 fault injection은 미실시.
- **백업 제외:** SQLite 본 파일뿐 아니라 WAL/SHM의 백업 제외 속성도 설정·실기기 확인. SQLite 초기화 실패 시 핸들 해제. 실제 iCloud 백업/복원 시험을 뜻하지 않음.
- **부팅 조회 실패:** 모든 프로세스가 `boot-unknown` 하나를 공유하던 fallback을 프로세스별 식별값으로 변경. 실제 sysctl 실패 분기 주입은 미실시.
- **검증 보고 도구:** 명시적 `-resultBundlePath`로 저장된 최신 결과도 탐색한다. 이전 DerivedData의 2026-10-09 기록만 읽던 문제 수정. 수정시간 기준 선택 및 skipped≠PASS 회귀 시험 추가.

## 3. 무엇을 실제로 검증했는가

| 범위 | 실행 방식과 결과 | 증명하지 않는 것 |
|---|---|---|
| 밝기 쓰기/되읽기 | 실제 UIScreen으로 60%→15%→60%, 비동기 반영 및 각 테스트 종료 복구 확인 | Shortcuts 기본 ‘밝기 설정’ 액션의 숫자 해석, 실제 광량 측정 |
| 후보/진입 | 무후보·알림만 도착·10%/15% bypass·0/44,999/45,000/45,001ms 경계 | 실제 Instagram 알림 판별/탭, 실제 시간을 기다린 TTL 시험 |
| 종료/외부 변경/OFF | 실제 밝기와 SQLite, 이벤트 및 외부 밝기는 시험 코드로 주입 | 실제 Instagram 앱 전환 자동화 C |
| 토큰/ACK | 실제 SQLite 원장, validate→쓰기→실제 acknowledge 경로, 취소/늦은 ACK/결과 불명 | 실제 Shortcuts 앱이 B/C를 실행하는 순서·병렬 프로세스 경합 |
| 수동 테스트 | 실제 AppModel, 정상·낮은 밝기·Task 취소·legacy·초기화 차단·현재 값 유지 | 모든 잠금/절전/메모리 압박 조합 |
| 홈 복귀 | XCUITest가 실제 홈 버튼 동작 후 4초 대기, 앱 복귀 및 원래 표시값 복구 확인 | 잠금 화면, 장시간 백그라운드, OS 강제 종료 |
| 실제 프로세스 종료 | 테스트 진행 중 앱 terminate, 같은 격리 SQLite로 새 프로세스 실행. 복구 및 TEST 성공 미기록 확인 | Instagram 세션의 실제 B/C 프로세스 종료, 기기 재부팅 |
| 복구 화면 | 저장값 60%와 현재 값 유지 선택을 실제 화면에서 확인·조작 | VoiceOver, 큰 글꼴, 영어 UI, 모든 화면 크기 |
| Keychain/백업 | 실제 안정적 ID, DeviceOnly 속성, SQLite 3파일 백업 제외 속성 | 다른 iPhone 복원·재설치 후 실제 동작 |

`ios/App/DeviceTests/DeviceBrightnessTests.swift`와 `ios/App/UITests/ReelDimUITests.swift`에 반복 가능한 시험을 남겼다. UI 시험은 DEBUG 전용 UUID별 임시 SQLite를 사용하며 사용자의 실제 설정·원장·Keychain을 초기화하지 않는다. Release 빌드에는 이 fixture 경로가 포함되지 않는다.

최종 화면 증거는 [`final-attachments/manifest.json`](device-2026-10-11/final-attachments/manifest.json)에 시험별로 연결되어 있다.

## 4. 실제 Shortcuts 조사 — 지원 UI만 확인

iOS 27에서는 자동화가 단축어 편집기에 통합되어 있었다. 실제로 다음 화면을 열었다.

1. `+` → 동작 선택 → `자동화` → `알림`.
2. `앱에서 알림을 수신할 때` 트리거와 앱 선택 자리.
3. `필터 추가` → 기본 `제목` → 선택 항목 **제목·부제·메시지**, 기본 비교 연산 **다음을 포함**.

근거:
- [`알림 트리거 화면`](device-2026-10-11/shortcuts-probe-attachments/A32DEF0F-1BEE-42A3-A707-3DA93AE0B4BC.png)
- [`필터 추가 화면`](device-2026-10-11/shortcuts-filters-attachments/D1C3C01A-6FE2-4BA1-B060-714CF281F8FD.png)
- [`필터 종류 화면`](device-2026-10-11/shortcuts-fields-final-attachments/A8BF8163-40E4-4F67-B3AB-8AFEE2C64F6C.png)

초기 탐색의 일반 검색 ‘알림’ 존재만으로는 충분하지 않다고 판단해 자동화 분류와 실제 필터 화면까지 추가 확인했다. 탐색 중 선택자 불일치·건너뜀·XCTest idle 대기 timeout도 있었으며 각 로그를 보존했다. 탐색 스크립트의 단순 PASS는 제품 연동 합격으로 사용하지 않는다.

**Instagram 앱/실제 메시지 조건을 지정하거나 자동화를 실행하지 않았다.** 조건 미설정의 비활성 조사용 항목만 만들었다. 조사 후 고유 QA 이름으로 식별해 해당 항목만 삭제했고, 목록에서 없어짐을 확인했다: `shortcuts-cleanup-verified.xcresult` 및 `.log`. OS 메뉴의 탐색 스크립트는 반복 시험에서 다른 사람의 단축어를 건드리지 않도록 제품 테스트에서 제거하고 `ShortcutsProbe.source.swift.txt`에 조사 기록으로만 보존했다.

따라서 “알림/메시지 필터 UI가 있다”까지 확인했으며, **실제 릴스와 일반 DM 구분·무인 실행·밝기 단위·B/C 결과 전달은 여전히 G0 미완료**다.

## 5. 호스트 검증과 빌드

- Swift 코어 14개 테스트 함수(공유 시나리오 122개 포함), SQLite 엔진 25개 통과.
- Swift/Kotlin: 시나리오 122개 및 10,000 fuzz 이력 일치. 506,574 reducer steps, 불변식 위반 0.
- Python 검증 도구 회귀 **21개 통과**.
- 최종 실기기 Debug 빌드/서명/설치/시험 성공. 테스트 타깃의 누락된 개발 팀/자동 서명 설정도 보강했다.
- **Release iOS 코드 빌드 성공**, `CODE_SIGNING_ALLOWED=NO`. 배포 서명/스토어 제출 검증은 아니다.
- Android 기기 시험은 이번 iPhone 조사에서 재실행하지 않았다. 이전 AVD 13개 결과와 이번 Swift/Kotlin 코어 재생을 구분한다.

## 6. 아직 남은 차단 항목

### P0 — 실제 Instagram/Shortcuts 전체 실행

동의한 계정의 실제 릴스 공유/일반 DM 알림을 받아 A/B/C를 실행해야 한다. 자동화가 확인 없이 실행되는지, 입력·출력 숫자 단위, App Intent가 앱을 전면으로 가져오지 않는지, 실제 이탈 시 복구하는지, 역순/지연 실행을 검증하지 않았다. 시험 전후 실제 앱은 **NEEDS_SETUP**, 자동화 실행 기록 0건이다. 시험이 통과했다고 사용자의 실제 설치가 준비 완료인 것은 아니다.

### P1 — 남은 안전성/복구 경계

- 실제 기기 재부팅, 잠금/해제·제어 센터·알림 센터, 장시간 절전·메모리 압박, 실제 여러 App Intent 프로세스와 늦은 OS 쓰기.
- `Engine.shared`의 `try!` 초기화가 남아 있다. Keychain/SQLite/파일 보호 오류 시 안전하게 멈추더라도 앱이 종료될 수 있고 사용자에게 복구 안내를 못 보여 준다. 별도 오류 화면/재시도 설계와 fault injection 필요.
- 런타임 원장 읽기 오류의 일부 UI 경로는 `try?`로 기본 상태를 보여 준다. 실제 쓰기 트랜잭션은 실패 시 차단되지만, 사용자가 저장소 오류를 명확히 알 수 있는지 추가 보강 필요.
- Android 수동 테스트 원장에는 iOS와 같은 installation/epoch 보호가 아직 없다. iPhone 수정으로 양 플랫폼 문제를 해결했다고 보지 않는다.

### P2 — 접근성/성능/배포

VoiceOver, 큰 글꼴, 영어 전체 UI, 실제 신규 사용자 A/B/C 온보딩, latency P95/장시간 전력, 실백업/복원, 배포 서명 및 스토어 정책 검증은 미완료다. 29개 통과는 이 항목들의 대체 증거가 아니다.

## 7. 기기 데이터와 작업 정리

- 시험 전후 실제 앱의 Application Support를 각각 `/tmp/reeldim-iphone12-before-20261011`, `/tmp/reeldim-iphone12-after-20261011`로 복사해 읽기 전용으로 비교했다.
- [`production-state-check.json`](device-2026-10-11/production-state-check.json): 양쪽 SQLite integrity `ok`, 같은 설치 ID·설정(ON/15%/45초), session/candidate 없음, automation_runs 0건, test_snapshot 0건.
- 네이티브 시험마다 시작 당시 밝기로 되돌린 후 최대 3초 되읽기 확인. 최초 약 27.9%; 마지막 네이티브 묶음은 `expected=0.2788514494895935`, `observed=0.2788514494895935`. UI의 저장/복구 값은 1/10,000 단위이며 홈/재실행 후 원래 표시값을 비교했다. 전체 시간 동안 물리 밝기가 한 치도 변하지 않았다는 주장은 아니다.
- 직접 실행한 Shortcuts PID 2505 종료 및 소멸 확인. 이후 OS가 새 PID로 띄운 Shortcuts는 소유를 단정하지 않아 종료하지 않았다. 최종 프로세스 목록에 ReelDim 앱/시험 Runner는 없었다. 이번에 설치한 `app.reeldim.ios.uitests.xctrunner`도 제거 확인했다. ReelDim 본 앱은 수정된 빌드를 유지했다.
- 남아 있던 Gradle/Kotlin 프로세스는 별도 `PicPri/android` 작업 소유임을 확인했고 종료하지 않았다. 이 작업의 xcodebuild는 종료했다.
- 브라우저 작업/설치 없음. 다른 휴대폰과 계정의 메시지를 사용하지 않았다. Git 저장소가 아니므로 커밋하지 않았다.
- 원본 xcresult·manifest에는 기기 식별자 등 로컬 시험 메타데이터가 들어 있다. 외부 공유 전 검토해야 한다.

## 재실행

대상 기기를 먼저 확인하고 잠금 해제한다. 결과 번들 경로는 매번 새 경로를 사용한다.

```sh
(cd ios/App && xcodegen generate)
xcodebuild -project ios/App/ReelDim.xcodeproj -scheme ReelDim \
  -destination 'platform=iOS,id=<확인한 iPhone 12 Pro UDID>' \
  -derivedDataPath ios/App/build-device \
  -resultBundlePath reports/device-YYYY-MM-DD/new-run.xcresult \
  -parallel-testing-enabled NO test
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
python3 tools/spec_check.py --run
python3 -m unittest -v tools.test_spec_check tools.test_compare_replay
```
