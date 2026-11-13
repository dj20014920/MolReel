# 레벨 그래프 단축어 전환 — 12 Pro 실기기 검증 (2026-11-04)

## 요약

토큰 그래프를 레벨 핸드오프 그래프로 바꾼 빌드를 12 Pro에 설치하고, 구형 단축어를 정리한 뒤 새 공통 A/C와 Instagram B를 가져와 자동화 3개를 모두 켰다. A(앱 열기/나가기), B(알림 감광), C(안전망 복구)가 실기기 원장에 기록됐다. 최종 화면은 A/C `준비됨`, Instagram `마지막 실행`, `지금 밝기 55%`다.

## 환경

- iPhone 12 Pro (iPhone13,3), iOS 27.2, USB 연결.
- 앱 1.1.0(10), 현재 작업 트리(미커밋) 빌드. 서명 템플릿 205개 검증 통과.
- 16 Pro는 네트워크 연결에서 A/C/B 자동화를 켰으나 B 첫 실행 권한을 마치지 못한 채 중단했다. 이 보고서의 검증 범위가 아니다.

## 수행

1. 12 Pro Shortcuts 보관함에서 구형 `MolReel - ...` 단축어 10개를 선택 삭제했다(iCloud 전체 기기 적용). 자동화 탭은 비어 있었다.
2. MolReel 설정 → **모두 지우기**로 앱 데이터를 초기화했다.
3. X(`앱 열 때`)와 Instagram(`알림 · 앱 열 때`)을 다시 추가했다.
4. 공통 A `ReelDim-A-Apps`, 공통 C `ReelDim-C-Banner`, Instagram B `Target-com.burbn.instagram-Notification`을 가져왔다.
5. Shortcuts 자동화 탭에서 3개 스위치를 모두 ON으로 두었다.
6. 첫 실행 권한 창은 **항상 허용**을 선택했다.

## 증거

### A — 앱 열기/나가기

- `ENTRY_DIM_ACCEPTED s280` 03:22:59.426, `EFFECT_CLAIMED s280` 03:22:59.563
- `op o281 dim phase=indeterminate patch=1500` (앱이 전경에서 되읽지 못함)
- X를 나간 뒤 `DUPLICATE_EXIT`·`RESTORED s280` 03:24:18.101, `op o282 restore phase=committed observed=5500`
- 준비 기록: `run FOREGROUND=1793816661969`

### B — Instagram 알림 감광

- `NOTIFICATION_WINDOW_RECORDED` 03:44:51.521, `NOTIFICATION_DIM_ACCEPTED s284` 03:44:51.522
- `EFFECT_CLAIMED s284` 03:44:52.584, `DIM_APPLIED s284` 03:44:58.381
- `op o285 dim phase=committed observed=1500`
- 준비 기록: `run T:com.instagram.android:NOTIFICATION=1793817891536`
- 첫 복구 op o286은 `observed=3500`으로 indeterminate였다. 이는 15% 고착이 아니며, 아래 C 안전망 실행에서 5500으로 복구됐다.

### C — 안전망

- B 실행 +2초에 MolReel 프로세스를 SIGKILL했다.
- `BANNER_HIDDEN s288` 03:55:52.900, `FOREIGN_SESSION_RESULT`·`STALE_READ_IGNORED`·`EFFECT_CLAIMED s288` 03:55:52.900~53.011
- `op o289 dim phase=indeterminate`, `op o290 restore phase=indeterminate observed=5500`
- 준비 기록: `run BANNER_END=1793818552899`
- 앱 최종 화면: A/C `준비됨`, Instagram `마지막 실행`, `지금 밝기 55%`
- 자동화 탭: A/B/C 3개 모두 ON

## 검증

- Python 66개, Swift 코어 26개, 서명 템플릿 205개 통과.
- 12 Pro 기기 테스트 61개: 58개 통과, 2개 skip, 기존 코어 이슈 1건(`testOpeningAppNeverStaysBlockedWhenTheRestoreDoesNotTake`, assertion 2개) 실패. 새 레벨 그래프 테스트(`testLevelGraphDimsHoldsAndHandsBackTheRestoreLevel`, `testHoldFollowsABannerThatArrivesWhileHolding`)는 통과.
- UI 테스트는 개발자 인증서 신뢰 오류(`Developer App Certificate is not trusted`)로 실행하지 못했다.

## 한계

- 실제 외부 Instagram 알림 배너로 B→C 전체 경로는 NOT_RUN이다. B는 Shortcuts에서 수동 실행했고, C는 안전망 알림으로 실행했다.
- 20앱 실기기 설치는 NOT_RUN.
- B 첫 복구는 3500 관측으로 indeterminate였다. C 안전망이 5500으로 복구했고, A 복구는 committed 5500이다.
- 구형 단축어 삭제는 iCloud 전체 기기에 적용됐다.
- 16 Pro는 A/C/B 자동화를 켠 채 남아 있다. 사용하지 않을 기기라면 Shortcuts 자동화 탭에서 끄거나 삭제해야 한다.

## 반영한 문서

- `01_functional_spec.md` §12 결정 로그
- `release/STATUS.md` 상단 2026-11-04 항목
- `shortcuts/MULTI_TARGET.md` 레벨 그래프 설치·정리 절차
