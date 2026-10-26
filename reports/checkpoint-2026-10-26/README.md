# 작업 체크포인트 / 커밋·Android 확인 — 2026-10-26

> **후속 검증:** 이후 정상 재페어링·사용자 잠금 해제·데이터 유지 업데이트에 성공했다. Android1.1.0(7)에서 실제 릴스/선택한 발신자 감광·자동 밝기 복구 및 일반 DM 음성을 확인했다. 새 등록 결함의 수정,51개 호스트 PASS, 실제 기기 증거와 미검증 범위는 [Galaxy 후속 보고서](../android-device-2026-10-26/README.md)를 따른다. 아래49개 시험/Swift 오류/페어링 차단은 `7be062b` 체크포인트 **당시**의 기록이며 최신 상태가 아니다.

## 체크포인트 당시 결론

사용자가 진행 사항의 commit/push와 Android 무선 확인을 명시적으로 요청했다. **이 체크포인트는 완료/출시 버전이 아니다.** 같은 checkout에서 Target/일반 앱·알림/배너 확장이 계속 진행 중이다. 해당 변경을 되돌리거나 작업 중인 다른 터미널을 중단하지 않고 현재 소스를 보존한다. 이전 [통합 보고서](../implementation-2026-10-26/FINAL_REPORT.md)의 결과는 각 기록 시점의 결과이며 이 체크포인트 전체의 기기 통과로 재사용하지 않는다.

## 새로 실행한 호스트 확인

JDK17, 기존 checkout, 외부 ASCII Gradle 출력 경로 `/tmp/molreel-checkpoint-build-20261026`를 사용했다. 다른 source 복사/worktree/branch는 만들지 않았다.

| 확인 | 결과 |
|---|---|
| Python 검증 도구·앱 카탈로그 시험 | **45 PASS**, exit0 (`python.log`) |
| Android `:core:test :app:testDebugUnitTest` | **core22 + app27 =49 PASS**, 실패/오류/건너뜀0 |
| Android `:app:lintDebug` | **0오류/19경고** |
| Android 계측 소스 컴파일·debug 조립 | **exit0**. 계측은 실행하지 않음 |
| Swift 패키지 fresh scratch build/test | **exit1**. 당시 `ReelDimEngine/Engine.swift:137`에서 `String?`를 기존 `Bool?` 매개변수에 전달하는 컴파일 오류 (`swift.log`) |
| 현재 전체 소스 안정성 | 확인 중에도 iOS AppModel 변경 및 TargetCatalog/TargetsView 추가를 관측했다. 새 전체 iOS 앱 빌드/실기기/양쪽 정규 재생을 통과했다고 주장하지 않음 |

실행 명령:

```sh
python3 -m unittest -q tools.test_spec_check tools.test_compare_replay \
  tools.test_generate_shortcuts tools.test_store_copy tools.test_build_app_catalog

cd android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home \
  ./gradlew --no-daemon -I /tmp/molreel-checkpoint-20261026.init.gradle \
  :core:test :app:testDebugUnitTest :app:lintDebug \
  :app:compileDebugAndroidTestKotlin :app:assembleDebug --rerun-tasks

cd ../ios/ReelDimCore
swift test --scratch-path /tmp/molreel-checkpoint-swift-20261026
```

Android의 새 일반 Target/알림·배너 모드와 이전 Instagram/발신자 모드는 계약이 다르다. 이전의 '알림만으로 쓰지 않음/복구 타이머 없음'을 새 generic notification 모드까지 그대로 적용했다고 해석하면 안 된다. 진행 중인 코어·어댑터·UI·명세 연동과 sender 관문은 단일 소유권 아래 최종 대조가 필요하다.

## Android 실제 연결 — 체크포인트 당시 재페어링 필요

- 사용자가 제공한 연결 endpoint만 대상으로 했다. 기기 검색/다른 Android·iPhone 조작은 하지 않았다.
- 직접 `adb connect`는 `No route to host`; 시스템 TCP 연결은 성공했다.
- 기존 시스템 `nc`를 통한 loopback-only TCP 중계로 동일 endpoint에 연결했고, **ADB의 정상 end-to-end TLS 인증은 그대로 유지**했다. 이 경로에서 현재 Android가 `SSLV3_ALERT_CERTIFICATE_UNKNOWN`으로 연결을 거부함을 확인했다. 인증을 끄거나 우회하지 않았다.
- 사용자가 **무선 디버깅 → 페어링 코드로 기기 페어링**의 주소(연결 포트와 다름)·6자리 코드를 제공해야 후속 확인이 가능하다. 기존 `adbkey`/paired-host 목록을 지우거나 재생성하지 않았다.
- `adb devices`에 승인된 기기가 없어 모델/앱 버전/설정/밝기 조회, APK 설치, 릴스 송수신·발신자 감광 시험은 **실행되지 않았다**. 이번 호스트49개 PASS를 Android 실기기 통과로 바꾸지 않는다.
- 임시 TCP 중계는 종료했다. 앱 데이터/복구 원장/밝기·자동 밝기/알림·사용 접근 권한은 변경하지 않았다. `EngineDeviceTest`의 기존 초기화가 실제 앱 데이터를 지울 수 있어 real-device 전체 계측을 무작정 실행하지 않는다.

## Git·보존 범위

- 사용자의 명시적 commit/push 요청에 따른 작업 상태 저장이다. 보안·복구 보완/조건부 발신자 작업과 현재 같은 프로젝트의 Target 확장 진행 사항을 포함한다. 최종 병합·전 기기 검증 완료로 소개하지 않는다.
- `promo/`, `.commandcode/`는 별도 작업이라 제외한다. 빌드 APK/서명 앱/기기 DB/원본 캡처·로그/키·인증 자료는 `.gitignore`에 따라 제외한다. 보고서의 시험 계정·기기 고유 식별값도 공개 commit 전에 가렸다.
- 제출된 MVP1 바이너리·키·스토어 심사 설정·공개 사이트를 새로 배포하거나 변경하지 않는다. `git push`는 소스 저장소 업데이트이며 스토어 업로드가 아니다.
- 다른 작업자가 이후 계속 수정한 내용은 working tree에 남을 수 있다. 이를 삭제하거나 과거 소스로 덮어쓰지 않는다. 커밋과 push 결과 해시는 Git 로그/최종 응답을 따른다.

## 체크포인트 당시 남은 일

1. 진행 중인 iOS Target 연동을 마친 뒤 Swift 패키지·iOS 빌드·정규 재생을 다시 실행한다.
2. Android 무선 재페어링 후 실제 기기의 설치 서명/기존 설정·복구 상태부터 확인하고, 데이터 유지 업데이트와 실제 양성/음성 시험을 진행한다.
3. 특정 발신자 iOS 미지원/Android payload 조건부 지원이라는 제한을 전체 앱·알림 모드와 혼동하지 않는다. 아직 전체 완료가 아니다.
