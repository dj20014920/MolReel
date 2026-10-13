# 사용자 요청에 따른 새 실기기 재시험 — 2026-10-13 16:11~16:19 KST

## 새 결과

iPhone 12 Pro/iOS 27.0.1, 이전에 설치한 빌드 2 아카이브의 개발용 재서명 앱을 그대로 사용. 재설치·코드 변경·설정 변경·수동 밝기 쓰기 없음. 기본25%/목표15% 화면에서 시작. 이번 요청 이후 실제 릴스를 **1회만** Aside cdj_studio9 → iPhone ongi89324로 전송.

| 단계 | 새 증거 |
|---|---|
| 알림 처리 | 16:16:23.248, 실제 A 후보 c29 기록 |
| Instagram 진입 | 약35.3초 후, s30 시작, 기준25% |
| 밝기 감소 | 16:16:59.766 DIM_APPLIED, o31 COMMITTED, native Shortcuts 읽기값15% |
| 제어센터 열기 | 16:17:25.454 C 실행. Instagram 이탈로 처리됨 |
| 복원 | 16:17:26.628 RESTORED, o32 COMMITTED, native Shortcuts 읽기값25% |
| 최종 | MolReel 화면 대기/현재25%, 원장 READY, 세션·후보 없음, Instagram foreground=false, test_snapshot 비어 있음 |

`journal-checkpoints.json`의 신규 s30/o31/o32는 이전 s22/s26 검증과 별개다. 실제 알림 기록 뒤 앱을 활성화했으며 후보 주입이나 미리 보기 시험을 실행하지 않았다. 알림 배너 직접 탭은 하지 않음.

## 이번에 확인한 중요한 제한

**제어센터를 여는 것만으로도 C 이탈 자동화가 실행돼 밝기가 복원된다.** 제어센터에서 본 밝기 표시가 처음과 같은25%인 것은 이번 실행에서 확인됐다. 따라서 제어센터 화면을 ‘Instagram에서15% 유지 중’의 독립 증거로 쓰면 안 된다. 감소15%는 DIM 후 읽기값과 복원 작업 직전 preimage15%로 확인했으며, 물리 패널 광량을 외부 카메라로 측정한 것은 아니다. 제어센터를 닫고 되돌아올 때의 모든 재진입 동작은 일반화하지 않는다.

`control-center-dim.json/.jpg`는 촬영 의도에 따른 파일명일 뿐 **실제 상태는 이미 복원된 제어센터**다. 이름을 근거로 dim 유지라고 해석하지 말 것. 시작/최종 캡처와 원장 확인은 저장했다. 홈 제스처 전체·영어 알림·Android·스토어 경유 설치는 여전히 별도 미검증.

## 녹화 시도 — 파일 확보 실패

- WDA `/wda/video/start`와 `/wda/video/stop` 성공 응답, 동일 UUID `38056B83-AE38-4B7A-A1FB-6224B1D7CACF` 소유 확인 후 중지. fps10. `video-start.json`, `video-stop.json`.
- 첫 사전 검사에서는 응답 envelope 전체와 null을 비교한 잘못된 assertion으로 중단했으며 녹화 동작을 실행하지 않았다. 실제 value=null 확인 후 올바른 검사로 시작.
- 종료 후 xcresult가 Info.plist 없는 미완성 번들이어서 `xcresulttool export attachments` 실패. 원본 로그에 attachment future는 있으나 **재생 가능한 녹화 파일을 확보/검수하지 못함**. 영상 증거가 있다고 주장하지 않는다. `video-export.log`, `video-export.exit`.
- 성공 판단은 새 원장(native 변경 후 읽기값), 실제 메시지 전송, 화면 캡처에 한정한다. 녹화 시작 성공이 영상 전달 성공을 의미하지 않는다.

## 정리

무선 WDA job cbfac321c5ed4dd490f86e7eeb581d56 / PID6430 및 localhost:18101 중계 PID7352를 종료. 상태 stopped, 관련 PID/리스너 없음 확인. 기존 앱/설정/과거 원장은 유지. 현재25%로 복원됐으며 사용자나 다른 작업의 프로세스는 종료하지 않음.
