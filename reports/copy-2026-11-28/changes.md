# 앱 문구 다듬기 (2026-11-28)

목적: 처음 보는 사람이 한 번에 알아듣게. 말투는 지금의 해요체 그대로.

점검 방법: humanize-korean 2.4.8(im-not-ai)의 어휘 점검(`lexical_layer.py hints`)을 iOS 238개 + Android 132개 한국어 문구에 돌렸고, 걸린 것은 0건(1건은 "잠금을 풀"로 예외 조건에 해당)이었다. 이 도구는 긴 글의 AI 말투를 잡는 용도라 짧은 화면 문구에서는 거의 발동하지 않는다. 아래는 화면을 보며 직접 고른 것이다.

## iOS (`Localizable.xcstrings`, 키 = 한국어 원문)

| # | 지금 (키) | 바꿀 한국어 | 바꿀 영어 | 다른 언어 |
|---|---|---|---|---|
| 1 | Pro에서 어두워져요 | Pro가 있어야 켤 수 있어요 | Needs Pro to turn on | 다시 번역 |
| 2 | 새 아이콘을 한 번 눌러 보세요 | 홈 화면의 새 아이콘으로 한 번 열어 주세요 | Open it once from its new Home Screen icon | 다시 번역 |
| 3 | 끝나면 앱 1개만 어두워져요. | 체험이 끝나면 앱 1개만 어두워져요. | When the trial ends, only one app dims. | 다시 번역 |
| 4 | 앱 20개까지 | 앱 20개까지 어둡게 | Dim up to 20 apps | 다시 번역 |
| 5 | 집에서는 고른 앱을 열어도 그대로예요. | 집에서는 고른 앱을 열어도 어두워지지 않아요. | At home, your apps don’t dim. | 다시 번역 |
| 6 | 집에서는 고른 앱을 열어도 화면이 그대로예요. 집인지 모를 때는 어둡게 해요. | 집에서는 고른 앱을 열어도 어두워지지 않아요. 집인지 밖인지 모를 때는 어둡게 해요. | At home, your apps don’t dim. When MolReel can’t tell whether you’re home, it dims. | 다시 번역 |
| 7 | 승인을 기다리고 있어요. 승인되면 바로 켜져요. | 결제 승인을 기다리고 있어요. 승인되면 Pro가 바로 켜져요. | Waiting for the payment to be approved. Pro turns on as soon as it is. | 다시 번역 |
| 8 | 구매를 불러왔어요. Pro를 쓰고 있어요. | 구매 내역을 찾았어요. 이제 Pro를 쓸 수 있어요. | Found your purchase. You have Pro now. | 다시 번역 |
| 9 | 아래 단축어가 한 번 실행되면 알아서 바뀌어요. 틀리면 직접 눌러 고칠 수 있어요. | 지금 있는 곳이에요. 아래 단축어가 한 번 실행되면 알아서 바뀌어요. 틀리면 눌러서 고쳐 주세요. | Where you are now. It changes by itself once the shortcuts below have run. If it’s wrong, tap to correct it. | 다시 번역 |
| 10 | 집 알려 주기 | 집이 어디인지 알려 주기 | (그대로: Tell MolReel where home is) | "집이 어디인지"라는 뜻이 빠진 언어만 고침 |
| 11 | 자동 | 알아서 채우기 | Fill Automatically | 다시 번역 |
| 12 | 앱 설정 따르기 | 앱에서 꾸민 대로 | As Set in the App | 다시 번역 |
| 13 | 전체 스위치 | 전체 켜고 끄기 | All Apps On/Off | 다시 번역 |
| 14 | 이 앱은 더 이상 어두워지지 않아요. 단축어와 홈 화면 아이콘은 직접 지워 주세요. | 이제 이 앱은 어두워지지 않아요. 단축어와 홈 화면 아이콘은 직접 지워 주세요. | (그대로) | 그대로 |
| 15 | 앱 선택이 지워져요. 단축어는 직접 지워 주세요. | 고른 앱이 모두 지워져요. 단축어는 단축어 앱에서 직접 지워 주세요. | This removes all the apps you chose. Delete the shortcuts yourself in the Shortcuts app. | 다시 번역 |
| 16 | 낮추지 못했어요. 앱을 연 채로 다시 해주세요. | 어둡게 하지 못했어요. 앱을 연 채로 다시 해 주세요. | (그대로) | 그대로 |
| 17 | 확인이 중단됐어요. 앱을 연 채로 다시 해주세요. | 확인이 중단됐어요. 앱을 연 채로 다시 해 주세요. | (그대로) | 그대로 |

