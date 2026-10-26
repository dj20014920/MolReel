# Galaxy 실제 알림·발신자·복구 검증 — 2026-10-26

## 결과 요약

**Galaxy SM-F707N / Android13, 로컬 개발 앱1.1.0(7)**에서 아래를 실제 Instagram 알림·탭과 네이티브 밝기/SQLite 원장으로 확인했다. 시뮬레이터·주입 이벤트·과거 결과가 아니다.

| 범위 | 실제 결과 |
|---|---|
| 릴스 수신만 | 후보1개 기록, 밝기/자동 밝기 변경 없음 |
| 실제 릴스 알림 탭 | raw119/AUTO →38/MANUAL(약47%→15%) |
| 홈 이탈 | 원장 되읽기119/AUTO 복구 COMMITTED. 자동 밝기 복귀 후 시스템이118로 자연 조정 |
| 일반 DM 실제 알림 탭 | 감광 없음. 후보·세션 없음, 새 밝기 원장 없음 |
| 발신자 선택 | 실제 알림의 공개 구조화된 발신자를 동의 후 한 명 선택·저장 가능 |
| 선택한 사람의 실제 릴스 | raw118/AUTO →38/MANUAL →홈 이탈118/AUTO, 양쪽 COMMITTED |
| 선택한 사람의 일반 DM | 감광 없음, 원장6건 유지 |
| 선택 삭제 | 선택만 모드를 유지하며 `NEEDS_SETUP / SENDER_SELECTION`. 전체 발신자로 자동 전환하지 않음 |
| 최종 상태 | 원래 모든 발신자 범위·기능ON·목표15%·자동 밝기 동의ON·Instagram 릴스 프리셋 복원, READY, 후보/세션/preview 없음 |

**선택한 사람 A를 유지한 채 다른 사람 B가 보내는 실제 릴스 음성 시험은 미실행**이다. 현재 Aside에 별도로 인증된 두 번째 발신 계정이 없어 로그인 화면에서 중단했다. 비밀번호를 묻거나 입력하지 않았고 원래 계정도 바꾸지 않았다. 서로 다른 key/동일 표시명/미상/그룹/오래된 세대의 거절은 호스트 회귀 시험에 포함된다. 이 제한을 숨기고 모든 발신자·OEM에서 검증됐다고 주장하지 않는다.

## 설치·기존 데이터 보존

- 사용자가 제공한 무선 endpoint와 일회용 코드로 정상 ADB 페어링했다. 코드·고유 기기/시험 계정 식별값은 이 Markdown/Git에 보관하지 않는다. iPhone이나 다른 Android는 조작하지 않았다.
- 기존 설치는1.0.1(4), non-debuggable, SQLite user_version2/runtime schema1이었다. 기존 인증서와 동일한 키로 별도 개발 APK를 서명하고 **삭제 없는 `install -r`**로4→6→7 업데이트했다. 스토어/기존 제출 바이너리/키 파일은 변경하지 않았다. 첫 기본 incremental 설치는 OS가 거부했으나 정상 streamed fallback이 성공했고,7은 `--no-incremental -r`로 성공했다.
- 새 debug 개발 앱의 최초 실행 전 데이터 사본을 로컬로 보존했다. 전후 실제 DB 비교에서 **설치 identity·enabled/목표/45초/자동 밝기 동의 및 기존 완료 원장2개가 그대로 유지**됐다. 새 runtime schema2/DB version5로 정상 해석됐다.
- 버전 변경은 오래된 준비 증거만 무효화했다. 실제 새 알림에서 기존 문구를 다시 확인하고 명시적으로 승인한 미리 보기로 준비를 완료했다. 기존 알림 접근·사용 접근·시스템 설정 변경 권한은 유지됐다. legacy listener 컴포넌트를 보존하는 현재 어댑터의 연결도 실제 확인했다.
- 최종 원장은 기존2개+이번 자동 감광/복구4개=6개이며 미완료 세션·preview는0이다. 테스트한 발신자 선택 이름/HMAC은 UI의 삭제로 지웠고 최종 selection은 `(selected_only=0, digest=NULL, label=NULL)`이다. 보안 revision은 정상 설정 변경에 따라2→5가 됐으며 과거 값으로 강제 되돌리지 않았다.
- 기존 private DB를 삭제/수정하거나 전체 계측의 초기화 코드를 실행하지 않았다. 실제 DB를 지울 수 있는 기존 `EngineDeviceTest` 전체 실행은 피했다.

## 발견·수정한 실제 결함

현재 Instagram452.1.0.54.64의 실제 MessagingStyle 알림은 같은 시각에 다음 두 항목을 제공했다.

1. `image/*` 썸네일 항목, `text=""`
2. `text="회원님에게 릴스를 보냈습니다"`

분류기는 빈 본문을 무시했지만 `Classifier.registrationPattern`은 첫 빈 항목을 다른 메시지로 보아 등록을 막았다. 새 알림이 와도 ‘이 알림에서는 등록할 문구를 확인할 수 없습니다’가 나오는 것을6에서 재현했다.

- `android/core/.../Classifier.kt`: **선행 빈 항목만** 건너뛴다. 뒤/중간의 빈 항목, 일반 DM 혼합, 그룹 요약·다른 프로필의 차단은 유지한다. 발신자 ID 요건이나 실제 클릭 요건은 완화하지 않았다.
- `MediaRegistrationTest.kt`: 수정 전2개 중1개 실패를 확인하고, 수정 후 선행 빈 썸네일 허용과 빈 내용/혼합/뒤·중간 빈 항목/그룹 요약·다른 프로필 거절을 검증했다.
- Android 개발 versionCode를7로 구분했다.7에서 실제 새 알림의 문구 등록·준비 완료·감광/복구까지 재확인했다.

