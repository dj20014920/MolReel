# MolReel 구조 재검증 보고서

> **페르소나: Release Truth Auditor + Minimal Architecture Engineer.** 쓰기는 효과가 아니고, 주장은 사실이 아니다. 새 추상화는 측정된 실패를 제거하거나 사용자 단계를 줄일 때만 추가한다.
>
> **North Star:** 사용자가 고른 앱에서만 화면이 어두워지고, 배너가 끝나거나 앱을 나가면 원래 밝기로 돌아오며, 앱은 그 사실을 과장 없이 보여준다. 설치 수는 기능을 팔지 않고 줄인다.

- 작성: 2026-10-31
- 대상: [`reports/architecture-unification-2026-10-31/REPORT.ko.md`](../architecture-unification-2026-10-31/REPORT.ko.md)의 최소 아키텍처 제안
- 기기: iPhone 12 Pro (iPhone13,3), iOS 27.0.1, UDID `00008101-…001E` (전체 값은 원 제안서 §1에 있음)
- 앱: MolReel 1.0.1 (9)
- 소스: HEAD `fe3f498` + 미커밋 7개 파일
- 검증 채널: USB + iPhone Use(PUA/WDA 16.14.0), Shortcuts 자동화 화면 직접 확인
- 문서 성격: **검증·반박 보고서.** 원 제안서를 대체하지 않고 보완한다. 원 제안서의 "3개 최소" 결론은 이 문서의 §5에서 반박된다.

> **한 줄 결론:** 원 제안서의 방향(R1~R3, P0→P1, 엔진 유지, C 분리)은 맞다. 그러나 **"자동화 3개가 최소"는 앱별 알림 토글을 포기한 값**이고, **성능 병목은 AppIntent 수가 아니라 Shortcuts 밝기 액션 rate limiter**다. 스토어 문구 충돌은 P3가 아니라 **P0 출시 차단**이다.

---

## 0. 요약

| 질문 | 판정 |
|---|---|
| 근본 원인 R1(요청값=관측값) | **사실.** 코드와 생성기에서 확인 |
| R2(2N 팬아웃) | **사실.** 12 Pro에서 자동화 6개(3앱) 확인 |
| R3(진실의 단일 소스 부재) | **사실.** "연결됨"은 과거 실행 이력 |
| "자동화 3개가 최소" | **반박.** 기능 유지 시 최소는 **N+2** |
| "AppIntent 14→2"가 성능 개선 | **반박.** 병목은 `Get Brightness`/`Set Brightness` rate limiter |
| "깜빡임 0" 수용 기준 | **반박.** C/B 순서 경합은 남음. 사양도 ~1초 밝아질 수 있음을 인정 |
| "시간 추론 0" | **수정.** 분류용 추론 0, 복구 타이머 1 |
| "402부 로직 복제" | **과장.** 하나의 생성기 산출물. 진짜 중복은 설치된 자동화 |
| U6(절대 어두운 채 남지 않음) 충족 | **반박.** 위젯 OFF는 실제 write 없음(F3) |
| U18(재설치 없이 로직 반영) 개선 | **부분.** 백그라운드 AppIntent는 앱이 직접 write 불가 |
| 스토어 문구 충돌 | **P0.** 공개 설명·심사 노트 모두 현재 코드와 불일치 |
| iOS 27 전용·199개 카탈로그 | **문서에 없는 전략 리스크** |
| Android 전역 밝기 | **더 나은 대안 있음.** `TYPE_APPLICATION_OVERLAY` 오버레이 |

---

## 1. 검증 환경과 한계

### 1.1 확인한 환경

| 항목 | 확인 내용 |
|---|---|
| 기기 | iPhone 12 Pro (iPhone13,3), iOS 27.0.1, USB 연결 |
| 앱 | MolReel **1.0.1 (9)** 설치·실행 |
| 앱 상태 | 대상 3개(Instagram, X, setlog) 전부 "연결됨", 자동 밝기 낮추기 ON, 낮출 밝기 15%, **지금 밝기 50%** |
| Shortcuts | 자동화 6개, 전부 ON. 앱 자동화 3개 + 알림 자동화 3개 |
| 소스 | HEAD `fe3f498` + 미커밋 7개 파일. **기기 빌드 9와 현재 소스는 동일하지 않음** |
| 정적 검증 | `validatedBrightness` 경로, 14 AppIntent, 1,267줄 Reducer, 402개 `.shortcut`, 7.9MB, 카탈로그 199개 |
| 테스트 | `swift test` **26 tests / 8 suites 통과**. 소스에는 Engine `@Test` 58개 + Core `@Test` 26개. Python `unittest` **66개 통과** |

### 1.2 한계

1. **기기 빌드와 소스 불일치:** 기기의 앱은 빌드 9이고 10/31 수정분은 폰에 없다. 기기에서 본 동작은 현재 소스의 동작이 아니다.
2. **지연 재측정 실패:** 앱 열기 자동화를 PUA의 프로그램matic launch로 실행했지만 개인용 자동화가 발화하지 않았다. 앱은 50%에 그대로 있었고, 로그에도 `MolReelTrace`/트리거 전이가 없었다. **새 지연 측정값은 얻지 못했다.** 이 문서의 98초/39초/16초는 [`01_functional_spec.md` §12](../../01_functional_spec.md)에 기록된 10/30~31 실측이며, 이번 세션의 재현이 아니다.
3. **앱 트리거 다중 선택:** 공개 TIL(Reddit r/shortcuts, "When any app is opened/closed" 다중 선택)로는 가능하지만, 이번 세션에서 Shortcuts UI 직접 확인은 실패했다(검색 입력이 기기 키보드에서 비었음). 알림 트리거의 다중 앱은 기기에서 직접 확인했다.
4. **알림 본문 전달:** iOS 27 베타 사용자 보고에서 title/body가 빈 값이라는 반대 증거가 있다. 27.0.1에서 재확인하지 않았으므로 **사용 불가로 전제**하는 것이 안전하다.
5. **Android/Galaxy:** 이번 세션에서 직접 시험하지 않았다. 공식 문서와 오픈소스 구현을 근거로 제안한다.

---

## 2. 문서 주장 대조표

표기: **실기기** = 12 Pro에서 직접 확인, **코드** = 소스에서 확인, **문서** = 기존 문서 기록, **공개** = 외부 공개 근거, **미검증** = 이번 세션에서 확정하지 못함.

