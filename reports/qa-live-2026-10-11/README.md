# 완성 단축어 설치 및 실제 Instagram QA · 2026-10-11

## 판정

**앱에서 완성 A/B/C를 가져오고, 실제 새 릴스 알림 → Instagram 진입 → 15% → 홈 이탈 → 기준 30% 복구까지 확인했다.** 동작 블록을 사용자가 조립하지 않는다. 다만 iOS의 추가 승인·자동화 ON·최초 권한 동의는 필요하다.

**알림 삭제 후 직접 진입을 배제하는 기능은 아니다.** 배너를 위로 숨기고 알림 센터에서 삭제한 뒤 약 18초 후 직접 Instagram을 열어도 15%가 적용됐다. 이 제한을 앱의 한국어·영어 안내와 설치 문서에 명시했다.

최신 반복 시험은 **네이티브 27개 통과**, UI Runner 초기화는 iPhone의 **Enable UI Automation 암호 승인**에서 막혔다. 앞선 실행의 UI 4개는 통과했지만, 서로 다른 실행을 합쳐 **최신 전체 31/31 통과**라고 보고하지 않는다. 출시 완료가 아니다.

## 범위와 측정

- 대상은 iPhone 12 Pro / iOS 27.0.1 (24A446)만 사용했다. 연결된 iPhone 16 Pro는 조작하지 않았다.
- 승인된 발신 `cdj_studio9` → 수신 `ongi89324`만 사용했다. 다른 수신자·공개 게시물 전송 없음.
- 기존 Aside 탭에서 실제 전송했다. iPhone에서는 실제 시스템 알림과 Instagram 화면을 조작했다. 엔진에 알림/진입 이벤트를 주입한 시험이 아니다.
- 기준 밝기 `0.30000001192092896`, 감광 `0.15000000596046448`. 스크린샷의 명암이 아니라 **UIScreen 밝기 되읽기 + SQLite 작업 원장**으로 판정했다. 물리적 광량 측정은 아니다.
- 기본 설정 ON / 목표 0.15 / 후보 45,000ms / revision 1 유지. 45초는 복구 타이머가 아니다.
- 캡처·계정 이름·xcresult 자동 진단에는 개인/기기 메타데이터가 포함될 수 있다. 외부 공유 전에 검토한다.

## 실제 시험 결과

| 흐름 | 결과 | 근거 |
|---|---|---|
| 수동 A 후보 → 실제 앱 진입/홈 이탈 | 30% → 15% → 30%, DIM/RESTORE COMMITTED. 실제 알림 양성 시험과 구분 | `manual-candidate-preflight-*` |
| **새 릴스 알림을 바로 누름** | A–B **1,168ms**. `s12/o13` DIM COMMITTED, 실제 15%. 홈 이탈 `o14` RESTORE COMMITTED, 30%, 세션 해제 | `positive-3-{send,tap,exit}.txt`, `positive-3-screen.png`, `positive-3-journal.json` |
| **이미 Instagram 안에서 릴스 수신** | 시스템 배너와 A 호출 확인. 30% 유지, 후보/세션 없음, Instagram foreground=true | `already-inside-{send,reading,ui}.txt`, `already-inside-screen.png`, `already-inside-journal.json` |
| **배너 즉시 위로 숨김 → 알림 센터에서 삭제 → 직접 앱 진입 → DM → 발신자 대화** | 숨길 때 30%. A–B **17,910ms**에서 15%, DM에서도 15%. 홈 이탈 후 30%, DIM/RESTORE COMMITTED, 세션 해제. 삭제에 따른 후보 취소는 없음 | `fast-banner-hide.txt`, `fast-delete-{before,after,entry,dm,restored}.txt`, `fast-delete-dm.png`, `edge-case-journals.json` |
| 삭제 후 늦은 직접 진입 | A–B **64,636ms**로 유효시간 초과. 앱/DM 진입 모두 30%. **삭제가 후보를 취소했다는 증거로 사용하지 않음** | `banner-swiped-up.*`, `after-notification-delete.txt`, `manual-{entry,dm}-after-delete.*`, `edge-case-journals.json` |
| **일반 DM 음성 대조군** | `ReelDim QA 일반 메시지 확인` 전송. 실제 알림 탭 후 30%, A 실행 시각 갱신 없음, 후보/세션 없음 | `normal-dm-{draft,send,entry}.txt`, `normal-dm-screen.png`, `edge-case-journals.json` |

