# 독립 C 대기 + 알림 날짜 하이브리드 검증

2026-11-05 · iPhone 12 Pro / iOS 27.2 · MolReel 1.1.0(10) 개발 빌드

## 결론

**1차 수정을 넘어서 실제 개선을 구현했다. 완전 해결이라고 부르지는 않는다.**

- B는 기다리지 않는다. **별도 C만 최신 알림 마감까지 기다린 뒤 현재 밝기를 새로 읽는다.** 실제로 C 대기 중 새 B가 실행됐다.
- B에 알림 트리거의 `Date`를 전달했다. 다만 날짜 보정만 쓰면 6초 경계에서 **0.484초 깜빡임**이 재발했다. 최종 C에는 **1초 유예**를 더해, 이미 도착한 푸시가 B에 전달될 시간을 준다. 재시험 K는 중간 밝아짐 없이 마지막 push→복구 **7.800초**, 단일 L은 **7.837초**였다. 정확한 7초보다 경합 완화를 택했으며 상한·p95가 아니다.
- 최종 5연속 M은 **push 5 → B 5**, 중간 밝아짐 없이 한 번만 복구했다. 다만 대기 뒤 밝기 읽기까지 약 1.15초 지연되어 마지막 push→복구 **9.031초**였다. 이전의 더 긴 5연속 G는 C의 12초 예산 후 예약 fallback으로 **9.719초**에 복구했다. 부하 시 지연은 여전히 남는다.
- 빠른 2연속에서는 **push 2 → B 1**, `VCVoiceShortcutsErrorDomain Code=6008`을 다시 관측했다. 앱에 전달되지 않은 알림의 마감은 연장할 수 없다.
- 백그라운드 UIKit setter는 **실제 밝기 변경 증거가 없어 채택하지 않았다.** 테스트 PASS를 밝기 쓰기 성공으로 읽지 않는다.

## 1. 바로잡은 가정

| 이전 가정/제안 | 확인 및 처리 |
|---|---|
| C가 기다려도 무조건 B가 막힌다 | 현재는 다른 워크플로다. 20:12:44 C 대기, 20:12:47 B 실행을 실기로 확인했다. 예전 같은 워크플로/두 앱 트리거의 직렬화와 구분한다. |
| `foregroundActive` 헬퍼 필터가 Apple의 금지 조건이다 | 코드 자체의 필터였다. 이를 제거하면 성공한다는 뜻은 아니며, 별도 네이티브 setter 실험은 부정 결과였다. |
| 기존 감광 로그가 UIKit 쓰기 성공 증거다 | 실제 주체는 Shortcuts 내장 Set Brightness였다. 혼동을 연구 보고서에도 정정했다. |
| C의 현재 밝기 읽기를 없애거나 대기 앞으로 옮기자 | 거절. 대기 중 사용자 변경을 덮어쓸 수 있다. **대기 후 읽기 + 최종 마감 재검증**을 유지한다. |
| `timeout=1`은 공식 1초 정책이다 | 단위·정책은 공개되지 않았다. 이 보고서는 관측된 rate limit만 주장한다. |

1차 깜빡임 재현과 8.072→1.089초 B 지연 개선은 [이전 보고서](../burst-latency-12pro-2026-11-05/REPORT.ko.md)의 결과다. 이번 결과와 성공률을 합산하지 않는다.

## 2. 구현

```text
B: 현재 밝기 → 알림 Date와 함께 BeginBrightness → 필요한 쓰기/settle → 즉시 반환
                 ├─ 새 C 실행 증거 있음: +1초 조기 깨움, 최신 마감+1.5초 fallback
                 └─ 구형 C: 기존 최신 마감 알림
C: 최신 원장 마감+1초 유예 추적(100ms 이하 간격, 전체 최장 12초)
   → 준비됐을 때만 현재 밝기 새로 읽기
   → 최신 마감/원장 검증 → 필요한 복구/settle
```

- 새 C를 실제 실행한 `BANNER_WAIT_V1` 증거가 없으면 조기 깨움을 켜지 않는다. 구형 C 설치자는 기존 예약 경로를 유지한다.
- waiter는 lease·저널·밝기를 변경하지 않는다. 취소/반환 시 소유 가드를 해제한다.
- 새 B 도착 시 deadline을 원장에서 다시 읽는다. 최종 C 처리도 deadline 전이면 쓰지 않고 재예약한다.
- 1초 유예는 **관측된 경계 경합을 줄이는 휴리스틱**이다. OS가 더 오래 지연한 B나 최종 읽기/쓰기 사이의 경합까지 없애지 않는다. 기본 배너 7초에 유예가 추가되므로 명목 목표는 알림 Date+8초다.
- 조기 깨움 알림에 ‘이미 복구했다’는 성공 문구를 쓰지 않고 기존 공통 C 이름을 사용한다.
- 완료된 window가 없으면 pending/delivered 조기 깨움·fallback을 정리한다.
- 기본 밝기·7초 설정, 기존 원장·사용자 설정은 유지한다. 초기화·삭제·재설치는 하지 않았다.
- `--app`으로 일부 B만 재생성할 때 전역 A의 대상 목록까지 줄어들던 생성기 문제도 고쳤다. 전역 A는 항상 전체 카탈로그로 만든다.

