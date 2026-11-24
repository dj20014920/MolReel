# MolReel

> **2026-11-13 화이트 포인트 전환 중 — 출시 보류:** 새 iOS 빌드는 밝기 숫자 대신 화이트 포인트 켬/끔을 판단하고 서명 단축어 세 개만 포함한다. Swift/Python 검사와 관련 12 Pro 단위 검사 6개는 통과했으나, 실제 전환 속도·외부 알림 복원·199개 트리거는 아직 인수하지 않았다. 기존 밝기 방식의 수치를 새 방식의 성능으로 해석하지 않는다. [현재 변경·검증·남은 작업](reports/white-point-continuation-2026-11-13.md). 새 리소스 생성은 `python3 tools/generate_whitepoint_shortcuts.py --sign`, 검증은 `python3 tools/verify_whitepoint_templates.py`를 사용한다. 아래 날짜별 기록은 이전 방식의 이력이다.

> **2026-11-07 속도 비교 완료:** 경량 공통 B·앱별 B·최소 native 대조군·Debug/Release/콜드 실행을 비교했다. 경량 B는 초반0.704초였지만 재측정1.134~1.281초, 같은 Release 교차 비교 이득은 평균55.5ms(각2표본)로 작고 변동적이었다. 5연속에서 늦은Date에 의한 조기복원도 관측해 기본채택하지 않았다. 최종은 regularRelease+기존 두앱 공통 B/A/C 총3개 ON이다. [비교 수치·실패·판정](reports/latency-comparison-12pro-2026-11-07/REPORT.ko.md).

> **2026-11-07 공통 B 실험:** 12 Pro에서 Instagram/X만 결합한 B 하나로 Instagram 2연속 알림 감광·복원 통과(감광0.818초, 마지막 알림→복원7.932초, 중간 밝아짐 없음). 활성 A/B/C는 총3개다. **X 실제 알림·교차·필터 E2E는 미검증이며, 기본199개 B는 긴 지연으로 배포 적합 판정을 받지 못했다.** 두 앱 프로토타입을 일반 배포판/전 앱 지원으로 간주하지 않는다. [최신 범위·기기 상태](reports/common-b-12pro-2026-11-07/REPORT.ko.md).

> **2026-11-05 후속 하이브리드:** B는 즉시 반환하고 **독립 C만 최신 마감+1초 유예까지 대기**한다. 실제 기기에서 C 대기 중 B 실행과 알림 날짜 전달을 확인했다. 최종 단일 복구 7.837초, 6초 경계 중간 밝아짐 없음/복구 7.800초, 5연속 중간 밝아짐 없음/복구 9.031초였다. 새 기능은 **B/C를 다시 가져와 각 자동화를 ON** 해야 한다. 구형 C는 기존 예약 복구를 유지한다. iOS가 B를 실행하지 않는 rate limit은 여전히 남는다. [후속 검증·남은 한계](reports/hybrid-notifications-12pro-2026-11-05/REPORT.ko.md).

> **2026-11-05 1차 연속 알림 수정 — 12 Pro 실측:** 실제 DM 1초 간격 2건에서 15%→50%→15%의 **0.964초 깜빡임**을 재현했다. B의 7초 대기를 없애고 C가 최신 마감 이후 복구하도록 수정·설치했다. 수정 후 2연속·5연속·6초 간격에서 감광/복구는 각 1회였고, 두 번째 push→B는 8.072→1.089초로 줄었다. **마지막 push→복구는 9.08–9.25초로 지연이 남고, 5연속 중 B 1회는 iOS 트리거 rate limit(`timeout=1`, 단위 미공개)으로 실행되지 않았다. 완전 무누락·정확한 7초 복구를 보장하지 않는다. C는 반드시 ON이어야 한다.** [시험·수정·한계](reports/burst-latency-12pro-2026-11-05/REPORT.ko.md).