| # | 문서 주장 | 판정 | 근거 |
|---|---|---|---|
| 1 | AppIntent 14개 | **사실 (코드)** | `ios/App/ReelDim/Intents/AutomationIntents.swift`에 14개 `struct ...Intent` |
| 2 | 번들 단축어 402개 | **사실 (코드)** | `shortcuts/generated`에 `.shortcut` 402개, 7.9MB |
| 3 | 자동화 2N (3앱=6, 20앱=40) | **사실 (실기기)** | 기기 자동화 목록 6개 = 앱 3 + 알림 3 |
| 4 | 알림 트리거 다중 앱 지원 | **사실 (실기기)** | 기기 행 제목 "2개의 앱 중 하나에서 알림을 받을 때" |
| 5 | 앱 트리거 다중 선택 미검증 | **부분 반박 (공개/미검증)** | 공개 TIL은 다중 선택 지원. 이번 세션 UI 확인은 미완. 생성기는 단일 `WFSelectedApps` dict를 씀 |
| 6 | `validatedBrightness`를 관측값으로 사용 | **사실 (코드)** | `AutomationIntents.swift:161-164`, `tools/generate_target_shortcuts.py:109-110` |
| 7 | 실행당 쓰기 최대 2회 | **사실 (코드)** | `guarded_write`가 1차 Ack의 pending 토큰으로 2차 validate/write/ack를 중첩 |
| 8 | 시간 추론 3곳 | **사실 (코드)** | `wakeLeadMs`, `duplicates`, `plannedFire` + `maxSleepMs` |
| 9 | 기존 engine 58 + core 26 테스트 유지 | **부분 (문서/코드)** | 소스의 `@Test` 선언 수는 58+26. 실제 `swift test` 실행은 26 tests/8 suites. "58+26"은 실행 수가 아님 |
| 10 | Python 37 tests OK | **반박 (실행)** | `python3 -m unittest discover -s tools -p 'test_*.py'` → **66 tests OK** |
| 11 | 26 suites/156 scenarios/10k histories | **부분 (실행)** | 156 scenarios/10k histories는 맞지만 **26 suites가 아니라 26 tests in 8 suites** |
| 12 | 스토어 문구 "헬퍼 1회/3초/릴스 프리셋" 충돌 | **사실, 더 심각 (문서)** | `release/store-copy.json`의 **공개 설명**과 심사 노트 모두 해당. 선택적 doc 충돌이 아니라 라이브 출시 차단 |
| 13 | 위젯 "밝기를 골라 주세요" | **사실 (코드)** | `ios/App/ReelDimWidget/ReelDimWidget.swift:163` |
| 14 | U6 "절대 어두운 채 남지 않음" 충족 | **반박 (코드/문서)** | 위젯 OFF는 `.shortcut(observed:nil)`로 실제 write 없음(F3). 10/30 기기 로그에도 15%에 남은 사례 |
| 15 | U18 "로직 수정이 재설치 없이 반영" 개선 | **부분 (코드)** | `ScreenBrightness.screen`은 `foregroundActive`만 사용. 백그라운드 AppIntent는 write 불가. 단축어가 여전히 Set Brightness/조건문을 보유 |
| 16 | "자동화 3개가 최소" | **반박 (코드/제품)** | 전역 B는 알림 출처 앱을 모름 → 앱별 알림 토글 붕괴. 기능 유지 시 N+2 |
| 17 | "깜빡임 0" 수용 기준 | **반박 (문서/구조)** | C와 B의 실행 순서 경합은 남음. `01_functional_spec.md` §12도 "거의 동시에 오면 약 1초 밝아질 수 있다"고 명시 |
| 18 | "시간 추론 0" | **수정 (구조)** | C도 배너 마감에 맞춘 타이머. 실제 개선은 "분류용 시간 추론 0 + C의 sleep이 B를 막지 않음" |
| 19 | "402부 로직 복제" | **과장 (코드)** | 402개는 하나의 생성기가 2×199+4로 만든 산출물. 해시 검증(`tools/verify_automation_templates.py`)도 있음. 진짜 중복은 설치된 자동화 |
| 20 | iOS 27 최소 버전 리스크 | **사실, 과소평가 (코드)** | `ios/App/project.yml` deploymentTarget 27.0. 2026-10 기준 iOS 27 설치 기반은 아직 작음 |
| 21 | `release/STATUS.md`가 1.0.1 build 9 상태 | **반박 (문서)** | STATUS는 1.0.0(2), 1.0.1(4) Android, 1.1.0을 언급. build 9 기록은 INDEX에만 있음 |
| 22 | 저장소 `.md` 57개 | **부분 (실행)** | 새 보고서 추가 전 58개. 추가 후 59개 |

---

## 3. 12 Pro에서 확인한 것

### 3.1 자동화 인벤토리 — 2N이 맞다

기기 Shortcuts 자동화 화면:

| # | 트리거 | 이름 | 상태 |
|---|---|---|---|
| 1 | Instagram 앱이 열리거나 닫힐 때 | MolReel - 인스타그램 - 앱을 열고 나갈 때 | ON |
| 2 | X 앱이 열리거나 닫힐 때 | MolReel - 엑스 - 앱을 열고 나갈 때 | ON |
| 3 | setlog 앱이 열리거나 닫힐 때 | MolReel - 셋로그 - 앱을 열고 나갈 때 | ON |
| 4 | **2개의 앱 중 하나에서** 알림을 받을 때 | MolReel - 인스타그램 - 알림이 올 때 | ON |
| 5 | **2개의 앱 중 하나에서** 알림을 받을 때 | MolReel - 엑스 - 알림이 올 때 | ON |
| 6 | **2개의 앱 중 하나에서** 알림을 받을 때 | MolReel - 셋로그 - 알림이 올 때 | ON |

이 화면은 두 주장을 동시에 증명한다.

- **2N 팬아웃은 실재한다.** 3앱에 6개, 20앱이면 40개.
- **알림 트리거의 다중 앱 선택은 실재한다.** 각 알림 자동화가 "대상 앱 + MolReel" 2개를 구독한다.

그리고 중복 처리 부채의 원인도 그대로 보여준다. MolReel이 배너 종료 알림 1개를 보내면 4·5·6번이 동시에 깨어난다. 이 3중 실행을 걸러내기 위해 `BannerEndTimer.classifyRun`의 `duplicates`와 10초 억제가 존재한다. **중복 처리는 기능이 아니라 팬아웃이 만든 세금**이라는 원 제안서의 지적은 정확하다.

### 3.2 iOS 27의 자동화 생성 모델이 바뀌었다

기기에서 확인한 iOS 27 Shortcuts는 예전처럼 "자동화 탭 → + → 트리거 선택"이 아니라, **단축어를 만든 뒤 상단에 트리거를 붙이는** 모델이다. 자동화 탭은 결과 목록이다.

이것은 원 제안서에 없는 UX 변경이다. 현재 [`shortcuts/MULTI_TARGET.md`](../../shortcuts/MULTI_TARGET.md)의 "가져온 자동화의 자동화 스위치를 켜요" 안내는 iOS 27의 새 모델과 맞는지 재검증해야 한다. 가져온 단축어에 트리거가 이미 붙어 있으면 자동화 목록에 나타나지만, 사용자가 "새 자동화"를 처음부터 만드는 경우의 안내는 달라져야 한다.

### 3.3 앱 상태 — "연결됨"은 여전히 과거형이다

앱 화면에서 확인한 값:

- 대상 3개 전부 **"연결됨"**
- 자동 밝기 낮추기 **ON**
- 낮출 밝기 **15%**
- 지금 밝기 **50%**

중요한 것은 "연결됨"이 **현재 자동화가 켜져 있다는 증거가 아니라는 점**이다. 앱은 Shortcuts의 자동화 스위치를 읽을 수 없고, 과거 실행 이력으로 추정한다. 원 제안서 R3의 지적은 기기에서 그대로 재현된다.

또한 Instagram을 프로그램matic launch로 열었을 때 자동화가 발화하지 않아 앱은 50%에 그대로 있었다. 이 사실은 두 가지를 말해준다.

- 개인용 자동화는 "사용자가 앱을 여는" 경로에서만 발화한다. 자동화/URL 실행은 같은 경로가 아니다.
- 따라서 자동화의 실제 동작을 측정하려면 **사람이 홈 화면에서 앱을 여는** 경로를 써야 한다.

---

## 4. 원 제안서가 맞는 부분

### 4.1 R1 — 요청값을 관측값으로 쓰는 계약 결함

```swift
// ios/App/ReelDim/Intents/AutomationIntents.swift:161-164
} else if let validatedBrightness {
    // Set Brightness just ran with this level; the next run's own reading catches any later change.
    observed = validatedBrightness
}
```

생성기는 항상 `validatedBrightness = allowed`를 넘긴다(`tools/generate_target_shortcuts.py:109-110`). 즉 **"15%로 써라"라고 요청한 값이 "15%가 관측됐다"로 원장에 기록**된다. `Engine.verification`은 `preimage != observed`만 보므로 항상 COMMITTED가 된다.

이 한 줄이 오염시키는 것:

- 복구 성공/실패 판정
- 사용자가 밝기를 올렸는지(취소) 판정
- `BYPASSED`/`USER_CONTROLLED` 전이
- "연결됨"의 근거

원 제안서의 지적은 정확하다. 더 깊은 층위도 맞다. iOS는 물리 휘도를 노출하지 않고, `UIScreen.brightness`는 우리가 쓰는 그 스칼라값이다. 자동 밝기·True Tone이 만드는 실제 어둡기는 원장에 없다. **제품의 핵심 루프가 OS가 제공하지 않는 관측에 의존**한다.

### 4.2 R2 — 앱 단위 팬아웃

기기에서 2N을 확인했다. 파생 증상도 원 제안서와 일치한다.

| 증상 | 실제 원인 |
|---|---|
| 알림 2·4가 감광 안 됨 | 10초 duplicate 억제가 정상 배너를 삼킴 |
| B3/B4 깜빡임 (15→60→15) | 이전 실행이 sleep 중이라 다음 배너 실행이 큐에 밀림 |
| 마지막 복구 39초 | 3개 자동화 × 직렬 실행 × 왕복 5회 |
| "연결됨"이 거짓 | 앱별 이력 기반 추정 |
| 앱 추가할 때마다 설치 2회 | 트리거가 앱 단위로 쪼개져 있음 |

### 4.3 R3 — 진실의 단일 소스 부재

- 설치 상태: iOS API 없음 → 이력으로 추정 (UI에 단정적으로 "연결됨")
- 스토어 문구: "헬퍼 1회", "3초", "릴스 프리셋 유지" — 현재 코드와 불일치
- 위젯 문구: "밝기를 골라 주세요"
- 위젯 OFF: `.shortcut(observed:nil)`로 상태만 바꾸고 실제 복구 write를 하지 않음