핵심 파일:
- `ios/App/ReelDim/Intents/AutomationIntents.swift`
- `ios/App/ReelDim/UI/TargetsView.swift`
- `tools/generate_target_shortcuts.py`
- `tools/test_generate_target_shortcuts.py`
- `ios/App/DeviceTests/DeviceBrightnessTests.swift`
- `ios/App/DeviceTests/LiveBackgroundBrightnessProbeTests.swift`

## 3. 날짜 변수: 추측 형식은 폐기

처음 시도한 `WFTextTokenAttachment/ExtensionInput/PropertyName=date`는 **가져온 편집기에서 날짜 칸이 비었다.** JSON 생성 테스트만 통과한 것으로 기능 성공을 주장하지 않는다.

기기 편집기에서 **알림 → 날짜**를 직접 선택하고 그 단축어 파일을 내보내 확인한 형식은 다음과 같다.

```json
{"WFSerializationType":"WFTextTokenString","Value":{
  "string":"\ufffc","attachmentsByRange":{"{0, 1}":{
    "Type":"TriggerOutput","TriggerIdentifier":"WFNotificationTrigger",
    "Aggrandizements":[{"Type":"WFPropertyVariableAggrandizement","PropertyName":"Date"}]
  }}
}}
```

- 원본 export의 해당 값만 `shortcuts/seeds/notification-date-variable.json`에 보존하고 모든 B 생성 결과와 비교한다.
- 실제 Date는 B 실행보다 표본에서 약 0.78–1.41초 앞섰다. SpringBoard 수신 요청 로그보다는 약 0.21–0.60초 빨랐다. **실행 시각은 아니지만, 배너 픽셀 등장 시각과 정확히 같다고 증명한 것은 아니다.**
- 날짜 없음/미래는 age=0, 오래된/비유한 값은 안전하게 제한한다. 이미 지난 배너를 새 7초 창으로 다시 시작하지 않는 회귀를 추가했다.
- 알림 본문·제목·보낸 사람은 새 인텐트로 전달하지 않는다. 날짜만 사용한다.

개발 검증 중 export를 USB로 회수하려고 **보고서 안의 앱 복사본에만** Files 공유 플래그를 임시 추가해 설치했다. 소스 설정에는 추가하지 않았고, 이후 XCTest/최종 정규 빌드가 이를 덮어쓴다. 다른 앱 데이터베이스·제3자 알림 DB는 읽지 않았다. 최초 export 사본 하나는 테스트용 `MolReel-NotificationDate-Probe-1105.shortcut` 이름으로 기기의 iCloud Drive에 저장했다. AirDrop은 대상 확인이 되지 않아 전송하지 않았다.

## 4. 물리 기기 결과

정밀 로그는 USB 실시간 스트림이 멈추는 문제가 있어 기기 logarchive를 회수한 뒤 `/usr/bin/log show`로 추출했다. relay는 초 단위 보조 증거다. `brightness change:... reason:setDisplayBrightness`만 실제 쓰기 시점으로 세고 commit/didChange 중복은 세지 않았다.