> **2026-10-31 P0/P1 상태:** 스토어 문구 17개 로케일 정정, `EFFECT_CLAIMED`/`COMMITTED` 분리, "마지막 실행" UI, 전역 A(199개 앱)·앱별 B를 1.1.0(10)에 반영해 12 Pro에 빌드·설치했다. 전역 A 트리거 등록·ON, Instagram entry/exit, 실제 X/Instagram 알림→B 발화(마지막 실행 갱신·restore 기록)를 확인했다. **전역 C는 내장 자동화 스위치를 켜고 B→C 1회 6.75초를 확인해 E2이며, 실제 외부 알림→B→C 연속·5연속 p95·20앱 설치는 E3**다. 06:54에는 기존 X/Instagram/setlog B가 MolReel 알림에도 묶여 13.34초였고, 세 B 트리거에서 MolReel을 제거한 뒤 6.75초로 돌아왔다. C가 꺼져 있던 동안 화면이 2%까지 내려가 Settings에서 54%로 복구했다. 완료된 C 행이 사라지던 UI와 수동 실행만으로 준비됨이 되던 판정은 수정·재빌드·설치했다. 삭제·재설치는 앱이 "앱 고르기"로 돌아가고 이전 실행/연결 표시가 남지 않음을 확인했다. 상세: [검증 보고서 §18](reports/architecture-review-2026-10-31/REPORT.ko.md).

> **2026-10-26 작업 체크포인트:** Android 최신 호스트49개·debug 조립은 통과했지만, iOS Target 확장과 전체 통합 검증은 진행 중이다. Android 실제 연결은 재페어링이 필요하며 앱/밝기는 아직 조작하지 않았다. 완료·출시 버전이 아닌 진행 상태 commit/push의 범위와 결과는 [체크포인트 보고서](reports/checkpoint-2026-10-26/README.md)를 따른다.

## 개발 점검 — 2026-10-26

후속 MVP2 개발 버전은 당시 **1.1.0 (iOS 4 / Android 6)**이었다. 현재 iOS 빌드는 1.1.0(10)이다. 새 iPhone12Pro 앱에서 실제 릴스75→15→75 및 일반 DM 감광 없음, Android 조건부 발신자 구현의 호스트 시험을 확인했다. **그 뒤 별도 Android 코어 개편이 진행돼 메인 최종 통합 검사가 실패했다. 현재 checkout 전체 완료·빌드 통과가 아니다.** 통과 산출물과 현재 소스, iOS 발신자 미지원과 Android 실기기 미검증을 [최종 통합 보고서](reports/implementation-2026-10-26/FINAL_REPORT.md)에 구분했다. 기존 제출물·공개 배포는 변경하지 않았다. 아래는 날짜가 명시된 이전 기록이다.

### MVP2 발신자 선택 — 조건부 개발 구현, 코어 통합 대기

Android 11 이상에서는 **릴스 알림 적용 범위**에서 모든 발신자/선택한 한 사람만을 고를 수 있다. 새로운 검증된 릴스 알림에 공개 MessagingStyle의 명시적 비그룹·단일 `Person.key`가 있을 때만 동의 후 선택·변경할 수 있다. 선택 모드의 미상·누락·그룹·다른 식별값·이름 변경은 감광하지 않는다. 선택 삭제만으로 모든 발신자로 전환하지 않으며 복구 전 설정 변경·초기화도 차단한다. 동의한 이름·HMAC만 로컬 저장한다.

`Person.key`는 Instagram 계정 인증 ID가 아니다. 실제 Instagram 필드 제공은 기기 검증 전 미확인이며 적합한 알림이 없으면 선택 기능이 이용 불가다. **iOS는 제목·부제·메시지에서 고유 계정을 구별할 수 없어 선택 기능을 제공하지 않는다.** 홈·설정·연결에 모든 발신자 범위와 비지원 이유를 표시한다. [구현·검증 범위](reports/sender-mvp2-2026-10-26.md).

## 멀티 앱 감광 — 2026-10-26

1차 범위를 Instagram 릴스 알림에서 **사용자가 직접 고른 앱 집합**으로 넓혔다. 앱 버전은 1.1.0(iOS 4 / Android 6), 설정·상태 스키마는 2다.

