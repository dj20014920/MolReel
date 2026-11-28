# MolReel MVP1 출시 현황

> **2026-11-28 다음 버전 계획 — iOS 1.3.1 (15), 제출 안 함:** 1.3.0 (14)이 승인·출시된 뒤에 낸다(심사 중인 1.3.0은 철회하지 않는다, 소유자 결정). main에 이미 들어간 것: (1) 한 번에 안 읽히던 문구 17개를 17개 언어에서 교체(`reports/copy-2026-11-28/changes.md`), (2) 구매 복원에서 Apple 계정 창을 닫았을 때 실패 문구가 뜨지 않게 함, (3) 무료 상태의 자물쇠 통일: 무료 앱 하나를 뺀 나머지는 켜져 있든 꺼져 있든 자물쇠(`ProState.gated`, 앱 목록과 위젯). 셋 다 12 Pro 실기기에서 확인(`reports/pro-qa-12pro-2026-11-28/README.md` 2차·4차). 제출 전에 할 일: `MARKETING_VERSION` 1.3.1 / 빌드 15, `새로운 기능` 문구 17개 언어, 아카이브·업로드. 아직 실기기에서 못 본 것: 샌드박스 7일 체험 시작 → 삭제·재설치 뒤 체험 날짜 유지, 재설치 뒤 구매 복원(12 Pro에 샌드박스 테스터 로그인이 필요, 구입 기록 없는 테스터 2개가 App Store Connect에 있음), 이미 올려 둔 위젯의 편집 화면에 옛 칸 이름이 남는 현상의 원인. 가격 모델은 그대로다: 7일 무료 체험 + 평생 구매 ₩2,900, 구독 없음(2026-11-28 소유자 결정). **Android 1.2.0 정식 출시는 보류:** 갤럭시(Z Flip 5G, Android 13) 실기기에서 어둡게 하기·외출 모드 소리 4종·위젯은 통과했지만(`reports/pro-qa-galaxy-2026-11-28/README.md`), Play가 서명한 빌드에서의 가격 표시와 실제 결제는 아직 확인 중이고, 백업을 끈 폰에서는 재설치로 체험을 다시 받을 수 있다(알려진 구멍, 소유자 수용). 정식 출시 전 남은 것: Play 설치 빌드에서 결제 확인, 문구를 반영한 빌드 14, 백그라운드 위치 권한 신고와 시연 영상, 개인정보 처리방침에 Android 위치 사용 추가, 스토어 설명 17개 언어, `pro_lifetime` 한국어 이름.

> **2026-11-28 iOS 1.3.0 (14) 심사 제출:** 소유자 결정(지금 제출, 승인되면 자동 출시)에 따라 버전 1.3.0과 앱 내 구입 2개(`MolReel Pro Lifetime` 6839868776, `7-day Trial` 6839870670)를 한 제출로 냈다. App Store Connect 표시: **`3개의 항목 제출됨`**, `1.3.0 심사 대기 중`, 제출 시각 2026-11-28 오전 6:12, 최대 48시간 안내. 제출 전 막힌 점 두 가지: (1) 앱 내 구입 화면의 `심사에 추가`는 누르면 어느 제출에 넣을지 고르는 메뉴가 뜨고, 거기서 `iOS 제출 초안`을 골라야 한다. (2) 두 상품 모두 `사용 가능 여부`가 한 번도 저장된 적이 없어 서버가 409(`IAP_SUBMISSION_NOT_ALLOWED_AVAILABILITY_NEVER_SET`)를 돌려줬다. 175개 국가·지역 그대로 `완료` → `저장`한 뒤 추가됐다. **실기기 미확인으로 제출한 것:** `DeviceBrightnessTests`(시뮬레이터 39개 중 27개 실패, 앱 데이터를 지우는 시험이라 16 Pro에서 안 돌림), 구매 복원, 무료 상태의 잠긴 칸 모습. 승인·출시 여부는 미확인.

> **2026-11-27 iOS 1.3.0 (14) 심사 제출 준비(제출 안 함):** App Store Connect에 버전 1.3.0을 만들고(`제출 준비 중`), 17개 로케일의 설명·새로운 기능·키워드(`release/store-1.3.0.json`)와 심사 메모(`i18n/store-shared.json`)를 입력·저장했다(재조회로 일치 확인). 빌드 14를 업로드해 버전에 연결했다(`release/builds/MolReel-1.3.0-14.xcarchive`, `release/builds/ios-1.3.0-14/`). 앱 내 구입 2개(`app.reeldim.ios.pro.lifetime` 6839868776, `app.reeldim.ios.pro.trial7` 6839870670)에 심사용 스크린샷(`reports/pro-ios-2026-11-27/iap-review/paywall-en.png`, 1206×2622)과 심사 메모를 올렸고 상태는 `제출 준비 중`이다. **`심사에 추가`와 최종 제출은 누르지 않았다.** 출시 방식은 `자동으로 버전 출시`가 선택된 상태다(소유자 결정 대기). Android는 내부 테스트에 1.2.0 (13)을 게시했다. 근거: [`reports/pro-plan-2026-11-27.md`](../reports/pro-plan-2026-11-27.md).