| 시험 | 관측 | 해석 |
|---|---|---|
| D1/D2, 약 4초 간격 | C 대기 중 두 번째 B 실행, 감광/복구 각 1회 | 독립 C 대기 가능. 알림 Date 도입 전 결과 |
| E1 단일, 수동 Date 연결 | push 20:33:43.845 → dim 44.619 → restore 50.750 | push→dim 0.774초, push→restore **6.905초** |
| F1/F2 빠른 연속 | push 20:49:21.430 / 22.395, B는 첫 알림만 실행 | 0.965초 간격에서도 6008 발생. 마지막 실제 알림 기준 7초는 보장 불가 |
| G1–G5, 약 2.4–2.6초 간격(유예 전) | push 20:51:08.067–18.037, B 5회. dim 08.765 / restore 27.756만 관측 | C의 12초 예산 후 fallback이 복구. 중간 밝아짐 없음, 마지막 push→복구 **9.719초** |
| H, 생성 파일 재가져오기, 유예 전 | date 입력 수동 편집 없이 전달 성공. push→복구 6.614초 | 직렬화 수정 확인. 이 시점의 빠른 복구를 최종 성능으로 주장하지 않음 |
| J1/J2, 유예 전 경계 실패 | push 21:10:03.370075 / 09.681666. C restore 10.251598 → B dim 10.735606 | 두 B 모두 실행됐지만 둘째 호출이 늦어 **0.484008초 밝아짐**. 이 결과 때문에 최종 유예를 추가 |
| **K1/K2, 최종 1초 유예** | push 21:15:29.683168 / 35.756145. dim 30.824853 / restore 43.555755만 관측 | C 대기 중 B가 `RESTORE_CANCELLED_NEW_NOTIFICATION` 기록. **감광/복구 각 1회**, 마지막 push→복구 **7.799610초** |
| **L, 최종 단일** | push 21:16:15.077508 → dim 15.988674 → restore 22.914107 | 감광 0.911166초, 복구 **7.836599초** |
| **M1–M5, 최종 5연속** | push 21:17:19.043955–25.466453, B 5회. dim 19.964280 / restore 34.497246만 관측 | **감광/복구 각 1회**, 마지막 push→복구 **9.030793초**. waiter ready 33.252876 이후 fresh read/판단 지연은 남음 |

원자료(개인 정보 포함 가능, Git 제외):
- `concurrency-precise.txt`, `date-events-precise.txt`
- `hybrid-relay.log`, `date-device.logarchive/`
- `e1-send.log`, `f-pair-send.log`, `g-five-send.log`
- `final-live.log`, 추린 `final-events.txt`, `h-final-send.log`–`m-grace-five-send.log`

K/L/M은 **최종 유예 빌드** 결과이고, E/F/G/H/J는 유예 전 탐색 결과다. 서로 다른 버전을 한 성공률로 묶지 않는다.

## 5. 백그라운드 UIKit 실험

`REELDIM_BACKGROUND_WRITE_PROBE=1`에서만 실행하는 opt-in 기기 테스트다. XCTest가 프로세스를 실행 가능하게 유지한 상태이며, `perform()` 반환 뒤 타이머 생존 시험이 아니다.

```text
20:19:06.090  background validTask=true
20:19:06.091  requested=0.35 sceneActive=false
20:19:07.109  selfRead=0.500000 (not independent)
20:19:07.109  restoreRequested=0.500000
```

같은 구간에 실제 시스템 밝기 0.35 쓰기 로그는 없었다. **이 구성에서는 성공 증거가 없으므로 production actuator를 바꾸지 않았다.** 모든 iOS 버전·모든 백그라운드 실행에서 불가능하다는 일반화도 하지 않는다. `beginBackgroundTask`가 유효했다는 사실은 setter 성공이나 반환 후 영속 실행을 증명하지 않는다.

## 6. 자동 검증

- Python **68 PASS**: 네이티브 Date fixture, C 대기→읽기 순서, B 비대기, 전역 A 전체 대상 보존 포함.
- 최종 12 Pro 선택 회귀 **10 PASS**: B 즉시 반환, 최신 deadline, 사용자 밝기 보호, C 대기 중 새 B, **기존 deadline 이후 도착한 B의 복구 취소**, bounded wait/취소 가드, 구형 C capability, stale/future Date, 알 수 없는 write 무시. `grace-build-tests.log`, `grace-regressions.xcresult`.
- Swift 코어 **26 PASS** 재실행(`swift-final.log`, exit 0).
- 네이티브 probe XCTest PASS는 실행 완료의 의미일 뿐이며, **밝기 쓰기 성공 수에 합산하지 않는다.**
- 앞선 엔진62 통과는 1차 보고서의 실행 결과다. 이번 전체 기기 테스트를 돌렸다고 주장하지 않는다.
- 전체 **205 서명 리소스 검증**, 최종 `build-for-testing` 성공, 12 Pro 정규 앱 설치 성공. Apple 서명 서비스의 1건 일시 실패는 해당 파일 재서명으로 해결했다. 실패한 첫 빌드 로그도 보존했다.
- 최종 빌드 Info.plist에 임시 `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` 없음 확인.

## 7. 연구와 채택/거절

조사 과정과 인용 원문은 [Apple 공식 조사](official-research.md), [오픈소스·커뮤니티·논문 조사](community-research.md)에 보존했다. 당시의 ‘미검증’ 판단은 이 보고서의 후속 실험으로 갱신된다.

