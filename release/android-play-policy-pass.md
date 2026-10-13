# Android Play 제출 준비 · 2026-10-12

## 빌드 2

iOS 제출 빌드는 변경하지 않았다. Android versionName 1.0.0 / versionCode 2에 다음만 보완했다.

- `MainActivity.kt`, `Screens.kt`: 기존 홈 행을 재사용한 개인정보처리방침/지원 링크. 외부 브라우저 `ACTION_VIEW`, 열기 실패 시 사이트 주소를 포함한 EN/KO 안내. 추가 라이브러리/네트워크 권한 없음.
- EN/KO `strings.xml`: 알림 내용·탭 신호, 전면 앱 사용 이벤트의 백그라운드/기기 내 처리 고지. 권한 설정 버튼 전에 표시한다.
- 알림 문구 화면을 닫으면 미리 보기가 사라진다는 부정확한 문구 수정. 실제 `RecentNotifications`는 최근 5개를 메모리에 두며 디스크에 저장하지 않는다. 확인한 문구는 별도로 로컬 저장한다. 이번에 수명/엔진/밝기 동작 자체를 변경하지 않았다.
- 브라우저 열기 실패 및 새 행의 실기기 상호작용은 실행하지 못했다. 디스크 부족으로 새 Android 에뮬레이터 캡처가 막힌 상태다.

검증: 서명 bundleRelease/assembleRelease, lintRelease 성공. 첫 빌드의 core:test는 UP-TO-DATE였으므로 별도 `--rerun-tasks`로 15/15 재실행(실패·오류·skip 0). lint 오류 0, 경고 8: 오래된 의존성 2, Cursor 5, 단색 런처 아이콘 1. EN/KO 리소스 키 114개 일치. APK badging에서 패키지/버전/min29/target36 및 INTERNET/AD_ID 권한 없음 확인. AAB jar verified; 자체 서명 체인/타임스탬프 경고 유지.

증거: `evidence/android-build2*`. Google 업로드에서도 2 (1.0.0), API 29+, target 36 확인. Google 출시 미리보기 경고 2개는 가독화 파일 및 네이티브 디버그 기호 없음이며 별도 차단 오류는 표시되지 않았다. 난독화는 켜지 않았다. 진단 가능성에 대한 경고이지 E2E 통과 증거가 아니다.

## 신고 근거와 범위

- 개인정보 URL `https://molreel.pages.dev/#privacy`, 지원 `studio@cdjstudio.xyz`, 웹사이트 `https://molreel.pages.dev/`. 공개 개인 전화는 입력하지 않았다.
- MolReel에는 계정·로그인·구매·광고·광고 ID SDK가 없다. Instagram 실연동에는 별도 Instagram 환경과 수동 권한 설정이 필요하다. 계정 없는 목표 설정/미리 보기와 실제 외부 연동을 혼동하지 않는다.
- Data safety: 수집/공유 없음. Play가 안내한 ‘수집’은 기기 외부 전송 기준이다. 소스와 패키지에 네트워크/분석 SDK 및 INTERNET 권한이 없고, 알림/사용 이벤트는 로컬 처리한다. 개인정보 접근 자체가 없다고 주장한 것은 아니다. 사이트의 Cloudflare 처리는 사이트 정책에 별도 명시되어 있다.
- 정부/금융/건강 기능 없음. 건강 효과를 주장하지 않는 밝기 도구다.
- IARC ‘다른 모든 앱 유형’: 앱 자체에는 성인/폭력 콘텐츠, 사용자 간 교환, 온라인 콘텐츠 서비스, 연령 제한 상품, 위치 공유, 디지털 구매/보상, 브라우저/검색, 뉴스/교육 기능 없음. Instagram 자체의 콘텐츠 등급을 MolReel 등급이라고 사용하지 않았다. 결과 ESRB 전체, PEGI 3, 한국 3세 이상.
- 의도된 대상은 Instagram 사용자 13세 이상으로 신고했다. 콘텐츠 등급과 타겟 연령은 별개다.
- 카테고리 도구. 기본 영어와 한국어 설명/이미지 등록. 공통 이미지 2장씩은 실제 iOS 화면 예시라는 표기를 유지했다. Android 촬영본 또는 Google 승인 자료라고 주장하지 않는다.
- AI 애셋 안내 `https://support.google.com/googleplay/android-developer/answer/17262077?hl=ko`를 확인하고 AI 보조로 구성한 feature graphic 및 네 장의 홍보 이미지에 라벨을 적용했다. 사용자 제공 아이콘의 원본 생성 출처는 단정하지 않았다. UI 픽셀은 실제 시뮬레이터 캡처다.

## 비공개 트랙

Alpha (`4698507678941961645`), 릴리스 `1.0.0 (2) - MVP1 closed`. 177개 국가/지역과 기타 국가를 선택했다. 프로덕션은 아직 접근 권한을 얻지 못했다.

LuneTest의 공개 신청 화면에서 제공한 CSV 15개 주소를 다운로드하고 Play 입력값과 전부 대조했다. 전용 `MolReel LuneTest 15` 목록을 생성해 `MolReel owner QA`와 함께 선택했다. 기존 다른 앱의 목록은 수정하지 않았다. CSV 사본은 checkout 밖 `~/.config/molreel/release/lunetest-tester-accounts.csv`에 0600으로 보관한다. 목록 생성/선택은 실제 참여나 설치가 아니다.

스토어/정책/트랙 변경 16개에 최종 검토 전송을 실행했다. 처음에는 빠른 검사 완료 대기였으며, 기다린 뒤 ‘변경사항을 검토 중입니다’로 전환한 것을 확인했다. 최종 상태는 `STATUS.md` 및 `evidence/play-closed-build2-in-review.txt` 참조. 앞선 검사 대기 증거도 보존했다. 심사 승인/테스터 배포/공개 출시를 아직 확인하지 않았다.

## LuneTest / 남은 단계

신청 폼은 MolReel / app.reeldim / Alpha / 무료 앱 / 대한민국 / 도구 / 쿠폰 4E3YLOZG로 준비했다. 이메일 등록 체크만 선택했다. 아직 게시되지 않은 트랙을 게시됐다고 체크하지 않았다. 화면의 기본형은 15대·15일·하루 1~2회 실행, 2,900원이며 쿠폰은 신청 시 적용한다고 한다. **최종 0원 미확인으로 신청/결제/테스트 시작을 실행하지 않았다.**

Google 빠른 검사/심사 통과와 실제 Alpha 게시 확인 → 쿠폰 적용 최종 0원 검증 → 허용 범위 내 서비스 신청/시작 → 실제 참여/설치 및 12명 이상 14일 확인 → 생산 환경 접근 신청 순서다. 서비스의 자동 실행 안내는 실제 Instagram/OEM/복구 안전성 검증이나 구체적인 사용자 피드백을 대신하지 않는다. 미검증 결과를 생산 환경 신청 답변에 만들어 넣지 않는다.