### 4.4 P0 → P1 순서, 엔진 유지

- P0(계약) 없이 P1~P2를 하면 "빠르지만 거짓인 시스템"이 된다는 판단은 옳다.
- Reducer·Engine·Store·원장을 버릴 필요가 없다는 판단도 옳다. 테스트 26개가 통과하고, 세션/홀드/저널 구조는 자산이다.
- 전면 재작성이 아니라 **어댑터와 트리거만 접는** 방향도 옳다.

### 4.5 C 전용 자동화의 근거

[`01_functional_spec.md` §12](../../01_functional_spec.md)에 기록된 10/31 비교 실험은 이 보고서에서 가장 강한 증거다.

- 열기/나가기를 두 자동화로 나눠도 iOS 지연은 줄지 않았다(빠른 전환 16회 중 정시 8회로 동일).
- **배너 끝 복구를 전용 자동화 하나로 받으면 알림당 실행이 4회→2회, 연속 알림 5개 지연 총합 98초→16초, 마지막 복구 39초→17초**였다.

이것은 "자동화 수를 줄이면 빨라진다"가 아니라 **"같은 이벤트에 깨어나는 실행 수를 줄이면 빨라진다"**는 것을 보여준다. 원 제안서의 P1(C 분리)은 이 실험으로 정당화된다.

---

## 5. 반박 — "3개가 최소"는 기능을 판 값이다

### 5.1 전역 B는 알림 출처 앱을 모른다

원 제안서의 목표 구조는:

- A: 앱 열기/닫기 (대상 전체) — 1개
- B: 알림 (대상 전체, MolReel 제외) — 1개
- C: 알림 (MolReel만) — 1개

이다. 여기서 B가 "대상 전체"를 한 자동화로 구독하면, **어느 앱의 알림이 왔는지 앱이 알 수 없다.** 알림 트리거의 `SelectedApps`는 배열이지만, Shortcut Input으로 앱 번들 ID나 출처 앱이 전달된다는 근거가 없다. iOS 27 베타 보고에서는 title/body가 빈 값이었다. `Conditions[Body]`는 필터일 뿐 입력이 아니다.

그 결과:

- Instagram 알림에만 감광을 켜고 X 알림은 끄고 싶어도, B는 "대상 중 하나"의 알림이면 감광한다.
- `Target.notification` 토글은 UI에만 존재하고 실제로는 전역 동작이 된다.
- FR-19("각 대상은 진입/알림 트리거를 개별로 가진다"), FR-23("대상별 준비 상태"), U8("다중 앱 일관성")과 충돌한다.

원 제안서 §15는 FR-18/FR-23 개정을 "사용자 승인 필요"로 표시했지만, §5의 목표 구조는 그 승인 없이 전역 B를 전제한다. **내부 모순**이다.

### 5.2 실제 최소 옵션

| 설계 | 앱 자동화 | 알림 자동화 | 복구 | 총합(3앱) | 총합(20앱) | 앱별 알림 토글 | 비고 |
|---|---:|---:|---:|---:|---:|---|---|
| 현재 2N | N | N | 0 | 6 | 40 | **유지** | 가장 느리고 설치 많음 |
| 원 제안서의 3 | 1 | 1 | 1 | 3 | 3 | **상실** | 가장 단순, 기능 축소 |
| **권장 N+2** | **1** | **N** | **1** | **5** | **22** | **유지** | 기능과 설치의 균형 |
| 앱 다중 선택 실패 시 | N | N | 1 | 7 | 41 | 유지 | 사실상 현재와 동일 |

**권장안은 N+2다.**

- A: 전역 앱 트리거 1개 (다중 앱 선택)
- B: 알림을 켠 앱마다 1개 (출처 앱을 정확히 아는 유일한 방법)
- C: MolReel 전용 복구 1개

3앱이면 5개, 20앱이면 22개. 현재 6/40보다 확실히 줄고, 앱별 알림 토글도 유지된다.

원 제안서의 "3"은 **전역 알림 토글로 제품을 바꾸는 결정**일 때만 맞다. 그 경우 UI에서 "알림 감광"을 앱별 토글이 아니라 전역 토글로 바꾸고, 마케팅 문구도 "선택한 앱의 알림"이 아니라 "대상 앱 중 하나의 알림"으로 정정해야 한다.

### 5.3 앱 트리거 다중 선택은 "미검증"이 아니라 "확인 필요"

공개 근거(Reddit TIL, "When any app is opened/closed" 다중 선택)로는 iOS Shortcuts의 앱 트리거가 다중 앱을 지원한다. 다만 현재 생성기는:

```python
# tools/generate_target_shortcuts.py
trigger = {
    "WFTriggerIdentifier": "WFAppInFocusTrigger",
    "WFTriggerSerializedParameters": {
        "WFAppState": "both",
        "WFSelectedApps": selected   # 단일 dict
    }
}
```

처럼 **단일 dict**를 쓴다. 다중 선택을 하려면 알림 트리거처럼 **배열**로 바꾸고, 기기에서 가져오기·실행을 검증해야 한다. 이것은 UI 설정이 아니라 **생성기/포맷 변경**이다.

또한 전역 A는 `Get Current App`의 **표시 이름**으로 대상을 매핑한다. 현재 코드도 `front == own` 문자열 비교를 한다. 앱 이름이 로컬라이즈되거나("X" vs "X (Twitter)") 바뀌면 매핑이 깨진다. 전역 A는 설치 수를 줄이는 대신 **정확성 위험**을 늘린다. 이 위험은 원 제안서에 없다.

---

## 6. 반박 — 병목은 AppIntent가 아니라 밝기 액션이다

원 제안서는 복잡도 회계에서 "AppIntent 14→2"를 강조한다. 하지만 12 Pro에서 측정된 지연의 주원인은 **`is.workflow.actions.getdevicedetails`(현재 밝기)와 `is.workflow.actions.setbrightness`의 rate limiter**다.

- 같은 동작을 5회 초과하면 iOS가 1·2·4·8·16·30초씩 지연시킨다.
- 10/31 실험에서 앱 열기/나가기를 2개 자동화로 나눠도 지연은 줄지 않았다(16회 중 정시 8회).
- 반면 배너 끝 복구를 전용 자동화로 분리해 **실행 수를 4→2로 줄이자 98초→16초**가 됐다.

즉 최적화 목표는 "AppIntent 수"가 아니라:

1. **이벤트당 단축어 실행 수** (특히 MolReel 알림에 3개가 동시에 깨어나는 것)
2. **이벤트당 `Get Brightness`/`Set Brightness` 횟수**
3. **한 실행 안의 두 번째 write 제거**

이다. 원 제안서의 P1(C 분리)이 P2(앱 트리거 통합)보다 먼저인 이유도 이것이다. P2는 설치 UX를 줄이지만, 지연의 주원인은 P1이 해결한다.

---

## 7. 반박 — "깜빡임 0"과 "시간 추론 0"은 보장이 아니다

### 7.1 깜빡임 0은 구조적으로 보장할 수 없다

C(복구)와 B(새 배너)가 경합할 때:

- B가 먼저 실행되어 새 window를 등록하면 → C의 `endNotificationWindows(through:)`가 새 window를 건드리지 않아 깜빡임 없음.
- C가 먼저 실행되어 복구 write를 하면 → 그 뒤 B가 감광 write를 해서 **15→60→15**가 된다.

B4 push가 B3 복구보다 먼저 도착해도, B4의 Intent가 복구 뒤에 도착하면 엔진은 B4를 모른다. 이것은 자동화를 어떻게 쪼개도 **실행 순서 경합**이다. [`01_functional_spec.md` §12](../../01_functional_spec.md)도 "배너가 복구 실행과 거의 동시에 오면 약 1초 밝아질 수 있다"고 명시한다. 원 제안서의 "12 Pro 3회 연속 배너에서 깜빡임 0" 수용 기준은 사양과 모순된다.

현실적인 수용 기준:

- 5연속 배너에서 **밝은 구간 p95 < 1.2초**, 발생률 < 10%
- 또는 "깜빡임 0"이 아니라 "복구 지연 p95"와 "놓친 감광률"로 평가

### 7.2 "시간 추론 0"은 수사다

C는 배너 마감에 맞춰 예약된 **로컬 알림**으로 깨어난다. 그 자체가 타이머다. 알림 전달은 0.5~1.0초 늦고, 정확히 맞추려면 C 안에서 짧게 sleep해야 한다. 원 제안서의 "시간 추론 0"은 다음처럼 정정해야 한다.

