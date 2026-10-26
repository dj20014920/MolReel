# MolReel 통합 결과 — 2026-10-26

## 결론

**구현·실기기 부분 검증은 확보했지만, 현재 checkout 전체의 통합 완료는 아니다.** 발신자 작업자의 시험 통과 뒤 동일 checkout에서 별도 Android 코어 개편이 진행됐고, 메인 최종 검증에서 컴파일 실패를 재현했다. 다른 작업의 변경을 되돌리거나 임의의 새 계약으로 병합하지 않았다.

- **iPhone12Pro:** 새 개발 앱 **1.1.0(4)**를 데이터 유지 업데이트 설치했다. 실제 릴스 알림 뒤 **75%→15%→Instagram 이탈 후75%**를 네이티브 단축어 되읽기·원장으로 확인했다. 실제 일반 DM에서는 새 후보/감광 명령이 없었다.
- **특정 발신자 — iPhone:** 공개 단축어 경로에서 고유한 Instagram 발신자 식별값을 확보하지 못했다. 제목·부제·메시지/표시 이름은 동명이인·그룹을 안전하게 구별하지 못하므로 **미지원**으로 표시한다. 이름 필터만 붙인 가짜 지원이나 조용한 전체 발신자 대체 모드는 만들지 않았다.
- **특정 발신자 — Android:** 구조화된 1:1 발신자 정보가 있는 경우의 **조건부 네이티브 구현**과 호스트 회귀 검증을 확보했다. 실제 Instagram이 적합한 정보를 제공하는지, 실제 Android 기기에서 선택 발신자만 동작하는지는 **미검증**이다. 현재 병행 코어 개편과의 통합도 남았다.

## 지금 구성된 동작

| 항목 | 검증한 개발 버전의 구성 |
|---|---|
| 기본 기능 | ON. ON 의도와 준비 상태는 별개 |
| 목표 밝기 | 기본15%. 현재값이 목표 이하이면 올리지 않음 |
| iPhone 진입 조건 | 릴스 알림 후보 뒤45초 이내 Instagram 열림. 실제 알림 탭/계정 ID 판별이 아님 |
| 복구 | Instagram 이탈 후 앱이 소유한 필드만 복구. 고정 시간 복구 타이머 없음 |
| 수동 변경 | 관측한 사용자/다른 앱의 변경을 존중 |
| 미리 보기 | 사용자가 명시적으로 승인한 약3초 시험만 실행 |
| 실패 복구 | 기준값·미완료 원장을 남기고 Restore/Keep 제공. 미완료 미리 보기/저장소 불확실성 중 초기화 차단 |
| 발신자 범위 | iPhone은 모든 발신자만 지원. Android 기본은 모든 발신자, 사용자가 선택만 모드로 전환 가능 |
| 실제12Pro 최종 확인 | enabled=true, target=0.15, validity=45,000ms, 설정 revision11 유지, READY, 후보·세션·preview 없음 |

75%는 기본 설정으로 강제한 값이 아니라 이번 실제 감광 직전의 밝기다. 이전 보고서의25%/95%를 복구 기준으로 재사용하지 않았다. 위 동작표는 시험한 버전의 계약이며, 병행 변경 중인 Android 코어의 새 Target/배너 계약까지 검증했다는 뜻이 아니다.

## Android 발신자 구현의 정확한 범위

- 설정/준비 화면/홈에 전체·선택만 범위를 표시하고 한 사람의 선택·변경·삭제를 제공한다. 여러 명 목록은 추가하지 않았다.
- Android11 이상에서 공개 `MessagingStyle` 메시지의 `Person.key`, 정확한 표시 이름, 명시적 비그룹 정보가 모두 있어야 선택 대상으로 제시한다. 제목/이름만으로 식별하지 않는다. Android10에서는 기존 전체 발신자 기능을 유지하되 발신자 추출은 하지 않는다.
- 누락/불명확한 정보, 그룹/요약/혼합 발신자, 다른 key, 이름 변경, 오래된 선택 세대는 선택만 모드에서 감광하지 않는다. 선택한 사람이 없어도 전체 모드로 몰래 전환하지 않는다.
- 선택/범위 변경과 기존 후보 삭제·설정 revision 갱신을 한 트랜잭션으로 처리한다. 세대 토큰을 회전하여 오래된 화면/콜백과 일반 호출의 우회를 막는다. 활성 세션이나 미리 보기 복구 중에는 변경을 거절한다.
- 원래 `Person.key`는 보관하지 않는다. 사용자가 동의한 이름·기기별 HMAC만 로컬 설정에 저장하고 선택 삭제/확인 초기화로 지운다. 원문·릴스 링크·로그인 정보나 선택 이름을 진단 기록으로 내보내지 않는다.
- 새 안내는 KO/EN이며 다른 언어의 새 문자열은 영어 대체다. 기존17개 로케일 전체를 새로 감수했다고 주장하지 않는다.

