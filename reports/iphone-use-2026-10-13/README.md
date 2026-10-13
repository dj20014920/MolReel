# iPhone-use 설치 및 실제 Instagram 검증 — 2026-10-13

## 사용자 요청 재시험 추가

16:16에 실제 릴스 1회로 새 s30/o31/o32 **25→15→25** 재확인. **제어센터를 열어도 이탈 자동화가 실행돼25%로 복원됨**을 발견했다. 녹화 시작·중지는 응답했지만 재생 파일 추출은 실패했으므로 영상 확보를 주장하지 않는다. [새 증거와 제한](recheck-1611/README.md).

## 최종 결과 — UI 자동화 활성화 후 무선 연결 성공

**iPhone 12 Pro/iOS 27.0.1에서 빌드 2 아카이브의 개발용 재서명 앱으로 실제 릴스 알림 → Instagram 진입 → 25%→15% → 이탈 시 25% 복원 두 차례 확인.** 테스트는 16:07 KST경 마무리했다. 아래의 USB/초기화 실패 항목은 이전 시도 기록이며 최종 차단 상태가 아니다.

- 사용자 UI 자동화 활성화 후 WDA가 정상 시작됨. 기본 USB forward 대신 **해당 12 Pro의 페어링된 CoreDevice IPv6 터널 → localhost:18101** 전용 중계 사용. USB 케이블 없이 제어함. iPhone-use의 동일 Runtime/상태/operation lock을 사용했으며 별도 병렬 제어 세션을 만들지 않음.
- `wireless-ready.json`: ready=true, phone_unlocked/session/source/viewport/foreground 확인. Pi MCP는 현재 대화에 재로드되지 않았으므로 upstream `phone.py --url http://127.0.0.1:18101` 사용. 화면 위젯은 사용하지 않음. 중계는 임시이며 기본 MCP 설정의 USB 경로를 영구 수정하지 않음.
- 보존 아카이브에서 debugging export한 1.0.0 (2)를 기존 앱 위에 설치. `installed-build2.json`, `build2-install.txt`. **App Store/TestFlight 경유 설치나 제출 IPA와 바이트가 동일한 실행파일이라고 주장하지 않음.** 기존 설치 ID/설정(revision 11, target15%, enabled)/원장 전체가 보존됐음을 비교 확인.
- Aside `cdj_studio9` → iPhone `ongi89324`로 릴스 3회 전송. 첫 번째는 관찰 도구 timeout으로 45초가 지나 양성 시험에 쓰지 않음. iPhone에서 수신 릴스 확인 후 답장 **“MolReel 실기기 테스트: 릴스 수신 확인했습니다.”** 1회 전송, Aside의 해당 대화에서 동일 답장 수신 확인 (`phone-thread-received.json`, `phone-reply-sent.json`, `aside-reply-received.txt`). 다른 계정에 전송하지 않음.
- 두 번째 릴스: 실제 A 후보 c21 → 약23.1초 뒤 진입 → s22/o23 DIM COMMITTED, 25%→15%. 릴스 뷰어 열림 확인. MolReel로 앱 전환 시 o24 RESTORE COMMITTED 15%→25%. 이 전환에는 C와 MolReel foreground 정리가 겹친 DUPLICATE_EXIT 기록이 있어 다음 시험을 분리함.
- 세 번째 릴스: 실제 A 후보 c25 → 약17초 뒤 진입 → s26/o27 DIM COMMITTED, 25%→15%. **MolReel을 열지 않고 설정 앱으로 전환하여 C만으로 o28 RESTORE COMMITTED 15%→25%**, 세션/후보 없음, Instagram foreground=false 확인 (`settings-exit-3.json`, `journal-checkpoints.json`). 후보 전 복사 한 번은 네트워크 소켓 오류로 실패했으며 재전송하지 않고 실제 실행 후 원장에서 A/B 순서·간격을 확인함.
- 마지막 MolReel 화면은 **대기 중 / 목표15% / 현재25%** (`final-home.json`, `final-home.jpg`). 두 사이클 모두 native Shortcuts의 변경 후 실제 밝기 읽기값이 원장에 1500→2500으로 기록됨. 최종 test_snapshot은 비어 있고 RECOVERY_REQUIRED가 아님.
- 첫 화면은23%였지만 실제 DIM 직전 시스템 읽기값은25%였다. 이 사전 변화의 원인은 확인하지 않았으며 자동 밝기나 사용자 변경이라고 단정하지 않음. 에이전트가 기준 밝기를 수동 설정하지 않았고 **직전 기준25%로 복원**했으며 임의로23%로 덮어쓰지 않음.

### 이번 증거의 범위와 제한

