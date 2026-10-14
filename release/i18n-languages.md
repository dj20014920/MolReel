# MolReel UI 언어 확장 (ko·en + 15개 언어) · 2026-10-14

사용자 결정에 따라 기존 한국어·영어에 **주요 15개 언어**를 추가해 앱 UI 리소스를 국가별로 구성했다. 자동 번역은 초벌 품질이 기준(오역 금지)에 미달해 폐기하고, 언어별로 직접 의역해 작성했다.

## 대상 언어

`en, ko`(기존) + `ja, zh-Hans, zh-Hant, es, pt-BR, fr, de, it, ru, id, hi, ar, vi, th, tr` = **17개 로케일**.

## Android

- `android/app/src/main/res/values-*/strings.xml` 15개 추가(`values-ja`, `values-zh-rCN`, `values-zh-rTW`, `values-es`, `values-pt-rBR`, `values-fr`, `values-de`, `values-it`, `values-ru`, `values-in`, `values-hi`, `values-ar`, `values-vi`, `values-th`, `values-tr`). 키·플레이스홀더는 기본 리소스와 일치시켰다.
- Android 13+ 앱별 언어 선택을 위해 `res/xml/locales_config.xml`을 추가하고 `AndroidManifest.xml`의 `<application>`에 `android:localeConfig="@xml/locales_config"`를 지정했다.
- 아랍어는 시스템 로케일이 RTL이며 매니페스트에 `android:supportsRtl="true"`가 이미 있다.

## iOS

- `ios/App/ReelDim/Localizable.xcstrings`의 221개 키 각각에 15개 언어 로컬라이즈를 채웠다(각 항목이 `en, ko` + 15 = 17개). 소스 언어는 `en`.
- 복수형 키(`%lld steps left`)는 언어별 CLDR 범주로 작성했다: ru `one/few/many/other`, ar `zero/one/two/few/many/other`(zero/one/two는 아랍어 관례대로 숫자 생략), 나머지 `one/other` 또는 `other`.
- `ios/App/project.yml`의 `knownRegions`에 15개 로케일을 반영했다. `ReelDim.xcodeproj`는 `.gitignore` 대상이며 XcodeGen이 `project.yml`에서 재생성한다.
- 번역 주입은 `tools/apply_ios_i18n.py` + `i18n/ios-<tag>.json`·`ios-<tag>.plural.json`으로 재현 가능하다. (초기 자동 번역 도구 `tools/gen_i18n.py`와 캐시는 폐기·삭제했다.)

## 검증

| 검사 | 명령 | 결과 |
|---|---|---|
| iOS 카탈로그 컴파일 | `xcrun xcstringstool compile --output-directory /tmp/xc_out ios/App/ReelDim/Localizable.xcstrings` | **EXIT=0**, 17개 `.lproj` 생성(ja `.strings` 220키, ru/ar `.stringsdict` 범주 확인) |
| 로케일별 번역 누락 | `python3 tools/apply_ios_i18n.py` | 15개 언어 모두 **authored=219, missing=0** |
| 플레이스홀더 정합성 | en 대비 `%lld`·`%%`·`%@` 토큰 비교 | 221키 × 15언어 **불일치 0** |
| 키 정규화 | NFC 검사 | 비NFC 키 **0** |
| Android 리소스·매니페스트 컴파일 | `./gradlew :app:processDebugResources` | **BUILD SUCCESSFUL** |
| Android 로케일 병합 | 패키징된 리소스 확인 | 15개 `values-*` 전부 포함 |

## 원어민·전문 번역가 시점 재검수 (2026-10-14)

저장된 문구를 언어별로 다시 읽고 결함을 수정했다. 필자가 그 언어의 번역가 관점에서 검토한 것이며, **실제 원어민 감수는 아니다.**

### 수정 내역 (Android 149건 · iOS 62건)

