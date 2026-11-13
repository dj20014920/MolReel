# 12 Pro 감광 지연 최적화 — 구현·실기기 비교 결과

2026-11-07 · 대상 `00008101-00040960026A001E` iPhone 12 Pro/iOS27.2만 사용

**후속 재분석·최종 제안:** [불필요한 밝기 읽기를 제거하는 설계](FINAL-PROPOSAL.ko.md). 기존 archive에서 B/C의 밝기 읽기에1·2·4초 rate limit이 걸린 것을 직접 확인했다. 아래 경량B 시험의 조기 복원은 C가 아니라 B4가 발급했다. 이는 새 기기 시험이나 개선안 구현 완료가 아니다.

## 결론

**계획했던 네 가지 비교 경로를 구현·서명·설치해 실제 Instagram 알림으로 비교했다. 경량 공통 B는 호출 비용을 줄였지만, 지속적인 큰 속도 개선은 확인하지 못했다. 최종 기기는 기존 두 앱 공통 B + A + 신형 C, 총3개 ON을 유지한다. 실험용 B는 모두 OFF다.**

- 가장 빠른 경량 B 표본은0.704초였지만 재측정은1.134~1.281초였다. ‘항상0.7초’, ‘즉시’로 개선했다고 주장하지 않는다.
- 같은 최종 Release 빌드에서 기존/경량을 번갈아 측정한 이득은 평균 **55.5ms**. 두 쌍 중 한 쌍은171ms 빨랐고 다른 쌍은60ms 느렸다. 각각2개 표본이라 통계적 우위를 확정할 수 없다.
- 앱별 B는 경량 공통 B와 비슷했고, 앱이 늘면N+2 자동화를 요구한다. 세 개 유지 요구를 포기할 근거가 없다.
- Release 최적화는 일관된 지연 단축을 입증하지 못했다. Debug 재측정도 느려졌으므로 ‘Release가 원인으로 더 느리다’고 단정하지 않는다.
- 최소 native 대조군조차0.607~0.625초 걸렸다. 이는 해당 조건의 비교값이지 공개 API의 이론적 하한이나 다른 모든 iPhone의 보장은 아니다.
- 5연속 경량 B 시험은 마지막 수신0.375초 후 복원됐다. 영구 감광/중간 재감광은 없었지만 **마지막 배너를 충분히 덮었다고 판정하지 않는다**. 기존 B에도 복원 지연과 iOS 전달/스케줄링 한계는 남아 있다.

## 1. 실제 구현

### 기존 공통 B(비교 기준)

`CheckNotificationTarget → 조건 → 현재 밝기 읽기 → Begin → 조건 → 밝기 설정 → Settle`

앞선 기기 설치에 있던 Instagram/X 두 앱 공통 B를 사용했다. 199개 공통 B와 앱별 B는 OFF했다. 기존 버전은 새 세션에서도3회 실측했다.

### 경량 공통 B

`현재 밝기 읽기 → Begin(출처·ON 검사 포함) → 조건 → 밝기 설정 → Settle`

- `tools/generate_target_shortcuts.py`: `build_global(..., notification_preflight=False)` 비교 옵션. 기본값은기존preflight 유지.
- `AutomationIntents.swift`: Begin의 공통 notification 경로에서 `CheckNotificationTargetIntent.accepts`와 같은 fail-closed 검사를 수행. 전체OFF, 알림OFF, unknown source를 쓰기 전에 거절한다. 화면 앞 앱을 출처로 추정하지 않는다.
- `HandleConfiguredAppIntent.run`에 테스트용 엔진 주입 경로를 추가해 실제 사용자 ledger를 건드리지 않고 분기 회귀를 실행했다.
- 원래 밝기의 실제 읽기·영속 저장·최종 검증·C예약·claim/settle을 제거하지 않았다. 캐시 UIScreen 읽기로 대체하지 않았다.
- 트레이드오프: OFF/비선택 앱에도 먼저밝기를읽는다. 쓰기는 안 하지만 iOS읽기rate limit 부하가 늘 수 있어 대규모 기본배포로 승격하지 않았다.

### 앱별 B