직접 앱 진입은 알림 탭 대신 XCTest의 실제 앱 전면화(`activate`)를 사용하고, DM 탭과 해당 대화는 실제 UI를 눌렀다. 배너 숨김과 삭제는 한 흐름으로 시험했다. 이미 Instagram 안에서 수신한 경우의 별도 즉시 스와이프 동작까지 수행했다고 확대하지 않는다.

한국어 실제 푸시는 **`제이, 회원님에게 릴스를 보냈습니다`**였다(`reel-push-discovery.*`). A 필터는 메시지에 `릴스를 보냈습니다` 포함이다. 일반 DM 대조군 하나가 모든 일반 대화·영어·묶음 알림의 분류 정확도를 증명하지 않는다.

## 구현 및 설치

- `tools/generate_shortcuts.py`: 공개 내보내기 seed 기반 결정적 A/B/C 생성 및 Apple `shortcuts sign --mode anyone` 서명.
- `shortcuts/seeds/instagram-notification.wflow`: 실제 iPhone 알림 트리거/메시지 필터.
- `shortcuts/seeds/instagram-entry.wflow`: iPhone에서 직접 확인한 변수 연결 비교 기준.
- `ShortcutInstaller.swift`: `UIDocumentInteractionController`로 앱 번들의 완성 파일을 시스템 가져오기 UI에 전달.
- `SetupView.swift`: C → B → A → 밝기 확인 순서. 가져오기 자체는 준비 완료로 기록하지 않음. 마지막 실행 기록과 현재 설치/활성화 상태를 구분.
- B/C는 밝기 읽기 → begin → 토큰 조건 → validate → 비음수 조건 → 쓰기 → 1초 → 새 읽기 → ACK. 후속 토큰은 최대 한 번 더 처리. 단위는 명시적 fraction.
- 문자열 토큰은 `WFTextTokenString` + `attachmentsByRange`로 직렬화한다. 숫자용 attachment와 구별하고 네이티브 출력 이름·조건 종료 UUID·workflow types를 맞췄다.
- Validate/ACK의 누락·빈 토큰은 추가 입력을 요구하지 않고 실패 폐쇄한다.
- 실제 가져오기에서 ON이 기본값이 아니었고, 교체 때에도 OFF 및 권한 재승인이 관찰됐다. 조용한 설치/활성화를 지원한다고 약속하지 않는다.

단축어를 정리한 뒤 최종 보관함은 A/B/C **세 개**다(`final-shortcut-library.txt`). B 타일 접근성의 `동작 없음` 표시는 실제 실행 및 편집기의 동작들과 불일치했다. `final-b-editor.*`, `final-b-enabled-editor.txt`에서 동작과 자동화 ON을 확인했다. 이 표시만으로 데이터가 비었다고 단정하지 않는다.

## 실패 기록을 보존한 이유

1. `positive-1`: A/B는 도착했지만 작업 토큰 입력 요청에서 30% 유지. 준비된 작업은 이탈 후 CANCELLED. 감광 성공 아님.
2. `positive-2`: 다시 A/B 도착, PREPARED/AWAITING_ISSUE에 머물고 30% 유지. 성공 아님.
3. 문자열 연결/출력명/종료 노드 등을 네이티브와 일치시키고, 중복된 소유 QA 항목을 정리한 뒤 새로 가져왔다. 여러 변경을 함께 했으므로 원인을 출력 이름 하나로 단정하지 않는다.
4. 과거 화면 캡처의 전경 앱 불일치를 발견했다. 드라이버는 관찰 앱이 전경일 때만 접근성 트리를 기록하고, 시스템 화면은 `XCUIScreen.main`으로 캡처하도록 고쳤다. 오래된 이미지는 `positive-1-stale-observer-image.png`로 표시했다.
5. 설치 후 반복 검사 `installer-final.xcresult`는 **30 PASS / 1 FAIL**: 소스의 서명 템플릿 폴더가 비어 앱 자산 검사에 실패했다. UI 4개는 이 실행에서 통과했다. 누락 원인은 확정하지 않았다.
6. 실제 라이브 시험에 사용한 canonical 번들의 서명 파일을 소스에 복구했다. 해시는 `bundled-template-sha256.txt`. Debug/Release에 동일 파일이 포함됨을 비교했다. 누락/잘못된 AEA1 헤더는 빌드 단계에서 실패하도록 추가했고, 자산 없는 빌드가 exit 65로 중단됨을 확인했다(`missing-template-build-guard.log`).
7. 재실행 `installer-final-2.xcresult`: **네이티브 27 PASS**, UI Runner 초기화 오류 **1건**, 전체 결과 **Failed**. 화면에서 iPhone 암호로 UI Automation을 승인하라는 요구를 확인했다(`ui-automation-approval-blocked.png`). 암호 추측·우회 없이 사용자 직접 승인을 요청했다.

