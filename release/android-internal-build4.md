# Android 1.0.1 (4) 내부 테스트 배포

- 확인: **2026-10-13 23:24 KST 게시**, Play Console에서 `활성 최신 출시 버전: 1.0.1 (4) - Galaxy fixes internal` 및 **`내부 테스터에게 제공됨`** 확인.
- 대상: MolReel `app.reeldim`, 기존 내부 테스트 트랙 `4701065403089095987`. 비공개 Alpha·프로덕션·iOS는 변경하지 않았다. 다른 미전송 게시 변경사항을 일괄 제출하지 않았다.
- 기존 `MolReel owner QA` 1명 목록만 선택된 상태를 유지했다. 다른 앱/테스터 목록은 수정하지 않았다.
- 참여 링크: https://play.google.com/apps/internaltest/4701065403089095987
- Play 안내상 표시까지 보통1시간 이내, 더 오래 걸릴 수도 있다. **내부 배포 완료이지 공개 출시가 아니며, Play 경유 설치·업데이트는 이 작업에서 확인하지 않았다.** 설치된 Galaxy 앱을 삭제하거나 데이터를 초기화하지 않았다.

## 코드와 아티팩트

- 수정 코드/실기기 결과 커밋: `9d07beb` (`fix(android): handle Galaxy Reel notifications`), 비공개 GitHub `dj20014920/MolReel`의 main에 push 확인.
- 한국어 알림의 분리된 제목/본문 등록 수정, 과거 잠금 이벤트를 새 세션에 재실행하지 않도록 수정. 실제 검증 범위는 [양쪽 실기기 보고서](../reports/dual-device-2026-10-13/README.md).
- 서명 AAB: `builds/MolReel-1.0.1-4.aab`; 검증 APK: `builds/MolReel-1.0.1-4.apk`.
- AAB의 `classes.dex`, `classes2.dex`는 실제 Galaxy에 설치해 검증한 APK와 byte-identical. 이것이 전체 패키지/Play 재서명 결과의 byte identity를 의미하지는 않는다.
- `:core:test :app:testReleaseUnitTest :app:lintRelease :app:bundleRelease` 성공. 변경 없는 테스트/린트 결과는 up-to-date 재사용. 앞선 core19+app2 테스트 PASS, lint0오류/8경고.
- AAB jarsigner 검증 성공. 자체 서명 인증서 체인/타임스탬프 경고는 기존과 동일하게 보존.
- 소스 스냅샷: `builds/MolReel-source-1.0.1-4-9d07beb.tar.gz` (추적된 소스/자산/문서). 원본 기기 증거·서명키·빌드 캐시는 포함하지 않으며 당시 문서에는 배포 전 상태가 남아 있다.
- 해시/DEX 비교/빌드/게시 확인/테스터 확인 증거: `evidence/internal-build4/` (원본 로그는 Git 제외).

## Play 등록 확인

- 버전코드4 / 버전이름1.0.1 / minSDK29 / targetSDK36. 기존 내부 빌드1은 새 출시에서 제외, 지원 기기 수 변화0.
- 영어/한국어 출시 노트 모두 등록. 실제 확인한 Galaxy 한 대의 결과만 서술했다.
- 미리보기 경고2개: 가독화 파일 없음, 네이티브 디버그 기호 없음. 배포 차단 오류는 없었다.
- 테스트 및 출시 개요에는 별도의 기존 DEX 최적화 경고(표시 기한2027년2월)와 edge-to-edge 권고도 보였다. 이번에 최적화 설정을 바꾸거나 해소했다고 주장하지 않는다.
- 내부 출시 화면의 `저장 및 출시`와 확인 대화상자를 완료한 뒤 내부 트랙의 제공 상태를 다시 읽었다. 업로드/초안 저장만으로 배포 완료라고 판정하지 않았다.

## 정리

빌드 프로세스PID56582 종료 확인. 새 기기 테스트/서버를 실행하지 않았고, 기존 adb 및 사용자 세션은 유지했다. 제출된 iOS2/Android2 및 실제 검증 APK4는 변경하지 않았다.
