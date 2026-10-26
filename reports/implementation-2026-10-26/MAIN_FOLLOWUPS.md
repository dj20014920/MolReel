# 메인 통합 점검 — 반영 및 검증 현황

2026-10-26. 아래는 이전 Swift/Android 작업자의 완료 보고를 메인이 수신·검토하고 파일 소유권을 반환받은 뒤 적용·검증한 **baseline 보완 이력**이다. 원장은 설정 초기화보다 우선한다.

> 이후 sender 구현과 새12Pro 실기기 부분 검증은 확보했으나, 별도 Android 코어 개편이 진행돼 메인 최신 통합 검사가 실패했다. 현재 전체 소스 보장으로 해석하지 않는다. [최종 통합 결과](FINAL_REPORT.md)를 우선한다.

## 반영 완료

1. **MolReel 전면 복귀:** Android `MainActivity.onResume()`는 미리 보기 중이 아닐 때 `OtherAppForegroundConfirmed`를 전달한다. Usage Access가 없더라도 MolReel 자체가 전면이라는 확실한 관측으로 기존 세션의 정리를 시작한다. 복구 실패는 원장을 남긴다.
2. **미완료 미리 보기와 초기화:** preview snapshot 또는 저장소 불확실성이 있으면 초기화를 거절한다. Restore/Keep 이후에만 초기화할 수 있으며 그 전에는 설정·문구·증거를 보존한다. 회귀 계측 소스 `resetWaitsForPreviewRecoveryBeforeClearingSettingsAndEvidence()`를 추가했다.
3. **설치 식별 실패:** 읽기 실패는 다른 설치라는 증거가 아니다. 불확실한 identity에서는 dispatch/preview/보조 데이터 변경/환경 관측을 차단하고 기존 원장과 snapshot을 보존한다. `UNSUPPORTED / INSTALL_IDENTITY_UNAVAILABLE`를 표시하고 watcher를 시작하지 않는다. 회귀 계측 소스 `unavailableInstallationIdentityDoesNotDiscardRecoveryOrPermitWrites()`를 추가했다.
4. **알림 세대 비교 오류:** 작업자가 추가했던 숫자 대소 비교는 메인이 기각·제거했다. generation은 정렬된 번호가 아닌 **불투명한 동등성 토큰**이다. 두 reducer의 `notificationGenerationsAreOpaqueAndLatestClassificationWins()`는 작은 값·음수 값도 유효하고 최신 관측 분류가 우선함을 검증한다. 클릭 때는 여전히 정확히 같은 토큰이어야 한다.
5. **알림 토큰 충돌 패턴:** Android `(postTime xor when).hashCode()`는 두 시간이 같으면 항상 0이었다. 두 Long을 각각 인코딩한 SHA-256의 Int 토큰으로 바꿨으며 같은 시간 쌍 및 양쪽 필드 참여에 관한 JVM 회귀 시험을 추가했다. 어댑터 버전을 2로 올렸다. Int 해시는 모든 가능한 입력에 대해 무충돌이라는 뜻은 아니다.

## sender MVP2 착수 전 fresh 검증

- `android-current.log`: JDK17 / 별도 ASCII 출력 경로에서 core·app JVM 시험, lint, 계측 소스 컴파일, debug 조립을 **모두 재실행**, exit **0**. JUnit 실측 **core22 + app14**, 실패·오류·건너뜀0. Lint0오류/15경고. 계측 시험은 실행하지 않았다.
- `baseline-spec.log`: `python3 tools/spec_check.py --run`, exit **0**. Swift 패키지·Kotlin 코어·도구 시험과 정규 재생 일치. 공유 시나리오122 및 seed 이력10,000/506,574단계, 불변식 위반0. 카탈로그는 UNIT57 PASS / INTEGRATION22·DEVICE19 NOT_RUN 유지.
- `ios-baseline-final.xcresult`: 최신 reducer를 포함한 unsigned `generic/platform=iOS` build-for-testing, exit **0**. 서명·설치·실기기 통과 증거는 아니다.
- Android baseline APK: `/tmp/molreel-final-build-20261026/app/outputs/apk/debug/app-debug.apk`, 1.0.1(5), 27,186,638 bytes, SHA-256 `1d0a3bdca8853bdb93a8e088eef75b427a2eac65df48ccdf80ea437f41615ceb`. sender 기능 추가 전 결과다.
- 소스 archive와 해시·소유권 전환은 `BASELINE_READY.json`에 기록했다. 첫 archive 단계만 존재하지 않는 `gradlew.bat` 참조로 실패했으며, 시험/빌드3종의 exit0을 확인하고 archive 단계만 수정·재실행했다. 실패 로그를 보존한다.

## 최종 감독·남은 검증

- sender 작업자 `ctx_e6574860a364`의 `worker_done / outcome=failed`를 메인이 수신했다. Android22+20호스트 통과/실제12Pro 부분 증거는 대조했지만 이후 병행 코어 개편으로 현재 통합이 차단된 결과를 그대로 수락·ACK했다. [작업자 보고서](../sender-mvp2-2026-10-26.md), [최종 메인 보고서](FINAL_REPORT.md).
- 새12Pro1.1.0(4)에서 실제75→15→75와 일반 DM 새 후보/감광 없음을 확인했다. 특정 발신자 iOS 미지원과 Android 기기 미검증을 분리한다. iPhone16Pro는 사용하지 않았다.
- 모델17/17 PASS는 전체 UI·큰 글자·RTL 통과가 아니다. 최신 메인 spec 실행은 Kotlin 컴파일 실패/재생 부재를 정직하게 기록하며 과거57 PASS로 되돌리지 않았다. 전체41개 기기/통합 절차의 NOT_RUN도 유지한다.
- 작업자 release는 external-terminal로 정산됐고 메인이 자신이 만든 worker/coordinator를 직접 닫아 둘 다 `ptyKilled=true`를 확인했다. 관련 PID(종료된 WDA zombie 포함)와18100/18101 listener 부재, booted simulator 없음도 확인했다. 다른 작업의 세션·프로세스·소스는 종료/복원하지 않았다.
- 새 코어 계약과 편집 소유권을 조정한 뒤에만 통합·전체 fresh 검증을 재개해야 한다.