**이 key는 알림 제공 앱이 지정한 값이지 검증된 Instagram 계정 ID가 아니다.** Android 실기기 payload의 적합성·안정성을 확인하기 전에는 보편적인 특정 계정 지원으로 소개하면 안 된다. 실제 Android 선택 발신자 양성/다른 사람 음성 시험은 실행하지 않았다.

주요 파일: `android/app/src/main/kotlin/app/reeldim/notify/SenderSelection.kt`, `ReelListener.kt`, `engine/Engine.kt`, `engine/Store.kt`, `engine/Readiness.kt`, `ui/MainActivity.kt`, `ui/Screens.kt`. iOS는 `UI/SettingsView.swift`의 `SenderScopeSection`과 홈/셋업에서 범위·미지원을 고지한다. 명세·계약·단축어 안내·로컬 지원/개인정보 문구도 변경했지만 공개 사이트/스토어에는 배포하지 않았다.

## 기존 명세 점검에서 보완한 안전성

상세: [메인 후속 점검](MAIN_FOLLOWUPS.md), [Swift 감사](../swift-gap-audit-2026-10-26.md), [Android 감사](../android-gap-audit-2026-10-26.md).

- 설치·OS·앱·어댑터 환경에 맞는 준비 증거만 신뢰한다. 환경 변경은 증거를 무효화하지만 설정·복구 기준값·미완료 원장을 지우지 않는다. iOS가 Instagram 버전이나 단축어의 현재 활성 상태를 읽는다고 주장하지 않는다.
- 설치 식별값을 읽지 못한 것은 다른 설치라는 증거가 아니다. Android는 이때 기존 원장을 보존하고 mutation/OS 쓰기/watcher 시작을 차단한다.
- 저장소 오류, 비정상 밝기 관측/되읽기, 오래된 명령은 안전하게 차단한다. Android는 실제 쓰기 직전에도 영구 저장된 소유권·명령·preimage를 다시 확인한다.
- MolReel 자체가 전면으로 돌아오면 확실한 Instagram 이탈로 정리를 시작한다. 미완료 미리 보기/저장 불확실성 중 초기화는 거절한다.
- 알림 generation은 **불투명한 동등성 토큰**이다. 작업자가 제안했던 숫자 대소 비교는 메인이 제거하고 양쪽 회귀 시험을 남겼다. Android의 두 timestamp XOR가 같은 값에서0으로 상쇄되는 문제도 수정했다.
- 진단 읽기/내보내기에도7일/200건 제한을 적용하되 미완료 복구 원장은 별개로 보존한다. UI의 잘못된 밝기 표시, 준비 상태 혼동, 중복 기록 ID, 실패 복구 안내도 보완했다.

## 검증 결과 — 서로 다른 시점을 합치지 않음