> **2026-11-24 iOS 1.2.0 (12) 심사 제출:** App Store Connect에 1.2.0 빌드 12를 업로드·첨부하고, 17개 로케일 `새로운 기능`과 심사 노트를 갱신한 뒤 **`1.2.0 심사 대기 중`**으로 제출했다(`1개의 항목 제출됨`, 최대 48시간 안내). 배포용 IPA는 `Apple Distribution: Dongjun Choo (D4P5YAD8CF)`·Store 프로필로 서명됐고, 업로드 산출물은 `release/builds/MolReel-1.2.0-12.xcarchive`와 `release/builds/ios-1.2.0-12/ReelDim.ipa`다. 같은 날 아이콘 만들기 화면을 한 화면으로 줄였다(안내 6단계 인라인, `만들기` 즉시 단축어 가져오기, 시트를 닫으면 흐름 자동 종료, 이름 입력·앱 그림 저장·사진첩 추가 권한 제거). `xcodebuild build-for-testing` 통과, iPhone 18 Pro 시뮬레이터 UI 테스트 7개 통과(LayoutSafety 1, ReelDimUITests 5개 전체, ScreenshotCapture 1). **실기기 단축어 가져오기·권한 창·감광/복구, 17개 언어 가이드 캡처 전체, 스크린샷 현지화는 NOT_RUN이다.** 증거: `.aside` 세션 `2026-11-24_wuZfMZ0APkN4b2Kd`의 `molreel-1.2.0-submitted.png`, `molreel-1.2.0-submission-evidence.json`. 근거: [`i18n-1.2.0/README.md`](i18n-1.2.0/README.md).

> **2026-11-24 Android/Play 17개 언어 등록정보 보강:** 프로덕션 `1.1.0 (10) instant dimming`은 **178개국 전체 출시(100%)** 상태다. Android 앱 UI 문자열은 이미 `41키 × 17개 로케일`로 누락·빈 값·플레이스홀더 불일치 0이었고, 앱별 언어(`locales_config`)와 RTL도 켜져 있다. 부족한 것은 Play 등록정보로, 실제 콘솔에는 **en-US·ko-KR 2개 언어만** 있었다. 1.1.0 접근성 서비스 방식에 맞춰 17개 언어 간단·자세한 설명을 다시 쓰고 `AI로 번역 가져오기`로 가져와 **19개 스토어 등록정보 변경(15개 언어 추가 + EN/KO 문구 갱신)** 을 **검토 중**으로 제출했다(제출 ID 5). 출시 노트는 **17개 중 17개 언어**로 저장돼 라이브 페이지에 반영됐다. **앱 바이너리는 변경하지 않아 새 AAB/버전은 만들지 않았다**(1.1.0(10)이 이미 17개 언어 UI를 포함). 남은 콘솔 경고는 DEX 최적화 0%(기한 2027-02), edge-to-edge 권장, 2027-02-01 판매자 상태 선언이다. 증거: `.aside` 세션 `2026-11-24_kt4jYjs5xN0z5Jmk`의 `22-publishing-overview-final-19-changes-draft.png`, `25-publishing-overview-in-review.png`, `26-submission-activity-5-in-review.png`. 근거: [`play-i18n-1.1.0/README.md`](play-i18n-1.1.0/README.md).

