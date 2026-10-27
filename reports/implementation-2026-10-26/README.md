# 명세 대조·구현 및 검증 — 2026-10-26

> **현재 통합은 병행 소스 변경으로 차단됐다.** 새 iPhone1.1.0(4)의 실제75→15→75/일반 DM 음성, Android 발신자 조건부 구현의 호스트 통과는 확보했으나 그 뒤 다른 코어 개편이 진행돼 메인 최신 통합 검사가 실패했다. 아래는 단계별 이력이며 현재 전체 PASS를 뜻하지 않는다. [최종 통합 결과·남은 결정](FINAL_REPORT.md)을 우선한다. 기존10월11~13일 결과는 이번 결과로 재사용하지 않는다.

> **멀티 앱 확장(2026-10-26):** 사용자가 고른 앱 집합에 대한 진입/알림 감광 구현과 호스트 검증은 [`../multiapp-2026-10-26.md`](../multiapp-2026-10-26.md)에 정리했다. 실제 기기 게이트와 iOS 자동화 한계도 그 문서를 따른다.

## 범위와 출발점

- 기준: `01_functional_spec.md` v1.0.1의 FR-01~18, `contracts/domain_contract.md`, `02_state_machine_test_spec.md`, `04_test_case_catalog.json`, 현재 소스와 출시 기록.
- 작업 전 Git은 `main` / `6e3803b`, 추적 파일 수정 없음이었다.
- 기본 감광·복구, iOS A/B/C 가져오기, 명시적 밝기 미리 보기, 설정, 수동 복구/현재값 유지, 로컬 원장은 이미 구현되어 있었다. 카탈로그의 NOT_RUN은 미구현과 동의어가 아니다.
- 발신자 지정은 원래 기능명세 §1.2의 제외 범위였으나, 사용자 후속 요청으로 별도 2차 MVP 구현을 시작했다. Pi `gpt-6.1-sol / max` 대화형 작업자를 기존 checkout에 열었다. 신뢰할 수 있는 발신자 전달 경로 없이 선택 UI만 붙이지 않는다. [현재 발신자 조사·구현 보고서](../sender-mvp2-2026-10-26.md).
- 기존 스토어 제출물·서명키·계정·자동화 설정·사용자 데이터는 변경하거나 삭제하지 않는다. 공개 배포/심사 상태는 이번에 확인하지 않았다.

## 1~10 점검 영역

| 영역 | 연결된 명세 | 점검 내용 |
|---|---|---|
| 1. 설정·준비 상태 | FR-02,03,05,13 | ON 의도/준비 상태 구분, 목표·45초, 지원/저하/미완료 표시 |
| 2. 후보·분류 | FR-01,04,12 | 알림만으로 쓰기 없음, 언어·요약·세대·만료·늦은 알림 |
| 3. 진입·명령 검증 | FR-06,07,17 | 최신 관측, 원장 선저장, 토큰 1회 검증, 기준값 불변 |
| 4. 밝기 OS 어댑터 | FR-02,09,16 | 이미 낮으면 쓰기 없음, 비정상 관측 거부, 쓰기 후 되읽기 |
| 5. 이탈·복구 | FR-08,09,10 | 외부 변경 유지, 필드별 소유권, 결과 불명 원장 보존 |
| 6. 사용자 제어 | FR-11,18 | OFF 뒤 정리, 명시적 미리 보기, Restore/Keep, 복구 전 초기화 금지 |
| 7. 저장·기기 식별 | FR-06,12,15 | DB 오류 차단, 설치별 증거, 부팅 구간, 외부 설치 원장 폐기 |
| 8. 생명주기·권한 | FR-10,12,13,17 | 종료·재진입, 권한/리스너/전경 실패, 오래된 완료 콜백 |
| 9. 개인정보·화면 | FR-05,13,14,16 | 익명 기록 보존 한도, 준비 상태, 오류 복구 안내, 접근성·다국어 |
| 10. 검증·출시 구분 | FR-16 및 G0~G5 | 재현→수정→회귀 검사, 재생 패리티, 실제 기기와 모의 시험 분리 |

## iOS 앱 화면에서 재현한 결함 및 수정