## 호스트 빌드·회귀

- 수정 전 focused 재현: `media-registration-before.log`, exit1, **2개 중1개 실패**.
- 수정 후 `android7-build.log`: JDK17/기존 checkout/ASCII Gradle 출력에서 **core24 + app27 =51 PASS**, 실패/오류/건너뜀0, lint0오류/19경고, 계측 소스 컴파일·debug 조립 exit0(48초). 계측은 컴파일만 했다.
- 앞선6 fresh 실행은 최초 foreground90초 도구 한도로 종료돼 통과로 세지 않았다. 이후 별도 background 실행은6분43초/exit0으로 완료했다. 새7 결과와 구분해 원본 로그를 보존한다.
- 새 의존성·worktree·branch·clone·브라우저 바이너리를 만들거나 설치하지 않았다. 브라우저는 기존 Aside만 사용했다.

## 실제 증거 연결

| 로컬 원본(모두 Git 제외) | 내용 |
|---|---|
| `data-before-first-launch.tar`, `before-data/` | 기존 설정·설치 identity·원장 보존 기준 |
| `preview-native-level-mode.txt`, `preview7-native-level-mode.txt` | 명시적 시험의 실제 밝기·자동 밝기 변화 |
| `wording-fresh.xml`, `wording-unmixed.xml`, `wording-fixed.xml` | 등록 거절 재현과7의 등록 가능 상태 |
| `candidate7-state.json` | 수신만으로 원장/밝기 변경 없음 |
| `reel-dim7-state.json`, `reel-restored7-state.json` | s5/o6/o7의119→38→119 네이티브 되읽기/COMMITTED |
| `selected-dim7-state.json`, `selected-restored7-state.json` | s8/o9/o10의118→38→118, 선택한 발신자 양성 |
| `dm-negative7-state.json`, `selected-dm-negative7-state.json` | 실제 일반 DM, 전체/선택 모드 양쪽에서 새 감광 없음 |
| `sender-cleared-no-fallback-state.json`, `original-scope-restored-state.json` | 선택 삭제·무자동전환·원래 범위 복원 |
| `final-home7-state.json`, `preservation-check.json`, `final-home7.png` | READY/무세션/무preview/원래 설정·과거 원장 보존 검증 |

이번에 사용자 소유 시험 계정 사이로 보낸 것은 릴스5개(등록 문제 재현·재확인 포함)와 일반 DM2개다. 제3자 메시지·공개 게시/댓글·팔로우·좋아요는 하지 않았다. 읽지 않은 과거 시험 대화를 열어 정리했지만 메시지/대화를 삭제하지 않았다. 다른 계정 로그인도 하지 않았다.

## 화면 유지·정리

사용자의 요청에 따라 작업 중에만 stay-on을0→7, 화면 timeout을600,000→1,800,000ms로 바꿨다. 시험 내내 잠금이 풀린 화면ON을 확인했다. 끝날 때 **소유 값이 그대로인지 확인한 뒤 정확히0/600,000ms로 복원**했으며 마지막 관측도 잠금 해제/화면ON이었다. 복구 중 밝기나 자동 밝기는 강제로 별도 기준값으로 덮어쓰지 않았다.

사용한 Aside 시험 탭/REPL 터미널은 닫아 `ptyKilled=true`와 PID 부재를 확인했다. 소유 build/sampler/pair·TCP relay는 종료됐고, 시험이 끝난 ADB server PID91524도 종료·포트 부재를 확인했다. 페어링 키는 삭제하지 않았고 다른 작업자의 터미널·프로세스는 건드리지 않았다. 앱은 정상 설치/준비 상태로 남겼다.

## 산출물과 범위 제한

- 로컬 APK: `molreel-1.1.0-7-device-debug.apk`, SHA-256 `cfce95eb9d04141b584078ff6e9cf6eea838daf969ede04d8e3999ccfe06e225`.
- 기존/새 signer SHA-256 일치: `d6f8c9127f1a055c55cbec6604a39d0c1965f5361865d20f139c196542856fa2`. 이는 로컬 동일 서명 업데이트 증거이며 Play 경유 설치·출시 증거가 아니다.
- 실제 앱의 공개 `Person.key` 조건이 이 기기/버전/시험 계정에서 충족됐다. 이 값은 Instagram 인증 계정 ID가 아니며 타 OEM·알림 스타일·동명이인/이름 변경/그룹의 실기기 전체 보장은 아니다.
- 범용 앱 진입/배너 타이머 모드는 이번 물리 시험에서 켜지 않았다. 비활성 진입 스위치를 눌렀지만 릴스 프리셋이 유지돼 설정 변경·감광이 없었던 기록은 `icon-without-candidate*`로 구분했다. 이를 generic ENTRY 통과라고 세지 않는다.
- 설치한7의 홈 안내는 릴스 프리셋만 켜져도 범용 앱 진입/알림 감광 설명을 보여 실제 범위와 맞지 않는다. 병행 UI 작업에 전달할 후속 항목이며, 새 바이너리에서 문구 수정/재검증까지 마쳤다는 뜻은 아니다.
- iOS·두 번째 실제 발신자 음성·잠금/재부팅/OEM 전체 절차·모든 카탈로그 기기 케이스는 완료하지 않았다. 카탈로그를 대량 PASS로 올리지 않는다.
- 병행 Target 확장/아키텍처 작업은 계속됐다. 이 APK는 시험 시점 working tree의 개발 산출물이며 현재 전체 checkout/최종 병합/출시가 완료됐다는 뜻이 아니다. 이번 commit은 등록 결함의 집중 수정과 이 보고서를 보존하며, 타 작업자의 진행 중 변경은 삭제/덮어쓰지 않는다. 키·APK·DB·원문 로그/캡처는 Git에서 제외한다.