> **분류를 위한 시간 추론 0. 복구 시각을 위한 타이머 1. C의 sleep은 B를 막지 않는다.**

이것이 실제 개선이다. C가 자는 동안 B는 새 배너를 처리할 수 있다. 현재 구조의 문제는 sleep 자체가 아니라 **B와 C가 같은 자동화를 공유해 sleep이 B를 막는 것**이다.

---

## 8. 반박 — "402부 로직 복제"는 과장이다

- 402개 = 2개 템플릿 × 199앱 + 레거시 4개.
- 하나의 [`tools/generate_target_shortcuts.py`](../../tools/generate_target_shortcuts.py)가 생성한다.
- [`tools/verify_automation_templates.py`](../../tools/verify_automation_templates.py)가 서명된 그래프와 해시를 검증한다.
- 번들 크기는 7.9MB로, 앱 전체에서 치명적이지 않다.

따라서 "로직이 402부 복제되어 배포된다"는 표현은 **소스 코드** 기준으로는 과장이다. 진짜 문제는:

1. **설치된 자동화**가 앱마다 2개씩 늘어나는 UX
2. 이미 설치된 사본은 앱 업데이트로 갱신되지 않는 **배포 드리프트**
3. 402개 리소스의 빌드/서명/검증 비용

이다. 복잡도 회계는 "파일 수"가 아니라 **"설치된 자동화 수"와 "이벤트당 실행 수"** 로 바꿔야 한다.

---

## 9. 반박 — U6/U18/"연결됨"은 아직 부분이다

### 9.1 U6 — 위젯 OFF는 실제 복구를 하지 않는다

[`ios/App/ReelDim/Intents/ToggleWidgetTargetIntent.swift`](../../ios/App/ReelDim/Intents/ToggleWidgetTargetIntent.swift)는:

```swift
_ = engine.dispatch(.settingsChanged(SettingsPatch(targets: targets)),
                    actuator: .shortcut(observed: nil))
```

`Actuator.shortcut(observed:)`는 `write: nil`이다([`Engine.swift:22`](../../ios/ReelDimCore/Sources/ReelDimEngine/Engine.swift)). 즉 위젯에서 OFF하면 상태만 바뀌고 **실제 화면 복구 write는 없습니다.** F3는 여전히 열려 있다. 원 제안서의 U6 "충족"은 성립하지 않는다.

위젯 확장에서 `UIScreen.brightness`를 직접 쓰는 것도 안전하지 않다. 위젯은 별도 프로세스이고, `ScreenBrightness.screen`은 `foregroundActive` 씬만 찾는다. 현실적인 해결은:

- OFF 시 "복구 대기" 상태를 명확히 표시하고, 앱을 열면 복구
- 또는 로컬 알림으로 C 자동화를 깨워 복구 (플랫폼 우회에 가까움)
- "위젯 OFF가 즉시 복구한다"고 약속하지 않기

### 9.2 U18 — 단축어는 여전히 미니 프로그램이다

[`ios/App/ReelDim/UI/AppModel.swift:353-357`](../../ios/App/ReelDim/UI/AppModel.swift)의 `ScreenBrightness.screen`은:

```swift
UIApplication.shared.connectedScenes
    .compactMap { $0 as? UIWindowScene }
    .first(where: { $0.activationState == .foregroundActive })?.screen
```

백그라운드 AppIntent에는 `foregroundActive` 씬이 없다. 그래서 앱은 백그라운드에서 밝기를 쓸 수 없고, 단축어의 `Set Brightness`가 필요하다. 현재 단축어는 여전히:

- `Get Brightness`
- `Get Current App` (앱 트리거)
- `HandleConfiguredAppIntent`
- 조건문
- `Set Brightness`
- `AcknowledgeOperationIntent`
- 중첩 조건문/2차 write
- `CompleteAutomationConnectionIntent`

을 포함한다. 이것은 "로직이 앱 안에 있어 자동 반영"이 아니라 **프로토콜이 단축어에 얼어붙는** 구조다.

U18을 실제로 개선하려면:

- `Reconcile` 1회 + `Set Brightness` 1회 + `DidWrite` 1회로 단축어를 **2~3 액션**으로 축소
- 토큰/프로토콜에 버전을 넣고, 구버전 단축어를 감지
- 앱이 백그라운드 write를 할 수 있는지 실기기 프로브 (현재 코드상 불가능에 가까움)

### 9.3 "연결됨"은 현재형이 아니다

전역 3증거(A/B/C 각 1회)로 바꿔도 **과거형**이다. 앱은 자동화 스위치를 읽을 수 없다. UI는:

- "연결됨" (X)
- "마지막 실행: 10/31 18:20 · 3일 전" (O)
- "최근 24시간 내 확인됨" (O)
- "한 번도 실행 안 됨" (O)

처럼 **시각과 신선도**를 보여줘야 한다. 원 제안서의 P3 "전역 readiness 3개 항목"은 방향은 맞지만, 문구는 여전히 현재형이다.

---

## 10. 스토어 문구는 P0다

> **2026-10-31 정정 완료:** 17개 로케일 `iosDescription`과 `reviewNotes`에서 helper/3초/iOS Reels 주장을 제거했다. 아래는 **발견 당시 기록**이며, 현재 `store_copy check`는 0 problems다.

당시 [`release/store-copy.json`](../../release/store-copy.json)의 **공개 iOS 설명**:

> "Add the supplied MolReel **helper once**, then import the ready-made automations..."
>
> "The existing **Instagram Reel-notification preset is retained**. In that preset, opening Instagram within 45 seconds of a matching notification may dim..."

현재 코드:

- 공용 helper는 `be0b198`에서 제거됨. 각 템플릿이 self-contained.
- Reels 프리셋은 10/29에 `entry`로 은퇴(`AppModel.retireReels`). `verifiedWording`은 저장된 값을 `entry`로 옮기고 false로 지움.

심사 노트:

> "import the supplied MolReel **helper once**..."
>
> "A real Instagram DM banner lowered to 15% and restored after the **3-second timer**."

현재 기본 배너 시간은 **7초**다(3초는 10/28에 폐기). helper도 없다.

이것은 "읽을 때 주의"할 문서가 아니라 **App Review와 사용자 신뢰에 직접 영향을 주는 라이브 문구**였다. 2026-10-31에 17개 로케일을 고쳤고, 콘솔 입력 전 `store_copy check`와 실제 콘솔 대조를 한 번 더 확인한다.

추가로 (2026-10-31 정정 완료):

- 위젯 "밝기를 골라 주세요" → "복구가 필요해요" (17개 로케일)
- [`RELEASE_PLAN.md`](../../RELEASE_PLAN.md)(10/12, Instagram 단일) 상단에 폐기 배너 추가
- [`release/STATUS.md`](../../release/STATUS.md)에 1.1.0(10) 부분 기기 검증 기록
- INDEX의 MD 수·줄 수·상태를 실제 값으로 갱신

---

## 11. iOS 27 전용 + 199개 카탈로그는 문서에 없는 전략 리스크다

- [`ios/App/project.yml`](../../ios/App/project.yml): `deploymentTarget: iOS 27.0`
- [`catalog/apps.json`](../../catalog/apps.json): 앱 199개
- iOS는 설치 앱 열거 API가 없어 카탈로그 + 직접 입력에 의존

이 두 가지는 "설치 3개"보다 더 큰 도달 범위 문제다. 2026년 10월 기준 iOS 27은 출시 한 달 남짓이므로, 잠재 사용자 대부분이 iOS 26 이하일 수 있다. [`ios/ReelDimCore/Package.swift`](../../ios/ReelDimCore/Package.swift)는 iOS 17을 지원하므로, 실제로 iOS 27 전용 API를 쓰는지 확인하고 **배포 타깃을 iOS 18/17로 낮출 수 있는지** 검토할 가치가 있다.

또한 199개 카탈로그에 없는 앱은 사용자가 선택할 수 없다. "직접 입력"이 UI에 있는지 확인하고, 없다면 번들 ID 직접 입력 또는 더 넓은 카탈로그가 필요하다. 원 제안서의 U11 "대상 최대 20개"는 맞지만, **카탈로그 커버리지**는 별도 요구다.

---

## 12. 실제 최적 아키텍처 (수정 제안)

### 12.1 iOS — N+2, 2 Intent, 1 read/1 write