`ios/App/DeviceTests/AppModelBehaviorTests.swift`에 먼저 회귀 시험을 추가했다. 수정 전 실행 로그 `model-before.log`에서 새 시험 4개가 실제 실패했다(잘못된 값별 assertion 포함 총 10개 assertion 실패). 해당 실행은 호스트 240초 제한으로 최종 xcresult 정리가 중단되었으므로 완전한 실행기 결과로 사용하지 않고 재현 로그로만 보존한다.

- 자동 세션의 수동 복구가 실제로 실패해도 오류 안내가 없었다. 복구가 미확인 상태로 남으면 저장값과 선택 안내를 유지하고 오류를 표시한다.
- 화면 밝기 읽기 실패 때 옛 수치를 현재값처럼 보여주거나 NaN/Infinity/범위 밖 수치를 UI에 전달했다. 유효한 0~1 값만 표시하고 읽을 수 없으면 현재값 행을 생략한다. 잘못된 수치의 정수 변환 충돌도 막는다.
- 중단된 미리 보기에서 ‘지금 밝기 유지’를 선택하거나 복구에 성공한 뒤 이전 실패 안내가 남았다. 명시적 사용자 결정/성공 후 오래된 오류·성공 문구를 정리한다.
- NEEDS_SETUP/DEGRADED/UNSUPPORTED가 모두 최초 연결 문구로 표시되었다. 상태별 제목과 독립된 준비 상태 행을 연결했다. ON 스위치와 준비 상태는 별개다.
- 같은 밀리초에 생성되는 여러 진단 항목을 시간 하나로 식별하던 기록 목록의 중복 ID를 제거했다.
- 저장소가 차단되거나 복구/미리 보기가 진행 중이면 실행할 수 없는 설치·복구·미리 보기 버튼도 비활성화한다.
- 복구가 실패한 초기화 요청에는 다음 조치를 안내하며 설정·기준값을 보존한다.

수정 직후 `model-after.xcresult`는 iPhone 12 Pro **시뮬레이터**의 모델 시험 15/15 PASS, 실행기 exit 0이었다. 이후 추가한 초기화 회귀 시험과 UI·큰 글자·RTL 검사는 별도 실행 결과로 기록한다. 물리 밝기/실제 Instagram 증거가 아니다.

## 작업자 → 메인 보고 체계

사용자 요청에 따라 단순한 작업자 터미널의 최종 답변을 전체 완료로 취급하지 않는다. 메인 전용 Orca coordinator inbox `run_a17622e524db`를 만들었고, 완료/idle이 확인된 기존 대화형 TUI만 재사용한다. 각 작업자는 Task/Dispatch가 포함된 지시를 받은 뒤 변경 파일·보고서·시험 종료 코드·남은 차단을 `worker_done`으로 coordinator에게 보고한다. 메인은 보고 내용을 실제 파일/시험 결과와 대조하고 후속 연동/검증을 수행한 뒤 수신을 확인한다. 작업 중인 세션에 끼어들거나 중단시키지 않는다. 정산된 작업자는 재사용 계획이 없으면 즉시 release하여 PTY 종료를 확인한다.

- Swift 최종 Task `task_4e65942451f5` / Dispatch `ctx_f5db35a9be2d`: `worker_done`의 `outcome=succeeded`를 수신했다. 저장된 설정 검증·동시 진단 조회 수정과 37개 엔진 시험 exit 0을 보고받고 실제 diff/회귀 시험 소스/보고서를 대조한 뒤 ACK했다. 외부 소유 터미널이므로 worker-release 뒤 메인이 자신이 생성한 PTY를 직접 닫아 `ptyKilled=true`, 관련 PID 부재를 확인했다. 보고서의 iOS 앱 연동 미완료 문구는 메인이 연결한 현재 상태로 보완했다.
- Android 후속 Task `task_31012f6537da` / Dispatch `ctx_4c0458fdda34`: `worker_done`을 수신하고 환경 증거·저장소·권한·원장 수정 및 시험 결과를 대조·ACK했다. 작업자와 coordinator 소유 터미널을 닫아 `ptyKilled=true` 및 PID 종료를 확인했다. 이후 메인이 초기화/identity/전면 복귀/알림 토큰 오류를 보완했다([후속 점검](MAIN_FOLLOWUPS.md)).
- sender MVP2는 새 Run `run_2bc330a4af6d`, Task `task_316a2adb3c51` / Dispatch `ctx_e6574860a364`로 감독한다. 초기 조사 동안 source gate를 유지했고 baseline 검증·보존 후 `BASELINE_READY.json`으로 소유권을 넘겼다. 메인은 해당 소스를 병행 편집하지 않고 완료 보고를 직접 회수·검토한다.

