# 시나리오 형식

`contracts/scenarios/*.json`의 각 파일은 `{"scenarios": [...]}`이며 Swift(`ReelDimSim/Scenario.swift`)와 Kotlin(`core/src/test/.../ScenarioRunner.kt`)이 같은 파일을 실행한다.

```json
{
  "id": "TC-IOS-003",
  "cases": ["TC-IOS-003"],
  "domainOnly": false,
  "platform": "IOS",
  "initial": {"readiness": "READY", "settings": {"enabled": true}, "device": {"level": 6000}},
  "steps": [
    {"at": 0, "event": "REEL_CANDIDATE_OBSERVED"},
    {"at": 44999, "event": "INSTAGRAM_ENTRY_OBSERVED"},
    {"expect": {"state": "DIMMED"}}
  ],
  "expect": {"writes": ["BRIGHTNESS 1500"], "baselineLevel": 6000}
}
```

- `cases`가 없으면 `id`가 곧 케이스 ID다. `domainOnly: true`는 INTEGRATION/DEVICE 케이스의 도메인 로직 부분만 재생한다는 뜻이며, 그 케이스를 PASS로 만들지 않는다.
- 기본값: iOS 기기 밝기 6000, Android 153/MANUAL, readiness READY, 설치 `device-A`, 부팅 구간 `boot-1`.
- 시뮬레이터는 명령에 자동으로 답한다. 정책 단계로 실패를 주입한다.

| 단계 | 의미 |
|---|---|
| `{"event": …}` | 이벤트 주입. `epoch`/`installationId`를 주면 그 값으로 보낸다. v1 이름 `INSTAGRAM_ENTRY_OBSERVED`/`INSTAGRAM_EXIT_OBSERVED`는 Instagram 대상 이벤트로 변환한다 |
| `{"device": {"level", "mode"}}` | 외부에서 설정이 바뀐 것처럼 기기 값만 바꾼다(이벤트 없음) |
| `{"policy": {…}}` | `readFails`, `snapshotPersistFails`, `journalPersistFails`, `dimWrite`, `restoreWrite`, `overrideLevel` |
| `{"release": outcome}` | `hold`/`holdBeforeIssue`로 멈춘 명령을 지정 결과로 진행 |
| `{"expect": {…}}` | 중간 점검 |

쓰기 결과(`dimWrite`/`restoreWrite`): `normal`, `noEffect`, `silentNoEffect`(OS는 성공이라 하지만 값 불변), `modeOnly`, `externalOverride`, `indeterminate`, `lost`(쓰기 후 프로세스 종료), `hold`, `holdBeforeIssue`.

기대값 키: `state`, `readiness`, `enabled`, `revision`, `targetBrightness`, `iosValidityMs`, `bannerVisibleMs`, `targets`(대상 id 목록), `candidates`, `candidateKeys`, `foregroundTarget`, `sessionTargetId`, `entryHoldTarget`, `notificationWindowCount`, `notificationWindowIds`, `notificationDimSuppressed`, `baselineLevel`(null 허용), `sessionRevision`, `sessionTarget`, `writes`(OS 쓰기 전체 목록), `writeCount`, `device`, `visited`, `notVisited`, `diagnostics`, `noDiagnostics`, `journal`(`TYPE:PHASE` 목록), `commands`/`noCommands`(정규 명령 접두어), `reads`, `snapshots`.

새 이벤트 이름: `TARGET_ENTRY_OBSERVED`(`targetId`), `TARGET_EXIT_OBSERVED`(`targetId`), `TARGET_NOTIFICATION_OBSERVED`(`targetId`), `NOTIFICATION_WINDOW_LEASE_ENDED`(`window`). `NOTIFICATION_WINDOW_ENDED`(`session`)는 v1/v2 session token 호환이다. `PROCESS_RESTARTED`는 `foregroundTarget` 문자열을 받고, v1 `instagramForeground` 불리언도 계속 받는다. `SETTINGS_CHANGED`는 `targets` 배열과 `bannerVisibleMs`를 받을 수 있다.

일반 알림 lease는 각각 `wN` id를 받는다. 공유 시나리오에서는 `NOTIFICATION_WINDOW_LEASE_ENDED`가 해당 id 하나만 닫는지, Android의 정확한 target/key/generation 제거가 오래된 generation을 무시하는지 검증할 수 있다. 새 알림이 미발행 restore 중 오면 기존 dim을 이어가고, restore가 이미 발행된 경우 restore가 끝난 뒤 살아 있는 lease로 새 dim을 시작한다. 128개를 넘으면 대상별 `overflow:<targetId>` token을 사용한다. overflow token은 미결 dim 검증은 할 수 있지만 조기 End는 무시하며, 최신 기한까지 유지된다.
