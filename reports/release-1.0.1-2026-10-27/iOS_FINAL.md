# MolReel iOS 1.0.1 (8) — 제출 완료

2026-10-27 14:47 KST 기준. App Store Connect 상태: **1.0.1 심사 대기 중 / 승인 후 자동 출시**.

## 해결한 오류

Xcode 아카이브 단계의 `Missing or unsigned automation templates`는 서명된 자동화 템플릿 602개 중 598개가 `ios/App/ReelDim/Resources/AutomationTemplates/`에서 사라져 발생했다. ReelDim 기본 4개만 남아 있었다.

- `python3 tools/generate_target_shortcuts.py --sign --jobs 6`으로 MolReel + 앱별 Entry/Exit/Notification 598개를 다시 생성·서명했다.
- `python3 tools/verify_automation_templates.py` → `Verified 602 signed automation resources.`
- 서명은 `shortcuts sign --mode anyone`을 사용했고, 모든 산출물이 `AEA1` 헤더임을 확인했다.

## 빌드·서명·업로드

- 아카이브: `release/builds/MolReel-1.0.1-8b.xcarchive` (`ARCHIVE SUCCEEDED`)
- 내보내기: `release/builds/ios-1.0.1-8b/ReelDim.ipa` (`EXPORT SUCCEEDED`)
- 서명: `Apple Distribution: Dongjun Choo (D4P5YAD8CF)`
- 프로비저닝: `iOS Team Store Provisioning Profile: app.reeldim.ios`, `get-task-allow=false`
- 버전/빌드: `1.0.1 (8)`, 번들 `app.reeldim.ios`
- IPA SHA-256: `ced7e88b0195b72fbb4060b17606401d8b485b10ddaea87e34ae2e7c20ede168`
- 업로드: `xcodebuild -exportArchive ... destination=upload` → `Upload succeeded`
- App Store Connect 빌드 8: `VALID`, `usesNonExemptEncryption=false`

## 제출

- 빌드 8을 1.0.1 버전에 연결했다.
- 심사 제출 생성 및 제출 완료: `submittedDate=2026-10-27T05:47:41Z`
- 버전 상태: `WAITING_FOR_REVIEW`
- 출시 설정: `AFTER_APPROVAL` (승인 후 자동 출시)

## p8/API 키 처리

처음에는 Xcode 계정이 없고 키체인에 iOS Distribution 인증서가 없어 API 키가 필요했다. 이후 Xcode에 `Dongjun Choo` 팀으로 로그인된 상태에서는 API 키 없이 아카이브·내보내기·업로드가 모두 성공했다.

- 임시 App Manager 키 `UT3HXVY5NY`는 사용 후 **무효화**했고, 로컬 `.p8`·CSR·개인키도 삭제했다.
- 기존 App Store Connect API 키 3개는 비공개 키 파일이 이 Mac에 없어 재사용할 수 없었다.

## 증거 파일

- `reports/release-1.0.1-2026-10-27/ios-release-archive-8b.log`
- `reports/release-1.0.1-2026-10-27/ios-release-export-8b.log`
- `reports/release-1.0.1-2026-10-27/ios-upload-8b.log`
- `reports/release-1.0.1-2026-10-27/ios-1.0.1-8b-sha256.txt`
- `reports/release-1.0.1-2026-10-27/asc-submit-8b.json`
- `reports/release-1.0.1-2026-10-27/regen-shortcuts-targets.log`

## 남은 것

- Apple 심사 결과와 실제 공개 시점은 아직 아니다. 승인 후 자동 출시 설정은 확인했지만, 심사 지연·거절 가능성은 남아 있다.
- 이번 턴에서는 Android 빌드를 다시 검증하지 않았다. 기존 1.0.1 (8) APK/AAB 서명·lint·테스트 통과 기록을 그대로 둔다.
- 602개 서명 템플릿과 생성 도구는 현재 작업 트리에 untracked 상태다. 커밋은 하지 않았다.