| 시점/대상 | 결과와 범위 |
|---|---|
| sender 전 baseline 메인 회귀 | Android core22 + app14, 실패/오류/건너뜀0; lint0오류/15경고; 계측 컴파일·debug 조립 exit0 |
| sender 전 정규 재생 | Swift/Kotlin122시나리오 및10,000이력/506,574단계 일치, 불변식 위반0. 당시 카탈로그 UNIT57 PASS / INTEGRATION22·DEVICE19 NOT_RUN |
| sender 작업자 Android 최종 실행 | **core22 + app20 PASS**, 실패/오류/건너뜀0; lint0오류/16경고; 계측 소스 컴파일·debug 조립 exit0. 이후 코어 개편 전 결과 |
| sender 작업자 Swift 패키지 | 전체 실행 exit0. 엔진37개 및 코어/속성 시험 포함. 기기 증거가 아님 |
| 새 iOS 모델 실행 | 시뮬레이터 **17/17 PASS**, 실패/건너뜀0, exit0. fake actuator 모델 시험이며 전체 UI 시험 아님 |
| 새 iOS 빌드/설치 | 서명 개발1.1.0(4) build exit0 및12Pro 데이터 유지 설치 성공 |
| 실제12Pro 릴스 양성 | 실제 알림→c48→s49/o50 COMMITTED7500→1500→o51 COMMITTED1500→7500. 후보부터 세션 시작까지13.866초. 재현된 것은 전체 발신자/앱 열림 방식 |
| 실제12Pro 일반 DM 음성 | 실제 DM 배너·`ENTRY_WITHOUT_CANDIDATE`, A 실행 시각/seq51 유지, 새 후보·세션·밝기 명령 없음 |
| 메인 최종 Python | 검증 도구4개 모듈 **36/36 PASS**, exit0 |
| **메인 최신 통합 검사** | **실패/통합 차단.** `main-final-spec.log` exit1. Swift 패키지는 PASS지만 당시 Kotlin `Classifier.kt:30,56`의 `INSTAGRAM_PACKAGE` 참조가 해소되지 않아 빌드 실패. fresh Kotlin 재생 파일도 없어 최신 양쪽 일치를 확인할 수 없었음 |

메인은 작업자의 JUnit/XML·lint·APK 버전/해시, iOS xcresult17/17, 설치 receipt, 로컬에 복사된 실제 DB 체크포인트를 직접 대조했다. 릴스 원장의 전후7500/1500과 최종 원장·preview 상태를 확인했으며 일반 DM도 별도 대조했다.

`final-home.json`이라는 파일의 첨부 관측은 MolReel 재열기 화면이며 `foreground_verified=false`다. 따라서 단독으로 Home 목적지를 검증한 증거로 쓰지 않는다. 정확한 주장은 **Home 명령 뒤 Instagram 이탈/C 복구가 확인됐다**는 것이다. 배너 직접 탭·모든 홈 전환·첫 프레임 이전 감광을 보장하지 않는다.

### 실패 기록과 미실행 범위

- sender Android 첫 컴파일의 잘못된 네이티브 API 호출, 두 번째 실행의 API30/min29 guard 및 의도적 영어 fallback lint 오류는 수정 후 세 번째 실행에서 통과했다. 실패 로그도 보존한다. 현재 메인의 별도 코어 컴파일 실패와 같은 문제로 묶지 않는다.
- 앞선 UI 배치는 snapshot/query/idle timeout으로 실패했다. 모델17개 통과를 전체 UI·큰 글자·RTL 통과로 바꾸지 않는다. 이후 반복 UI 재시도는 하지 않았다.
- Android 기기/에뮬레이터를 실행하지 않았다. 계측 소스는 컴파일만 했다. 잠금·재부팅·백업 복구·OEM 수명주기·전체98개 절차를 새로 수행하지 않았다.
- 메인 최신 실패 실행의 자동 생성 보고서/카탈로그를 과거 PASS로 되돌리지 않았다. 해당 체크포인트는 UNIT1 PASS/1 FAIL/55 NOT_RUN, INTEGRATION22·DEVICE19 NOT_RUN이며, 양쪽 재생 부재가 실패/미확인 원인이다. 실패 당시 출력은 `main-final-failed-verification.txt`, `main-final-failed-catalog.json`에 별도 보존했다. 다른 작업이 이후 다시 갱신할 수 있다.

## 현재 통합 차단과 다음 결정

작업자 최종 통과 뒤 `android/core/.../Model.kt`, `Events.kt`, `Reducer.kt`, `Canonical.kt`, `StateCodec.kt`, `ScenarioRunner.kt` 등에 별도 Target/알림·배너 방식 개편을 관측했다. 발신자 어댑터가 시험한 후보/이벤트 모델과 달라졌고 메인 검증 도중에도 입력 파일이 바뀌었다. 작성 주체나 새 요구사항의 우선권은 임의로 결정하지 않는다.