기존 앱별 generator 본문을 별도 비교 이름으로 생성했다. 고정Instagram bundle ID, native Date, 동일C·guarded write/settle. 앱 속성 변환을 안 하지만 앱마다B가 필요하다.

### 앱 호출 없는 최소 native 대조군

`현재 밝기 읽기 → 읽은 현재 밝기로 다시 설정`

두 동작뿐이다. 임의의 밝기15%를 먼저 쓰지 않는 **no-op 기준군**이므로 복원 state가 유실되거나 수동 변경을 덮어쓸 배너 대기 루프가 없다. **이것은 감광 제품 후보가 아니라 native 설정 동작까지의 지연 대조군**이다. Native가0.61초였다는 것을 ‘안전한 감광·복구를0.61초에 구현했다’로 바꾸어 읽으면 안 된다.

### 재현 도구/격리

- `tools/generate_latency_shortcuts.py`가 `Latency-Baseline`, `Latency-Fast`, `Latency-PerApp`, `Latency-Native`를 만든다. workflow 이름·trigger/group/action UUID를 각각 분리하고 출력 참조도 재연결한다.
- 생성물은 보고서 `fixtures/`에만 저장·서명했다. production리소스/manifest를 비교용fixture로 덮어쓰지 않았다.
- 가져오기에는 기기에 설치할 **빌드 사본에만** Files공유플래그를 잠시 넣었다. 최종 regularRelease앱에는 `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace`가 없다. 앱 삭제/초기화 없이 `devicectl install`로 업데이트했다.

재생성:

```bash
PYTHONPATH=tools python3 tools/generate_latency_shortcuts.py \
  --output reports/latency-comparison-12pro-2026-11-07/fixtures --sign
PYTHONPATH=tools python3 -m unittest discover -s tools -p 'test_*.py'
```

## 2. 단일 알림 결과

시작=SpringBoard `Received remote notification request`, 끝=backboardd `reason:setDisplayBrightness`. commit/didChange 중복은세지않았다. 배너첫프레임/패널광량을 광학촬영한 결과는아니다. 정밀시각은기기logarchive, relay는보조다.

| 구성/조건 | 실제push/감광 | 개별감광지연(초) | 중앙값 |
|---|---:|---|---:|
| 기존B Debug, 초기기준 | 3/3 | 1.213, 1.118, 1.091 | **1.118** |
| 경량B Debug, 초기 | 3/3 | 1.107, 0.706, 0.704 | **0.706** |
| 최소native no-op | 3/3설정 | 0.625, 0.608, 0.607 | **0.608** |
| 앱별B Debug | 2/2 | 0.711, 0.693 | **0.702** |
| 기존B Release, READY후 | 2/2 | 1.301, 1.346 | **1.324** |
| 경량B Release, READY후 | 3/3 | 1.197, 1.094, 1.267 | **1.197** |
| 앱별B Release | 3/3 | 1.134, 1.158, 1.154 | **1.154** |
| 경량B Debug, 뒤의재측정 | 3/3 | 1.281, 1.134, 1.164 | **1.164** |
| 경량B Release, 명시적프로세스종료후 | 1/1 | 1.376 | **1.376** |

- 앱별Debug와기존Release READY후에는브라우저에서각3건의보내기/말풍선을확인했지만,기기archive에서각2건의push만확인했다. **세번째전송→push성공이나자동화누락으로확정하지않고,미관측으로보존한다.** 실제수신2건만지연분모로사용했다. 웹말풍선만으로iOS수신을판정하지않는다.
- 최소대조군이외의정상single표본에서는감광뒤실제원래밝기쓰기까지확인했다. 복원은대체로7.7~8.0초였지만약9.94~10.15초표본도있었다. 복원deadline코드/유예는이번속도실험에서바꾸지않았다.
- 초기baseline밝기는25%,후속은사용자현재30%였다. 코드에서과거25/55%로강제복구하지않았다. 감광15%/배너설정7초는유지했다.
- 32초간격의single과초기/후기측정은순서·캐시·시스템부하가다르다. 초기0.706과1.118만비교해37%개선으로광고하지않는다.

