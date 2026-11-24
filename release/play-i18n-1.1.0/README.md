# Android Play 17개 언어 등록정보·출시 노트 (2026-11-24)

## 확인한 상태 (읽기 전용 감사)
- 앱 `MolReel` / `app.reeldim` / Play 앱 ID `4972183629949935093`.
- 프로덕션 **`1.1.0 (10) instant dimming`**: `Google Play에 제공됨`, **전체 출시 100%**, **178/178개국**, 게시일 2026-11-20 00:47. 내부 테스트·비공개 Alpha도 같은 1.1.0(10) 바이너리다.
- Android 앱 UI 리소스: `values` + 16개 번역 로케일 = **17개 로케일 × 41키**, 누락 0·빈 값 0·플레이스홀더 불일치 0. `locales_config.xml`(Android 13+ 앱별 언어), `supportsRtl="true"` 포함.
- **실제 갭:** Play 스토어 등록정보 언어가 **en-US·ko-KR 2개뿐**이었다. 나머지 15개 언어는 영어 등록정보로 대체 표시됐다.
- 라이브 EN/KO 설명은 이미 1.1.0 접근성 서비스 방식이었지만, 저장소의 `i18n/store-*.json` `androidDescription`은 1.0.x의 사용정보·알림 접근·배너 타이머 설명에 머물러 있었다.
- 라이브 1.1.0(10)의 출시 노트는 편집 가능했고, 출시 노트는 새 빌드 없이 갱신할 수 있었다.

## 반영한 것
- `i18n/store-<tag>.json` 17개 언어의 `shortDescription`·`androidDescription`을 1.1.0 접근성 서비스 방식으로 다시 썼다.
  - 핵심: 고른 앱이 열리는 순간 감광, 나가면 복구, 밝기 설정·자동 밝기는 변경하지 않음, 권한은 접근성 서비스 하나, 화면 내용·입력·메시지·알림은 읽지 않음, 동의 전 동작 없음, 인터넷 권한 없음.
  - `Instagram`·`17`·`studio@cdjstudio.xyz` 표기를 모든 로케일에 유지했다.
- `release/store-copy.json` 재생성: `python3 tools/store_copy.py check` 0 problems, `python3 -m unittest tools.test_store_copy` 9 tests OK.
- Play 가져오기용 원본:
  - `release/play-listing-1.1.0-17.json` — 로케일별 `short`, `full`, `releaseNotes`.
  - `release/play-listing-1.1.0-17.csv` — `locale,app_name,short_description,full_description` 17행, 43,238 bytes.
- Play Console `AI로 번역 가져오기`로 업로드:
  - 신규 15개 언어: ja-JP, zh-CN, zh-TW, es-ES, pt-BR, fr-FR, de-DE, it-IT, ru-RU, id, hi-IN, ar, vi, th, tr-TR.
  - 기존 2개 언어: en-US, ko-KR 덮어쓰기.
  - 가져오기 후 17개 언어 전부 설명이 CSV와 문자 단위로 일치함을 확인. hi-IN에서 한 번 잘못 변환된 danda(`।`→`。`) 1건은 정확한 문자열로 덮어쓰고 재확인했다.
- 게시 개요: **19개 스토어 등록정보 변경**(15개 언어 추가 + en-US/ko-KR 각 간단·전체 설명 변경)을 **검토 중**으로 제출했다(제출 ID 5, 2026-11-24 23:56).
- 출시 노트: 1.1.0(10)에 **17개 중 17개 언어**로 저장했고, 이미 게시된 릴리스의 노트라 공개 페이지에 즉시 반영됐다(최장 de-DE 132자 / 제한 500자).

## 검증과 한계
- 앱 바이너리는 변경하지 않았다. 1.1.0(10)이 이미 17개 언어 UI를 포함하므로 새 버전코드/AAB를 만들지 않았다. 이번 변경은 Play 메타데이터와 출시 노트다.
- 스크린샷은 기존 EN/KO 3장씩(Android 1.1.0 화면)이며, 나머지 15개 언어는 같은 이미지로 대체 표시된다. 언어별 스크린샷은 아직 만들지 않았다.
- Play 콘솔 경고(이번에 변경하지 않음): DEX 코드 최적화 0%(기준 25% 미만, 기한 2027-02), SDK 35 edge-to-edge 권장, 2027-02-01까지 판매자 상태 선언.
- 앱 UI 17개 언어는 기존 1.1.0 빌드에 포함되어 있으나, 실기기에서 17개 언어 전부를 다시 캡처/검수한 것은 아니다.

## 콘솔 증거
`.aside` 세션 `2026-11-24_kt4jYjs5xN0z5Jmk/artifacts/`
- `21-editor-language-menu-17-languages.png` — 언어 관리 17개
- `22-publishing-overview-final-19-changes-draft.png` — 제출 전 19개 변경 초안
- `23-release-notes-17-languages-saved.png` — 출시 노트 17개 언어 저장
- `25-publishing-overview-in-review.png` — `검토 중인 변경사항`
- `26-submission-activity-5-in-review.png` — 제출 ID 5 `검토 중`
- `06-store-listing-languages-manage-2-only.png` — 작업 전 EN/KO 2개
- `03-production-release-detail-version-10.png` — 라이브 1.1.0(10)
