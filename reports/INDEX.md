# MolReel 문서 지도

최종 갱신: 2026-11-07 · 기준 커밋 `fe3f498` + 미커밋 변경

저장소에 마크다운 문서가 60여 개 있다. **전부 읽을 필요는 없다.** 아래 3단으로 나눈다.

---

## 0. 30초 요약

| 질문 | 문서 |
|---|---|
| "지금 구조가 왜 이렇고 어떻게 바꿀까" | `reports/architecture-unification-2026-10-31/REPORT.ko.md` |
| "그 제안이 정말 최적인가" | `reports/architecture-review-2026-10-31/REPORT.ko.md` |
| "지연 최적화 후보를 전부 비교한 결과" | `reports/latency-comparison-12pro-2026-11-07/REPORT.ko.md` |
| "최종 경량화 제안·B/C 읽기 제한의 직접 근거" | `reports/latency-comparison-12pro-2026-11-07/FINAL-PROPOSAL.ko.md` |
| "공통 B로 자동화3개·연속 알림 실측/남은 X 검증" | `reports/common-b-12pro-2026-11-07/REPORT.ko.md` |
| "독립 C 하이브리드·알림 날짜·백그라운드 쓰기 검증" | `reports/hybrid-notifications-12pro-2026-11-05/REPORT.ko.md` |
| "연속 알림 깜빡임·속도 실측과 수정" | `reports/burst-latency-12pro-2026-11-05/REPORT.ko.md` |
| "이번 레벨 그래프 전환 결과" | `reports/level-graph-12pro-2026-11-04/REPORT.ko.md` |
| "검증 결과가 반영된 정본" | `01_functional_spec.md` §14 · `contracts/domain_contract.md` §11 · `release/STATUS.md` |
| "제품이 뭘 해야 하나" | `01_functional_spec.md` |
| "구현이 어떤 계약을 지켜야 하나" | `contracts/domain_contract.md` |
| "지금 출시 상태" | `release/STATUS.md` |
| "왜 이렇게 됐나(증거)" | `reports/device-root-cause-2026-10-30/`, `reports/root-cause-analysis-2026-10-30/` |

---

## 1. 지금 유효한 문서 (결정·실행용)

| 문서 | 줄 | 역할 | 핵심 |
|---|---|---|---|
| `reports/latency-comparison-12pro-2026-11-07/REPORT.ko.md` | — | **최적화 구현·실측 비교** | 경량B/앱별B/native/Debug·Release·콜드 비교. 교차평균55.5ms 이득이나 변동·조기복원으로 기본승격 안 함; 최종 regularRelease+기존 두앱 B/A/C3개, Python72·기기6 |
| `reports/common-b-12pro-2026-11-07/REPORT.ko.md` | — | **공통 B 부분 통과·배포 미완료** | A/B/C 총3개 ON, Instagram2연속 감광0.818초/복원7.932초·중간 복원 없음; X E2E 미검증·기기 회귀 실행 전 차단·199개 기본 B 부적합 |
| `reports/hybrid-notifications-12pro-2026-11-05/REPORT.ko.md` | — | **최신 후속 12 Pro 실측** | 독립 C+Date+1초 유예, 최종 단일7.837초/경계 무플래시7.800초/5연속 무플래시9.031초, Python68·기기10·코어26; rate limit 잔존 |
| `reports/burst-latency-12pro-2026-11-05/REPORT.ko.md` | — | **1차 12 Pro 실제 DM 실측** | 0.964초 깜빡임 재현→B 대기 제거; 2/5연속·6초 간격 중간 복구 없음. 최종 복구 약 9초·iOS 트리거 rate limit은 남음(로그 `timeout=1`, 단위 미공개) |
| `reports/level-graph-12pro-2026-11-04/REPORT.ko.md` | 66 | **12 Pro 실측** | 레벨 그래프 A/C/B, 자동화 3개 ON, A dim 1500→restore 5500, B 수동 실행, C 안전망 `BANNER_END`, 한계 |
| `reports/architecture-review-2026-10-31/REPORT.ko.md` | 778 | **검증·반박 보고서** | 12 Pro 실기기 재확인, 3-자동화/N+2 논쟁, rate limiter 병목, 스토어 P0, Android 오버레이, **§18 실행 대장(1.1.0(10), 199개 A, B/C 수동, 실제 배너 NOT_RUN)** |
| `reports/architecture-unification-2026-10-31/REPORT.ko.md` | 527 | **최소 아키텍처 제안서** | 근본원인 R1~R3, 목표 구조(자동화 N+2, 3은 전역 토글 시 / Intent 2 / 쓰기 1), U1~U20 요구 대조, F1~F13, FR 영향도, 미충족 5건, P0~P3, **부록 A 검증 정정** |
| `01_functional_spec.md` | 609 | **기능 명세 (단일 진실)** | FR-01~FR-24, §13 다중 앱 모델, §12 결정 로그(append-only, 10/28~11/04), **§14 구조 검증 반영** |
| `contracts/domain_contract.md` | 215 | 도메인 계약 v3.1.0 | 상태·이벤트·불변식. **§11 EFFECT_CLAIMED/COMMITTED, INV-13~15** |
| `contracts/scenario_format.md` | 39 | 시나리오 형식 | `contracts/scenarios/*.json` 해석 규칙 |
| `README.md` | 120 | 프로젝트 개요 | 구조·빌드·테스트 진입점, 2026-10-31 P0/P1 상태 |
| `release/STATUS.md` | 84 | 출시 현황 | **2026-11-04 레벨 그래프 12 Pro 검증**, A/C/B 자동화 3개 ON, 20앱/실제 외부 알림 NOT_RUN |
| `shortcuts/README.md` | 83 | 자동화 설치 안내 | 사용자용 절차 |
| `shortcuts/MULTI_TARGET.md` | 86 | 멀티앱 연결 안내 | 레벨 그래프 N+2 절차, A 199개 트리거 ON, B 수동/C 안전망 12 Pro 확인, 실제 외부 알림/20앱 NOT_RUN |