- Android는 설치된 런처 앱 목록에서 여러 앱을 고른다. 앱을 열면 감광하고, 나가면 복구한다.
- 알림 감광은 대상 앱의 알림이 도착하면 시작하고, **상단 배너가 자동으로 사라지는 시간**(`bannerVisibleMs`, 기본 7초, 1–8초 조정) 뒤 복구한다. Android는 알림이 먼저 제거되면 그때 즉시 복구한다. 알림을 누르면 앱 이탈까지 유지한다.
- Instagram은 기존 릴스 알림/45초/클릭 프리셋을 그대로 유지한다. 필요하면 일반 진입/알림 모드로 바꿀 수 있다.
- 일반 대상은 알림 본문을 읽지 않는다(패키지·키·세대만). 문구 분류와 보낸 사람 선택은 Instagram 프리셋에만 적용한다.
- iOS는 설치 앱 열거 API가 없고 앱별 자동화를 대신 만들 수 없다. `catalog/apps.json`(App Store KR/US 차트에서 생성)에서 고르고, 앱마다 열림/닫힘(필요하면 알림) 자동화를 단축어 앱에서 한 번씩 연결한다. 앱은 대상별 실행 증거를 확인해 준다. 알림 소멸은 감지할 수 없어 배너 시간으로 근사한다.
- 카탈로그: `python3 tools/build_app_catalog.py --country kr,us`가 `catalog/apps.json`과 iOS 번들 리소스를 갱신한다. 2026-10-26 기준 199개(SNS·메신저·소개팅).

검증(2026-10-26): 공유 시나리오 **136개**가 Swift·Kotlin에서 모두 통과했고 정규 트레이스가 바이트 단위로 일치했다(시드 이력 10,000개 포함). 카탈로그는 UNIT **71 PASS**, INTEGRATION 24·DEVICE 19는 NOT_RUN이다. Android 실제 앱 진입/알림/배너 폴링과 iPhone 앱별 자동화·배너 시간은 기기 게이트로 남아 있다. 상세: [`reports/implementation-2026-10-26/`](reports/implementation-2026-10-26/FINAL_REPORT.md).

## 이전 실사용 체크포인트 — 2026-10-13

**iPhone 기본 실사용 흐름 성공.** iPhone 12 Pro에서 제출 빌드 2 아카이브의 개발용 재서명 앱으로 실제 한국어 릴스 알림 → Instagram 진입 → **25%→15%→이탈 후25% 복원**을 확인했다. 사용자 요청에 따른 추가 재시험도 성공했다. 제어센터를 열어도 이탈로 처리돼 복원되는 제한은 유지한다. 저녁 추가 검사에서는 iPhone95→15→95% 두 차례와 **Galaxy 빌드4(1.0.1)의 실제 알림 탭→약47→15→47%/자동 밝기 복원**을 확인했다. Galaxy의 분리된 제목/본문 등록 오류와 과거 잠금 재실행 오류를 수정했다. 일반 DM은 양쪽 모두 감광하지 않았다. [양쪽 실기기 결과와 한계](reports/dual-device-2026-10-13/README.md). 다른 OEM과 스토어 경유 설치는 미검증이다. **23:24에 빌드4를 Google Play 내부 테스트에 게시했고 ‘내부 테스터에게 제공됨’을 확인했다.** [배포 기록·참여 링크](release/android-internal-build4.md). 공개 출시는 아니다.

최신 상태는 [`release/STATUS.md`](release/STATUS.md), 추가 재시험은 [`reports/iphone-use-2026-10-13/recheck-1611/README.md`](reports/iphone-use-2026-10-13/recheck-1611/README.md)를 따른다. 아래 수치에는 날짜별 과거 검증도 포함된다.

Git에는 소스·테스트·설정·배포 자산·보고서 문서를 보존한다. 서명키, 빌드 산출물, 원본 기기/브라우저 기록과 캡처는 `.gitignore`로 제외하고 로컬에 유지한다. 문서가 참조하는 원본 증거가 clone에 모두 포함되는 것은 아니다. 내부 패키지/프로젝트 이름 `ReelDim`은 유지한다.