드라이버 `TEST SUCCEEDED`는 명령 처리 세션의 종료를 뜻한다. 제품의 실제 양성/음성 시험 결과를 대신하지 않는다.

## 반복 검사

- 생성기: **7개 통과**. seed 비변경/결정성, 앱·문구 제한, 네이티브 B 연결 일치, 참조 순서/조건 균형/ID 유일성, 최대 두 쓰기/새 되읽기/문자열 형식.
- 물리 네이티브: **27개 통과**. 기존 25개에 빈 토큰 실패 폐쇄와 번들 서명 아카이브 포함 검사를 추가.
- UI: 설치 버튼 C/B/A의 접근성을 추가한 **4개는 앞선 실행에서 통과**. 자산 복구 후 최신 전체 UI 재실행은 기기 승인 대기.
- Release: **unsigned Release 빌드 통과** (`../device-2026-10-11/installer-release.log`). 배포/스토어 설치 검증은 아님.
- 호스트: Swift/Kotlin 공유 시나리오 122개와 10,000개 이력 재생 일치, UNIT 57 PASS. Python **28개 통과**(검증 도구 21 + 생성기 7). `../verification_report.md`, `../device-2026-10-11/installer-host-checks.log`, `../device-2026-10-11/installer-python-tests.log` 참조.
- 과거 29/29(`final.xcresult`)는 설치기 변경 전 결과다. 최신 전체 성공으로 재사용하지 않는다.

## 정리 및 남은 상태

- 라이브 UI 드라이버는 중지·소스 보관 후 기본 UI 테스트 타깃에서 제거했다(`LiveSetupDriver.source.swift.txt`). 호스트 명령 helper도 보관 후 `/tmp`에서 제거했다. 소유한 시험·빌드 launcher 프로세스 다섯 개의 종료를 확인했다(`cleanup-verification.json`).
- 기기 Documents에 만든 QA 내보내기 **7개만** 골라 삭제하고 휴지통에서도 해당 7개만 영구 삭제했다. 공개 파일 복사로 Documents/Trash에 파일이 남지 않았음을 확인했다. 다른 파일은 삭제하지 않았다.
- `QA-Info.plist` 및 파일 공유 설정을 제거했다. 생성된 Debug/Release Info.plist에 두 공유 키가 없음을 확인했다.
- 기존 read-only 조사 Orca 터미널은 `operator_close`, disconnected/exited 상태를 확인했다. Mac fixture 작업 터미널도 앞서 종료했다. 사용자 브라우저 탭/전송한 대화/다른 작업 프로세스는 유지했다.
- 반복 검사 전후 생산 설정·설치 ID·원장·세션·후보·전경 상태·자동화 실행 기록이 동일함을 비교했다. 마지막 라이브 원장: READY, 세션 없음, 후보 없음, Instagram foreground=false. 설정 유지. 라이브 종료 때 30%였고 이후 네이티브 테스트 teardown에서도 기준 약 30% 복구를 확인했다(`final-live-state.json`, `final-live-brightness.txt`, native test log).
- iPhone에는 의도한 A/B/C를 남겼다. UI Runner 재실행은 **사용자의 기기 암호 승인 후** 가능하다. 실행 중인 라이브 드라이버를 남겨 둔 것은 아니다.

실제 재부팅, 잠금/제어 센터 이탈, 장기 OS 종료, 다중 App Intent 프로세스 경합, 영어/모든 알림 변형, Galaxy/OEM, 실제 백업·복원과 배포는 미검증이다. 저장소/Keychain 초기화의 `try!` 경로와 Android 부팅 구간 수동 복구 등 이전 출시 차단 항목도 남는다. INTEGRATION/DEVICE 전체 카탈로그를 통과로 변경하지 않는다.
