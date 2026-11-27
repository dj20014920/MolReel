# 아이폰 Pro 구현 상태 (2026-11-27)

계획: `reports/pro-plan-2026-11-27.md`. 커밋하지 않은 작업 상태예요.

## 만든 것

| 항목 | 위치 |
|---|---|
| 유료 규칙 (무료 1개, 7일 체험, 집 밖에서만, 소리) | `ios/ReelDimCore/Sources/ReelDimCore/Pro.swift` |
| Pro 상태 파일 (앱·위젯·단축어 공용) | `ios/App/ReelDim/Engine/ProFile.swift` |
| 어둡게 판단에 규칙 적용 | `ios/App/ReelDim/Intents/DimSwitchIntent.swift`, 예전 단축어 경로는 `AutomationIntents.swift` |
| 집을 나갈 때 / 집에 올 때 동작 | `ios/App/ReelDim/Intents/HomeIntents.swift` |
| 결제 (평생 상품, 0원 7일 체험 상품) | `ios/App/ReelDim/Pro/ProStore.swift` |
| 결제 안내 화면 | `ios/App/ReelDim/Pro/PaywallView.swift` |
| 집 모드 화면, 홈의 Pro 줄 | `ios/App/ReelDim/Pro/HomeModeView.swift` |
| 잠긴 앱 표시, 무료 앱 바꾸기 | `ios/App/ReelDim/UI/TargetsView.swift`, `AppModel.swift` |
| 위젯 잠금·체험 배지·집/밖 표시 | `ios/App/ReelDimWidget/ReelDimWidget.swift` |
| 집 단축어 2개 (서명됨) | `ios/App/ReelDim/Resources/HomeTemplates/`, 생성 도구 `tools/generate_home_shortcuts.py` |
| 새 문구 46개 × 17개 언어 | `ios/App/ReelDim/Localizable.xcstrings`, `i18n/ios-*.json`, 원문 `i18n/pro/ios-pro-source.json` |
| 로컬 결제 시험 설정 | `ios/App/Config/Pro.storekit` |

상품 ID: `app.reeldim.ios.pro.lifetime`(평생), `app.reeldim.ios.pro.trial7`(0원, 이름 "7-day Trial").

앱별 단축어 199개와 기존 홈 화면 아이콘은 바꾸지 않았어요.

## 시험 결과

| 시험 | 결과 | 수 |
|---|---|---|
| 유료 규칙 (Swift) | 통과 | 17개 |
| 기존 코어·엔진 (Swift) | 통과 | 27개 + 63개 |
| 도구 (Python, 집 단축어 3개 포함) | 통과 | 79개 |
| 결제 처리 (시뮬레이터, 로컬 결제 시험 환경) | 통과 | 5개 |
| Pro 화면 UI (시뮬레이터 iPhone 18 Pro) | 통과 | 5개 |
| 기존 UI (같은 시뮬레이터) | 통과 | 9개 |
| Pro 화면 큰 글씨·긴 번역 (아랍어, 독일어, 러시아어, 태국어, 한국어) | 통과 | 1개 |
| 시뮬레이터 빌드 | 성공 | — |

결제 처리 시험이 확인한 것: 상품 두 개가 ₩2,900과 ₩0으로 불러와짐, 체험이 구매 시각부터 7일, 상태 파일을 지워도 같은 시작일이 스토어에서 돌아옴(재설치 악용 방지), 평생 구매와 환불 반영, 스토어 새로고침이 집 모드 설정을 지우지 않음.

UI 시험이 확인한 것: 무료는 앱 1개만 켜진 것으로 보이고 나머지는 잠김, 앱 추가와 잠긴 앱 켜기는 결제 안내로 감, "무료로 이 앱 하나만" 선택 시 무료 앱이 바뀜, 체험 중 남은 날짜 표시와 전체 해제, 체험 종료 후 1개로 복귀하고 체험을 다시 권하지 않음, 구매자는 권유가 없고 집 모드 스위치가 동작, 무료 사용자의 집 모드 스위치는 결제 안내로 감.

화면: `paywall.png`(상품을 못 불러온 상태), `free-home.png`, `trial-home.png`, `home-mode.png`.

## App Store Connect 상품 (2026-11-27 등록, 심사 제출 안 함)

| 상품 | 제품 ID | Apple ID | 가격 | 상태 |
|---|---|---|---|---|
| MolReel Pro Lifetime | `app.reeldim.ios.pro.lifetime` | 6839868776 | 대한민국 ₩2,900 (기준), 미국 $1.99 등 자동 환산 | 제출 준비 중 |
| 7-day Trial | `app.reeldim.ios.pro.trial7` | 6839870670 | ₩0 / $0.00 | 제출 준비 중 |

- 둘 다 비소모품, 판매 국가 전체(175), 가족 공유 꺼짐, 표시 이름·설명은 한국어와 영어(미국).
- 0원 가격은 비소모품에서 그대로 고를 수 있었어요.
- 화면 안내: "첫 번째 비소모성 앱 내 구입은 새로운 앱 버전으로 제출해야 합니다." 그래서 상품 심사는 새 앱 버전과 함께 내야 해요.
- 심사용 스크린샷과 메모는 아직 올리지 않았어요.
- 샌드박스 테스트 계정은 이미 3개 있어요(대한민국).
- 같은 화면에서 본 것: iOS 1.2.0이 "배포 준비됨" 상태예요.

## 아직 안 한 것 (NOT_RUN)

- **12 Pro 실기기 시험 전부.** 지금 12 Pro가 Mac에서 보이지 않아요.
  - 집 단축어 2개를 폰으로 가져왔을 때 도착·떠남 자동화가 남는지, 위치를 고르면 켜지는지
  - 실제 음량이 0이 되고 되돌아오는지
  - 실제 Apple 계정(샌드박스) 결제, 승인 대기, 구매 복원
  - 위젯 실물
- **0원 체험 상품의 구매 창이 실제로 어떻게 보이는지.**
- 스토어 문구 수정.

## 알려진 점

- 번역 도구(`tools/apply_ios_i18n.py`)를 그대로 돌리면 기존 번역 90건이 Android 문구로 바뀌어요. 이번에는 새 문구만 남기고 되돌렸어요.
- 기존 문구 115건은 15개 언어 번역이 원래부터 비어 있어요(Pro와 무관).
- 아랍어·힌디어의 위젯 "체험 N일" 약어는 원어민 확인을 권해요.