Instagram 릴스 공유 알림 뒤 Instagram에 들어가면 화면 밝기를 15%로 낮추고, Instagram을 나가면 원래대로 되돌리는 개인용 유틸리티. iOS·Android 명세, 두 플랫폼 구현, 검증 도구를 담는다.

기준일 2026-10-08, 개정 2026-10-09 (v1.0.1). 확정값: **기능 ON / 목표 밝기 15% / iPhone 후보 유효시간 45초 / Instagram 이탈 시 복구**.

## 출시 순서

2026-10-12 결정: **1차 MVP는 릴스 알림 뒤 Instagram 진입 시 밝기 감소 → 이탈 시 복귀**다. 보낸 사람 지정은 제외한다. 1차의 필수 동작·안전성 확인 후 App Store와 Google Play 심사를 제출하고, 심사 대기 중 **2차 MVP인 사람 지정**을 개발한다. 2026-10-12 마지막 확인에서 iOS 빌드 2는 심사 대기, Android 빌드 2는 비공개 Alpha 검토 중이었다. 승인·공개 출시는 확인되지 않았다. 후속 항목은 [`RELEASE_PLAN.md`](RELEASE_PLAN.md)에 정리했다.

## iPhone 설치

앱의 **설정 이어하기** 또는 **밝기·연결 설정 → 단축어 연결 확인**에서 **공통 앱 열기/나가기 1개 + 공통 알림 종료 1개 + 알림을 켠 앱마다 알림 1개**를 가져온다. 3앱이면 5개다. 동작 블록을 직접 만들지 않는다. iOS의 추가 승인, 각 자동화 ON, 최초 권한 동의는 필요하다. 마지막 단계에서 **밝기 미리 보기 → 어둡게 해보기**로 한 번 확인하고, **실제 알림·앱 전환으로 감광·복구**를 확인한다. 미리 보기는 약 3초간 낮췄다가 되돌리며, 일반 앱 실행 시 자동으로 시작하지 않는다. 자세한 절차는 [`shortcuts/README.md`](shortcuts/README.md). 여러 앱 설치는 [앱별 자동화 안내](shortcuts/MULTI_TARGET.md)를 따른다.

**iOS 제한:** 배너가 사라지는 순간은 앱에 알려지지 않아 설정한 배너 시간(1–8초, 기본 7초)으로 근사한다. 고른 앱의 알림이면 문구를 구분하지 않는다. 예전 Instagram 릴스 프리셋을 계속 쓰는 경우에만 45초 후보 규칙이 적용되며, 새 iOS 설정 화면은 일반 알림/앱 열기 방식을 쓴다.

## 구성

| 경로 | 내용 |
|---|---|
| `01_functional_spec.md` | 기능명세. FR-01~FR-24, 상태 모델, 플랫폼별 명세, 변경 내역(§12), 구조 검증(§14) |
| `02_state_machine_test_spec.md` | 114개 테스트의 사전조건·입력·기대값과 각 케이스의 실행 상태 |
| `03_default_config.json` | 확정값과 설계값. 실제 휴대전화 설정을 바꾸는 파일이 아님 |
| `04_test_case_catalog.json` | 114개 케이스의 기계 판독용 카탈로그와 실행 증거 |
| `05_structure_validation.json` | 문서·JSON 구조 검사 결과. 기능 결과가 아님 |
| `contracts/` | 두 구현이 따르는 도메인 계약 v2, 공유 시나리오 136개와 형식 |
| `catalog/` | iOS 대상 카탈로그(App Store KR/US 차트 + 검수 시드) |
| `fixtures/` | 분류기 입력과 합성 문구 템플릿(모두 `verified=false`) |
| `ios/ReelDimCore/` | Swift 패키지: 리듀서·분류기, SQLite 엔진, 시뮬레이터·퍼저, `reeldim-replay` |
| `ios/App/` | SwiftUI 앱과 App Intents (`xcodegen generate`로 프로젝트 생성). UI는 17개 언어(String Catalog) |
| `android/` | Kotlin 코어(JVM)와 Compose 앱, 알림 리스너·전경 감시·밝기 어댑터. UI는 17개 언어(문자열 리소스) |
| `shortcuts/README.md` | 완성 자동화 A/B/C 설치·서명 생성·실기기 확인 범위 |
| `reports/qa-live-2026-10-11/README.md` | 실제 릴스/일반 DM·알림 삭제 시험과 설치기 회귀 검사 |
| `reports/ux-2026-10-12/README.md` | 밝기 반복 변경 조사, 사전 확인·화면 개선과 실제 밝기를 쓰지 않는 후속 검사 |
| `tools/` | 명세 검사·검증 보고서 생성, Swift·Kotlin 재생 비교 |
| `reports/verification_report.md` | 마지막 실행의 검증 보고서 |
| `reports/implementation_review_2026-10-11.md` | 결함 재현·수정 내역, 빌드 결과, 남은 출시 차단 항목 |