- Apple [`AppIntent.perform()`](https://developer.apple.com/documentation/appintents/appintent/perform()): 반환 후 detached 작업의 지속 실행 계약으로 읽지 않는다.
- Apple [`beginBackgroundTask`](https://developer.apple.com/documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:)): 유한·거부/만료 가능. 이번 probe의 valid assertion과 실제 setter 결과를 구분했다.
- Apple [`UIScreen.brightness`](https://developer.apple.com/documentation/uikit/uiscreen/brightness): 전경에서 쓴 값의 유지와 백그라운드 setter 허용을 혼동하지 않는다. UIKit 문서의 잠금 복원 설명을 Shortcuts 쓰기에도 자동 적용하지 않는다.
- Apple [`UNUserNotificationCenter`](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter): 자기 앱 알림만 관리한다. 누락된 Instagram 트리거를 독립 조회할 수 없다.
- Apple [`UNNotification.date`](https://developer.apple.com/documentation/usernotifications/unnotification/date): delivery date 정의를 참고했지만 Shortcuts entity와의 대응은 실제 UI/export/로그로 별도 확인했다.
- Apple [`BGContinuedProcessingTaskRequest`](https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtaskrequest): 전경 사용자 작업을 이어가는 용도여서 알림마다 타이머를 우회 실행하는 수단으로 채택하지 않았다.
- [NotiKeep](https://notikeep.app/en/ios-27-notification-automation/), [shortcutkit](https://github.com/frontboat/shortcutkit/blob/main/docs/shortcut-file-format.md): Date 탐색 단서였지 올바른 직렬화의 증거는 아니었다. 최종 기준은 기기 export다.
- [capacitor-community/screen-brightness](https://github.com/capacitor-community/screen-brightness), 커뮤니티의 background setter·동시 실행 사례는 가설에만 사용했다. 이 앱에서의 성공 보장으로 인용하지 않는다.
- Gray & Cheriton, [Leases, SOSP ’89](https://doi.org/10.1145/74850.74870): 원장의 유한 소유권·갱신 모델을 설명하지만 iOS CPU·알림 권한을 만들어 주지 않는다.
- silent audio/위치/Live Activity 오용, 사설 API·탈옥, 동시 중복 자동화 팬아웃은 채택하지 않았다.

## 8. 설치·한계

- 새 **B/C 재가져오기 → 각 내장 자동화 ON**, 이전 사본 OFF. 가져오기 성공이나 수동 실행 하나를 스위치 ON 증거로 간주하지 않는다.
- 구형 C 실행 증거만 있으면 조기 wake를 켜지 않는다. 새 C를 처음 실제 실행한 뒤 다음 B부터 hybrid가 동작한다.
- 진짜 배너 소멸을 감지한 것이 아니다. 사용자의 배너 시간에 맞춘 근사이며, 읽기/쓰기/예약/트리거 rate limit이 추가 지연이나 누락을 만들 수 있다.
- 12초를 넘는 연속 알림은 정밀 waiter 대신 fallback으로 늦어질 수 있다. fallback도 OS가 실행해야 한다. 12초 예산은 유예를 포함하며, 그 뒤의 Shortcuts 밝기 읽기·쓰기는 별도 지연될 수 있다.
- 최종 검증 이후에도 잠금/해제·장시간 idle·저전력·재부팅·20앱·최종 읽기와 실제 쓰기 사이의 모든 경합은 미검증이다. App Store 제출·커밋·푸시는 하지 않는다.

## 9. 최종 상태·정리

- 12 Pro에 최종 유예 빌드 설치. 자동화 목록에서 전역 A ON, Instagram B 하나 ON/다른 사본 OFF, 구형 C OFF/새 C `…뒤 2` ON 확인. 최종 코드 갱신은 그래프를 바꾸지 않아 재가져오지 않았다.
- 최종 앱: X 앱 열 때, Instagram 알림·앱 열 때, 감광 15%, 배너 7초, **현재 밝기 50%**, A/C 준비됨(`final-settings.jpg`).
- 소유 WDA 작업 `fdf1…`, `e3a8…`, `c9bff…`은 각 테스트 전환/종료 시 stop. 최종 WDA worker PID 89111과 자식 채널 종료 확인.
- 소유 relay PID 27129, 정밀 logger PID 81126은 SIGTERM 후 사라짐 확인. 서명·빌드·XCTest·archive·Swift 테스트 프로세스도 종료 확인.
- Aside 테스트 탭은 매번 만든 탭만 닫았다. 기존 탭은 유지했다. 임시 내보낸 개발 단축어·원자료는 보고서/앱 Documents에 보존했고 Git 제외다. iCloud Drive의 테스트 export 사본은 남아 있으며 공유 링크·AirDrop 전송은 하지 않았다.