- 실제 한국어 Instagram 알림/실기기/기존 수동 활성화된 A/B/C를 사용했다. 후보를 직접 주입하거나 앱의 미리 보기 시험 버튼을 누르지 않음.
- 알림 배너를 직접 탭한 경로는 아님. **실제 알림 수신 후 45초 이내 앱 활성화**를 시험함. 정확한 알림 탭 식별이나 모든 이탈 방식(홈 제스처 포함)을 검증했다고 주장하지 않음.
- 초기 Instagram→WDA homescreen 전환에서는 C가 기록되지 않았음. Shortcuts의 실제 C 활성화/닫힐 때 설정을 읽은 뒤 일반 앱 전환에서는 C가 실행됨. 토글/동작을 변경하지 않았으며 최초 미관측 원인은 미확인. 따라서 모든 홈 전환의 신뢰성은 별도 확인 필요.
- 첫 릴스의 만료 후 진입은 CANDIDATE_EXPIRED/ENTRY_WITHOUT_CANDIDATE, 추가 DIM 없음. 알림 없는 사전 진입에도 추가 DIM 없음.
- 실패한 wait, 알림센터 제스처, 비동기 전환의 이전 화면 관찰은 성공 증거로 쓰지 않음. 화면 녹화/DeviceHub/외부 카메라를 사용하지 않았고, 스크린샷이 물리 패널 밝기를 표현한다고 주장하지 않음.
- 새 설치/수동 설정 전체, 영어 알림, 홈 제스처 모든 경우, 잠금/재부팅/수동 밝기 변경/전체 장애 카탈로그 및 **Android 실제 Instagram**은 이번 시험 범위 밖.
- 제출물과 소스/엔진 코드를 변경하지 않음. 제출 아티팩트 해시 재확인 기록 유지.

### 소유 프로세스

- 성공한 WDA start job `4c951d7efcfd49158d2a78d5ab70cf7e` / PID60097.
- hostname DNS 지연이 있던 첫 임시 중계 PID62982는 종료 후, 확인된 터널 IPv6를 사용하는 중계 PID65447로 교체.
- 실제 시험 종료 후 해당 WDA job과 중계를 종료하고 PID/18100·18101 listener/관련 forward 부재 확인. WDA 설치/빌드와 Pi 설정은 재사용할 수 있게 보존.

## 초기 설치 결과 (아래는 완료 전의 시간순 기록)

- **실제 DM 송수신·밝기 검증은 아직 실행하지 않음.** USB 연결이 없어 중단하고 사용자 연결을 기다림.
- Pi에 `git:github.com/zhongerxin/iPhone-use@08ed5b00965025120f572a7635aef6698f05cf1a` 설치. Codex 전용 설치 스크립트는 실행하지 않음.
- 전역 Pi MCP `iphone_use` 등록 후 `pi mcp list`에서 연결 및 19개 도구 확인. 이 대화에는 MCP 도구 바인딩이 새로 로드되지 않아 upstream의 `scripts/phone.py` fallback 사용. 다음 Pi `/reload` 또는 새 세션에서 사용 가능.
- `IPHONE_USE_ANALYTICS=0`, `DO_NOT_TRACK=1`로 통계 전송 비활성화. 모든 직접 호출에도 동일 설정 적용.
- Pi는 MCP 화면 위젯을 렌더링하지 않음. 위젯/녹화/스크린샷만으로 물리 패널 밝기가 증명되는 것은 아님.

## 기기·상태 보존

- 대상은 허가된 iPhone 12 Pro만 사용. iPhone 16 Pro에는 설치/앱 조작을 하지 않음.
- 시작 시 MolReel 번들 `app.reeldim.ios`는 **이전 개발 빌드 1**. Instagram 450.1.0 설치 확인. TestFlight는 조회 결과에 없음.
- 기존 앱의 Application Support를 `/tmp/molreel-live-20261012-before`에 읽기 전용 복사. 폴더 이름은 이전 날짜지만 실제 복사 시각은 2026-10-13임.
- 백업 상태: READY, enabled=true, target=15%, revision=11, candidate/session 없음, instagramForeground=false, test_snapshot 비어 있음. 과거 원장 보존. 현재 시스템 밝기는 아직 읽지 않음.
- Aside의 기존 Instagram 탭에서 `cdj_studio9` 로그인 확인. iPhone의 실제 로그인 계정은 이번 작업에서 아직 UI 확인하지 않음. 허가된 상대는 `ongi89324`만.

## 빌드 2 준비