## 중요한 구현 계약

알림이 도착하기만 해서는 밝기/자동 밝기 모드를 바꾸지 않는다. 45초는 iPhone 진입 판정 기간이며 밝기 유지·복구 타이머가 아니다. 현재 밝기가 이미 15% 이하이면 올리지 않는다. 원래 밝기는 실제 쓰기 직전에 한 번만 저장하고, 저장이 커밋된 뒤에만 쓴다. 결과는 쓴 뒤 다시 읽은 값으로만 판정한다. 사용자의 관측된 외부 변경은 존중하며 복구 원장을 먼저 삭제하지 않는다.

Android는 식별된 알림이 REASON_CLICK으로 제거되는 경우와 Instagram 전경을 연결한다. iOS는 최근 후보와 앱 열림을 연결하는 추정형으로, 앱 아이콘/다른 DM 진입과 실제 릴스 알림 탭을 직접 구별하지 않는다.

멀티 앱 대상에서 Android는 `UsageStatsManager`로 앱 전경을 관측한다. 기능 ON·대상 있음·READY일 때 1초(세션 중 250ms) 간격이며 화면이 꺼지면 폴링하지 않는다. iOS는 앱별 단축어 자동화가 유일한 진입/이탈 경로다. 알림 감광 세션은 배너 시간 또는 알림 제거로 반드시 끝나며, 다른 대상으로 바로 전환하면 기존 세션을 먼저 복구한다.

## 검증 상태

`python3 tools/spec_check.py --run`이 Swift·Kotlin 코어/엔진과 검증 도구 시험을 실행하고 카탈로그를 갱신한다(Android 빌드에는 JDK 17 이상이 필요하다). 기기 계측 시험은 별도 명령이며 보고서는 기존 결과 파일의 출처를 표시한다. 최신 자동 검증: **2026-10-26**. 실패한 실행기·건너뛴 테스트·이전 Kotlin 결과·빈 재생 출력은 PASS 증거로 인정하지 않는다.