근거: `baseline-events.txt`, `debug-variants-events.txt`, `release-ready-events.txt`, `release-perapp-events.txt`, `final-singles-events.txt`, `metrics.json`, `send-*.log`.

### 동일Release에서순서를번갈아확인

| 순서 | 구성 | 감광(초) | 복원(초,push기준) |
|---|---|---:|---:|
| 1 | 기존B | 1.370 | 7.914 |
| 2 | 경량B | 1.199 | 7.890 |
| 3 | 기존B | 1.317 | 7.912 |
| 4 | 경량B | 1.377 | 7.419 |

기존평균1.3435초,경량평균1.2880초,차이 **0.0555초(약4.1%)**. 호출경계를줄이는방향은타당하지만OS변동을압도하는큰개선이라고할수없다. 표본2개로p95나유의성을주장하지않는다.

## 3. 실패·콜드기동을숨기지않음

첫Release설치뒤앱을열지않고실행한경량3건/기존3건은 **push6건/감광0건**이었다. 이전C가물리적으로30%를썼지만ledger가claim-only `RESTORING`이었고,프로세스재시작후`PROCESS_RESTART_DURING_OPERATION`→`RECOVERY_REQUIRED`로차단됐다.

- 이6건을성공/빠른응답표본으로세지않는다. `release-events.txt`에보존했다.
- 앱을열자fresh읽기로`RECOVERY_DISMISSED_BY_USER`가남고30%/일반상태로회복했다. 위험차단을끄거나사용자원래값을초기화하지않았다.
- 이후Release READY후측정은별도행이다.
- 별도의실제콜드비교는복구·idle확인후홈으로나가서기기앱프로세스PID3143을명시적으로종료했고,프로세스가없음을확인한뒤알림을보냈다. 새PID3146이처리해 **감광1.376초/복원7.945초**였다. 사용자스와이프강제종료나장시간OS유휴와동일조건이라고주장하지않는다.
- foreground초기화/기동관련마이크로최적화나별도AppIntents확장분리는아직구현하지않았다. 이는‘콜드실행이실제병목일경우만’의후속후보였으며,이번측정은확장타깃추가로큰차이를얻는다는근거를주지못했다. 네가지비교그래프/Debug·Release·명시적콜드실행은완료했다.

## 4. 5연속과OFF

### 경량B5연속 — 배너커버관점실패

- 웹에서5건발신,기기push5건/B5실행. actualdim1회/restore1회.
- 첫push23:04:02.457→dim03.684, **1.227초**.
- 마지막push23:04:13.869→restore14.244, **0.375초**.
- 늦은B의Date age가7,021ms/12,881ms여서`NOTIFICATION_BANNER_ALREADY_GONE`처리됐다. 실제수신보다오래된nativeDate와추가전달/실행지연이겹쳤다. 한알림의Date23:04:08.849와마지막수신13.869는약5.02초차이다.
- 실제배너표시프레임은측정하지않았지만,**마지막수신후7초간어둡게유지하는요구는통과시키지않는다.** 단지중간복원쓰기없이한번복원됐다는이유로성공처리하지않는다.
- Date의의미/장기지연을해결하지않은문제이며,preflight제거가이문제의유일원인이라고는입증하지못했다. 복원race/실행limit을고쳤다는주장도하지않는다.
- **추가 archive 분석:** `recheck-burst-phases.txt`에서 B4의 밝기 읽기1초, C의 읽기2초, B5의 읽기4초 제한을 확인했다(`threshold of 5 runs`). B4가14.148에 `RESTORING op=o522`를 발급하고14.244에 실제 복원했다. C의 읽기는15.484에 끝났다. 따라서 이 사례를 단순히 ‘C 타이머가 너무 일찍 복원’한 것으로 설명하면 안 된다.

### 기존B5연속 — 감광유지·복원확인,복원지연남음

- 기기push5/B5,actualdim1/restore1. 중간밝아짐없음.
- 첫push23:06:51.604→dim52.825, **1.221초**.
- 마지막push23:06:58.861→restore23:07:09.241, **10.380초**.
- 같은발신간격을사용했지만실제push분포는달랐으므로‘기존만안전/경량만위험’이라는인과결론으로일반화하지않는다. 다만경량의최종안전회귀를전체통과로승격하지않을근거는충분하다.