## 자동 검증 기록

- Python 검증 도구: `python3 -m unittest -v tools.test_spec_check tools.test_compare_replay tools.test_generate_shortcuts tools.test_store_copy` — 36/36 PASS.
- 명세 구조: `python3 tools/spec_check.py` — STRUCTURE PASS.
- iOS 앱에 OS 빌드·앱 버전/빌드·어댑터/단축어 버전으로 구성한 환경 서명을 연결했다. Instagram 버전은 iOS에서 읽을 수 없으므로 포함하지 않는다. 사용자 언어에 따라 서명이 달라지지 않도록 숫자 OS 버전과 공개 `kern.osversion` 값을 사용한다.
- 개발 소스의 iOS 버전은 **1.0.1 (3)**으로 분리했다. 기존 제출된 1.0.0 (2) 바이너리는 건드리지 않았다.
- `ios-unsigned-build.xcresult`: `generic/platform=iOS` / `CODE_SIGNING_ALLOWED=NO`의 build-for-testing **exit 0**. 새 소스의 iOS 대상 컴파일 증거일 뿐 서명·설치·실기기 시험 증거가 아니다.
- 첫 UI/모델 배치 `ui-and-model.xcresult`: **20 PASS / 2 FAIL / 0 SKIP**, 실행기 exit 65. 실패를 보존했다. 큰 글자에서는 SwiftUI List의 화면 밖 행이 아직 생성되지 않는데 존재를 먼저 기다리던 시험과, 결합된 접근성 준비 상태를 별도 StaticText로 찾던 시험이었다. 실제 아랍어 XXXL 홈 캡처에서 큰 글자·RTL 표시와 화면 밖 설정 위치를 확인한 뒤, 스크롤로 행을 드러내고 결합된 label/value를 읽도록 시험을 수정했다. `ui-final.xcresult`에서 재검증하며 첫 실패를 성공 수치에 섞지 않는다.
- 두 번째/최종 UI 배치 `ui-final.xcresult`: 모델은 새 환경 메타데이터 검사를 포함해 **17/17 PASS**. 첫 UI 케이스에서 **`Failed to get matching snapshots: Timed out while evaluating UI query`**가 발생했고 앱 idle 및 FontServices 연결 중단도 관측됐다. 원인은 확정하지 않았다. 해당 케이스 실패 뒤 더 진행되지 않아 자신이 시작한 실행기를 SIGINT로 종료했다(exit **75**). 결과 번들의 집계는 **17 PASS / 1 FAIL / 0 SKIP**, 나머지 선택 UI 5개는 실행 완료 증거가 없다. 수정한 UI 시험 전체나 큰 글자/RTL 5개 언어가 통과했다고 주장하지 않는다. 이후 시험용 시뮬레이터를 shutdown/delete하고 booted simulator 없음과 해당 시험 프로세스 종료를 확인했다. 실제 12 Pro나 다른 기기에는 영향이 없다.
- 시뮬레이터 서비스/디스크 자원을 정리한 뒤 새 소유 시뮬레이터에서 누락된 UI 검사만 **한 번** 복구 시도했다(`ui-recovery.xcresult`). 자동 재시도 옵션 없이 케이스별 240초/최대 300초 한도를 설정했다. 첫 케이스가 앱 시작·자동화 세션·navigation 뒤 idle 대기에서 **4분 실행 한도를 초과**했다. 루트 원인은 확정하지 않았다. 이 복구 시도도 통과 증거가 아니며 실행기를 종료(exit 75)하고 새 시뮬레이터도 shutdown/delete했다. 더 이상 반복하지 않는다. 두 시도 모두 물리 기기가 아닌 iOS 27.0 시뮬레이터다.
- `ios-current-build.xcresult`: 최종 Swift 원장 수정과 앱 환경 서명 연결을 포함한 `generic/platform=iOS` build-for-testing **exit 0**, 새 경고 없음. OS 빌드 C 문자열 디코딩은 별도 Swift assert 자기 검사로 null 종료 전 값만 사용함을 확인했다.
- **sender 변경 전 최종 baseline:** `android-current.log`에서 core22 + app14 JVM PASS(실패/건너뜀0), lint0오류/15경고, 계측 컴파일·debug 조립 exit0. 계측은 실행하지 않았다. Android1.0.1(5) APK와 SHA-256은 [후속 점검](MAIN_FOLLOWUPS.md)에 기록했다.
- `baseline-spec.log`: `python3 tools/spec_check.py --run` exit0, Swift·Kotlin 정규 재생122시나리오/10,000이력/506,574단계 일치, 불변식 위반0. UNIT57 PASS / INTEGRATION22·DEVICE19 NOT_RUN. 도구가 함께 표시하는 과거 기기 결과는 이번 재실행이 아니다.
- `ios-baseline-final.xcresult`: 최신 reducer를 포함한 unsigned generic-iOS build-for-testing exit0. 서명·설치·실기기 시험은 별도다. 소스 snapshot을 `BASELINE_READY.json`의 해시로 보존한 뒤 sender 작업자에게 넘겼다.