> **2026-11-19 Android 1.1.0 (10) Play 프로덕션 검토 제출:** 접근성 서비스 방식(열림→감광 0.06–0.15 s, 갤럭시 실측)을 서명 AAB(업로드 키 SHA-256 `d6f8c912…6fa2`)로 올렸다. 프로덕션(178개 국가, 전체 출시)·비공개 Alpha를 1.1.0으로 교체하고 내부 테스트는 즉시 게시했다. 접근성 선언(용도 앱 기능, 수집·공유 없음, 영상 https://youtu.be/o8o-mK_p8Rc 일부 공개), 스토어 설명 영·한 교체, 휴대전화 스크린샷 영·한 3장씩(에뮬레이터 1.1.0 화면, `release/store-1.1.0-android/`), 사이트 개인정보 고지 갱신(molreel.pages.dev). 변경사항 11개를 검토에 전송했고 승인 결과는 미확인. 관리형 게시가 꺼져 있어 승인되면 바로 공개된다. 근거: [`reports/android-instant-2026-11-19/README.md`](../reports/android-instant-2026-11-19/README.md).

> **2026-11-07 속도 후보 구현·비교:** 경량 공통B/앱별B/native no-op 대조군 및Debug/Release/프로세스종료후 실행을 검증했다. 같은Release 교차비교에서 경량의 평균이득55.5ms(각2표본), 한쌍은60ms 느렸다. 경량5연속은 마지막수신0.375초후 복원돼 최종안전게이트 미통과, 기존5연속은중간복원없음/마지막수신10.380초후복원. 기본B는유지하고실험용B는OFF했다. regularRelease설치·임시Files플래그제거, Python72·코어26·기기격리회귀6·서명206검증. X/잠금/장시간idle·199개배포기본B는출시게이트로남는다. [전체비교](../reports/latency-comparison-12pro-2026-11-07/REPORT.ko.md). 제출없음.

> **2026-11-07 공통 B 부분 검증·출시 차단:** 두 앱만 결합한 공통 B와 A/C 총3개 ON에서 Instagram 실제2연속을 처리했고, 25%→15%→25%·중간 복원 없음·감광0.818초/마지막 push→복원7.932초를 확인했다. **X 실제 알림·교차·필터 E2E 미검증, 기본199개 B는 긴 지연으로 부적합, 선택 기기 XCTest는 로컬 앱 산출물 누락으로 실행 전 중단**이다. 저장소 기본 리소스와 두 앱 기기 프로토타입이 달라 일반 배포판 완료로 세지 않는다. Python69 PASS. [최신 보고서](../reports/common-b-12pro-2026-11-07/REPORT.ko.md). 제출 없음.

> **2026-11-05 후속 개발 검증:** 독립 C 대기 + 최신 알림 날짜 + 1초 경합 유예 + 예약 fallback을 구현·설치했다. 최종 단일 7.837초, 6초 경계 중간 밝아짐 없음/복구 7.800초, 5연속 중간 밝아짐 없음/복구 9.031초. Python68·Swift 코어26·기기 선택 회귀10 통과, 서명 리소스205 검증. C 대기 중 새 B의 독립 실행을 실기로 확인했다. B/C 재가져오기·자동화 ON이 필요하며 구형 C는 기존 경로를 유지한다. UIKit 백그라운드 쓰기는 실제 밝기 변경이 확인되지 않아 채택하지 않았다. rate limit·잠금·장시간 idle에 대한 보장은 없다. [후속 보고서](../reports/hybrid-notifications-12pro-2026-11-05/REPORT.ko.md). 스토어 제출 없음.

> **2026-11-05 1차 12 Pro 연속 알림 수정·개발 설치:** 실제 1초 간격 DM에서 0.964초 중간 복원을 재현한 뒤 B의 배너 종료 대기를 제거했다. 기존 단축어 그대로 2연속·5연속·6초 간격에서 감광/복구 각 1회를 확인했다. 두 번째 push→B 8.072→1.089초, 마지막 push→복구 9.08–9.25초. **복구 지연은 남고, 5연속 중 1회는 iOS 트리거 rate limit(`timeout=1`, 단위 미공개)으로 B 미실행**이다. C는 안전망만이 아니라 필수 복구 경로다. Swift 엔진62+코어26, Python66, 12 Pro 회귀4 통과. 전체 기기 회귀·잠금·20앱·장시간 idle 미검증, 스토어 제출 없음. [상세 보고서](../reports/burst-latency-12pro-2026-11-05/REPORT.ko.md).

> **2026-11-04 레벨 그래프 전환 — 12 Pro 실기기 검증 완료(범위 한정).**
> 12 Pro에서 구형 MolReel 단축어 10개와 구형 자동화를 정리하고, 앱 데이터를 초기화한 뒤 X(앱 열 때)·Instagram(알림·앱 열 때)를 다시 설정했다. 공통 A(`ReelDim-A-Apps`), 공통 C(`ReelDim-C-Banner`), Instagram B(`Target-com.burbn.instagram-Notification`)를 가져와 **자동화 3개를 모두 ON**으로 두었다. A는 X 열기/나가기에서 dim 1500→restore 5500, B는 수동 실행에서 dim 1500, C는 B 실행 중 MolReel 강제 종료 후 **안전망이 `BANNER_END`를 기록하고 5500으로 복구**했다. 최종 화면은 A/C `준비됨`, Instagram `마지막 실행`, `지금 밝기 55%`다. 구형 단축어 삭제는 iCloud 전체 기기에 적용됐고, 16 Pro는 네트워크 연결 상태에서 A/C/B 자동화를 켰으나 B 첫 실행 권한을 마치지 못한 채 중단했다(이번 검증 범위 아님). 20앱 설치는 NOT_RUN. 12 Pro 기기 테스트는 61개 중 58개 통과·2개 skip·기존 코어 이슈 1건(2 assertion) 실패, UI 테스트는 개발자 인증서 신뢰 오류로 미실행이다. 근거: [`reports/level-graph-12pro-2026-11-04/REPORT.ko.md`](../reports/level-graph-12pro-2026-11-04/REPORT.ko.md).

> **2026-10-31 P0 문구 정정 완료 — 1.1.0(10) 부분 기기 검증.**
> `release/store-copy.json`의 `reviewNotes`·`iosDescription`에서 (1) "공통 헬퍼를 한 번 설치", (2) "3초 타이머로 복구", (3) "Instagram 릴스 프리셋 유지" 주장을 17개 로케일 전부에서 제거·정정했다. 현재 기본 배너 시간은 7초(1–8초 조정)이고, iOS 앱은 릴스 전용 프리셋 대신 일반 알림/앱 열기 방식을 쓴다. Android 문구의 릴스 프리셋은 코어에 남아 있으므로 유지한다. **이 문서는 1.1.0(10)의 스토어 제출 상태를 기록하지 않는다(제출하지 않았다).** 12 Pro에서는 빌드·설치·전역 A(199개 앱)·B 수동 실행·실제 X/Instagram 알림→B·삭제·재설치를 확인했다. **전역 C는 C 단축어 상단의 내장 자동화 스위치를 켜고 B→C 1회 6.75초를 확인해 E2이며, 실제 외부 알림→B→C 연속·5연속 p95·20앱 설치는 E3**다. 06:54에는 기존 X/Instagram/setlog B가 MolReel 알림에도 묶여 C 복구가 13.34초로 늘었고, 세 B 트리거에서 MolReel을 제거한 뒤 07:22 6.75초로 돌아왔다. 완료 전에는 "출시 준비 완료"로 읽지 않는다. 근거: [`reports/architecture-review-2026-10-31/REPORT.ko.md`](../reports/architecture-review-2026-10-31/REPORT.ko.md) §18.

**2026-10-31 1.1.0(10) 12 Pro 검증:** `xcodebuild` 성공, pre-build `Verified 404 signed automation resources`, 설치 성공. Shortcuts 자동화 목록에 `199개 중 임의의 앱이 열리거나 닫힐 때`가 등록되어 ON이었고 Instagram entry/exit가 `via=app`으로 기록됐다. C는 별도 자동화 탭 항목이 아니라 C 단축어 상단의 내장 자동화(`앱에서 알림을 수신할 때` → MolReel)였고, 처음에는 이 스위치가 꺼져 있었다. 수동 C 실행만으로 앱이 `준비됨`을 표시한 것은 P1 거짓 준비였다. 스위치를 켜고 X B→MolReel 알림→C 복구(밝기 60%)를 확인했으며, `HandleBannerEndIntent`는 활성 window가 있을 때만 실행 기록을 남기고 완료된 C 행은 `준비됨`으로 유지하도록 수정·재빌드·설치했다. 이어 06:54 trace에서 기존 X/Instagram/setlog B가 MolReel 알림에도 묶여 C 복구를 13.34초로 늘리는 것을 확인했고, 세 B 트리거를 각 대상 앱만 남기도록 수정했다. 07:22 Instagram B→C는 6.75초였다. 5연속은 1회만 측정했고 나머지는 Shortcuts 편집기 실행 제어 불안정으로 NOT_RUN이다. `MolReel - 인스타그램 - 알림이 올 때` 실행 후 앱 기록에 `어둡게 했어요`(20:55:38, 20:55:59)와 `되돌렸어요`(20:59:49~21:05:52)가 남았고 현재 밝기 50%·활성 세션 없음이었다. 21:05:52에는 `확인이 필요해요`와 `되돌렸어요`가 함께 기록됐다(거짓 성공이 아니라 미확인 상태). 이후 Aside `cdj_studio9`에서 기기 계정 `ongi89324`로 DM 2건을 실제 전송했고, 4:38에 Instagram B와 X B의 `마지막 실행`이 갱신되며 기록에 `되돌렸어요` 4:38:20·4:38:28이 남았다. 실제 X/Instagram 알림→B는 E2다. 다만 `어둡게 했어요` 커밋 없이 restore만 남아 dim은 claim-only였고, C가 꺼져 있던 동안 화면이 2%까지 내려가 Settings에서 54%로 복구했다. 실제 외부 알림→B→C 연속은 E3다. 삭제·재설치는 `devicectl uninstall/install` 후 앱이 "앱 고르기"로 돌아가고 이전 실행/공통 자동화 표시가 없음을 확인했다(E2). 마이그레이션 가드(`classifyRun(targetOnly:)`의 ±2초 창) 추가 후 1.1.0(10)을 재빌드·재설치했고 최종 화면은 "앱 고르기"다. 실제 배너·5연속 지연·20앱 설치는 E3로 남긴다.

**2026-10-26 개발 점검(당시 빌드 4):** 새 개발 버전은 1.1.0(iOS4/Android6)이었다.12Pro의 실제 릴스75→15→75·일반 DM 음성과 Android 조건부 발신자 구현의 호스트 통과를 확보했으나, 이후 병행 Android 코어 개편으로 메인 최종 통합 검사가 실패했다. **현재 checkout 전체 검증/출시 완료가 아니다.** iOS 발신자 지정은 미지원, Android 실제 발신자 기기 검증도 남았다. [최종 통합 보고서](../reports/implementation-2026-10-26/FINAL_REPORT.md)를 따른다. 기존 제출물14개 해시 일치를 재확인했고 이번 작업에서는 스토어 제출/공개 배포를 하지 않았다. 아래 콘솔 상태는 과거 확인 기록이다.

**2026-10-26 멀티 앱 감광:** 1차 범위를 사용자가 고른 앱 집합으로 넓혔다. 공유 시나리오 135개가 Swift·Kotlin에서 통과하고 정규 트레이스가 일치했으며, Android 빌드·lint·단위 테스트와 iOS 시뮬레이터 빌드가 통과했다. 실제 기기에서의 상시 전경 폴링, 앱 진입/알림 배너 복구, iPhone 앱별 자동화·배너 시간은 **NOT_RUN**이다. iOS는 서드파티 TeamIdentifier를 확보할 수 없어 앱별 사전 서명 자동화를 제공하지 않고, 카탈로그 + 동적 대상 Intent + 앱별 설치 안내로 대체했다. [보고서](../reports/multiapp-2026-10-26.md)

**2026-10-13 23:24 KST Android 1.0.1 (4) 내부 테스트 게시 완료, `내부 테스터에게 제공됨` 확인.** [내부 배포 기록](android-internal-build4.md). iOS와 비공개 Alpha의 아래 상세 심사 상태는 2026-10-12 마지막 확인 기록이며, 이번에는 해당 심사 상태를 재검증하거나 제출물을 변경하지 않았다. **iOS 1.0.0 (2)는 정식 App Store 심사 제출 완료, `심사 대기 중`이다. 승인 후 자동 출시 설정이다.** 승인·공개 출시는 아직 아니다. Android 1.0.0 (2)는 비공개 Alpha 트랙의 Google 사전 검사 후 **`변경사항을 검토 중입니다`** 상태까지 확인했다. 아직 승인·비공개 배포·프로덕션 출시는 아니다.

## 확인된 상태

### iOS 1.0.0 (2)

- App Store Connect 앱 `6821714197`, 번들 `app.reeldim.ios`. 앱 내 개인정보/지원 링크를 보완한 빌드 2의 서명 아카이브/IPA 생성·업로드·처리 완료. 버전 1.0.0에 빌드 2를 연결하고 최종 `심사를 위해 제출`까지 실행했다. `1개의 항목 제출됨` 및 `심사 대기 중` 확인.
- Apple 지침·화면 점검: [ios-guideline-device-audit.md](ios-guideline-device-audit.md). iPhone 전용/portrait/iOS 27+, iPad에서는 iPhone 호환 모드다. 네이티브 iPad 지원이라고 소개하지 않는다.
- TestFlight `MolReel MVP1`: 내부 테스터 1명 / 빌드 1개. `vinny4920@gmail.com`은 콘솔에서 **초대됨**. 수락·실제 설치·메일 수신은 확인하지 않았다. 그룹의 자동 배포는 생성 시 껐다.
- 영어 기본·한국어 현지화 설명과 각 3장의 스크린샷 등록. 실제 격리 시뮬레이터 UI를 균일 축소한 이미지이며, READY 예시는 실제 Instagram 연결 완료 증거가 아니다. 한국어 01→02→03 순서는 최종 재조회에서도 확인했다.
- 가격 페이지 재조회: **175개 국가/지역 사용 가능**, 현재 가격 표의 각 통화 0.00. Mac 및 Vision Pro 사용 가능 체크는 꺼져 있다. 이는 출시 지역 설정이지 공개 출시 완료가 아니다.
- 유틸리티, 기본 언어 en-US, 연령 등급 172개 지역 4+ / 대한민국 전체. 개인정보 페이지에서 정책 URL과 **데이터 수집 없음·게시됨** 확인.
- 지원/개인정보 사이트: https://molreel.pages.dev/ . iOS 45초 근사 조건·알림 삭제 후에도 동작할 수 있음·수동 단축어 설정을 공개했다.
- 심사 연락처 차단은 해결했다. 인증된 Apple Developer 계정의 실제 등록 번호를 사용해 연락처/메모·로그인 불필요를 저장했다. 번호는 추측하지 않았으며 보고서에서는 가린다.
- 제출 증거: `evidence/app-store-submission-build2-redacted.txt`. **자동 출시**가 선택되어 있다. Apple 승인 및 실제 스토어 공개 여부는 후속 확인이 필요하다.

### Android 1.0.0 (2)

- Play 앱 `4972183629949935093`, 패키지 `app.reeldim`. 서명키는 checkout 밖 0700 디렉터리/0600 파일로 유지했다.
- 빌드 2에 홈의 개인정보처리방침·지원 링크와 브라우저 열기 실패 안내를 추가했다. 알림/사용 정보의 백그라운드·기기 내 처리를 EN/KO로 명시하고, 사실과 달랐던 ‘문구 화면을 닫으면 알림 내용이 사라짐’ 안내를 ‘최근 5개 메모리 전용’으로 바로잡았다. 엔진/밝기 동작은 바꾸지 않았다.
- 서명 AAB/APK 빌드 및 AAB `jarsigner` 검증 성공. APK에서 versionCode 2 / 1.0.0 / min 29 / target 36 확인. INTERNET·광고 ID 권한 없음. 자체 서명 체인·타임스탬프 경고는 보존했다.
- **영어 기본 + 한국어 등록정보 저장 및 검토 요청 완료.** 각 언어 공통 이미지 01→02 두 장을 적용했다. 이미지/상세 설명에 **iOS 화면 예시이며 Android UI/설정은 다름**을 명시하고 iOS 전용 단축어 이미지는 제외했다. 실제 Android 캡처나 Google 승인 증거가 아니며 교체 요구 가능성은 남는다.
- Play AI 애셋 선언에서는 AI 보조로 구성한 feature graphic 및 EN/KO 홍보 이미지 4장을 표시했다. 제공받은 원본 아이콘의 생성 출처는 추정하지 않았다. 실제 UI 캡처의 픽셀을 생성/재그림한 것은 아니다.
- 앱 설정 필수 항목 완료: 개인정보 URL, MolReel 로그인 불필요, 광고/광고 ID 없음, 서버 수집·공유 없음, 정부/금융/건강 기능 없음, 도구 카테고리, 13세 이상 타겟. IARC 설문 결과 ESRB 전체/PEGI 3/한국 3세 이상. 콘텐츠 등급과 타겟 연령은 다른 개념이다. 공개 연락처는 `studio@cdjstudio.xyz`와 지원 사이트만 등록했고 개인 전화는 공개하지 않았다.
- 비공개 **Alpha**, 트랙 `4698507678941961645`: 177개 국가/지역 + 기타 국가, `1.0.0 (2) - MVP1 closed`, EN/KO 출시 노트. LuneTest 제공 CSV와 정확히 대조한 전용 `MolReel LuneTest 15` 및 `MolReel owner QA`를 선택·저장했다. 다른 앱의 기존 목록은 변경하지 않았다.
- 변경사항 16개를 최종 전송했다. 빠른 검사 완료를 기다린 뒤 **`변경사항을 검토 중입니다. 앱을 검토하는 과정에서 추가 문제가 발견될 수도 있습니다.`**로 전환한 것을 확인했다. 최종 증거 `evidence/play-closed-build2-in-review.txt`; 앞선 검사 대기 증거도 `play-closed-build2-review-requested.txt`에 보존했다. 관리형 게시 꺼짐. 승인/테스터 배포/프로덕션 공개 완료로 해석하지 않는다.
- 비공개 참여 주소: https://play.google.com/apps/testing/app.reeldim . 아직 게시 전이므로 참여 가능 여부·설치를 확인하지 않았다. 마지막 대시보드 실제 참여자 **0명**. 12명 이상·14일 이상 조건은 아직 시작 완료가 아니다.
- 내부 테스트의 원본 빌드1과 소유자 목록을 보존했다. 2026-10-13 23:24 내부 트랙의 최신 출시는 빌드4로 업데이트했고, 소유자 목록은 그대로다. 내부 URL https://play.google.com/apps/internaltest/4701065403089095987 . 내부 참여는 비공개 테스트 조건을 대신하지 않는다.
- LuneTest 폼의 트랙을 `Alpha`로 맞추고 이메일 등록만 확인했다. 서비스는 15대/15일/하루 1~2회 실행을 안내한다. **트랙 게시 및 쿠폰 적용 후 0원 미확인으로 신청·결제하지 않았다.** 화면에는 2,900원과 쿠폰 `4E3YLOZG`가 표시되며 할인은 신청 시 적용한다고 한다. 게시되지 않은 트랙을 게시됐다고 체크하지 않았다. `evidence/lunetest-pending-publication-and-zero-total.txt`.

### 후속 수정 Android 1.0.1 (4) — 내부 테스터에게 제공됨

- 2026-10-13 저녁 Galaxy SM-F707N/Android13에서 제목 `제이`와 본문 `회원님에게 릴스를 보냈습니다`가 분리돼 문구 등록이 막히는 결함을 재현·수정했다. 이름은 감지 조건으로 저장하지 않는다.
- 중간 빌드3은 문구 등록만 해결했고 실제 탭 후 감광은 실패했다. 전경 조회의 과거 잠금 기록이 새 세션을 취소하는 결함을 추가 수정한 **빌드4**를 동일 서명으로 데이터 유지 업데이트 설치했다.
- 실제 릴스 알림 탭 → **raw119/AUTO→38/MANUAL→홈 이탈 후119/AUTO** 성공. 알림 패널에서는38 유지. 복원 뒤 자동 밝기 값은118로 변했고, 마지막 앱 화면은46%/준비됨이었다. 일반 DM 탭은 감광하지 않았다.
- iPhone 제출 빌드2 개발용 재서명 앱도 실제 알림으로 **95→15→95% 두 차례** 재확인했다. 일반 DM은 감광하지 않음. 실제 직전 기준값을 복원했으며 낮 시간의25%로 강제하지 않았다.
- core19 + app JVM2 =21개 PASS, lint0오류/8경고. 빌드4 APK 서명·빌드2와 인증서 일치 확인. 제출 iOS2/Android2 해시 불변. 이 실기기 검사 뒤 사용자 요청으로23:24에 빌드4를 Play 내부 테스트에만 게시했다. Alpha/프로덕션 승급과 Play 경유 실제 설치는 미검증. [내부 배포](android-internal-build4.md), [결과·실패·범위](../reports/dual-device-2026-10-13/README.md).

### UI 다국어 확장 (2026-10-14) — 코드·스토어 문구 반영 완료, 콘솔 입력·실기기 미검증

- 기존 ko·en에 주요 15개 언어(ja, zh-Hans, zh-Hant, es, pt-BR, fr, de, it, ru, id, hi, ar, vi, th, tr)를 추가해 iOS·Android 앱 UI 리소스를 17개 로케일로 구성했다. 자동 번역은 폐기하고 언어별 직접 의역으로 작성했다.
- Android는 `values-*/strings.xml` 15개와 `res/xml/locales_config.xml`(앱별 언어, `android:localeConfig`)를 추가했고, `:app:processDebugResources`가 **BUILD SUCCESSFUL**로 병합 15개 로케일을 확인했다. iOS는 `Localizable.xcstrings` 221키 전량에 15개 로케일을 채우고 `project.yml` `knownRegions`에 반영했으며, `xcrun xcstringstool compile`이 **EXIT=0**, 로케일별 누락 0·플레이스홀더 불일치 0이다.
- 스토어 등록정보도 같은 17개 로케일로 작성해 `release/store-copy.json`에 담았다. 작성 원본 `i18n/store-<tag>.json`·`i18n/store-shared.json`, 조립·검증 `tools/store_copy.py build|check`, 테스트 `python3 -m tools.test_store_copy`(8건). 기존 EN/KO 상세 설명이 "다른 언어는 영어로 표시된다"고 안내하던 사실 오류를 17개 언어 목록으로 바로잡았다. **App Store Connect·Play Console 입력은 하지 않았다.**
- 2026-10-14 전문 번역가 시점으로 저장 문구를 재검수해 **Android 149건·iOS 62건**을 수정했다(뜻 손실·문법·설정/셋업 용어 혼동·복원 동사 오역·터키어 존칭 불일치·인용부호 이스케이프). 자세한 범주·범위는 [i18n-languages.md](i18n-languages.md).
- **원어민 감수·회귀 번역과 아랍어 RTL·힌디어/태국어 줄바꿈·러시아어/아랍어 복수형의 실제 표시는 기기에서 확인하지 않았다.** iOS 단축어 전용 문구는 ar·hi·th·ru·ja만 전수 정독했고, 나머지 10개 언어는 핵심 용어 워치리스트와 자동 감사(placeholder·state·존칭)만 거쳤다. Android 아랍어 복수형 `zero/one/two`의 숫자 생략은 관례를 따랐으나 lint `StringFormatMatches`로는 확인하지 못했다(이 머신에서 `lintDebug`가 데몬 종료로 완주 실패). 실기기 E2E는 한국어 알림 기준이며 다른 언어 알림 문구로는 검증하지 않았다. **스토어 등록정보 문구는 같은 17개 로케일로 작성해 `release/store-copy.json`에 담았지만 콘솔 입력은 하지 않아**, 다른 언어 지역에는 여전히 기존 영어 문구가 노출된다(스크린샷도 EN/KO 2장뿐). 상세와 검증 증거는 [i18n-languages.md](i18n-languages.md).

## 검증과 남은 제한

- **2026-10-13 16:16 추가 재시험:** 실제 릴스 1회로 새 s30/o31/o32에서 25→15→25 재확인. **제어센터를 열어도 Instagram 이탈로 처리되어 복원됨**을 확인했다. 제어센터의25% 화면은 dim 중 화면이 아니라 이미 복원된 상태다. 녹화 시작/중지는 응답했지만 xcresult 미완성으로 재생 가능한 영상 추출은 실패했다. 새 원장·캡처 및 한계: [재시험 보고서](../reports/iphone-use-2026-10-13/recheck-1611/README.md).

- **2026-10-13 iPhone 12 Pro 실제 한국어 Instagram 검증:** 제출 빌드 2 아카이브를 개발용 재서명하여 설치하고, 실제 릴스 알림→45초 이내 앱 진입→**25%→15%→이탈 후25%** 두 차례 확인. 두 번째 복원은 MolReel을 열지 않고 설정 앱으로 나가 C 자동화만으로 확인했다. DM 왕복도 확인. 기존 설정/설치 ID/과거 원장은 유지됐고 최종 세션/후보 없음, READY/현재25%. [실기기 증거](../reports/iphone-use-2026-10-13/README.md). 스토어 경유 설치·제출 IPA와 byte-identical 실행파일·배너 직접 탭 검증은 아니다. 초기 WDA homescreen 이탈에서는 C 실행을 관측하지 못했으므로 모든 홈 전환 성공으로 일반화하지 않는다. 당시 Android 실사용은 미완료였으며, 저녁의 Galaxy 빌드4 결과는 위 별도 항목을 따른다.

- 최신 빌드 2 소스: 작은 iPhone SE 3세대 **13/13**(모델 11 + UI 2), iPad mini A17 Pro 호환 모드 **4/4**(UI 2 + EN/KO 캡처 2) 통과. `evidence/layout-20261012/{compact-final,ipad-confirm}-summary.json`. 앞선 큰 iPhone 18 Pro Max의 모델/캡처 13/13은 빌드 1 시점이다. 이 시뮬레이터 점검에서는 물리 기기의 밝기·글자 크기·테마를 바꾸지 않았다.
- iPad 최초 app-window 캡처는 잘못 잘려 최종 증거로 쓰지 않는다. 전체 화면 방식으로 수정 후 `captures/layout-ipad-confirm/`에서 재검증했다. 회전·분할 화면·큰 글자/VoiceOver·iPad 실기기 Instagram 연동은 미검증.
- 과거 실기기 31/31은 UX 변경 전 결과다. 과거 한국어 실제 Instagram 흐름과 최신 시뮬레이터 결과를 혼합하지 않는다. 영어 알림 실기기 E2E, 위 Galaxy 외 다른 Android/OEM 동작, 전체 재부팅·잠금·백업 복구는 미검증.
- Android 빌드 2: 호스트 테스트를 `--rerun-tasks`로 새로 실행해 **15/15**, 실패/건너뜀 0. lint 오류 0/경고 8(의존성 2·Cursor 5·단색 아이콘 1). `evidence/android-build2-core-tests-summary.json`, `android-build2.log` 참조. 새 UI/브라우저 실패 경로의 기기 실행은 미검증. 이번 release 작업에서는 계측 테스트를 실행하지 않았다. 이전 13개 에뮬레이터 계측은 주입 이벤트 기반이다.
- Android 캡처 AVD는 데이터 파티션 생성에 7372.80 MB를 요구해 부팅 전 실패했다. 별도 소유 AVD에 `-partition-size 1024`를 지정한 재시도도 같은 요구량으로 실패했다(`evidence/android-shots-emulator.log`). 실패 AVD/설정은 삭제했다. 당시 소유 캐시 정리 후 약 5.4 GiB, 이번 Android 빌드 2 작업 후 약 4.6 GiB 여유로 실제 캡처에는 추가 공간 또는 허용된 다른 환경이 필요하다. `pripic36`과 기존 adb는 변경하지 않았다.
- 지원 사이트 내용은 Aside DOM에서 확인했고 정적 디자인 검사 결과는 `[]`이다. 모바일 viewport API는 `TypeError: not a function`으로 사용할 수 없었다. full-page 캡처는 첫 화면이 반복되어 `evidence/site-desktop-fullpage-invalid.jpeg`로 보존했다. 전체 페이지/모바일 시각 검증 완료나 독립 디자인 리뷰 완료로 취급하지 않는다. 대체 브라우저를 설치하지 않았다.
- 사용한 iOS 캡처 시뮬레이터와 실패한 전용 Android AVD는 종료·삭제했다. 세 release 작업자 터미널도 종료했다. 원본 실패 로그와 결과는 유지한다.

## MVP1 보존

- Android 빌드 2는 `builds/MolReel-1.0.0-2.{aab,apk}`, 해시는 `evidence/android-build2-sha256.txt`에 별도 보존한다. 제출 요청 직후 iOS 2 + Android 2 소스는 `builds/MolReel-MVP1-source-complete-ios2-android2.tar.gz`에 별도 보존한다(동봉 상태 문서는 빠른 검사 진행 시점이며 최신 심사 상태는 이 문서 기준). 기존 iOS 제출물 및 빌드 1 아티팩트를 덮어쓰지 않았다. 상세 변경·정책 근거는 [android-play-policy-pass.md](android-play-policy-pass.md).

- 제출된 iOS 빌드 2: `builds/MolReel-1.0.0-2.xcarchive`, `builds/ios-1.0.0-2/ReelDim.ipa`. `evidence/ios-build2-sha256.txt`의 IPA·앱 실행파일·Info/Privacy plist·4개 템플릿 검증 통과. 소스는 `builds/MolReel-MVP1-source-complete-1.0.0-2.tar.gz`에 별도 보존한다(같이 포함된 Android는 빌드 1). 깨끗한 환경 재빌드는 미검증.
- 이전 `builds/MolReel-1.0.0-1.aab`, `builds/MolReel-1.0.0-1.apk`, `builds/ios-export/ReelDim.ipa`, `builds/MolReel.xcarchive`도 덮어쓰지 않고 보존한다.
- `evidence/mvp1-artifact-sha256.txt`의 네 아티팩트와 `evidence/archived-template-sha256.txt`의 네 단축어 해시 검증 통과. 아카이브 버전/빌드, 네 AEA1 템플릿, 개인정보 manifest 존재도 확인했다(`evidence/archived-build-check.json`).
- 기존 `builds/MolReel-MVP1-source-1.0.0-1.tar.gz`는 선택된 앱/테스트/설정 소스 스냅샷이다. Gradle 실행 스크립트·contracts·일부 검증 도구가 빠져 있어 전체 소스 백업으로 부르지 않는다.
- 보완 스냅샷 `builds/MolReel-MVP1-source-complete-1.0.0-1.tar.gz`에는 소스·설정·wrapper·contracts/fixtures·도구·단축어·스토어 자료를 포함한다. 빌드 캐시, agent 세션, 테스트 결과, 개인 서명키는 제외한다. 목록·해시는 `evidence/mvp1-source-complete-*`에 기록한다. 깨끗한 환경에서의 재빌드는 별도 검증이 필요하다.
- 제출 시점에는 Git 메타데이터가 없어 commit/branch 동결 대신 아카이브와 해시로 보존했다. 2026-10-13 사용자 요청으로 현재 소스·문서의 Git 관리를 시작했다. 서명키·빌드 산출물·원본 기기/브라우저 증거는 Git에서 제외하고 로컬에 유지한다. iOS는 빌드 2를 심사 제출했으며, 제출/보존된 바이너리와 자료를 MVP2 작업으로 덮어쓰지 않는다. 발신자 지정은 후속 버전으로 미룬다.
