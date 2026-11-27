# 수익화 근거 조사 (money.md)

기준일 2026-11-27. 읽기 전용 조사. 라벨: **확인됨** = 1차 페이지를 Aside 탭으로 직접 열어 문장·수치를 읽음 / **가능성 높음** = 열람했으나 2차 자료이거나 차트 픽셀 추정이거나 WebFetch로만 읽음 / **불확실** = 검색 스니펫만 보았거나 자기보고·가정 기반.
"출처 진술"과 "추론"은 항상 구분했다. 찾지 못한 값은 "not found"로 적었다.

---

## (a) 결정에 쓸 핵심 근거 (12개)

1. **iOS 비구독 체험은 공식 문구가 아직 있다.** App Review Guidelines 3.1.1 (Last Updated 2026-10-16): "Non-subscription apps may offer a free time-based trial period before presenting a full unlock option by setting up a Non-Consumable IAP item at Price Tier 0 that follows the naming convention: 'XX-day Trial.'" https://developer.apple.com/app-store/review/guidelines/ — 확인됨
2. **Google Play 일회성 상품에는 무료 체험 offer가 없다.** one-time product offer 종류는 Pre-order, Discount, Play Games reward뿐이고, "free trial"은 구독 offer에만 있다. https://support.google.com/googleplay/android-developer/answer/16430488 — 확인됨 (Android의 7일 체험은 앱 안 타이머로 직접 구현해야 함)
3. **₩2,900은 한국 App Store IAP로 실재한다.** 세계문학 일력, 좋은가계부, 카카오톡, 심스페이스 등 한국 앱 IAP 목록에서 ₩2,900을 직접 확인했다. https://apps.apple.com/kr/app/id362057947 (카카오톡) 외 — 확인됨. 단, 달러 환산(equalization)은 $1.99 → ₩3,300이고 ₩2,900은 나오지 않는다 (https://metarun.dev/guides/app-store-price-tiers, 2026-10-12 / https://obelisk.club/tools/app-store-price-points, 2026-11-01) — 가능성 높음 (제3자, 두 곳 일치)
4. **한국 개인 개발자가 유료 판매를 하려면 사실상 사업자등록이 필요하다.** Apple DPLA Exhibit C 7. KOREA: "it is a condition of Schedule 2 and Schedule 3 that You have a Korean Business Registration Number ("BRN") or a Registration Number with Korean National Tax Service" https://developer.apple.com/support/terms/apple-developer-program-license-agreement/ — 확인됨. Google Play도 한국 유료·IAP 개발자에게 사업자등록번호·통신판매업 번호·신고기관을 요구한다 https://support.google.com/googleplay/android-developer/answer/6223646 — 확인됨
5. **통신판매업 신고는 간이과세자이거나 직전연도 거래 50회 미만이면 면제**(공정위 고시 제2022-4호 제2조). https://www.law.go.kr/admRulInfoP.do?admRulSeq=2100000210384 — 확인됨. 하지만 Play의 요구 항목에는 면제 예외 문구가 없다 — 확인됨(없다는 사실)
6. **순수령액 계산**: 수수료 15%(Apple Small Business, Google 첫 $1M 15%)는 VAT 제외 가격 기준이다. ₩2,900 → 순 약 ₩2,241, ₩4,400 → ₩3,400 (소득세 전). Apple 공식: "Developer Proceeds … customer price minus applicable taxes and Apple's commission", 한국 개발자는 VAT 추정액을 먼저 뺀 뒤 수수료 계산 https://developer.apple.com/support/terms/apple-developer-program-license-agreement/ — 확인됨
7. **일회성 Pro의 설치→구매 전환은 소표본에서 대략 1~5%.** r/androiddev $0.99 해제 "400+ downloads and 20+ premium purchases"(약 5%, 2024-09-22), Indie Hackers $2.99 광고제거 "1-2% of people who Dl the app to pay"(2020-11-24), r/iosapps "for every 100 downloads… 1-2 find they need Pro"(2026-09-29). 전부 자기보고 — 불확실~가능성 높음
8. **구독 앱 기준 벤치마크**: RevenueCat 2026 D35 download-to-paid 중앙값 freemium 2.1% / hard paywall 10.7%, 전체 2.0%(Utilities·Productivity는 차트 픽셀 추정 약 1.9%) https://www.revenuecat.com/state-of-subscription-apps — 확인됨(Utilities 값만 가능성 높음)
9. **체험 길이**: 인과 증거(무작위 현장실험)는 7일이 14·30일보다 낫다 (Yoganarasimhan et al., Management Science 2022, 7일 uniform이 "5.59% increase in subscriptions", https://arxiv.org/abs/2006.13420). 벤더 상관 데이터는 길수록 높다(RevenueCat 17–32일 42.5% vs ≤4일 25.5%). 5–9일이 "sweet spot" — 가능성 높음 (SaaS 실험, WebFetch)
10. **수요 순위: (b) 사생활 보호 어둡게 > (a) 앱 열면 무음 > (c) 집 밖에서 무음.** (b) 대중교통 훔쳐보기 경험 67.4%(Eiband CHI 2017), 알아챈 사람의 90.2%가 부정 감정; (c)는 단축어/갤럭시 루틴이 이미 해결 — 확인됨/가능성 높음
11. **경쟁 가격 앵커**: Android 앱별 화면 어둡게 PriVight 평생 ₩8,900(무료 앱규칙 1개), 앱별 볼륨 AppVolume Pro ₩3,300~6,900(무료 규칙 2개), Darker Pro ₩3,900; 습관 앱 one sec 평생 ₩149,000(무료 앱 1개). iOS에서 "앱 열면 자동 어둡게" 앱은 못 찾음. https://play.google.com/store/apps/details?id=com.tazapps.privight — 확인됨
12. **기존 무료 기능을 잠그면 반발**: one sec Play 리뷰 2026-11-08 3점 "Not cool to see developers put existing features behind a paywall", Opal·Auto Screen Dimmer 등 동일 패턴. 반발을 피한 사례는 전부 기존 사용자 영구 무료(grandfathering)였다 (Donny Wals 2026-01-30 `originalAppVersion` 방식, Velja는 구버전 무료 유지) — 확인됨

---

## (b) 제시된 전제와 근거가 어긋나는 부분

| 전제 | 근거 | 라벨 |
|---|---|---|
| "개인 개발자가 단순히 ₩2,900을 팔면 된다" | Apple은 한국 거주 개발자에게 BRN 또는 국세청 고유번호를 조건으로 건다(미제공 시 한국 스토어에서 앱 제거 또는 송금 보류 가능). Google Play는 한국 유료·IAP 개발자에게 사업자등록번호+통신판매업 번호+신고기관명을 요구. 현재 Android가 무권한·무수익이라 이 요건을 지금까지 피했을 가능성이 크다. 사업자등록(간이과세)이 사실상 선행 조건. | 확인됨 |
| "₩2,900 = 미화 $1.99" | Apple 자동 환산은 $1.99 → ₩3,300, $2.99 → ₩4,400. ₩2,900은 가격 포인트로 존재하지만(여러 한국 앱 IAP에 있음) 환산에서는 나오지 않으므로 KRW로 직접 지정해야 한다. 한국 가격이 2026-05-28에 한 번 갱신됨(기준 스토어가 한국이 아닌 경우). | 확인됨(존재)/가능성 높음(환산값) |
| "Android 빌드는 권한 0개" | 인앱 결제(Play Billing)를 붙이면 결제 권한이 manifest에 병합될 가능성이 높다(조사 자료에는 없음, 제 지식 기반 추론). 또한 "집 밖일 때만"은 위치 또는 Wi-Fi SSID 판별이 필요해 보이며 Android 최근 버전에서 SSID 조회에는 위치 권한이 필요한 것으로 알고 있다(미검증). 스토어의 "권한 없음, 계정 없음, 분석 없음" 홍보와 충돌 가능. | 불확실(추론) |
| "스토어 문구: 무료, 광고·구독 없음" | 일회성 구매는 "구독 없음"과는 양립하지만 "무료" 문구는 수정해야 한다. 현재 무료로 쓰는 기능(앱 1개 초과)을 유료로 옮기면 retroactive paywall로 반발. | 확인됨(반발 사례) |
| "7일 무료 체험을 양 플랫폼에서 동일하게" | iOS는 ₩0 비소비성 IAP("XX-day Trial")가 공식 방식이고, 앱 자체 로컬 타이머만으로는 거절된 사례가 있다(r/iOSProgramming 2026-04-10, 거절 문구 "Pro features were automatically implemented without triggering any purchase flow"). Android는 일회성 상품에 체험이 없어 로컬 타이머뿐. 두 플랫폼 UX가 달라진다. | 확인됨(문구)/불확실(거절의 일관성) |
| "서버 없음, 로컬 체험 타이머로 충분" | 로컬 타이머는 앱 재설치·시간 조작으로 우회 가능하다. iOS는 ₩0 IAP의 `purchaseDate`로 신뢰성 있게 시작/종료를 관리하라는 것이 Apple 직원 안내. | 확인됨 |
| "카운트다운 같은 압박 UI는 한국 다크패턴 규제 대상" | 공정위 가이드라인 본문에 카운트다운·타이머 전용 유형은 없다(검색 결과 0건). 다만 거짓 할인·유인판매는 제21조 제1항 제1호로 다룬다. 숨은갱신(제13조 제6항)은 정기결제만 해당이므로 일회성 평생 구매는 해당되지 않는다. | 확인됨(없음)/가능성 높음(적용 범위) |
| "추천 안: 가격은 낮을수록 좋다" | 인디 사례 대부분 $0.99/$1.99/$2.99 사이 전환 차이를 못 느꼈고, 가격을 두 배로 올려도 판매량이 거의 안 변한 사례가 있다. 반대로 게임 IAP 가격탄력성 −1~−4 연구도 있다. 증거가 갈린다(§9). | 불확실 |
| RevenueCat 문헌의 "lifetime이 더 좋다" 인상 | lifetime-dominant 앱의 install당 매출은 D60 $0.24로 yearly-dominant $0.46보다 낮다. Adapty: lifetime은 구독 매출의 1%(이를 파는 앱 평균 5.6%). | 확인됨/가능성 높음 |

---

## Q1. 프리미엄 설계 근거

### 1-1. 벤더 보고서 수치 (직접 열람 후 재대조)

| 항목 | 값 | 출처 | 라벨 |
|---|---|---|---|
| 하드 vs 프리미엄 download-to-paid D35 중앙값 | hard 10.7% (상위 25% 20.0%), freemium 2.1% (상위 25% 4.5%, 범위 0.3–8.2%) | RevenueCat State of Subscription Apps 2026, https://www.revenuecat.com/state-of-subscription-apps (페이지에 날짜 없음, 데이터 2025~2026-01/02, 115,000+ 앱) | 확인됨 |
| 하드 vs 프리미엄 1년 리텐션 | 27% vs 28% | 동일 | 확인됨 |
| 하드 vs 프리미엄 RPI D60 | $3.09 vs $0.38 | 동일 | 확인됨 |
| download-to-trial D30 | Utilities 6.5%, Business 9.1%, H&F 6.9% | 동일 | 확인됨 |
| download-to-paid D35 Utilities / Productivity | 텍스트에 없음. 차트 픽셀 추정 Utilities 중앙값 약 1.9%(상위 25% 약 4.4%), Productivity 약 1.9–2.0%, 전체 2.0% | 동일(차트 스크린샷, 오차 ±0.1pp 자체 보정) | 가능성 높음 |
| 체험 길이별 trial→paid 중앙값 | ≤4일 25.5%, 5–9일 37.4%, 10–16일 35.4%(분산 큼), 17–32일 42.5%. "5–9 days appears to be a 'sweet spot'" | 동일 | 확인됨 |
| 체험 Day 0 취소율 | 3일 55.4%, 7일 39.8%, 14일 35.7%, 30일 31.1% | 동일 | 확인됨(재대조) |
| Utilities 월간 플랜 체험 | 10–16일 47.4%, 17–32일 44.0% | RevenueCat blog "free trial length", 2026-09-25, https://www.revenuecat.com/blog/growth/free-trial-length (WebFetch). 글 스스로 "correlational"이라 경고 | 가능성 높음 |
| 가격대별 D35 download-to-paid | 낮은 가격 1.4%, 중간 2.0%, 높은 가격 2.8% | RevenueCat 2026 | 확인됨 |
| lifetime 병행 | 구독 앱의 23.2%가 구독+lifetime, "One in four apps offer a lifetime plan"; lifetime-dominant 앱 RPI D14 $0.19 / D60 $0.24 (yearly-dominant $0.36/$0.46) | RevenueCat 2026 | 확인됨 |
| Adapty 퍼널 | 설치→체험 10.9%, 체험→유료 25.6% (한국어 리포트 FAQ); Utilities 블로그는 13.8% / 26.2% | https://adapty.io/ko/state-of-in-app-subscriptions/ , https://adapty.io/blog/utilities-app-subscription-benchmarks (Updated 2026-06-29) | 확인됨 |
| Adapty 일회성 구매 매출 비중 | 6.42%(2023) → 7.83% → **10.32%(2025)** | 동일 한국어 리포트 | 확인됨 |
| Adapty 온보딩 vs 이후 페이월 | 온보딩 0.85% vs 이후 0.23%(조회→유료), 첫 구매의 93%는 설치 당일, 이후 페이월이 구독 매출의 38% | https://adapty.io/state-of-paywalls/ (2026, WebFetch) | 가능성 높음 |
| Adapty Utilities/Lifestyle | 매출의 48%는 첫 세션 이후에 시작 | https://adapty.io/blog/paywall-optimization-tests (2026-11-01, WebFetch) | 가능성 높음 |
| Adapty lifetime | 14% 앱이 제공, 구독 매출의 1%(제공 앱 평균 5.6%), 연간 옆에 놓으면 이긴 테스트에서 매출 +10–15%, 가격은 연간의 약 1.3배 | 동일 블로그 | 가능성 높음 |
| 소프트 vs 하드 | 소프트가 페이월 조회→결제 전환 약 50% 높음, 하드는 LTV 21% 높음; 하드는 체험 시작 +48%, 직접 구매 −33% | Adapty 2026 리포트/State of Paywalls | 확인됨/가능성 높음 |
| 설치→체험 무체험 | Utilities 체험 채택 78.0% → 84.7%; 12개월 install LTV 중앙값 Utilities $1.09 | Adapty Utilities blog | 확인됨 |

**정정(중요)**: 1차 보고서에 있던 "Adapty 체험→유료 27.8%, 설치→체험 11.2%"는 재대조에서 확인되지 않았다. 27.8은 전환율이 아니라 "리텐션 1위와 꼴찌 카테고리 격차 27.8%p"(Utilities 58.1% − H&F 30.3%)였다. 위 표의 10.9%/25.6%를 쓸 것. (Aside 재열람, 가능성 높음 → 확인됨)

**사용 주의**: 이 숫자들은 구독 앱 중심이다. 일회성 해제 앱의 직접 벤치마크는 Appfigures·Sensor Tower·data.ai에서 not found. AppsFlyer State of App Monetization 2026은 "Non-gaming apps convert 9.84% of installs to one-time buyers … within 30 days"라고 쓰나 분모 정의를 페이지에서 확인하지 못했으므로(IAP 측정 앱의 설치로 보임) 위 2%대와 직접 비교하면 안 된다. https://www.appsflyer.com/resources/reports/app-marketing-monetization-report — 가능성 높음(분모 불명). Apple Tech Talk은 대시보드 예시로 "after one day, 1% of users who downloaded this app made a purchase and after 60 days it's up to 3%"라고 말하지만 벤치마크가 아니라 예시다 https://developer.apple.com/videos/play/tech-talks/111460/ — 확인됨(예시일 뿐).

### 1-2. 학술 논문 (WebFetch로 초록/원문 열람, Aside 아님)

| 논문 | 핵심 | 시사점 | 라벨 |
|---|---|---|---|
| Niculescu & Wu (2014), *Information Systems Research* 25(1):173–199, https://pubsonline.informs.org/doi/abs/10.1287/isre.2013.0508 | 2기 모형. "FLF is optimal when the prior on premium functionality is either relatively low or high, but not in between." 효과 크기 없음 | 기능제한 프리미엄은 조건부 최적(a),(c) | 가능성 높음 |
| Cheng & Liu (2012), *ISR* 23(2):488–504, https://pubsonline.informs.org/doi/10.1287/isre.1110.0348 | 시간제한 체험의 최적 시간 존재, 기능제한과 비교 | 시간제한 vs 기능제한은 네트워크 효과·불확실성에 의존 | 가능성 높음 |
| Cheng, Li & Liu (2015), *POM* 24(3), https://journals.sagepub.com/doi/10.1111/poms.12248 | "The hybrid strategy weakly dominates the limited and time-locked versions" | **기능제한 무료 + 시간제한 전체 체험의 혼합이 우월**(= 현재 설계와 같은 구조) | 불확실(스니펫) |
| Dey, Lahiri & Liu (2013), *JMIS* 30(2):239–268, https://www.jmis-web.org/articles/293 | "A time-locked trial is optimal only when the rate of learning is sufficiently large" | 학습이 빠른 제품(설정 한 번에 효과가 보이는 이 앱)일수록 시간제한 체험이 맞다 | 가능성 높음 |
| Yoganarasimhan, Barzegary & Pani (2022), *Management Science*, https://pubsonline.informs.org/doi/10.1287/mnsc.2022.4507 , https://arxiv.org/abs/2006.13420 | SaaS 무작위 현장실험 7/14/30일. "shorter trial lengths (surprisingly) maximize customer acquisition, retention, and profitability"; 7일 uniform이 최선, "5.59% increase in subscriptions"; 개인화 정책은 30일 uniform 대비 +6.8% | **체험 7일 선택을 지지하는 유일한 인과 증거**. 단 B2B SaaS | 가능성 높음 |
| Datta, Foubert & Van Heerde (2015), *JMR* 52(2):217–234, https://journals.sagepub.com/doi/10.1509/jmr.12.0160 | "the average customer lifetime value of free-trial customers [is] 59% lower than that of regular customers" | 체험 유입 고객의 가치가 낮다(구독 맥락) | 가능성 높음 |
| Gu, Kannan & Ma (2018), *Journal of Marketing* 82(6):10–27, https://journals.sagepub.com/doi/abs/10.1177/0022242918807170 | 무작위 현장실험(책). 상위 티어 추가가 기존 프리미엄 판매를 늘림(compromise/attraction effect) | 잠긴 상위 옵션을 보여주는 것이 전환을 올릴 수 있음(d). 책 시장 한정 | 가능성 높음 |
| Koch & Benlian (2017), *Electronic Markets* 27:67–76 | 225명 온라인 실험. Premium-first가 Free-first보다 전환 유의하게 높음 | 처음에 프리미엄 경험을 주는 편이 유리(d) | 불확실(스니펫) |
| Lambrecht & Misra (2017), *Management Science* 63(4), https://pubsonline.informs.org/doi/10.1287/mnsc.2015.2383 | 수요가 높을 때 무료를 더 많이 | 무료 비율은 고정이 아니라 가변(c) | 가능성 높음 |
| Pauwels & Weiss (2008), *Journal of Marketing* 72(3):14–31 | 무료→유료 전환은 양날의 검, 새 무료 가입 모멘텀이 선행 | 기존 무료를 유료화하는 위험(e) | 가능성 높음 |
| Cao, Chintagunta & Li (2023), *JMR*, https://journals.sagepub.com/doi/10.1177/00222437221131562 | 무작위 현장실험. "hard landing"이 기존 사용자 전환에 유리, 효과 크기 불명 | 기존 사용자 대상 하드 전환의 상반된 근거 | 불확실(스니펫) |
| Kannan·Gu·Li 정리(AMA) | "The conversion rate from free to premium upgrades for most firms range between 2–5 percent." https://www.ama.org/marketing-news/selecting-and-optimizing-the-freemium-sales-model | 2–5% 기준선 | 가능성 높음 |
| Liu, Au & Choi (2014), *JMIS* 31(3):326–354 | 711개 Google Play 앱 패널. 무료 앱 품질이 유료판 매출에 중요 | 무료 티어 품질(c) | 가능성 높음 |

못 찾은 것: 사용자가 말한 "Lee & Choeh", "Adoption, Piracy, and Optimal Free-trial"은 해당 제목으로 확인되지 않았다(Lee & Tan 2013 JMIS는 freeware vs trialware 차이 없음 — 스니펫). Wagner·Benlian·Hess(2014)는 Springer 에러로 초록만 스니펫. Eiband 외 이외의 위 논문은 효과 크기가 초록에 거의 없다.

### 1-3. 질문별 정리 (출처 진술이 아닌 **추론**)
- **(a) 기능제한 vs 시간제한**: 이론은 조건부이고, 혼합이 우월하다는 결과(Cheng·Li·Liu)가 현재 설계(앱 1개 무료 + 7일 전체 체험)와 맞는다. 이 앱은 효과가 설정 직후 보이는 제품이라 시간제한 체험의 조건(빠른 학습)을 충족한다.
- **(b) 체험 길이**: 인과 실험은 7일 우세, 벤더 상관은 길수록 높음(생존편향 경고). 7일은 방어 가능한 선택. 3일은 Adapty가 주간 플랜 전용으로 권장.
- **(c) 무료 비율**: 검증된 최적 비율은 없다. 경쟁 앱 무료 한도는 앱 1개(one sec), 앱 1개·규칙 1개(PriVight), 규칙 2개(AppVolume), 규칙 3개(Opal) — §7.
- **(d) 잠긴 기능 노출**: 증거는 "보여주는 편이 유리"(Gu et al.)와 "티저가 오히려 구독 클릭을 낮춤"(뉴스 페이월 연구, 스니펫)으로 갈린다. Clearspace 리뷰는 "무엇이 무료인지 모르겠다"며 불만 — 경계를 명확히 하는 것이 중요.
- **(e) 페이월 타이밍**: 산업 데이터는 초반 우세(온보딩 4배, 첫 구매 93%가 설치 당일). 반대로 Utilities는 매출 48%가 첫 세션 이후. 온보딩 vs 맥락형 페이월의 동료심사 연구는 not found. 이 앱은 "두 번째 앱을 고르려는 순간" 같은 필요 시점 페이월이 자연스럽다(추론).

---

## Q2. 일회성 구매 경제성 (인디 실제 보고)

모두 자기보고이고 대부분 Reddit이다. 생존자 편향 있음. 한국어 소스에서는 설치→구매 수치를 가진 글을 못 찾았다(GeekNews, velog, 네이버, Mastodon, HN 모두 not found).

| 사례 | 수치 | 날짜 | URL | 라벨 |
|---|---|---|---|---|
| r/androiddev, 2개 무료+$0.99 해제 | "400+ downloads and 20+ premium purchases" (약 5%) | 2024-09-22 | https://www.reddit.com/r/androiddev/comments/1fmtzts/frustrated_with_1_star_reviews_complaining_about/ | 가능성 높음 |
| r/indiehackers Mac 앱 $4.99 | "840 product page views and 22 sales in a single day (a 2.6% conversion rate)"(페이지뷰 기준) | 2025-09-10 | https://www.reddit.com/r/indiehackers/comments/1nd671j/launched_my_first_mac_app_heres_the_data_from_my/ | 가능성 높음 |
| r/AppStoreOptimization | "746 downloads", 55 purchases, $339 (약 7.4%). 평생 $4.99→$9.99→$24.99 인상 | 2026-04-11 | https://www.reddit.com/r/AppStoreOptimization/comments/1sidstm/i_made_339_proceeds_in_45_days_of_app_release | 가능성 높음 (다운로드 대비 구매 55/746) |
| r/iosdev | 2K downloads, 총 $98, 구매자당 $4.08 (약 24명, 약 1.2%) | 2026-01 | https://www.reddit.com/r/iosdev/comments/1qp5w29/indie_ios_app_stats_after_some_time_live_recently/ | 가능성 높음 (구매자 수는 제 계산) |
| r/iosapps 댓글 | "For every 100 downloads, and 30 retained users, 1-2 find they need Pro"; "$2.98 lifetime", "$3.99 lifetime" | 2026-09-29 | https://www.reddit.com/r/iosapps/comments/1wtoovh/discussion_is_it_a_new_trend_that_users_are_angry_about_having_to_pay/ | 가능성 높음 |
| Indie Hackers 광고제거 IAP $2.99 | "getting about 1-2% of people who Dl the app to pay", "$0.99, $1.99를 써봤지만 차이를 못 느꼈다" | 2020-11-24 | https://www.indiehackers.com/post/everyday-100-200-new-organic-downloads-are-good-or-average-numbers-for-ios-app-1ff4744406 | 불확실(오래됨) |
| r/SideProject | 1,250 downloads, 52 lifetime + 2 monthly, 약 $700 (약 4%; 평생 가격 본문에 없음, $13 정도로 추정) | 2026-02-14 | https://www.reddit.com/r/SideProject/comments/1r4i7b1/1250_downloads_54_paying_users_i_genuinely_thank | 불확실(가격 범위 밖일 수 있음) |
| Emrld Labs, 12개 앱 런칭 | "Conversion from free to paid ranged from 3% to 12%" | 2026-04-03 | https://emrldlabs.com/blog/freemium-vs-paid-what-we-learned-from-12-app-launches | 불확실(원자료 없음) |
| 클리앙 | 유료 앱 990원+인앱 5,500원 구조가 "수익이 가장 높았습니다"; 유료 1위 때 "일 200불-400불" | 2023-10-10/11 | https://www.clien.net/service/board/park/18354706 , https://www.clien.net/service/board/park/18355746 | 불확실(수치 삭제됨) |
| 디스콰이엇 | 프리미엄 ₩14,900 비소비성 3건 결제(설치 수 없음) | 2026-08-20 | https://disquiet.io/articles/oos3lB | 불확실 |
| r/iOSProgramming 선결제 $4.99 | 171 downloads, 전환 0.6%(페이지뷰→다운로드), proceeds $627 | 2026-01-08 | https://www.reddit.com/r/iOSProgramming/comments/1q7ez09/postmortem_the_reality_of_a_paid_upfront_niche_app/ | 가능성 높음 (IAP 아님, 가격 장벽 근거) |

**제 해석**: 소표본에서 설치→구매 약 1~5%, 기사 간 일관되게 "1–3%" 대역(FunnelHound 2026-11-03, techconcepts 2026-05-27 0.5–3%는 2차). 쇼트폼 유입은 저의도 설치가 많아 하단에 가깝다고 보는 것이 안전하다.

### 가격·인상·할인·지역가격·팁·하이브리드
- **$0.99/$1.99/$2.99 차이 없음**: Indie Hackers 2020 위 글 — 불확실(오래됨).
- **인상해도 판매 유지**: Vaultaire "I almost doubled the price, expecting conversion to fall… sales volume barely changed and revenue essentially doubled overnight" (2026-10-08, https://www.indiehackers.com/post/tech/how-rasty-turek-built-vaultaire-in-three-weeks-and-grew-it-to-40k-month-1BjFvs2akwfIVjMGYO54), SinceWhen $4.99→$9.99(구매 1건)→$24.99 (https://www.reddit.com/r/AppBusiness/comments/1rro8ta/got_240_revenue_and_370_installs_in_10_days_of_my/). 둘 다 $4.99 초과 가격대 — 불확실.
- **가격대 프레임**: Emrld Labs "Under $2.99 — cheaper apps can convert worse", "$2.99 to $4.99 — the impulse purchase zone"(근거 없는 주장); ezscreenshots "$1.99–$2.99 is the dead zone"(스니펫) — 불확실.
- **지역 가격**: r/indiehackers B "$4.99 USD… selling for the equivalent of $8-$9 in Europe", 지역 일괄 인하 시 판매 감소 보고; r/SideProject 댓글 "India and Gulf users at US prices will almost never convert" — 불확실.
- **평생+구독 하이브리드**: Vaultaire 월 $1.99/연 $9.99/평생 $29.99에서 평생이 고객의 약 54%, 매출의 79%; Bartender 6 $20 일회성 + Pro $15/년 (https://www.reddit.com/r/macapps/comments/1tb494r/bartender_enters_a_new_era_with_top_shelf/ , 2026-05-12) — 가능성 높음.
- **팁 jar**: 수익 수치 not found. 경쟁 앱 ScreenZen(US 평점 55K)과 Foqos(6.2K)는 팁 IAP만 있다(§7) — 확인됨(구조), 수익은 not found.
- **런칭 할인**: Sindre Sorhus 블랙프라이데이 (§7). Adapty: 할인 ≤30%면 6개월 매출 90% 유지, 60% 초과는 46% (https://adapty.io/blog/paywall-optimization-tests, WebFetch) — 구독 데이터, 가능성 높음.

### 무료 앱이 나중에 유료화된 사례
- **Velja (Sindre Sorhus)**: "After providing Velja for free for 3 years with 130K downloads, I made the decision to make it paid. This isn't about revenue. It's about managing my time more effectively by reducing the support burden." 구버전은 무료로 유지("they will not run on newer macOS versions") https://sindresorhus.com/velja — 확인됨. 리뷰 반발 수치 not found.
- **KeepGoing Hub → Den**: 기존 사용자 "licensed, for good… it stays free, all of it", 신규 $14.99/런칭가 $9.99, 14일 체험 https://dev.to/hoatrinhdev/my-free-mac-app-now-has-a-price-here-is-the-line-i-drew-2eim (2026-10-25) — 확인됨
- **Donny Wals, Maxine 유료→프리미엄**: 기존 사용자 평생 무료, `AppTransaction.originalAppVersion` 비교 https://www.donnywals.com/migrating-an-ios-app-from-paid-up-front-to-freemium (2026-01-30) — 확인됨. RepChime(Medium 2026-05-02): 샌드박스에서 `originalAppVersion`이 "1.0"으로 보여 심사자가 legacy 유저로 오인될 수 있다는 함정.
- **Notability**: 구독 전환 시 기존 구매자 1년 무료를 약속했다가 반발로 "lifetime access"로 번복 https://forums.appleinsider.com/discussion/224926/notability-backs-down-on-subscriptions-for-existing-users (2021-11-03) — 확인됨(구독 맥락).
- **경쟁 앱 리뷰(2026)**: one sec Play 2026-11-08 3점 "Not cool to see developers put existing features behind a paywall"; Auto Screen Dimmer 2023-11-02 "So now I have to pay for something that I've had for free for a year"; Opal 2026-06-03 "리뉴얼 때 기존 무료 기능 유료화" — 확인됨(리뷰 인용).
- **제 추론**: 반발을 피한 사례는 (a) 기존 기능 유지, (b) 기존 사용자 영구 무료, (c) 구버전 무료 유지 중 하나였고 반발은 "이미 쓰던 것"을 잠글 때 집중된다. 신규 기능(위치 조건, 소리 끄기, 시간표)만 Pro로 묶고 기존 사용자는 grandfathering 하는 것이 안전하다.

---

## Q3. 일회성 구매 체험 (iOS ₩0 IAP / Google Play)

**공식 문구 (확인됨)**: App Review Guidelines 3.1.1, Last Updated 2026-10-16, https://developer.apple.com/app-store/review/guidelines/
> "Non-subscription apps may offer a free time-based trial period before presenting a full unlock option by setting up a Non-Consumable IAP item at Price Tier 0 that follows the naming convention: 'XX-day Trial.' Prior to the start of the trial, your app must clearly identify its duration, the content or services that will no longer be accessible when the trial ends, and any downstream charges the user would need to pay for full functionality. Learn more about managing content access and the duration of the trial period using Receipts and DeviceCheck."

같은 3.1.1: "Apps may not use their own mechanisms to unlock content or functionality, such as license keys, augmented reality markers, QR codes…", "you should make sure you have a restore mechanism for any restorable in-app purchases." 2025–2026 변경 이력(Apple News)에서 3.1.1 체험 문구가 바뀐 기록은 없다(2026-10-16판은 3.1.1(a) 음악 스트리밍 항목만 수정) — 확인됨.

- **Apple 직원 안내**: Developer Forums thread 722874 (2023-01) "App Store Commerce Engineer": 상품 2개(체험용 $0 비소비성 + 유료 전환 상품)를 만들고 "Your app must accurately provide free trial access based on the name of the IAP and will use the transaction purchaseDate to reliably start/end their trial experience." https://developer.apple.com/forums/thread/722874 — 확인됨
- **로컬 타이머 거절 사례**: r/iOSProgramming 2026-04-10 "App Review rejected it saying 'Pro features were automatically implemented without triggering any purchase flow.' … I'm using a local timer" https://www.reddit.com/r/iOSProgramming/comments/1shzq01/how_do_you_offer_a_trial_period_for_a_onetime/ ; Apple 포럼 thread 129010(2020-02~, 구독 앱이 로컬 체험으로 거절, 다른 앱은 Tier 0 IAP로 승인). **일관된 규칙인지는 확인 못 함** — 불확실. 상반 사례로 3Nsofts(2026-08-05)는 자체 14일 평가판을 소개하며 리뷰 이슈를 언급하지 않았다.
- **0원 구매 시트 UX**: 시트 화면을 직접 보여주는 자료 not found. 확인된 것: 체험 시작 시 Apple ID 확인 단계가 필요하다는 개발자 설명, 그리고 RevenueCat 커뮤니티 답변(2025-04-24, 스니펫) "Apple and Google only support free trials for subscriptions - not non-consumables… the user would need to complete two purchases: one for the free trial, and another for the full unlock" — 불확실.
- **사용 앱**: Omni Group(OmniGraffle)이 2020-01 "$0 trial in-app purchase… 14 days"를 썼다(Indie Spark 2020-01-02 글 인용, 위임 에이전트의 열람 보고에 근거하며 URL은 보고에 없어 not found). 2025-03 Omni 지원 문서는 현재 Omni Account 로그인으로 14일 체험이라 안내해 현재도 $0 IAP인지는 not found. Sindre Sorhus는 IAP가 아니라 앱 페이지의 별도 체험 빌드 zip 사용. 그 외 유명 앱 사례는 not found.
- **심사 관행**: Omni 글 "App Review often mandates that the app would need to still be 'useful' in some capacity even after the trial period"(2020). 2026 현재 관행인지는 미확인 — 불확실.
- **부작용**: 체험을 넣으면 앱이 무료 다운로드가 되어 Free 차트에서 경쟁(Reverse Everything 2026-08-14, 저자 경험) — 불확실. 이 앱은 이미 무료이므로 해당 없음.
- **한국 규제 관련**: Apple News 2025-02-14 "additional consent must be obtained for your trial or offer… within 30 days"는 자동갱신 구독에만 해당. 비구독 "XX-day Trial"에 적용된다는 문구는 not found.

**Google Play (확인됨)**: "Overview of one-time products", https://support.google.com/googleplay/android-developer/answer/16430488 — 구조 One-time product → Purchase option(Buy, Rent) → Offer. offer 종류 "Pre-order offer", "Discount offer", "Play Games reward offer"; 페이지에 "trial"이 없다. 사전예약은 "currently available only in an Early Access Program (EAP)". 무료 체험은 구독에만: "Offers can provide the user with free trials and/or introductory pricing through one or more offer phases." (Understanding subscriptions, https://support.google.com/googleplay/android-developer/answer/12154973, 스니펫). 일부 검색 결과의 "trial and/or introductory price" 문구는 구독 offer 문서였다고 판단(불확실).
- **제 추론**: Android는 (a) 앱 내 로컬 체험 타이머 + 평생 구매, (b) 구독+평생 병행 중 선택. Google 쪽에 로컬 체험 타이머가 정책 문제가 된다는 근거는 찾지 못했다(not found).

---

## Q4. 가격 포인트

- **Apple 공식 (확인됨)**: https://developer.apple.com/in-app-purchase (Korea (KRW) 탭, Apple Newsroom 2022-12-05 "App Store Pricing Update" PDF p.4 동일): 가격 단계 ₩100(400~20,000), ₩500(500~100,000), ₩1,000(1,000~200,000), ₩5,000, ₩10,000 …; 지원 관례 "Double first digit 440~9,900,000", "X00 400~16,000,000", "X,900 / X9,000 / X90,000 / X900,000 900~15,900,000". "Choose from up to 800 price points by default…" https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase . 개별 가격 포인트 전체 목록(1,000~6,000)은 App Store Connect 로그인이 필요해 not found.
- **₩2,900 실재 확인 (확인됨, 열람한 한국 앱 IAP 목록)**: 세계문학 일력(…/id6752370745) 2,900 ×4, 좋은가계부(id6761641953) 2,900 ×2, 카카오톡(id362057947) 2,900 외 2,500·3,800·3,900·5,000·5,900, 심스페이스(id6471550457) 2,900. **존재 확인되는 인접 가격**: 1,900(사주핑 id6752281515, "Bouns 5 Pings"), 2,200(PhiGolf, It's meee, 포스텔러), 2,500(카카오톡, SBS play, 하루콩), 3,000(네이버 웹툰, 라프텔, 글레이즈), 3,300, 3,900, 4,400(라프텔), 4,900, 5,500. 이 목록은 앱당 약 10개만 보이고 구독·소모성 포함이며, 일부(₩3,000 등)는 2022년 이전 가격 유지일 수 있다. 2,900은 2024년 출시 앱(심스페이스)에도 있어 옛 가격만은 아님.
- **달러 환산 (가능성 높음)**: $0.99 → ₩1,100, $1.99 → ₩3,300, $2.99 → ₩4,400, $3.99 → ₩6,600, $4.99 → ₩7,700, $5.99 → ₩9,900 (metarun.dev 2026-10-12, obelisk.club 2026-11-01, repricecat.com 2026-08-19 모두 $1.99=₩3,300). 한국 가격이 2026-05-28에 갱신됨(기준 스토어가 한국이 아닐 때): https://developer.apple.com/news/?id=y3w8ck7j (2026-05-11). 환산 결과 ₩2,900·2,200·2,500·3,000은 달러 환산으로는 안 나오므로 KRW 직접 지정 필요(추론). 상충하던 "Galva $1.99=₩1,900"은 페이지 404라 폐기.
- **Google Play KR (확인됨)**: "South Korea (KR) … KRW 70 - 600,000" (유료 앱·IAP·구독 공통) https://play.google.com/supported-locations/ (2026-09-28 게시). 제3자 "₩1,000~550,000" 주장은 공식과 달라 폐기. 한국 유료 앱 상세 페이지에서 ₩2,900(Cyberpunk Widgets & Icons, Launcher OS Pro), ₩2,500(Glass Widgets), ₩1,900(Evrything Glass Widget Pack) 가격 확인 — 확인됨(유료 앱 가격이며 IAP 가격 설정과는 별개).

---

## Q5. 수수료·세금 (한국 개인 개발자)

**공식 (확인됨)**
- Apple Small Business Program: "reduced commission rate of 15% on paid apps and Apple In-App Purchases". 자격: 본인·연계 계정 합산 직전 12개 회계월 proceeds ≤ USD 1M(당해도 ≤1M). 등록: ① Account Holder, ② 최신 Paid Apps agreement(Schedule 2) 동의, ③ Associated Developer Accounts 등록. 적용: 승인된 회계월 종료 15일 후부터 조정. https://developer.apple.com/app-store/small-business-program/
- Google Play: "15% for the first $1M (USD) revenue earned by the developer each year", 초과 30% https://support.google.com/googleplay/android-developer/answer/112622 ; 15% 등록은 payments profile, Account Group 생성, 15% 약관 동의 https://support.google.com/googleplay/android-developer/answer/10632485 — 한국은 새 수수료표 적용 지역(호주·EEA·일본·영국·미국)에 포함되지 않아 기존 표 적용.
- **VAT 처리**: Apple 한국 개발자는 "Apple will estimate the VAT amount… deducted from the price payable by End-Users… prior to the calculation of Apple's commission" (DPLA Exhibit B 각주). Apple은 수수료에 한국 VAT를 부과·공제하고 BRN 검증 시 전자세금계산서 발급 https://developer.apple.com/help/app-store-connect/manage-tax-information/manage-invoices-and-other-tax-documents . Google: "If you're located in South Korea, you're responsible for determining, charging, and remitting Value Added Tax (VAT)… If you do not provide Google with your Business Registration Number, Google will charge and remit 10% VAT on invoiced service fees"; 수수료는 순가격 기준 https://support.google.com/googleplay/android-developer/answer/138000 — 확인됨.
- **세무 (공식)**: 기획재정부 해석(국세법령정보시스템 서면-2016-부가-3071 인용): "국내 사업자가 개발한 스마트폰용 응용프로그램을 인터넷 상의 오픈마켓에 등재하고 오픈마켓 운영자의 중개 하에 국내・외 소비자가 이를 유상으로 다운로드받아 사용하는 경우, 동 거래는 용역의 공급으로서 … 과세대상이고, 국외 소비자 … 영세율" https://taxlaw.nts.go.kr/qt/USEQTA002P.do?ntstDcmId=010000000000324937 — 확인됨. 간이과세 기준 2024-07-01부터 연 공급대가 8천만원 → 1억400만원 미만(국세청 보도참고자료 2024-06-18, 스니펫 / 법 제61조 열람) — 가능성 높음; 2026-11 시점 재변경 여부는 미확인.
- **원천징수**: Apple·Google의 열람 공식 문서에 한국 개발자 소득세 원천징수 언급 없음(not found, "없다"가 아니라 "확인 못 함"). 3.3% 원천징수는 클라이언트가 지급하는 외주 개발에 해당한다는 세무사 설명(비공식).

**사업자등록 필요성**
- 공식: 부가가치세법 제2조·제8조 "사업자는 … 사업 개시일부터 20일 이내에 사업장 관할 세무서장에게 사업자등록을 신청하여야 한다". 국세청은 SNS마켓 안내에서 "일회성이 아닌 계속적, 반복적으로 … 판매 … 사업자 등록을 하여야 합니다", 미등록 가산세 공급가액 1% (https://www.nts.go.kr/nts/cm/cntnts/cntntsView.do?cntntsId=7804&mi=2460) — SNS마켓 대상이라 앱마켓에 직접 쓴 문장은 아님(적용은 추론).
- 비공식: 종로세무사 블로그 2025-09-08 "모바일 앱개발자도 마찬가지로 사업자등록을 해야 합니다 … 구글이나 애플에서 발생한 매출도 국세청에 통보가 되기 때문에" https://m.blog.naver.com/saramtax/223999953502 — 불확실(세무사 의견).
- 국세청이 "앱 개발자 = 사업자등록 필요"를 직접 쓴 페이지는 not found.
- **Apple**: Apple 한국 BRN/고유번호 조건 (위 핵심 4). Apple 컴플라이언스 정보에는 개인도 이메일과 BRN만(통신판매업 번호 입력란 없음) https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-korea-compliance-information — 확인됨.
- **통신판매업 신고**: 전자상거래법 제12조 제1항 단서 + 공정위 고시 제2022-4호 제2조("직전년도 동안 통신판매의 거래횟수가 50회 미만" 또는 간이과세자) — 확인됨. **앱마켓이 중개자라서 개발자가 면제된다는 규정은 not found**(1차 보고서 질문의 "시행령 제12조 면제" 전제는 틀렸고 면제 근거는 고시). 공정위 FAQ에서 앱 개발자가 통신판매업자인지 직접 답한 문장 not found. 블로그 의견은 갈림(모두의MVP 2026-10-13: "관할 구청에 확인하세요", 스니펫).
- **Google Play**: 한국 개발자의 유료·IAP에는 "Business registration number / E-commerce license number / The name of the agency which issued the e-commerce license" 요구, 2023-08-31 이후 개인 계정은 전화번호 인증 추가 https://support.google.com/googleplay/android-developer/answer/6223646 , https://support.google.com/googleplay/android-developer/answer/3255733 — 확인됨. 번호가 없을 때의 불이익은 공식 페이지에서 not found(개인 블로그 주장 URL은 404).
- 한국 소비자 영수증 발행 주체는 어느 공식 페이지에서도 not found.

**제 추론**: 지금 수익이 0인 상태에서 Pro(₩2,900)를 팔려면 (1) 간이과세 사업자등록, (2) Play용 통신판매업 번호(면제 대상이어도 입력은 요구됨) 확인, (3) Apple 세금 정보에 BRN 제출이 필요할 가능성이 높다. 이 앱 매출 규모에서는 부가세 관리 비용이 수익을 상회할 수 있다(§9 참조). 세무사 확인 권장.

---

## Q6. 한국 다크패턴 규제 (전자상거래법 개정, 2025-02-14 시행)

- **시행**: 법률 제20302호(2024.2.13) 부칙 "공포 후 1년이 경과한 날" → 2025-02-14 (https://www.law.go.kr/lsInfoP.do?lsId=009318) — 확인됨.
- **제13조 제6항 (숨은갱신)**: "재화등이 무상으로 공급된 후 유료 정기결제로 전환되는 경우에는 … 소비자의 동의를 받고 … 고지하여야 한다." 전환 전 30일 이내(시행령 제20조의2). **정기결제에만 적용** — 일회성 평생 구매에는 해당 없음(제 추론, 법문 근거). 공정위 가이드라인(2026.9): "이 가이드라인은 법적 구속력이 없으며…", 동의는 계약 시 일괄 수령 불가, "단순 이용 지속이나 거부의사 미표현을 묵시적 동의로 해석해서는 안된다". https://www.ftc.go.kr/www/selectBbsNttView.do?bordCd=3&key=12&nttSn=48089 (2026-10-06) — 확인됨.
- **제21조의2 제1항 5개 유형**(웹·모바일 앱 모두 적용, 정기결제 한정 아님): 순차공개 가격책정, 특정옵션 사전선택, 잘못된 계층구조, 취소·탈퇴 방해, 반복간섭 — 확인됨. 가이드라인 13개 유형에는 거짓 할인·추천, 유인 판매, 속임수 질문, 숨겨진 정보 등도 포함. 과태료: 숨은갱신·순차공개 등 1천만원 이하, 거짓 할인 2천만원 이하(법 제45조) — 가능성 높음.
- **카운트다운·시간 압박**: 가이드라인 본문에서 "카운트다운, 타이머, 마감, 임박, 시간제한" 검색 0건(Task A). 독립 유형 아님. 가짜 타이머·가짜 재고는 거짓·과장 표시(법 제21조 제1항 제1호, 표시광고법)로 다뤄질 것이라는 해석은 **공식 확인되지 않은 추론**. 일회성 구매의 "무료 체험 후 유료 전환" 직접 규정은 not found.
- **Apple/Google**: Apple 5.6 "Apps should never prey on users or attempt to rip off customers, trick them into making unwanted purchases… raise prices in a tricky manner… engage in any other manipulative practices", 2.3.1 "promoting a false price… is grounds for removal"; 가이드라인 본문에 countdown/urgency/scarcity 단어 없음, 위젯 전용 규정 not found — 확인됨. Google 구독 정책 "We do not allow apps that subject users to deceptive or manipulative purchase experiences (including in-app purchases or subscriptions)", 체험은 전환 시점·가격·취소 방법 고지 요구 https://support.google.com/googleplay/android-developer/answer/9900533 — 확인됨. 카운트다운 전용 문구 not found.
- **제 추론(실무)**: 위젯·알림에 "체험 N일 남음"을 표시하는 것은 사실 기반이면 규정 위반 근거가 열람한 자료에 없다. 가짜 마감·가짜 할인 문구만 피할 것. 체험 시작 전 기간·잠기는 기능·이후 가격(₩2,900)을 명시해야 하는 것은 Apple 3.1.1 문구에 있다.

---

## Q7. 경쟁·유사 앱 (App Store/Google Play 직접 열람, KR/US, 2026-11-27)

Play 웹은 개별 IAP 목록 없이 "항목당 최저~최고" 범위만 표시. App Store 웹 리뷰는 앱당 약 5~8개만 보여 리뷰 주제는 표본이다.

### 습관·차단 앱 (앱 열기 가로채기 계열)
| 앱 | 가격 구조 | 무료 한도 | 평점/수 | 가격 불만 주제 |
|---|---|---|---|---|
| one sec (https://apps.apple.com/kr/app/one-sec-screen-time-focus/id1532875441) | KR: Pro 1개월 ₩5,000, 1년 ₩15,000, **Lifetime ₩149,000**, Family Lifetime ₩229,000. US: $6.99/$19.99/**$99.99**. Play KR 항목당 ₩3,000–180,000 | **앱 1개**("앱 하나는 무료… 더 많은 앱을 사용하려면 one sec pro") | iOS 4.8 (KR 1.1천, US 24K), Play 4.7~4.8 (4.66만) | 평생·연간이 비쌈("FIFTY dollars… $15 maximum", 2024-12-17), 기존 무료 기능이 유료로 넘어갔다(2026-11-08), 앱 1개만 무료(2026-09-13), 결제 후 오작동 환불 요구 |
| ScreenZen | 무료, 팁 IAP만(KR ₩7,700–66,000, US $5–40) | 앱 수 제한 문구 없음 | iOS 4.9 (KR 391, US 55K), Play 4.8 (37K) | 가격 불만 없음. "One Time Payment… free" 칭찬 |
| Opal | 연 $99.99(KR ₩73,000), 월 $19.99 | 무료 규칙 3개 | iOS 4.7 (92K) | 연 $80–120 비쌈, "single purchase였어야"(2026-09-15), 무료는 규칙 3개뿐 |
| Foqos | 무료, 팁 IAP(KR ₩3,300–17,000, US $1.99–9.99) | 한도 없음 | iOS US 4.9 (6.2K) | "Finally, no paywalls!" |
| Clearspace | KR Premium ₩66,000, 월 ₩9,900 | **앱 1개**(리뷰) | iOS US 4.7 (9K) | 연간 강제, "you really don't know what's free vs not", 광고와 다른 기능 |
| Jomo | KR 평생 ₩129,000/₩149,000, US Lifetime $99.99 | 무료: 세션 1·액션/제한 1·스크린타임 예산 1 | iOS 4.8 (US 2.6K) | 표본에서 가격 불만 거의 없음 |

→ 앱 개수 1개 무료 한도는 one sec·Clearspace·PriVight에서 실제 확인됨(확인됨). ScreenZen·Foqos는 한도 없이 팁 모델.

### 화면 어둡게 / 사생활 보호 / 앱별 밝기 (Android 중심)
| 앱 | 가격 | 비고 |
|---|---|---|
| **PriVight: 화면 어둡게 필터** (com.tazapps.privight, KR) | IAP 항목당 ₩8,900(평생 Premium) | **직접 경쟁**: 선택한 앱이 열려 있을 때 지정 프로필 적용. 무료판은 "사용자 프로필 1개, 앱 규칙 1개, 일정 1개". 다운로드 100+, 평점 표시 없음 |
| Darker (Screen Filter) (com.mlhg.screenfilter) | IAP ₩3,900, Darker Pro 유료 ₩3,900 | 평점 4.6 (2.19만), 100만+ |
| 나이트 스크린: 화면 디머 | IAP ₩1,499–29,000, 배너 광고 1개 | 평점 4.8 (13.6만), 1,000만+, 가격 불만 없음 |
| Brightness Control per app (Galaxy studio) | $0.99–99.99, 주 $14.99 구독 유도 | 리뷰: "I'm not paying for a simple screen filter", "$14.99 PER WEEK" |
| 언제나 밝음 (앱별 최대 밝기) | 첫 앱 무료, 이후 보상형 광고 | 밝게 하는 방향 |
| Privacy Filter: Screen Dimmer | 유료 ₩3,100(광고 없음) | 접근성 서비스로 알림·잠금화면 포함 |
| AppTune – Per-App Settings | IAP $4.99–69.99, 무료 프리셋 3개 | 위젯 누르기 방식, 자동 감지 아님 |
| Luma Sleep (iOS) | KR Luma Pro ₩2,200, Lifetime ₩33,000 | 단축어로 시스템 전체 필터. 앱별 자동 적용 확인 못 함 |
| **iOS에서 "앱을 열면 자동으로 어둡게" 앱** | — | **not found** (Dimmer, Night Screen 등은 수동·프리셋) |

### 앱별 볼륨·자동 음소거 (Play KR만)
AppVolume 앱별 볼륨조절 & 자동 음소거(com.coco.appvolume): IAP ₩3,300–6,900, Pro 일회성, 무료는 조건 규칙 2개; Volume Control by App — Auto: ₩3,300; Auto Volume(Krepel Studio): ₩8,000, 무료는 최대 2개 앱; 앱별 볼륨 조절 & 볼륨 부스터: ₩7,500; ZenMute(위치 기반 자동 무음): ₩1,800. iOS "앱 실행 무음"은 "Mute@Open: Shhh Social Scroll"(평점 0건) 하나뿐. 이 앱들의 리뷰는 표본이 너무 작다 — 확인됨/not found.

### KRW 가격 앵커 (Play·App Store에서 관찰)
소액 일회성 유료·IAP는 ₩1,000~₩8,900에 모인다: ₩1,499(나이트 스크린), ₩2,200(Luma Pro), ₩3,000(one sec 최저), ₩3,300(AppVolume), ₩3,900(Darker), ₩8,900(PriVight 평생). 이 앱의 ₩2,900/₩4,400은 이 대역의 중하단이다(제 추론).

### Sindre Sorhus (https://sindresorhus.com/about , /apps/faq , /apps/discounts — 확인됨)
- 공개 원칙: "Pay once, own forever", "Prices in whole dollars, not $4.99. I have no wish to manipulate my users", "Optimize for Monthly Happiness Percentage, not monthly recurring revenue."
- FAQ: "Why are most of your apps free? … I don't care much about money and I earn enough on my paid apps." 체험: "Most trials are the full app, with a reminder to buy it every 12 hours and no automatic updates" — App Store $0 IAP가 아니라 별도 체험 빌드.
- 2026-11-27 열람 시점의 가격(블랙프라이데이 기간이라 일부 할인가): Dato $12.49(세일, 정가 $18 추정), Velja $7(세일; 스니펫 $10), Supercharge $20, Lungo $4, Menu Bar Calendar $2, Super Menu $4, Bare $3, Scratchpad $12, Aiko $19, Default Browser $6, One Task $2(세일), Text Lens $3.59, Mailway $2, Folder Peek $3(세일). 무료: Gifski, Actions, Pasteboard Viewer 외 약 30개. 블랙프라이데이(2026-11-24~30): App Store 앱 20–50% 할인.
- 인터뷰(Indie Dev Monday 2021-07-26): "I don't have a consistent rule for when to charge. I'm also conflicted about it."
- 가격·일회성 구매에 대한 블로그 글은 not found(블로그 5건, 가격 주제 없음). 유료 업그레이드 사례도 not found. 후원 수익은 공개되지 않음.
- 주의: Sindre 페이지 하단에 AI 에이전트를 향한 지시문처럼 보이는 문장이 있었으나 위임 에이전트가 따르지 않고 무시했다.
- **시사점(추론)**: 소액 정수 가격($2–$4), 무료 체험, 상시 할인 없음 — ₩2,900/₩3,000 같은 낮은 가격이 이 세계의 일반적인 가격이다.

---

## Q8. 수요 신호

**결론(제 판단)**: (b) 사생활 보호 어둡게 > (a) 앱 열면 무음 > (c) 집 밖 위치 기반 무음.

### (a) 앱 열면 자동 무음 — 불편 강도는 높고 앱 요청 글은 소규모
- r/shortcuts "How can I stop my 'mute Instagram/TikTok on open' automation…" (점수 2, 댓글 11, 2025-11-28) "to avoid the classic loud-video-in-a-silent-room horror" https://www.reddit.com/r/shortcuts/comments/1p8mhu4/how_can_i_stop_my_mute_instagramtiktok_on_open/ — 확인됨
- r/shortcuts "Mute phone speaker volume when I leave home" (2024-05-10, 댓글 10) "I hate it when I accidentaly blast everyone's ear…" https://www.reddit.com/r/shortcuts/comments/1coigom/mute_phone_speaker_volume_when_i_leave_home — 확인됨
- 네이버 블로그 2026-10-26 "지하철 공공장소에서 갑자기 소리가 크게 흘러나와서 … 얼굴이 빨개졌던 민망한 기억" https://m.blog.naver.com/songasis/224432527680 — 확인됨
- 서울교통공사 열차 내 소음 민원 2026년 상반기 7,520건, 2025년 전체 11,354건 https://www.kseniornews.com/news/articleView.html?idxno=26922 (2026-07-25) — 확인됨
- 한국 포럼에서 "앱 열면 자동 무음 앱 만들어 달라"는 직접 요청 글은 not found. 틱톡 "Open TikTok on Mute", 유튜브 "피드에서 재생: 사용 안 함", iOS 단축어로 이미 해결 가능(추론).
- 공공장소 소음 설문: Uswitch(영국, 2026-07/08 갱신) 긴 여정에서 가장 견디기 힘든 것 "폰 음악/영상 소리" 35%, 폰 소리에 짜증 난 적 있다 63%, **이어폰을 깜빡해서 소리를 낸 비율 26%** https://www.uswitch.com/media-centre/2026/07/pump-down-the-volume-i-phone-owners-up-to-twice-as-likely-as-android-users-to-play-music-videos-and-calls-out-loud-in-public/ — 확인됨(영국 설문). BBC/TfL 1,000명 중 70%가 이어폰 없는 음악·통화에 불편 (2026-08-05) — 확인됨. 공공장소 우발 재생만 다룬 학술 연구는 not found.

### (b) 화면 어둡게·훔쳐보기 방지 — 가장 두터운 수요
- **Eiband et al., "Understanding Shoulder Surfing in the Wild", CHI 2017**: 설문 N=174. 대중교통 130/193 = **67.4%**, 스마트폰 89.7%, 모르는 사람 74.1%, 정기적 발생 21.8%, 알아챈 사용자의 부정 감정 **90.2%**, 반응은 화면·몸 돌림 43.5%. 설계 시사점: "Privacy protection should not have to be initiated by the user", 대중교통 탑승 같은 상황 정보로 자동 보호 제안. 수치는 저자 공개 PDF를 로컬 pdftotext로 추출(https://www.medien.ifi.lmu.de/pubdb/publications/pub/eiband2017chi/eiband2017chi.pdf), ACM 초록 페이지는 차단 — 가능성 높음/확인됨
- **반대 근거**: Harbach et al., SOUPS 2014: 3,410개 상황 중 11건(0.3%)에서만 위험으로 인식(스니펫), Schneegass 외 437건 중 11건(2.5%)(2차 인용) — 불확실. **제 추론**: "보안 위협" 프레임은 약하고 "민망함·불쾌감" 프레임이 체감과 맞다.
- Tjeldflaat et al. (arXiv 2026-02-09, N=22 2주 현장연구, https://arxiv.org/abs/2602.08465): 노출 걱정 감소 d=1.1, 대중교통 편안함 증가 d=0.67, 피하던 앱 사용 증가(영상통화 82%→41% 등) — 가능성 높음(초록 열람, 세부는 스니펫).
- 한국 반응: 클리앙 "지하철에서 휴대폰 보기..." 조회 39,719·댓글 82(2022-08-26, 매너 이야기가 중심), "사생활 보호 필름 후기" 조회 26,766(2024-11-01) 단점 "필름 자체가 어둡습니다", "주변보니까 다들 필름 바꾸시네요" 댓글 35(2025-05-04) — 확인됨. 조선일보 2026-01-29 삼성 갤럭시 S26 울트라 필름 없는 프라이버시 디스플레이 발표, 필름은 "내 눈에도 화면이 약간 어두워져 보이는 게 단점" — 확인됨. **제 추론**: 필름 불만이 소프트웨어 대안 수요를 시사하나, Samsung 하드웨어 해법은 경쟁 위협.
- Nord 설문(2025-03-26): 출퇴근 미국인 23%가 누군가 자기 기기를 쳐다보는 것을 목격 — 불확실(본문 비어 스니펫).

### (c) 집을 나설 때 무음 — 기본 기능이 이미 해결
- r/shortcuts 3건 모두 "도착하면 볼륨 0%" 한 줄 해법 제시. 갤럭시 "모드 및 루틴"으로 장소별 무음(스니펫). 위치 기반 무음 앱 FamilyZone 평점 0건. ZenMute IAP ₩1,800, 다운로드 50+. 요청의 강도는 (a)와 (c)가 한 글에 섞여 나오는 경우가 많다 — 가능성 높음.
- **제 추론**: "집 밖에서만"은 독립 구매 사유로 약하다. (a)·(b)를 "외출 중일 때만 켜기" 조건으로 묶는 보조 기능으로 쓰는 편이 증거와 맞는다.

---

## Q9. 현실적 수익 모델 (인용한 수치만 사용)

**전제(모두 출처 있음 또는 계산)**
- 순수령액/건 = 가격 ÷ 1.1(VAT 10%) × 0.85(수수료 15%). 근거: Apple Small Business 15%, Google 첫 $1M 15%, 수수료는 VAT 제외 가격 기준(Q5). 소득세·종합소득세·부가세 납부 후 소득은 반영하지 않음. 환불(RevenueCat 가격대별 환불 중앙값 저가 2.7%~고가 4.5%, 구독 데이터)은 반영하지 않음.
  - ₩2,900 → ₩2,636 → **₩2,241**
  - ₩3,300 (Apple $1.99 자동 환산) → ₩3,000 → **₩2,550**
  - ₩4,400 → ₩4,000 → **₩3,400**
- 설치→구매 전환 시나리오(Q2·Q1 범위): **하 1% / 중 2% / 상 5%**. 1% 근거는 r/iosapps·Indie Hackers "1–2%", 2%는 RevenueCat freemium 중앙값 2.1%와 Utilities 차트 추정 약 1.9%, 5%는 r/androiddev $0.99 사례와 AMA 요약의 2–5%. 이 앱은 일회성이고 쇼트폼 유입(저의도)이라 중앙 이하가 현실적(제 판단). 주의: RevenueCat 수치는 구독 앱이다.
- 일회성이므로 "월 순수익"이라기보다 **설치 1,000건당 누적 순수익**이고, 구매의 대부분은 초반에 발생한다(Adapty: 첫 구매의 93%가 설치 당일 — 구독/페이월 맥락).

| 시나리오 | 전환 | 구매자 수/1,000 설치 | ₩2,900 순수익 | ₩3,300 순수익 | ₩4,400 순수익 |
|---|---|---|---|---|---|
| 하 | 1% | 10 | ₩22,410 | ₩25,500 | ₩34,000 |
| 중 | 2% | 20 | ₩44,820 | ₩51,000 | ₩68,000 |
| 상 | 5% | 50 | ₩112,050 | ₩127,500 | ₩170,000 |

(같은 전환율을 가정한 표. 가격이 오르면 전환이 떨어진다.)

**가격 민감도(상수 탄력성 가정)**: ₩2,900→₩4,400은 +51.7%이고 순수령은 1.517배다. 전환 탄력성 e일 때 4,400의 수익은 2,900의 1.517^(1−e)배다.
- e=0.5: 1.23배 (4,400 우위)
- e=1: 1.00배 (손익분기)
- e=2: 0.66배, e=4: 0.29배 (2,900 우위)
- 근거 충돌: 인디 사례는 비탄력적(Indie Hackers $0.99/$1.99/$2.99 차이 못 느낌; Vaultaire·SinceWhen 가격 인상 후 판매 유지)인 반면, 게임 IAP 2023 연구는 전환의 가격탄력성 −1~−4 (ScienceDirect, 스니펫만 — 불확실), Adapty 구독은 "Monthly conversion drops ~53% as prices move from low to mid range"(구독, 가능성 높음). 이 앱의 탄력성은 **미지수**이며, 실제로 안다고 말할 수 없다. 두 가격을 지역·기간별 A/B로 시험해야 한다(예: Apple은 가격 변경 예약 가능).

**Pro 7일 체험의 영향**: 일회성 체험의 전환 데이터는 not found. Datta et al.(구독)은 체험 유입 고객 LTV 59% 낮음, Yoganarasimhan et al.은 7일이 14·30일보다 구독 수가 많음. 방향이 갈리므로 체험이 전환을 올릴지 낮출지는 알 수 없다.

**규모감**: 설치 1,000건 중 중간 시나리오(2%)에서 ₩2,900 순수익은 약 ₩45천. 월 1,000 설치에서 월 약 ₩4.5만, 월 10,000 설치에서 약 ₩45만. 이 수익이 사업자등록·세무 관리 비용·Play 결제 정책 대응을 상쇄하는지는 개발자 판단 사항. 한 가지 직접 참고: 여러 앱을 운영하는 인디의 "2,100 installs, 45 bucks revenue in 5 months"(r/SideProject 2026-10-17, 스니펫·본문 삭제) — 불확실.

---

## Q10. 마케팅 각도

- **메시지 A/B 데이터는 not found.** 프라이버시 vs 민망함 vs 눈 편안함을 직접 비교한 실험 자료 없음. 간접 근거:
  - 알아챈 사용자 90.2%가 부정 감정(분노, 불안, 압박, 당혹)이지만 위험으로 인식은 0.3~2.5% (Eiband, Harbach) → **"보안"보다 "민망함 방지" 프레임이 체감과 맞다**(제 추론).
  - 눈 편안함 시장은 크지만 경쟁이 큼: 블루라이트 차단 Play 1,000만+ 설치, 리뷰 34.2만(스니펫). 사생활 보호 화면 앱은 Screen Guard 100만+(평점 3.1, 리뷰 1.22만), Privacy Display: Screen Filter 100만+(평점 3.3, 리뷰 6.64K, 2026-11-27 열람) → 기존 앱 불만이 크다(추론).
- **쇼트폼의 설치 효과**: 소형 유틸 앱 사례는 not found. 가장 가까운 스크린타임 앱 BePresent: TikTok 7개+Instagram 2개 계정, 한 계정 약 4,040만 뷰, 월 4만+ 다운로드, 월 약 $20,000 (2025-01, 에이전시 글, 2026-10-30) https://reelsfarm.com/blog/bepresent-tiktok-marketing-case-study — 불확실(에이전시 홍보). Magnetic(말하기 앱) 하루 약 10건 → 최고 200건, 수익 약 $4,000, 이후 포맷 효과 소멸 https://jackmitchell.space/articles/how-i-got-3-million-views-on-instagram (2026-10-06) — 가능성 높음(창업자 자기보고). 조회 대비 설치 약 0.6~0.7%는 에이전시 글의 수치·제 계산이며 실측 신뢰도 낮음. 대부분 소수의 히트 영상에서 나온다.
- **한국 키워드(2026-11-27 App Store KR 검색 API로 확인, 확인됨)**: "화면 어둡게" 8건(상위: Night Screen 평점 2건, 조광기 86건 2.59, 야간 조명 934건 4.03), "사생활 보호" 6건(대부분 VPN·사진 가리기, 화면 가림 앱 없음), "훔쳐보기 방지" 2건(평점 합계 1~0건), "지하철 소리 무음" 2건(평점 0~2건), "앱 실행 무음": Mute@Open(평점 0건). → 경쟁이 빈약한 키워드. 단, 검색 수요도 낮다.
- **한국 검색량(열람, 확인됨, 상대값만)**: 네이버 데이터랩(2025-11-26~2026-11-26): "사생활 보호 필름" 평균 약 50.7(최고 2026-02-26), "보안 필름" 약 2.4, "화면 어둡게" 0, "지하철 훔쳐보기" 0, "훔쳐보기 방지" 연중 0. Google Trends KR 12개월 평균: 사생활 보호 필름 48, 화면 어둡게 1, 보안 필름 1, 지하철 훔쳐보기 0. 최고점은 2026-03-01 주(100)로 삼성 프라이버시 디스플레이 기사(2026-01-29) 이후이나 인과는 확인 못 함. **제 추론**: 사람들은 문제 표현이 아니라 제품명("사생활 보호 필름")으로 검색한다. 스토어 설명에 "사생활 보호 필름 대신 앱으로" 같은 제품 대체 키워드를 포함하는 것이 검색 연결이 된다. 문제 표현 키워드만으로는 검색 유입을 기대하기 어렵다. App Store 검색광고 인기도는 로그인이 필요해 not found.

---

## 조사 방법과 한계

**Aside 탭으로 직접 열어 읽은 것(확인됨 표기 근거)**: Apple 심사 가이드라인·가격표·Small Business·세금·DPLA·뉴스, Google Play Help(one-time products, service fees, 15% 등록, 국가별 요건, 138000 VAT, 정책), 국가법령정보센터(전자상거래법, 공정위 고시, 부가가치세법), 공정위 다크패턴 보도자료·가이드라인, 국세청·정부24 페이지, 국세법령정보시스템 질의회신, RevenueCat State of Subscription Apps 2026(본문 146k자+차트), Adapty 한국어 리포트·Utilities 블로그, App Store/Google Play 앱 페이지(KR/US), Reddit·Indie Hackers·클리앙·디스콰이엇·dev.to·Sindre Sorhus 사이트, 네이버 데이터랩, Google Trends, Eiband PDF(Aside 다운로드 후 로컬 pdftotext).
**Aside가 아니라 WebFetch/WebSearch로 읽은 것**: Q1의 학술 논문 초록·Adapty State of Paywalls/Paywall Optimization 블로그·RevenueCat free-trial-length 블로그(위에서 "WebFetch"로 표기). 이들은 가능성 높음 이하 라벨.
**스니펫만 본 것**: Koch & Benlian, Wagner et al., Cao et al., 게임 IAP 탄력성 논문, 뉴스 페이월 연구, Harbach(SOUPS), Nord 설문, Business of Apps 계열, 일부 블로그(dabo.dev, ezscreenshots 등).
**미검증/not found**:
- 앱스토어 KRW 가격 포인트 전체 목록(App Store Connect 로그인 필요). 달러 환산표는 제3자 3곳.
- Utilities·Productivity D35 download-to-paid의 정확한 값(차트 픽셀 추정), lifetime 전용 환불·이탈률, 일회성 해제 앱의 업계 벤치마크.
- 일회성 IAP 체험 전환 데이터, 0원 구매 시트 UX 화면, 로컬 타이머 거절의 일관성.
- 앱 개발자의 통신판매업 신고 필요 여부에 대한 공식 해석, 국세청의 앱 개발자 사업자등록 직접 안내, 한국 소비자 영수증 발행 주체, Google 번호 미기재 시 제재, Apple·Google의 한국 개발자 소득세 원천징수 여부.
- 메시지 A/B 데이터, 소형 유틸 쇼트폼 설치 사례, 검색광고 인기도, 공공장소 우발 재생만 다룬 학술 연구, 한국 에브리타임·디시·더쿠·블라인드(접근 불가).
- 일부 열람 페이지 간 수치 불일치(예: Adapty 설치→체험 10.9%/11.2%/13.8%, RevenueCat Productivity 월간 77% 서술 모순)는 그대로 표시했다.

**부수 효과**: 위임 세션 2개가 공정위·국세청 PDF 링크를 열면서 브라우저가 `~/Downloads`에 PDF를 자동 다운로드했다. 둘 다 이 조사로 생긴 공개 문서이며 삭제했다(`240618 나도 간이과세…pdf` 포함). Eiband PDF는 세션 임시 폴더에 내려받아 로컬 pdftotext로 읽었다. 브라우저·바이너리는 설치하지 않았다.