| 범위 | 결과 |
|---|---|
| 문서·카탈로그 구조 | 통과 |
| UNIT 71개 | 71개 PASS. Swift와 Kotlin 각각 공유 시나리오 136개 통과 |
| 교차 플랫폼 재생 | 시나리오 136개와 시드 이력 10,000개(리듀서 506,574단계)의 정규 트레이스가 두 구현에서 일치. 불변식 INV-01~12 위반 0 |
| SQLite 엔진(Swift) | 2026-10-31: `swift test` **62 engine tests + 26 core/sim tests** 통과. claim-only 비커밋, 다음 읽기 commit/no-effect/recovery, claim timeout 비복구, restore claim 확인, 기존 28개 엔진 동작 포함 |
| Android 에뮬레이터(Android 16) | 실제 `Settings.System`으로 감광·복구, 자동 밝기 동의 유무, 사용자 변경 유지, 권한 회수 후 복구 필요, 재시작 후 복구에 더해 스냅샷 저장 실패·진단 저장 실패·수동 테스트 원장 보호 — 13개 통과(2026-10-11 재실행). Instagram 이벤트는 주입 |
| 검증 도구(Python) | 2026-10-31: `python3 -m unittest discover -s tools -p 'test_*.py'` **71개 통과**. 17개 로케일 금지 주장 센서, 전역 A/C 템플릿, B 트리거 축소, build_global 테스트 포함 |
| iPhone 12 Pro 반복 시험(iOS 27.0.1) | 2026-10-12 사용자 승인 후 **단일 실행 31/31 통과**, 실패·건너뜀 0(`installer-final-3.xcresult`). 이는 후속 UX 변경 전 결과다. 2026-10-31에는 1.1.0(10) 설치·전역 A 199개 트리거·B/C 수동 실행·삭제·재설치를 확인했고, 실제 배너·5연속·20앱 설치는 NOT_RUN이다. 두 결과를 합산하지 않는다 |
| 실제 Instagram/Shortcuts (레거시 릴스 프리셋) | 새 한국어 릴스 알림 → 1.168초 후 진입 → **15% → 홈 이탈 → 기준 30% 복구**, 양쪽 원장 COMMITTED. 이미 앱 안에서 수신/시험한 일반 DM은 30% 유지. 숨김·삭제 뒤 18초 내 직접 진입은 15% 적용되는 제한 재현 |
| INTEGRATION 22개 / DEVICE 19개 | **NOT_RUN.** 도메인 재생·에뮬레이터·iPhone 부분 증거가 있어도 전체 절차를 실행하지 않은 항목은 통과로 세지 않는다 |

iPhone에서는 실제 한국어 문구 `릴스를 보냈습니다`, 0–1 밝기 전달, 관찰한 구간의 백그라운드 App Intent 실행을 확인했다. 영어·모든 알림 변형·잠금·실제 재부팅과 Galaxy 실기기는 미검증이다. iPhone의 확인 문구를 Android의 검증된 분류기로 자동 승격하지 않는다. Android는 사용자가 실제 알림으로 문구를 등록해야 한다. 두 OS가 알림 탭을 같은 정확도로 판별한다고 결론 내리지 않는다.

**출시 완료 상태는 아니다.** 최신 빌드의 실제 iPhone 재부팅·잠금·장기 종료·경합 등 전체 안전성 목록과 위 Galaxy 외 Android/OEM 동작은 미검증이다. UX 변경 뒤 전체 기기 검사를 재실행한 것은 아니지만 빌드 2의 기본 실사용 흐름은 위 체크포인트에서 새로 확인했다. 최신 실기기 근거는 [`reports/iphone-use-2026-10-13/README.md`](reports/iphone-use-2026-10-13/README.md), 이전 실제 알림 시험은 `reports/qa-live-2026-10-11/README.md`, 설치기 변경 전 시험은 `reports/iphone12_review_2026-10-11.md`를 따른다. 누락된 설치 자산으로 인한 실패와 그 수정, UI Runner 승인 실패도 원본 결과에 보존했다.

## 실행

```sh
# 명세 검사만
python3 tools/spec_check.py
# Swift 코어·엔진 테스트, 재생 도구
swift test --package-path ios/ReelDimCore
swift run --package-path ios/ReelDimCore reeldim-replay scenarios contracts/scenarios
# Kotlin 코어 테스트, Android 앱
(cd android && ./gradlew --no-daemon :core:test :app:assembleDebug :app:lintDebug)
# 연결된 에뮬레이터·기기에서 Android 계측 테스트
(cd android && ./gradlew --no-daemon :app:connectedDebugAndroidTest)
# iOS 앱
(cd ios/App && xcodegen generate && xcodebuild -scheme ReelDim -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build)
# 검증 도구 자체의 회귀 테스트
python3 -m unittest -v tools.test_spec_check tools.test_compare_replay tools.test_generate_shortcuts
```

macOS에서 Homebrew JDK가 설치돼 있어도 기본 Java를 찾지 못하면, 실행 전에 해당 설치 경로를 지정한다. 이 환경의 검증에는 `export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`을 사용했다.