| 범주 | 예시 |
|---|---|
| 뜻 손실·오역 | zh-Hans `status_bypassed` "已经低于"→"已经低于或等于"(이하→이하 또는 동일), ar `o_not_reel` 어순(ليس مشاركة Reel), ja `Back to %lld%% on exit`이 "…に"로 잘려 있던 것 복원, ja `Your previous brightness was restored after the interrupted check.`가 "중단된 확인을 완료했다"로 단정하던 것 수정, es `o_superseded` "Cambió…sin cambios" 모순 제거 |
| 문법·일치 | hi `step_notification_detail` "आपकी पुष्ट किया हुआ 텍스트"→"आपका …", hi "मिट जाएँगी"→"मिट जाएँगे", hi "सहेजा बहाली डेटा"→"सहेजा हुआ …", fr `o_bypassed` "Déjà sombre, inchangé"→"laissée telle quelle", ja `status_armed` "%1$d%% に暗くします"(조사 오류) → "Instagram が %1$d%% の明るさで開きます" |
| 설정/셋업 용어 혼동 | "설정"과 겹치지 않게 셋업 라벨을 구분. Android: 初始设置·初始設定·Первичная настройка·Erste Einrichtung·Configuração inicial·Thiết lập ban đầu·ตั้งค่าเริ่มต้น·الإعداد الأولي·Kurulum·セットアップ / iOS: Configuração inicial·الإعداد الأولي·Thiết lập ban đầu·ตั้งค่าเริ่มต้น |
| 동작 동사 오역 | de에서 밝기 복원을 `zurücksetzen`(초기화)으로 쓰던 것 → `wiederherstellen`, vi `install`과 `settings`가 모두 "Cài đặt"로 겹치던 것 → `install`="Cài", id 복원 동사를 `kembalikan/pulihkan` 혼용 → `pulihkan`으로 통일 |
| 말투(존칭) 불일치 | tr iOS는 존칭(`istersiniz`)인데 Android는 비존칭(`bak/dokun`)이었다. Apple·Google 터키어 관례에 맞춰 **문장은 존칭(siz)** 로 통일(버튼은 터키 UI 관례상 단수 명령형 유지) |
| 인용부호·이스케이프 | ar·vi·th·id·pt-BR에서 Android 이스케이프 `\"`로 남아 있던 직선 인용부호 → 언어별 인용부호(« », “ ”) |

### 이번에 확인한 것

- 존칭 과잉(딱딱한 말투) 스캔: Veuillez·Пожалуйста·โปรด·يرجى·请务必·Mohon·Lütfen·请您 등 과잉 공손 표지 **0건**(재스캔에서 th `wording_no_sender`의 "โปรด" 1건을 추가 제거). 터키어 비존칭 문장 **0건**, 인도네시아어 복원 동사 혼용 **0건**까지 확인했다. ja의 `〜してください`·`お試しください`는 Apple/Instagram 일본어 관례와 같은 표준 정중체로, 딱딱한 문체가 아니라고 판단해 유지했다. hi는 `आप`(표준 존칭), tr는 위와 같이 통일했다.
- iOS 카탈로그 3,330개 번역 전부 `state=translated`, `%lld·%%·%@` 플레이스홀더 불일치 **0**. Android는 기본 리소스 대비 15개 로케일 플레이스홀더 전부 일치.

### 검수 범위(정직한 구분)

- **Android**: 15개 언어의 112개 키(라벨·문장·복수형) 전수 정독.
- **iOS**: ar·hi·th·ru·ja는 219개 문구 전수 정독. 나머지 10개 언어(de·fr·es·it·pt-BR·id·vi·tr·zh-Hans·zh-Hant)는 **단축어/자동화 전용 문구를 개별 정독하지 않았고**, 셋업·복원·상태·복수형·라벨 등 핵심 용어 워치리스트와 자동 감사(placeholder·state·인용부호·존칭)만 거쳤다.

## 남은 한계

- 번역은 전부 필자가 의역했고, **해당 언어 원어민 검수·회귀 번역은 하지 않았다.** 이번 재검수도 필자 1인의 검토다.
- Android 아랍어 복수형 `readiness_steps_left`의 `zero/one/two`는 관례대로 숫자(`%1$d`)를 생략했다. 표시는 자연스럽지만, 엄격한 Android lint `StringFormatMatches`가 문제 삼을 수 있다. 이 머신에서 `lintDebug`가 Gradle 데몬 종료로 완주하지 못해 **확인하지 못했다**(문제가 되면 해당 세 항목에 `%1$d`를 넣거나 항목을 제거하면 된다). 특히 아랍어 RTL 화면, 힌디어·태국어 줄바꿈, 러시아어·아랍어 복수형의 실제 표시는 **기기에서 확인하지 않았다.**
- 실기기 E2E는 한국어 알림 기준이다. **영어권 외 다른 언어 알림 문구**로는 검증하지 않았다. 알림 감지용 등록 문구는 언어별로 달라질 수 있다.
- **스토어 등록정보 문구·스크린샷은 아직 EN/KO만**이다. 앱 지역 설정은 iOS 175개 지역·Android 177개 지역이지만, 다른 언어 지역에는 영어 문구가 노출된다.
- Android의 앱별 언어 전환은 OS 13+ 기능이며, 각 제조사 설정 경로·구형 OS 동작은 확인하지 않았다.
