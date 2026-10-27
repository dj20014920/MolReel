# MolReel 1.0.1 build 9 release record (2026-10-27)

- Source: commit 81cf7ff. iOS 1.0.1 (9), Android versionName 1.0.1 / versionCode 9.
- iOS: build 8 submission was cancelled in App Store Connect ("개발자가 취소함"), build 9 uploaded and
  submitted for review (state: WAITING_FOR_REVIEW, auto release after approval).
- Android: signed AAB uploaded and published to the Play Internal testing track (1.0.1 (9)).
  Closed Alpha NOT updated: Play requires a FOREGROUND_SERVICE_SPECIAL_USE declaration
  (demo video link + description) before the release can be saved. Alpha still serves 1.0.0 (2).
- Hashes: see sha256.txt. Build logs in this folder.
- Known gaps: UITests still reference removed screens; spec_check STRUCTURE FAIL (TC-BURST-001..009 missing
  from the catalog, pre-existing); non-Korean device screens not checked on hardware.