## 2. 근거 문서 (숫자·반례가 필요할 때)

| 문서 | 줄 | 무엇이 들어있나 |
|---|---|---|
| `reports/device-root-cause-2026-10-30/REPORT.ko.md` | 290 | 12 Pro 실측: 전이 로그, B3/B4 깜빡임, 지연 시간, 화면 기록 |
| `reports/root-cause-analysis-2026-10-30/ANALYSIS.ko.md` | 350 | F1~F10 결함 목록, 코드 반례, `ack-probe`, 감사 시나리오 |
| `reports/shortcut-wiring-audit-2026-10-31.md` | 55 | 기존 번들 단축어 402개 전수 접속표 (역사). 현재 서명 리소스는 404개(전역 A/C 추가) |
| `02_state_machine_test_spec.md` | 1259 | 상태 머신 TC, 통합 테스트 명세 |
| `reports/verification_report.md` | 111 | 검증 보고서 |

> 기기 원본 증거(`*.jsonl`, `*.jpg`, `*.log`)는 `.gitignore`(`/reports/**`, `!*.md`)로
> **로컬에만** 있다. 문서가 그 파일을 인용하면 같은 머신에서만 열린다.

## 3. 출시·운영

| 문서 | 역할 |
|---|---|
| `release/ios-engineering.md`, `release/android-engineering.md` | 플랫폼별 엔지니어링 노트 |
| `release/i18n-languages.md` | UI 언어 확장(ko·en + 15) |
| `release/ios-guideline-device-audit.md` | 심사·화면 점검 |
| `release/android-internal-build4.md`, `release/android-play-policy-pass.md` | Android 배포 |
| `release/marketing-research.md` | 마케팅 조사 |
| `RELEASE_PLAN.md` | 출시 범위 (2026-10-12 결정) |
| `promo/COPY.md`, `promo/LAUNCH_PLAN.md`, `promo/README.md` | 홍보 문구·런칭 계획 |

## 4. 이력 (판단 당시 기록 — 현재 기준 아님)

- **2026-10-11** `reports/iphone12_review_2026-10-11.md`, `implementation_review_2026-10-11.md`,
  `qa-live-2026-10-11/`, `live-instagram-2026-10-11/`, `shortcuts_integration_plan_2026-10-11.md`
- **2026-10-12** `reports/ux-2026-10-12/`, `sender-slider-2026-10-12/`
- **2026-10-13** `reports/dual-device-2026-10-13/`, `iphone-use-2026-10-13/`
- **2026-10-26** `implementation-2026-10-26/`, `android-device-2026-10-26/`, `multiapp-2026-10-26.md`,
  `sender-mvp2-2026-10-26.md`, `swift-gap-audit-2026-10-26.md`, `android-gap-audit-2026-10-26.md`,
  `checkpoint-2026-10-26/`
- **2026-10-27** `release-1.0.1-2026-10-27/`, `release-1.0.1b9-2026-10-27/`,
  `release-review-2026-10-27/`, `release-fix-2026-10-27/`, `qa-multiapp-iphone12-2026-10-27/`,
  `ios-release-brightness-2026-10-27.md`
- **2026-10-30~31** `device-root-cause-2026-10-30/`, `root-cause-analysis-2026-10-30/`,
  `architecture-unification-2026-10-31/`, `architecture-review-2026-10-31/`, `shortcut-wiring-audit-2026-10-31.md`

## 5. 충돌·구버전 (읽을 때 주의)

| 문서 | 문제 | 현재 기준 |
|---|---|---|
| `release/store-copy.json` | "공통 헬퍼 1회", "3초 타이머", "iOS 릴스 프리셋 유지" | **17개 로케일 정정 완료 (E1).** `store_copy check` 0 problems. 콘솔 입력은 미실행 |
| `ios/App/ReelDimWidget/ReelDimWidget.swift` 문구 | "밝기를 골라 주세요" | **정정 완료:** "복구가 필요해요" (17개 로케일) |
| `RELEASE_PLAN.md` (10-12) | Instagram 단일 범위 | §13·§14로 대체. 문서 상단에 폐기 배너 |
| `shortcuts/MULTI_TARGET.md` | 예전 2N 설명 | **레벨 그래프 N+2로 개정.** A 199개 등록·ON, A/B/C 12 Pro 실측, 외부 배너/20앱 NOT_RUN |
| `reports/*-2026-10-11~13` | 현재 구조 이전 측정 | 이력으로만 |
| `architecture-unification-2026-10-31/REPORT.ko.md`의 "3개 최소"·"깜빡임 0"·"시간 추론 0" | 본문 수정 + 부록 A 정정표 | N+2(기능 유지) / p95 분포 / C 타이머 1 |

## 6. 읽는 순서

1. **결정**: `architecture-unification-2026-10-31/REPORT.ko.md`
2. **검증**: `architecture-review-2026-10-31/REPORT.ko.md` — 3개 최소/N+2, rate limiter, P0 스토어 문구
3. **요구 확인**: `01_functional_spec.md` (§2 FR 표, §13, §14, §12 로그)
4. **수치 검증**: `device-root-cause-2026-10-30/REPORT.ko.md`
5. **반례 확인**: `root-cause-analysis-2026-10-30/ANALYSIS.ko.md`
6. **구현 착수**: `contracts/domain_contract.md` → `02_state_machine_test_spec.md`
7. **출시**: `release/STATUS.md`
8. **실기기 증거·한계**: `reports/architecture-review-2026-10-31/REPORT.ko.md` §18