### 알림OFF한앱

경량B를ON으로유지한채Instagram알림모드만OFF했다. OFF구간에기기push2건이관측됐고모두`NOTIFICATION_SOURCE_REJECTED`,밝기쓰기0회였다. 해당구간웹발신은1건이므로관측push2건을서로다른시험발신2건이라고세지않는다. 최종Instagram알림·앱열기설정을원상복구했다.

근거: `final-validation-events.txt`, `final-complete-events.txt` 및각발신로그. 수동밝기변경보호는기기내격리회귀에서통과했지만이번턴에별도실제ControlCenter조작시나리오까지실행한것은아니다. X수신/두앱교차·잠금/장시간idle은여전히미검증이다.

## 5. 테스트/산출물

- Python **72 PASS**: 기존69+실험fixture3. 기본graph유지,경량은preflight/바깥조건만제거,Begin/Settle·App/Date유지,고유trigger·output참조·조건중첩,Native는읽은값만쓴다는회귀.
- 12 Pro격리회귀 **6 PASS**: 공통필터/3슬롯,경량OFF·unknown차단,Date만료,지연B교체유예,대기중수동변경보호,유한대기/취소cleanup.
- Swift코어 **26 PASS**. 앞선엔진63결과를이번재실행결과로합산하지않는다.
- **206 production서명리소스검증**. 별도실험4개서명.
- Debug `build-for-testing`및Release build성공. 임시Files공유사본외최종앱은regularRelease서명산출물이다.
- 파일:`tools/generate_latency_shortcuts.py`, `tools/test_generate_latency_shortcuts.py`, `tools/generate_target_shortcuts.py`, `ios/App/ReelDim/Intents/AutomationIntents.swift`, `ios/App/DeviceTests/DeviceBrightnessTests.swift`.

## 6. 최종기기상태/권고

- 최종앱: regular **Release**,1.1.0(10). Files공유임시플래그없음. 사용자ledger/기존자동화보존.
- ON: 기존공통A(199개앱열기/나가기),**두앱공통B의기존preflight그래프**,신형C(`알림이사라진뒤2`). 총 **3개**.
- OFF:199개알림공통B,기존InstagramB사본들,구형C,Latency-Fast/Native/PerApp. 삭제하지않았다.
- X앱열기만,Instagram알림·앱열기,감광15%/배너7초,실제현재30%확인. 마지막시험후앱을열어세션을정리하고홈으로돌려놨다.
- **왜기존B유지인가:** 개선폭이작고변동적이며,경량은OFF소스도밝기를읽고5연속최종커버검증에실패했다. 필요없는읽기를먼저차단하는기존B가현재의보수적선택이다. 실험구현은남겨재현가능하게했다.
- 저장소기본공통B리소스는여전히199개이고,기기에연결한B는두앱사본이다. 이보고서가199개기본배포판/임의앱지원의출시승인은아니다. 앱에서‘다시추가’하면검증된두앱구성과달라질수있다.
- 백그라운드UIKit직접쓰기·저장전감광·복구예약생략·캐시밝기·무한keepalive편법은사용하지않았다.

## 7. 작업정리

- 소유WDA기존job `e72160b29b9149058bf7d4d2b9fea200`은통신오류로자체실패했다. 후속 `976114a1a3324f869bb8c17669191d21`은기기XCTest전에stop,마지막 `e21e64b30b144fb283db54747fcc8b8c`도완료후stop. 18100listener없음.
- logger PID44632종료/사라짐확인. Debug/Release build·서명·발신·archive·XCTest모두완료. WDAworker49624는실행이끝난zombie로부모회수대기이며부모MCP는건드리지않았다.
- 각발신용Aside탭은finally로닫음. Aside만사용,기존브라우저바이너리추가설치없음. X메시지전송/16 Pro조작없음.
- 원시자료·앱사본·기기archive는Git제외. Markdown보고서는보존. 커밋/푸시/스토어제출없음.