```text
L1 Trigger (Shortcuts)
  A: 앱 열기/닫기 (대상 전체, 다중 선택)         ×1
  B: 알림 (알림을 켠 앱마다)                     ×N
  C: 알림 (MolReel 전용, 배너 마감)              ×1
  총 N+2 (3앱=5, 20앱=22)

L2 Port (AppIntent ×2)
  Reconcile(kind, front, at, brightness)
    → Action{token, level} | nil
  DidWrite(token, claimedLevel)
    → EFFECT_CLAIMED (관측 아님)

L3 Decision (Engine + Reducer + Store + Journal)  유지
L4 Effect
  Get Brightness (1회/run)
  Get Current App (A만)
  Set Brightness (1회/run)
```

**Invariants:**

- I1: 관측은 `(value, source, at)`. 출처 없으면 관측 아님.
- I2: write는 자기 증거가 아님. `DidWrite`는 `EFFECT_CLAIMED`까지만. `COMMITTED`는 **다음 실행의 독립 읽기**에서만.
- I3: 시간은 엔진 시계. C의 sleep은 허용하되 B를 막지 않음.
- I4: 세션 1개, 대상 1개, 진행 중 write 1개.

**단축어 예산:**

- A: `Get Brightness` → `Get Current App` → `Reconcile` → 조건 → `Set Brightness` → `DidWrite` (6 액션)
- B: `Get Brightness` → `Reconcile` → 조건 → `Set Brightness` → `DidWrite` (5 액션)
- C: `Reconcile(.deadline)` → 조건 → `Set Brightness` → `DidWrite` (4 액션)
- 중첩 2차 write 없음. duplicate 분류 없음. MolReel 알림은 C만 깨움.

**주의:**

- 전역 A는 `Get Current App`의 표시 이름 매핑이 필요. 로컬라이즈/이름 변경/중복 이름을 테스트. 불안정하면 A를 앱별로 유지(2N+1)하는 편이 정확.
- C가 복구 write를 할 때 새 B가 이미 등록됐는지 확인하는 토큰 규칙 유지.
- 구버전 단축어 호환: 기존 14 Intent는 남기되 `isDiscoverable = false`로 피커에서 숨김.
- 업그레이드 경로: 기존 2N 자동화를 앱이 삭제할 수 없음. "이전 자동화 끄기" 안내 + 새 A/B/C 설치 체크리스트가 필요.

### 12.2 Android — 전역 밝기보다 오버레이가 낫다

현재 Android는 `WRITE_SETTINGS` + `Settings.System.SCREEN_BRIGHTNESS`로 **전역 밝기**를 바꾼다. 그래서 iOS와 같은 소유권/기준값/자동 밝기 복구 문제가 생긴다.

이 제품의 목적(특정 앱에서 눈이 편한 밝기)에는 **`TYPE_APPLICATION_OVERLAY` 오버레이**가 더 적합하다.

- 대상 앱 위에만 반투명 검정을 그려 감광
- 시스템 밝기를 건드리지 않음 → 자동 밝기와 충돌 없음, 전역 복구 불필요
- 시스템 최소 밝기보다 더 어둡게 가능
- 앱을 나가면 오버레이만 제거 → 복구가 즉시·국소적

비용:

- `SYSTEM_ALERT_WINDOW` 특별 권한
- 포그라운드 서비스(`specialUse` 또는 적절한 타입) + Play Console 선언
- 보안 창(`FLAG_SECURE`)에서는 오버레이가 가려질 수 있음
- LCD에서는 백라이트를 줄이지 않음(체감 밝기만 감소)
- Play 정책상 "핵심 기능" 입증 필요

오픈소스 근거:

- **Red Moon**(LibreShift): 오버레이 + 앱별 일시정지 + 스케줄. 현재 유지보수 중단.
- **EcoDimmer**: 프라이버시 우선 오버레이.
- **Twilight**: 451k ratings. 오버레이/블루라이트 필터의 대중성 증거.

권장:

- Android는 **오버레이를 기본 효과**로, `WRITE_SETTINGS`는 폴백으로.
- Reducer의 세션/홀드/알림 window는 유지하되, 효과 어댑터를 `BrightnessEffect` / `OverlayEffect`로 분리.
- Galaxy SM-F707N/Android 13에서 보안 창·배터리·Play 정책을 먼저 실험.
- iOS와 Android에 같은 효과 모델을 강제하지 않기.

이것이 원 제안서의 가장 큰 구조적 누락이다. 원 제안서는 iOS 중심으로 "자동화 3개"를 최적화하지만, Android에는 전역 밝기 대신 오버레이라는 더 나은 선택지가 있다.

---

## 13. 경쟁사·시장 분석

### 13.1 경쟁 지형

| 경쟁자 | 방식 | 강점 | 약점 / MolReel과의 차이 |
|---|---|---|---|
| iOS Screen Time / App Limits / Downtime | 앱 차단/시간 제한 | 무료, 시스템 통합 | 감광이 아니라 차단. 알림 단위 아님 |
| iOS Night Shift / Reduce White Point | 전역 색온도/휘도 | 무료, 즉시 | 앱별 자동화 없음. Reduce White Point는 수동 |
| Android Digital Wellbeing / Bedtime / Extra dim | 전역 감광/그레이스케일 | 무료, 시스템 | 앱별/알림별 자동화 없음 |
| **one sec** | 앱 열기 전 호흡/일시정지 | 강한 브랜드, 행동 습관 | 감광이 아니라 마찰. 알림 단위 아님 |
| **Opal** | 앱 차단/스크린타임 | 프리미엄 브랜드 | 차단 중심. 감광 아님 |
| **Twilight** | 오버레이/블루라이트 | 451k ratings, 성숙 | 시간/전역 중심. iOS 앱별 자동화 없음 |
| **Red Moon** | 오버레이 + 앱별 pause | 오픈소스, 정확한 개념 | 유지보수 중단, Android 전용 |
| **Dimmer / Iris** | 전역 밝기/필터 | 단순 | 앱별/알림별 자동화 없음 |
| **DIY Shortcuts** | 앱 열기/알림 + Set Brightness | 무료, 네이티브 | 직접 조립, 복구/원장 없음. **가장 직접적인 대체재** |

MolReel의 진짜 경쟁자는 Twilight가 아니라 **Shortcuts DIY**다. 기술 사용자는 앱 열기 자동화 + `Set Brightness` 3~4 액션을 10분이면 만든다. MolReel의 가치는 그 조립을 대신하고, **복구 원장·미확인 write 보호·알림 마감·다중 앱·위젯**을 제공하는 데 있다. 그런데 현재 설치는 앱당 2개 + helper + 권한으로 DIY보다 더 번거롭다. **N+2는 경쟁력의 문제이지 단순 UX 개선이 아니다.**

### 13.2 시장 수치

2026년 3자 통계(주의: 1차 데이터 아님):

- Instagram 사용자 평균 **33분/일**, Gen Z **53분/일**
- Reels는 Instagram 체류 시간의 **46%**
- 18–24세는 Reels **44분/일**, 35세 이상 **18분/일**
- 전 세계 소셜 미디어 평균 **2시간 21분/일**

시사점:

- 눈 피로/야간 시청 문제는 넓고 지속적이다.
- 그러나 "밝기 조절"은 무료/내장 기능이 많아 **지불 의향이 낮다.**
- MolReel은 무료·광고 없음이므로 성공 지표는 ARPU가 아니라 **설치 완료율, 7일 리텐션, 복구 실패율, 자동화 유지율**이다.
- iOS 27 전용 + 199개 카탈로그는 TAM을 크게 줄인다. 배포 타깃 하향과 카탈로그 확장이 성장의 선행 조건이다.
- "MolReel"이라는 이름은 기능을 설명하지 않는다. 스토어 부제/키워드에 "screen dimmer / brightness / Reels / night"를 명시해야 한다.

### 13.3 경쟁 리스크

- Apple이 Shortcuts에 네이티브 "앱별 감광" 액션을 추가하거나 Screen Time에 감광을 통합하면, MolReel의 트리거 가치는 급감한다.
- Android OEM의 "Extra dim"/Bedtime이 이미 전역 감광을 제공한다.
- 따라서 해자는 "감광" 자체가 아니라 **복구 안전성(원장), 알림 단위 정확성, 설치 단순성, 크로스 앱 프로필**이다. 원 제안서의 P0/P1이 이 해자를 강화한다.

---

## 14. 공식 가이드·오픈소스 근거

### Apple