1. **동시에 진행 중인 코어 개편과 이 발신자 작업 중 어느 계약을 기준으로 통합할지 확인해야 한다.** 다른 작업을 중단시키거나 예전 코어로 덮어쓰지 않았다.
2. 단일 편집 소유권을 정한 뒤 발신자 관문·영구 저장·기존 복구 보호를 그 계약에 연결하고 전체 호스트/재생/빌드 검사를 다시 해야 한다.
3. Android 실제 payload/선택 발신자 양성·다른 사람/일반 DM 음성을 검증하기 전에는 Android 기능의 실기기 완료를 선언할 수 없다. iPhone의 성공은 Android 발신자 식별 증거가 아니다.
4. iOS 특정 계정 식별은 현재 경로에서 미지원이다. 표시 이름 근사 필터를 별도로 원한다면 안전성·오탐 범위를 새로 합의해야 하며 이번에 몰래 추가하지 않았다.

## 산출물·배포·보존

- 통과한 Android APK는 개발 **1.1.0(6)**,27,925,450 bytes, SHA-256 `877490c03087dd71d6b510046cce8392997e229cd5dd1c9bcff0a6eba11259f2`. 안정적인 로컬 보존 경로는 `reports/sender-mvp2-2026-10-26/known-good-1.1.0-6-debug.apk`이며 메인이 해시를 재확인했다. 같은 폴더에 JUnit/lint/단축어·기기 체크포인트, 서명 iOS 앱 archive, sender 소유 소스 archive와 해시를 보존했다. 소스 archive는 전체 통합 빌드의 완전한 재현 snapshot이 아니다. 현재 checkout으로 만든 최종 통합 APK라고 부르지 않는다.
- iPhone에는 개발 **1.1.0(4)**가 설치돼 있고 기존 자동화·설정·설치 identity를 유지했다. 환경 갱신 때 구 증거와 오래된c47만 무효화됐으며, 복구 데이터는 업데이트 과정에서 보존했다. 완료된 기록은 기존 보존 한도에 따라 순환할 수 있으므로 전후 DB 사본도 로컬 보존한다.
- 기존 제출 iOS2/Android2 및 이전 MVP1 산출물14개는 메인이 SHA-256 재검사해 **모두 일치**했다(`main-final-submitted.log`, exit0). 스토어 상태 조회·업로드·공개 사이트 배포·출시·commit/staging/새 branch/worktree/clone은 하지 않았다.
- `.commandcode/`, `promo/`와 다른 작업의 터미널·프로세스·코어 변경을 임의로 삭제/종료/되돌리지 않았다.
- baseline 소스 archive/hash는 `BASELINE_READY.json`에 있다. 로그·xcresult·실제 DB·서명 산출물은 Git 제외 로컬 파일이며 Markdown 보고서와 구별한다. 개인정보/서명 자료를 공개 artifact로 올리지 않았다.

## 감독·정산

기존 Swift/Android 감사 작업자의 완료 보고는 메인이 수신·검토·ACK하고 소유 터미널을 종료했다. 새 발신자 작업은 Pi 대화형 TUI **gpt-6.1-sol / max**로 수행했다: Run `run_2bc330a4af6d`, Task `task_316a2adb3c51`, Dispatch `ctx_e6574860a364`.

추가 리뷰는 checkpoint mailbox queue로만 전달했고 실행 중 steer/interrupt/terminal 입력을 하지 않았다. 메인은 저장된 발신자 모드의 SQLite 타입 강제 변환 오류를 발견해 strict type 검사·회귀 시험을 추가하도록 했으며, Home 증거의 과장도 정정했다.

최종 `worker_done` 메시지 `msg_96f6a2f266bb`의 **outcome=failed**를 메인이 직접 수신하고 보고서·원본 증거와 대조·ACK했다. 실패는 조건부 구현 자체를 폐기했다는 뜻이 아니라 **병행 소스 개편 때문에 최종 통합 수락 조건이 미충족**이라는 뜻이다. 신규 작업을 중복 실행하지 않았다.

`worker-release`가 external terminal 정산을 반환한 뒤 메인 소유 worker와 coordinator를 직접 닫았고 둘 다 `ptyKilled=true`를 확인했다. 최종 확인에서 관련 PID36508/36618/36718/48610/61097와 임시 pipeline PID1671/66176은 없었고18100/18101 listener도 없었다. 종료된 WDA의 일시적 zombie 역시 부모 종료 후 사라졌다. booted simulator 없음, reclaimable worker 없음도 확인했다. 다른 작업의 세션은 그대로 두었다.