## 실기기 연결 — 초기 실패 보존, 현재 제어 복구

- 허용 대상은 **iPhone 12 Pro / iOS 27.0.1**뿐이다. iPhone 16 Pro는 조작·설치·테스트하지 않는다.
- 최초 조회에서는 기기가 unavailable이었다. 재조회에서 페어링된 12 Pro의 **localNetwork 연결**을 확인했다. USB만이 가능한 연결이라고 단정하지 않는다.
- 기존 PUA 설정/서명 빌드를 재사용해 시작했다. 첫 job `0375d3960c1649ea84efe9597adbe78c`는 대상 미발견으로 종료, 이후 job `e424285160be404899c8a2d1175015e7`는 실제 Runner의 **Timed out while enabling automation mode**로 실패했다. 단순 관찰 wait 만료와 구분한다.
- 기본 USB forward도 해당 기기를 찾지 못했다. 과거 무선 터널 중계로 성공한 이력이 있지만, 이번에는 UI 자동화 초기화 자체가 실패해 제어 READY를 얻지 못했다.
- 초기 실패 뒤 사용자에게 UI 자동화 활성화/잠금 해제를 요청했다. 이후 사용자가 Aside↔12Pro 실험을 명시적으로 요청했고, sender 작업자가 기존 build를 재사용하여 시작했다(job `3acff4b37cfc444b89bf9bbad5492438`). 현재 페어링된 네트워크 endpoint와 local-only relay를 통해 **PUA READY=true**를 보고했다. 새로운 기기나 다른 브라우저로 우회하지 않았다.
- 제어를 독점한 작업자가 Aside의 사용자 소유 계정에서 12Pro 수신 계정으로 최소 릴스1개를 보내 실제 후보c47 기록을 관측했다. 이 관측은 **기존 설치 앱** 결과이며 최신 개발 앱의 감광·복구나 특정 발신자 판별 성공으로 세지 않는다. 메인은 원본 증거와 최종 보고를 회수해 대조한다.
- 이후 새 개발1.1.0(4)를 데이터 유지 설치하고 실제 릴스c48→s49/o50 COMMITTED7500→1500→o51 COMMITTED1500→7500 및 실제 일반 DM의 새 후보/감광 없음까지 확인했다. 메인이 복사된 DB/설치 receipt/모델 xcresult를 대조했다. Home 명령 뒤 C 복구는 확인했지만 deferred tree만으로 정확한 Home 목적지까지 검증했다고 하지 않는다.
- 특정 발신자 식별은 iOS 공개 경로에서 **미지원**이며 Android는 조건부 구현/호스트 시험만 확보했다. 잠금·재부팅 전체 절차는 미완료다. 그 후 별도 Android 코어 개편으로 최신 메인 검증이 실패했으므로 과거 통과 APK/부분 실기기 증거를 현재 checkout 전체 PASS로 사용하지 않는다. [최종 보고서](FINAL_REPORT.md).

## 원본 및 정리

실행 로그·xcresult는 이 폴더의 Git 제외 로컬 파일로 보존한다. 테스트용 시뮬레이터와 자신이 시작한 테스트 프로세스/검토 터미널은 검증 종료 후 종료한다. 사용자나 다른 작업의 기기·세션·프로세스에는 손대지 않는다.