- 제출 보존 아카이브 `release/builds/MolReel-1.0.0-2.xcarchive`를 `method=debugging`으로 별도 export 성공.
- 파일: `/tmp/molreel-live-dev-export-20261013/ReelDim.ipa`.
- bundle/version/build=app.reeldim.ios/1.0.0/2. 네 signed Shortcut 템플릿은 아카이브와 일치.
- 개발용 재서명 export이며 실행파일 전체 해시는 아카이브와 다름. 제출 IPA와 byte-identical 또는 스토어 설치라고 주장하지 않음.
- **MolReel 빌드 2는 아직 기기에 설치하지 않음.** 기존 빌드 1과 데이터는 유지.
- 제출 아카이브/IPA 해시는 작업 전후 모두 검증 통과 (`submitted-hash-{before,after}.txt`).

## 제어 연결과 차단 원인

- WDA 16.14.0 pinned commit `d17782422d55ff1e5e0ceb74eb1fd509cc0c35b6` fetch/build 성공.
- 사용자의 기존 개발 팀으로 `app.molreel.iphoneuse.runner` 서명. Runner 시작 로그에 기기에서 `Running tests...` 확인.
- Xcode가 기기를 localNetwork transport로 발견했지만 USB forward는 반복해서 `Could not find the expected device`를 반환함. **pua_ready=true 증거 없음.** 빌드 성공/Runner 설치를 제어 가능 판정으로 사용하지 않음.
- 생성 작업: fetch PID19213 / build PID20515 완료. start job `13dd9cb9066d43778fa61bd9e9a63feb`, PID23202는 USB 부재 확인 후 명시적으로 종료. 상태 stopped, 프로세스/18100 리스너/관련 forward가 없음을 확인함. 관찰 timeout 자체 때문에 중단한 것이 아님.
- WDA 설정·빌드는 `~/.local/share/iphone-use/`에 보존하여 USB 연결 후 재사용. 이 작업에서 시작한 백그라운드 서비스는 남기지 않음.
- 종료 후 devicectl의 앱 목록 재조회는 15초 timeout으로 실패함. 최종 기기 설치 목록을 재검증했다고 주장하지 않음. 시작 시 목록과 Runner 실행 로그만 확인됨.

## 무선 재확인 — 2026-10-13 15:39–15:42 KST

- 사용자 지적 후 재조회: **iPhone 12 Pro는 localNetwork / connected / paired**. 기기 미인식이라는 표현은 잘못이며, USB가 무조건 필요하다고 단정할 수 없음.
- iPhone-use 기본 forward는 usbmux 경로를 사용하여 현재 무선 CoreDevice 연결을 그대로 사용하지 못함. 기기의 CoreDevice hostname은 실제로 IPv6 주소로 해석됨. 초기 tunnel IP는 이미 바뀌어 No route to host, hostname으로 재시도한 WDA 8100은 Connection refused. 제어 성공 증거는 아님.
- 기존 WDA build로 새 start job `99421576b2f044a5abdea1efac89a1cd` / PID43612, xcodebuild PID43629를 실행했으나 약 65초 뒤 **`The test runner failed to initialize for UI testing. ... Timed out while enabling automation mode.`**로 실제 실패. 단순 관찰 wait 만료가 아님.
- 기기 조회에서는 passcodeRequired=false, unlockedSinceBoot=true. UI 자동화 활성화 여부나 기기 승인 화면은 직접 확인하지 못함. 설정 문제가 확정된 것은 아님.
- 해당 job은 failed로 종료됐고 위 PID들·18100 listener·forward가 남아 있지 않음을 확인. 자동 생성된 실패 xcresult와 로컬 진단은 보존; 외부 전송하지 않음.
- 이번에도 실제 DM·밝기 변경 없음. `wifi-connection-check.json`, `wifi-start-failed.json` 참조.

## 재개

1. 무선 인식은 확인됐으므로 우선 12 Pro의 설정 → 개발자 → UI 자동화 활성화와 사용자 승인 요청을 확인. 기기는 잠금을 풀어 유지. USB만을 필수 조건으로 요구하지 않음. WDA 자동화 초기화와 별도 무선 전달 경로는 아직 해결되지 않음.
2. 동일 설정의 setup status → 기존 build로 start 한 번 → 같은 job 관찰 → ready 검증. 사용자 계정/신뢰/인증은 사용자 직접 처리.
3. 기존 밝기·원장 보존 확인 후 별도 export한 빌드 2를 업데이트 설치하고 데이터 유지 확인. TestFlight/App Store 설치 검증과 구분.
4. iPhone 로그인 계정 확인 후 두 허가 계정 사이 실제 릴스 공유 및 DM 응답. 실제 알림 → 진입 → 목표 밝기 → 이탈/복원 수치를 기록. 테스트 목적 외 메시지 금지.
5. 종료 시 밝기/복구 상태 확인, 소유한 서비스 종료. Android 실사용 검증은 별도 미완료.