- [`UIScreen.brightness`](https://developer.apple.com/documentation/uikit/uiscreen/brightness): 메인 스크린만, 0.0–1.0. **변경은 기기 잠금 전까지 유지되며, 앱을 닫아도 유지된다.** 따라서 복구가 실패하면 사용자는 어두운 화면에 남는다. 이 제품의 "복구 원장"은 과잉 설계가 아니라 필수다.
- [`AppIntent.supportedModes`](https://developer.apple.com/documentation/appintents/appintent/supportedmodes): foreground/background 모드를 지정. 현재 인텐트는 `openAppWhenRun = false`로 백그라운드 실행. `ScreenBrightness.screen`은 `foregroundActive`만 찾으므로 **백그라운드 인텐트에서 앱이 직접 write하는 것은 현 구조에서 불가능**하다. 원 제안서의 L1 write는 정당화된다.
- [Shortcuts Event Triggers](https://support.apple.com/guide/shortcuts/event-triggers-apd932ff833f/ios): 알림(앱/제목/부제/메시지 필터), 앱 열림/닫힘. 기기에서 알림 다중 앱을 확인했다. 앱 다중 선택은 공개 근거가 있으나 이번 세션 직접 확인은 미완.
- iOS 27 Shortcuts: 자동화를 "단축어 + 상단 트리거"로 만드는 모델. 설치 가이드 갱신 필요.
- App Review Guidelines 4.2(최소 기능), 2.5.1(공개 API). Shortcuts 의존 앱은 "wrapper"로 보일 위험이 있다. 네이티브 원장/위젯/Android 앱을 심사 노트에서 강조해야 한다.

### Android

- [`Settings.System`](https://developer.android.com/reference/android/provider/Settings.System) + `WRITE_SETTINGS`: 전역 밝기, 특별 권한. 자동 밝기와 충돌.
- [`SYSTEM_ALERT_WINDOW` / `TYPE_APPLICATION_OVERLAY`](https://developer.android.com/reference/android/view/WindowManager.LayoutParams#TYPE_APPLICATION_OVERLAY): 다른 앱 위에 오버레이. 화면 감광 앱의 표준 경로.
- [Foreground service types](https://developer.android.com/develop/background-work/services/fgs/service-types): Android 14+ FGS types. `specialUse`는 Play Console 선언과 실제 사용 사례 입증 필요. 현재 앱의 `specialUse`는 심사 리스크.
- Play 정책: 포그라운드 서비스/전체 화면 인텐트 요건, 오버레이 권한의 핵심 기능 입증.
- Galaxy: 사용자의 SM-F707N/Android 13에서 보안 창, 배터리 최적화, FGS 유지, Play 정책을 실기기로 확인해야 한다.

### 오픈소스

- [Red Moon](https://github.com/LibreShift/red-moon): 오버레이 + 앱별 pause + 스케줄. Android에서 "앱별 감광"이 이미 오픈소스로 구현됐다는 증거. 유지보수 중단은 기회.
- EcoDimmer: 현대적 오버레이, 인터넷 권한 없음.
- AdvancedAutoBrightness: 자동 밝기 곡선/그래프. 전역 밝기 제어의 복잡성을 보여줌.
- iOS에는 공개 API 한계로 동등한 오픈소스가 없다. 이 제품의 iOS 구조는 독자적이며, 그만큼 원 제안서의 가치가 있다.

### 참고 링크

- Reddit r/shortcuts, "TIL that I can select multiple apps for a single 'When any app is opened/closed' automation": <https://www.reddit.com/r/shortcuts/comments/18tc6k0/til_that_i_can_select_multiple_apps_for_a_single/>
- Reddit r/shortcuts, iOS 27 notification automation input report: <https://www.reddit.com/r/shortcuts/comments/1u0hpvs/os27_beta_new_automation_to_trigger_shortcuts/>
- Apple Shortcuts User Guide, Add automations: <https://support.apple.com/guide/shortcuts/add-automations-apdfbdbd7123/ios>
- Instagram Reels statistics 2026 (Loopex Digital): <https://www.loopexdigital.com/blog/instagram-reels-statistics>
- Instagram screen time statistics 2026 (Blank Spaces): <https://www.blankspaces.app/blog/instagram-screen-time-statistics>
- Hootsuite Instagram statistics 2026: <https://blog.hootsuite.com/instagram-statistics/>

---

## 15. 우선순위 — 무엇을 먼저 할 것인가

### P0 — 진실·출시 (1~2일, 기기 동작 변화 없음)

1. **스토어 문구 정정**: helper 1회, 3초, Reels preset 유지 삭제. 공개 설명 + 심사 노트 둘 다.
2. **위젯 문구**: "밝기를 골라 주세요" → "복구가 필요해요".
3. **계약**: `AcknowledgeOperationIntent`에서 `validatedBrightness` → `observed` 대체 경로 삭제. `EFFECT_CLAIMED` 도입. `COMMITTED`는 다음 실행의 독립 읽기에서만.
4. **UI**: "복구 완료" 대신 "복구 요청됨(미확인)" 구분.
5. **문서 정합**: 테스트 수(26/8, 66), 402/7.9MB, STATUS build 9, MD 59개.
6. **수용 기준**: 요청값만으로 COMMITTED가 되는 경로 0건. 기존 26 테스트 유지.

### P1 — C 분리 (3~5일, 가장 큰 UX 개선)

1. C 전용 자동화(MolReel 알림만) 추가.
2. B에서 MolReel 제거, `classifyRun`/duplicates 제거.
3. 실행당 write 1회. 중첩 2차 write 제거.
4. 12 Pro에서 5연속 배너 측정:
   - 배너당 실행 수 2
   - 총 지연 / 마지막 복구
   - 밝은 구간 p95, 놓친 감광률
5. **수용 기준**: 98초→16초, 39초→17초 수준 재현. 깜빡임 "0"이 아니라 p95 < 1.2초.

### P2 — 앱 트리거 통합 (3~5일)

1. `WFAppInFocusTrigger` 다중 앱 배열 프로브. 실패 시 앱별 유지.
2. 성공 시 A 1개로 통합, `Reconcile`이 `appId` 대신 `front`만 받도록.
3. **N+2** 설치 플로우. 앱별 알림 B는 유지.
4. **수용 기준**: 앱 3개 추가/제거 시 자동화 수 불변(5 또는 22). 앱 이름 로컬라이즈/중복 테스트.

### P3 — 신뢰·도달 (1주)

1. "연결됨" → "마지막 실행 시각 + 신선도".
2. 위젯 OFF 복구 경로: 즉시 복구를 약속하지 말고 "복구 대기" + 앱 열기 안내.
3. 카탈로그 직접 입력/확장.
4. iOS 배포 타깃 하향 검토(iOS 18/17).
5. Android 오버레이 스파이크: Galaxy에서 보안 창/배터리/Play 정책.

### P4 — 선택 실험

- 앱이 백그라운드에서 `UIScreen.brightness`를 쓸 수 있는지 프로브. 현재 코드상 불가능에 가깝다.
- 가능하면 단축어를 2액션으로 축소, U18을 실제로 달성.
- 불가능하면 U18을 "부분"으로 정직하게 표기.

---

## 16. 문서별 판정

| 문서 | 판정 | 이유 |
|---|---|---|
| [`architecture-unification-2026-10-31/REPORT.ko.md`](../architecture-unification-2026-10-31/REPORT.ko.md) | **방향 70% 맞음, 결론 30% 과장** | R1/R2/R3, P0→P1, 엔진 유지, C 분리는 맞음. "3 최소", "flicker 0", "time 0", "402 복제", U6/U18은 과장/모순 |
| [`01_functional_spec.md`](../../01_functional_spec.md) | **정본, §14 반영** | §12 결정 로그·§14 구조 검증·N+2/A 199개 결과가 실제 근거 |
| [`contracts/domain_contract.md`](../../contracts/domain_contract.md) | **v3.1.0 개정 반영** | `claimedAt` 기반 `EFFECT_CLAIMED`, `COMMITTED` 독립 읽기, `INV-13`~`15` |
| [`release/STATUS.md`](../../release/STATUS.md) | **1.1.0(10) 부분 검증 기록** | 12 Pro 빌드·설치·A/C·B 수동 실행. 실제 배너/삭제는 NOT_RUN |
| [`release/store-copy.json`](../../release/store-copy.json) | **17개 로케일 정정 완료** | helper/3초/iOS Reels 주장 제거. `store_copy check` 0 problems |
| [`shortcuts/MULTI_TARGET.md`](../../shortcuts/MULTI_TARGET.md) | **N+2 절차로 개정** | 전역 A 199개 트리거 등록·ON. 실제 배너·20앱 설치는 NOT_RUN |
| [`reports/shortcut-wiring-audit-2026-10-31.md`](../shortcut-wiring-audit-2026-10-31.md) | **역사 문서** | 기존 402개 접속표. 현재 서명 리소스는 404개 |
| [`reports/device-root-cause-2026-10-30/REPORT.ko.md`](../device-root-cause-2026-10-30/REPORT.ko.md) | **가장 신뢰할 수 있는 실측** | 전이 로그, B3/B4, 39초, 권한창 실패 경로가 구체적 |
| [`reports/root-cause-analysis-2026-10-30/ANALYSIS.ko.md`](../root-cause-analysis-2026-10-30/ANALYSIS.ko.md) | **F1~F10 대부분 유효** | F1은 현재 소스에서 수정됨. F2/F3는 여전히 열려 있음 |
| [`reports/INDEX.md`](../INDEX.md) | **지도로서 유용, 갱신됨** | 59개, build 1.1.0(10), §18 링크 반영 |

---

## 17. 최종 판정

**원 제안서는 "무엇이 근본 원인인가"는 잘 맞혔지만, "무엇이 최소인가"와 "무엇이 보장되는가"에서 과장했다.**

- **맞힌 것**: R1(요청값=관측값), R2(2N 팬아웃), R3(진실 부재), P0→P1, 엔진 유지, C 분리, 10/31 98→16초.
- **틀린 것**: "3개가 최소"(기능 축소), "AppIntent 14→2가 성능"(rate limiter가 병목), "깜빡임 0"(순서 경합), "시간 추론 0"(C도 타이머), "402부 복제"(생성기 산출물), "U6/U18 충족"(위젯/백그라운드 write 한계).
- **빠진 것**: 스토어 문구 P0, iOS 27 전용/199 카탈로그 도달 범위, Android 오버레이, 업그레이드 경로(기존 2N 자동화), 전역 A의 앱 이름 매핑 위험.

**다음 2주에 할 일은 명확하다.**

1. **P0**: 스토어 문구 + EFFECT_CLAIMED/COMMITTED. 기기 동작 변화 없이 "거짓 성공"을 없앤다.
2. **P1**: C 전용 자동화. 12 Pro 5연속 배너로 98→16초를 재현한다.
3. **P2**: 전역 A + N+2. 앱별 알림 토글을 유지한 채 설치를 5/22로 줄인다.
4. **P3**: "연결됨"을 시각 기반으로, 위젯 OFF를 정직하게, 카탈로그/배포 타깃을 넓힌다.
5. **Android**: 오버레이 스파이크를 별도로. iOS의 전역 밝기 모델을 강제하지 않는다.

**가장 큰 한 문장:** 지금 필요한 것은 "더 빠른 3개"가 아니라 **"거짓말하지 않는 2 Intent + 기능을 유지하는 N+2 + 측정 가능한 C 분리"** 다.

---

## 부록 A. 재현 명령과 증거

### A.1 기기·앱 인벤토리

```bash
xcrun devicectl list devices
xcrun devicectl device info details --device 00008101-00040960026A001E
xcrun devicectl device info apps --device 00008101-00040960026A001E | grep -i reeldim
```

Shortcuts 자동화 화면은 PUA READY 후 직접 확인했다. 6개 행, 전부 ON, 알림 행 제목 "2개의 앱 중 하나에서 알림을 받을 때".

### A.2 코드 증거

```bash
grep -n "validatedBrightness" ios/App/ReelDim/Intents/AutomationIntents.swift
grep -n "validatedBrightness=allowed" tools/generate_target_shortcuts.py
grep -n "static func shortcut" ios/ReelDimCore/Sources/ReelDimEngine/Engine.swift
grep -n "foregroundActive" ios/App/ReelDim/UI/AppModel.swift
grep -n "밝기를 골라" ios/App/ReelDimWidget/ReelDimWidget.swift
grep -n "deploymentTarget" -A2 ios/App/project.yml
wc -l ios/ReelDimCore/Sources/ReelDimCore/Reducer.swift
find shortcuts/generated -name '*.shortcut' | wc -l
du -sh shortcuts/generated
```

### A.3 테스트

```bash
cd ios/ReelDimCore && swift test
cd ../.. && python3 -m unittest discover -s tools -p 'test_*.py'
```

이번 세션 결과:

- `swift test`: **26 tests / 8 suites 통과**
- `python3 -m unittest discover`: **66 tests OK**
- 소스의 `@Test` 선언: Engine 58 + Core 26

### A.4 스토어 문구

```bash
grep -n "helper once\|3-second\|Reel-notification preset is retained" release/store-copy.json
grep -n "retireReels\|verifiedWording" ios/App/ReelDim/UI/AppModel.swift
```

### A.5 기기 지연 측정의 한계

프로그램matic launch는 개인용 자동화를 발화시키지 않았다. 앱은 50%에 그대로 있었고, `idevicesyslog`에도 `MolReelTrace`/트리거 전이가 없었다. 실제 지연을 재려면 사람이 홈 화면에서 앱을 여는 경로를 써야 한다. 10/31 98→16초는 [`01_functional_spec.md` §12](../../01_functional_spec.md)의 기록이며 이번 세션의 재현이 아니다.

---

## 부록 B. 이번 세션에서 확정하지 못한 것

| 항목 | 상태 | 확인 방법 |
|---|---|---|
| 앱 트리거 다중 선택 | 공개 근거 있음, 기기 UI 확인 미완 | Shortcuts에서 앱 트리거를 만들고 앱 2개 선택 → 가져오기·실행 |
| 알림 본문 전달 | iOS 27 베타 부정 보고 | 실제 알림으로 Shortcut Input의 title/body 확인 |
| C 분리 후 98→16초 | 원 제안서 §12 기록 | 12 Pro에서 5연속 배너 재측정 |
| Android 오버레이 | 미시험 | Galaxy SM-F707N/Android 13에서 보안 창·배터리·Play 정책 |
| 시장 지불 의향 | 3자 통계만 | 실제 사용자 인터뷰/가격 실험 |
| 앱 이름 매핑 | 미검증 | 로컬라이즈/중복 이름 앱으로 `Get Current App` 값 확인 |

---

## 18. 실행 대장 (2026-10-31)

이 표는 주장·코드·테스트·기기 증거를 한 곳에 묶는다. E0은 경로만, E1은 단위/생성기 테스트, E2는 기기 로그·화면, E3은 NOT_RUN이다.

| 주장 | 코드 경로 | 테스트 | 기기 증거 | 판정 | North Star |
|---|---|---|---|---|---|
| 요청값은 관측값이 아니다 | `Model.swift` `claimedAt`; `Engine.claim`/`claimResolution`; `Reducer.operationEffectClaimed` | `claimAlone…`, `claimThenBaseline…`, `claimIsNotTimedOut…`, `claimedRestore…` | 1.1.0(10) history 21:05:52에 `확인이 필요해요`와 `되돌렸어요`가 함께 기록됨 | **E1 통과, E2 부분** | 과장 없이 보여준다 |
| COMMITTED는 독립 읽기에서만 | `Reducer.operationResult(.verified)`; `Engine.claimResolution` | 62 engine tests | history의 dim/restore 이력, 현재 밝기 50%·세션 없음 | **E1 통과, E2 부분** | 과장 없이 보여준다 |
| 스토어 문구가 코드와 일치 | `i18n/store-*.json`, `i18n/store-shared.json`, `release/store-copy.json` | `store_copy check` 0 problems; 9 tests | 해당 없음 | **E1 통과** | 출시 문구가 코드와 일치 |
| "연결됨"은 과거형 | `TargetsView.status` → `마지막 실행 %@`; `ReelDimWidget.status` → `복구가 필요해요` | UI 코드 경로 | 앱 홈 "마지막 실행 4분 전", "공통 자동화 준비됨" | **E2 통과** | 과장 없이 보여준다 |
| B는 대상 앱만, C는 MolReel만 | `generate_target_shortcuts.py` `build`/`build_global`; `HandleBannerEndIntent` | 27 generator tests | Shortcuts에 B/C/전역 A 카드 생성; B 수동 실행 시 감광·복구 이력 | **E1 통과, E2 부분** | 배너 후 복구 |
| N+2 전역 A | `build_global` `ReelDim-A-Apps`; `HandleConfiguredAppIntent` `appId == "*"` | 199개 트리거 테스트 | Shortcuts 자동화 "199개 중 임의의 앱이 열리거나 닫힐 때" 등록·ON, Instagram entry/exit 발화 | **E2 통과 (트리거 형식)** | 설치 수를 줄인다 |
| 12 Pro 실제 복구 | 설치본 1.1.0(10) | 5연속 배너·X 알림·앱 전환·삭제 | B/C 수동 실행으로 dim/restore 확인. 실제 Instagram 배너는 계정 불일치로 NOT_RUN | **E2 부분** | 실제로 복구된다 |
| 삭제·재설치 | `devicectl uninstall/install` | 1회 | 재설치 후 "앱 고르기", 이전 실행/공통 자동화 표시 없음 | **E2 통과** | 과장 없이 보여준다 |
| 문서 정합 | 이 보고서·정본·INDEX·STATUS | 링크 0건, `git diff --check` 0 | 해당 없음 | **E1 통과** | 문서가 증거와 일치 |

### 18.1 2026-10-31 21:05 실기기 관측

- **설치:** iPhone 12 Pro에 1.1.0(10) 설치. `xcodebuild` 성공, pre-build `Verified 404 signed automation resources`.
- **전역 A:** Shortcuts 자동화 목록에 `199개 중 임의의 앱이 열리거나 닫힐 때`가 등록되어 ON. Instagram entry에서 `MolReelTrace begin app=com.instagram.android event=entry via=app ...`, exit에서 `event=exit via=app front=단축어`가 기록됐다. 199개 다중 선택 형식은 기기에서 수용됐다.
- **전역 C:** C 자동화는 별도 자동화 탭 항목이 아니라 **C 단축어 상단의 내장 자동화**(`앱에서 알림을 수신할 때` → MolReel)다. 2026-11-01 5:43에 이 스위치가 꺼져 있었고, 수동 C 실행만으로 앱이 `준비됨`을 표시한 것은 **P1 거짓 준비**였다. 스위치를 켠 뒤 X B 실행→MolReel 알림→C가 실제로 복구해 밝기 60%로 돌아왔고, 앱의 C 행은 `준비됨`으로 유지된다. `HandleBannerEndIntent`는 활성 window가 있을 때만 실행 기록을 남기고, 완료된 global slot은 사라지지 않고 `준비됨` 행으로 표시하도록 수정·재빌드·설치했다.
- **B:** `MolReel - 인스타그램 - 알림이 올 때`를 실행했다. 앱 기록에 `어둡게 했어요`(20:55:38, 20:55:59), `되돌렸어요`(20:59:49, 21:00:52, 21:00:59, 21:01:06, 21:01:16, 21:05:52)가 남았다. 현재 밝기 50%, 활성 세션 없음.
- **주의:** 21:05:52에 `확인이 필요해요`와 `되돌렸어요`가 같은 초에 기록됐다. 이는 claim이 독립 읽기로 확정되기 전에 복구가 먼저 확인된 경우로, **거짓 성공이 아니라 미확인 상태를 남긴 것**이다. 세션은 복구로 끝났고 화면은 50%로 돌아왔다. 이 순서를 줄이는 것은 P2 후속 과제다.
- **Instagram 실제 알림:** Aside `cdj_studio9`에서 기기 계정 `ongi89324`로 DM 2건을 실제 전송했다(`SENT`, `SENT2`, `direct/t/18142305829548066`). 앱에 Instagram 대상을 추가한 뒤 4:38 무렵 Instagram B `마지막 실행`이 갱신됐고, 기록에 `되돌렸어요` 4:38:20·4:38:28이 남았다. 첫 DM의 실제 트리거→B는 E2다. 두 번째 DM(4:40)의 독립적인 B 발화는 추가 확인하지 못했다.
- **X 실제 알림:** 4:38·4:42에 X 배너를 실제로 관측했다(`2026-11-01-ig-b-run2.png`). X B `마지막 실행`이 1~2분 전으로 갱신됐고, 기록에 `되돌렸어요` 4:38:20·4:38:28이 남았다. **실제 X 알림 트리거→B는 E2**다. 다만 `어둡게 했어요` 커밋 없이 restore만 남아 dim은 claim-only였고, 당시 C 내장 자동화가 꺼져 있어 B→C 전체 경로는 E3였다. 이후 C를 켜고 X B→C 복구를 E2로 확인했다.
- **밝기 부작용:** C 내장 자동화가 꺼져 있던 상태에서 화면이 2%까지 내려갔다. Settings의 `화면 밝기` 슬라이더로 54%까지 직접 복구했다. 전역 C가 실제로 켜져 있지 않으면 B 이후 복구가 보장되지 않는다는 실기기 증거다.
- **C 활성화·B→C:** C 단축어의 `자동화` 스위치를 켜고, X B를 Shortcuts에서 실행해 MolReel 알림을 발생시켰다. C가 이를 받아 복구했고 밝기는 60%로 돌아왔다. 앱 홈은 `앱을 열고 나갈 때 준비됨`+`알림이 사라진 뒤 준비됨`을 함께 표시한다. **B→C 경로는 E2**다.
- **old B 마이그레이션:** 06:54 trace에서 X/Instagram/setlog의 기존 B 자동화가 **MolReel 알림에도 묶여** C 종료 알림 때 다시 실행됐다. 그중 X/setlog B가 새 window를 만들어 C 복구가 **13.34초**(06:54:03.279 begin → 06:54:16.623 restore)로 늘었다. 세 B 트리거에서 MolReel을 제거해 각 대상 앱만 남긴 뒤, 07:22 Instagram B→C는 **6.75초**(07:22:20.149 begin → 07:22:26.904 validate, claim 6.94초)로 돌아왔다. 5연속은 이 1회만 측정했고, Shortcuts 편집기의 추가 실행 제어가 불안정해 나머지 4회는 **NOT_RUN**이다.
- **결론:** 실제 알림 트리거→B는 Instagram·X 모두 E2, C 내장 자동화를 켠 뒤 B→C 1회는 6.75초로 E2다. **실제 외부 알림→B→C 연속·5연속 p95·20앱 설치는 E3**다. 수동 C 실행만으로 준비됨이 되지 않도록 판정을 고쳤고, 완료된 C 행은 `준비됨`으로 유지된다.
- **삭제·재설치:** `devicectl uninstall` → `install` → 실행 후 앱이 **"앱 고르기"** 로 돌아갔고, 이전 "마지막 실행"·"공통 자동화 준비됨"·대상 목록이 남지 않았다. 앱이 삭제 후 연결을 주장하지 않음을 확인했다(E2). 그룹 루트 `reeldim.sqlite`는 devicectl 접근 제한으로 직접 읽지 못했다.
- **마이그레이션 가드:** 새 B가 기존 2앱 알림 자동화에 의해 MolReel 종료 알림에도 실행될 수 있다. `BannerEndTimer.classifyRun(targetOnly:)`에 계획된 발화 시각 ±2초 창을 추가해, 그 창 밖의 새 대상 배너는 `.banner`로 처리하고 `.duplicate`로 억제하지 않게 했다. 가드 추가 후 1.1.0(10)을 재빌드·재설치했고, 최종 화면은 "앱 고르기"다. B/C 실기기 이력은 가드 추가 직전 빌드에서 얻은 것이며, 가드 자체는 E1 코드 경로다.

**현재 판정:** P0 코드·문구, 전역 A/C 준비됨, N+2 트리거 형식, 삭제·재설치, 실제 X/Instagram 알림→B, B→C 1회 6.75초는 기기에서 확인됐다. 실제 외부 알림→B→C 연속·5연속 p95·20앱 설치는 E3로 남는다. 이 항목을 E2로 바꾸기 전에는 "전체 기기 검증 완료"라고 쓰지 않는다.

---

## 부록 C. 문서 지도와의 관계

- 원 제안서: [`reports/architecture-unification-2026-10-31/REPORT.ko.md`](../architecture-unification-2026-10-31/REPORT.ko.md)
- 이 문서: **검증·반박.** 원 제안서의 "3개 최소"를 그대로 구현하지 말 것.
- 제품 명세: [`01_functional_spec.md`](../../01_functional_spec.md)
- 도메인 계약: [`contracts/domain_contract.md`](../../contracts/domain_contract.md)
- 기기 실측: [`reports/device-root-cause-2026-10-30/REPORT.ko.md`](../device-root-cause-2026-10-30/REPORT.ko.md)
- 코드 반례: [`reports/root-cause-analysis-2026-10-30/ANALYSIS.ko.md`](../root-cause-analysis-2026-10-30/ANALYSIS.ko.md)
- 단축어 감사: [`reports/shortcut-wiring-audit-2026-10-31.md`](../shortcut-wiring-audit-2026-10-31.md)
