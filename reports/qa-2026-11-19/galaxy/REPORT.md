# Galaxy QA — MolReel Android 1.1.0 (2026-11-19)

기기: Galaxy Z Flip SM-F707N, Android 13 / One UI 5.1, 대상 Instagram, 15%. 근거: 이 폴더의 `S*.log`(시나리오·회차별), `_all_filtered_logcat.log`.
판정 기준: DisplayPowerController `reason=override[38]`(어둡게) / `automatic[..]`(복귀), `mPowerRequest screenBrightnessOverride=0.15|NaN`. 지연은 `ActivityTaskManager: START` 기준.
수행: sonnet QA 서브에이전트(adb). 소스 수정 없음.

## 결과: 13개 시나리오 FAIL 없음

| # | 시나리오 | 회차 | 결과 |
|---|---|---|---|
| 1 | 열기 → 홈 | 2+ | dim 0.09–0.14 s(첫 회 0.24), release 0.08 s |
| 2a | 홈 후 0.56 / 1.2 / 2.2 s 만에 재진입 | 각 2 | 끝 상태 어두움, dim 0.10–0.12 s |
| 2b | 홈 직후 ~0.07 s 재진입 | 2 | 끝 상태 정상, 0.25 s 밝아졌다 다시 어두워짐(아래 3) |
| 2c | 최근 앱 카드로 재진입 | 2 | 탭 → dim 0.15–0.21 s |
| 3 | 0.5 s 간격 5회 반복 후 인스타 → 홈 | 2 | 매 회 dim 0.09–0.17 s, release 0.07–0.08 s |
| 4 | 60 s 백그라운드 후 최근 앱 / 아이콘 | 4 | dim 0.16–0.21 / 0.10–0.13 s |
| 5a | force-stop | 2 | release 0.15 s, 다음 콜드 오픈 dim 0.06–0.08 s |
| 5b | 최근 앱에서 밀어 닫기, 모두 닫기 | 4 | release 0.08 s, 재진입 매번 dim |
| 6 | 인스타 → Chrome → 인스타 | 2 | release 0.15–0.37 s, 복귀 dim 0.10–0.14 s |
| 7 | 인스타 → MolReel → 인스타 | 5 | release 0.09–0.11 s(1회 0.59 s), 복귀 dim 0.11–0.14 s |
| 8 | 알림창·빠른 설정·키보드 | 각 2 | 내내 override 유지 |
| 9 | 사용자가 밝기 변경 | 2 | release 0.09–0.10 s, 재진입 dim 0.11 s |
| 10 | MolReel 프로세스 사망 | 2 | release 0.02 s, 서비스 자동 재연결 후 재진입 dim |
| 11 | "자동으로 어둡게" 끄기/켜기 | 3 | 끔: dim 없음, 켬: dim 0.11 s |
| 12 | 인스타 링크(알림 탭과 같은 진입) | 2 | dim 0.004–0.023 s |
| 13 | 끝 상태 | 1 | 자동 밝기 유지, override 없음 |

## 의심 동작 (밝게 남는 쪽 = 안전 쪽)
1. 접근성 서비스가 다시 연결되는 순간 이미 인스타 안에 있으면, 그 방문은 어두워지지 않는다(나갔다 다시 열면 정상). 화면 내용 권한 없이는 연결 시점의 앞 앱을 알 수 없다.
2. 서비스가 죽었다 다시 붙는 1–10 s 사이는 어둡지 않다(재연결은 자동).
3. 홈 직후 ~0.07 s 안에 재진입하면 0.25 s 밝아졌다 다시 어두워진다. 0.5 s 이상 간격에서는 없다.
4. MolReel 화면 시작 화면(스플래시) 동안 release가 1회 0.59 s.