## Android (`res/values*/strings.xml`)

| # | 이름 | 지금 (ko) | 바꿀 한국어 | 바꿀 영어 | 다른 언어 |
|---|---|---|---|---|---|
| A1 | paywall_trial_terms, loc_later, home_denied | "집 모드" | "외출 모드" | home_title과 같은 말로 | 17개 언어 모두 home_title과 같은 말로 통일 |
| A2 | home_status_on | 지켜보는 중 | 설정했어요 | Set | 다시 번역 |
| A3 | home_status_none | 아직 안 했어요 | 아직 설정 안 했어요 | (그대로: Not set yet) | 그대로 |
| A4 | home_event_arrived | %1$s 집에 도착했어요 | %1$s 집에 왔어요. | (그대로) | 그대로 |
| A5 | paywall_error | 결제를 끝내지 못했어요. 잠시 뒤에 다시 해 주세요. | 결제를 마치지 못했어요. 잠시 뒤 다시 해 주세요. | (그대로) | 그대로 |
| A6 | slot_auto | 자동 | 알아서 채우기 | Fill automatically | iOS #11과 같은 번역 |
| A7 | slot_follow | 앱 설정 따르기 | 앱에서 꾸민 대로 | As set in the app | iOS #12와 같은 번역 |
| A8 | slot_all | 전체 스위치 | 전체 켜고 끄기 | All apps on/off | iOS #13과 같은 번역 |
| A9 | strength_footer | 움직이는 동안 이 화면에서 미리 보여 줘요. 화면이 이미 더 어두우면 그대로 둬요. | 막대를 움직이면 이 화면에서 바로 미리 볼 수 있어요. 화면이 이미 더 어두우면 그대로 둬요. | Drag the slider to preview it on this screen. If the screen is already darker, it\'s left as is. | 다시 번역 |
| A10 | setup_body | 앱을 여는 순간 바로 어두워지려면 MolReel의 접근성 권한을 켜야 해요. | 앱을 여는 순간 바로 어둡게 하려면 MolReel의 접근성 권한을 켜야 해요. | (그대로) | 그대로 |

## 손대지 않은 것

- 권한 안내문(접근성, 위치): 스토어 정책에 맞춰 쓴 글이라 뜻이 바뀌면 안 된다.
- 단축어 앱 안에서만 보이는 동작 이름·설명(밝기 처리, 작업 번호 등): 사용자가 직접 만들지 않는다.
- 설정 순서 안내(①~⑥, 1~4): 실기기에서 확인한 문구다.

## 반영 결과 (2026-11-28)

- iOS: 17개 키를 Swift 소스, `Localizable.xcstrings`, `i18n/` 원본에 반영. 13개 키는 15개 언어 재번역, #10은 de·tr만 수정. 시뮬레이터(iPhone 18 Pro)에서 `ProUITests` 6개, `WidgetLayoutUITests` 1개, `LayoutSafetyTests` 6개 통과.
- Android: A1~A10을 17개 언어에 반영. 위젯 칸 이름 세 개(slot_auto, slot_follow, slot_all)는 iOS 번역과 맞춤(인도네시아어·중국어 간체는 Android에서 쓰는 "aplikasi"·"应用" 표기 유지). `testDebugUnitTest`(66개)와 `lintDebug` 통과.
- 화면 확인: Android 17 에뮬레이터에서 스페인어 칸 선택 목록이 잘리지 않음(`shots/android-es-chooser.png`). 다른 언어와 아이폰의 위젯 편집 목록은 화면으로 보지 않음.
- 원어민 확인이 필요한 번역: hi·ar·th·ja의 #9·#11~#13, es의 #2.
- 심사 중인 iOS 1.3.0 (14)에는 들어가지 않음. 다음 빌드부터.
