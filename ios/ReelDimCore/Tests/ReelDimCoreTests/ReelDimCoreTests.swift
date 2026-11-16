import Foundation
import Testing
@testable import ReelDimCore
import ReelDimSim

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

func json(_ relative: String) throws -> [String: Any] {
    try JSONSerialization.jsonObject(with: Data(contentsOf: repoRoot.appendingPathComponent(relative))) as! [String: Any]
}

nonisolated(unsafe) let scenarios: [[String: Any]] = (try? ScenarioRunner.loadAll(
    directory: repoRoot.appendingPathComponent("contracts/scenarios"))) ?? []

@Suite struct Scenarios {
    @Test func catalogueIsLoaded() {
        #expect(scenarios.count >= 100)
    }

    @Test(arguments: scenarios.indices)
    func scenario(_ index: Int) throws {
        let r = try ScenarioRunner.run(scenarios[index])
        #expect(r.failures.isEmpty, "\(r.id)\n\(r.failures.joined(separator: "\n"))\n\(r.trace.joined(separator: "\n"))")
    }
}

@Suite struct Properties {
    /// 10 000 seeded histories (02 §4). Seeds are reproducible: `reeldim-replay fuzz <seed> 1`.
    @Test func invariantsHoldOnRandomHistories() {
        var violations: [String] = []
        for seed in UInt64(1)...10_000 { violations += fuzzHistory(seed: seed).violations }
        #expect(violations.isEmpty, "\(violations.prefix(20).joined(separator: "\n"))")
    }

    /// INV-01: with no entry or click in the history there is never an OS write.
    @Test func notificationsAloneNeverWrite() {
        var violations: [String] = []
        for seed in UInt64(1)...2_000 { violations += fuzzHistory(seed: seed, notificationsOnly: true).violations }
        #expect(violations.isEmpty, "\(violations.prefix(20).joined(separator: "\n"))")
    }
}

@Suite struct DefaultConfig {
    /// TC-CFG-001: the shipped defaults equal the confirmed values in 03_default_config.json.
    @Test func defaultsMatchConfigFile() throws {
        let c = try json("03_default_config.json")
        let ios = c["ios"] as! [String: Any]
        let android = c["android"] as! [String: Any]
        let settings = Settings()
        let tuning = Tuning()
        #expect(c["enabled"] as? Bool == settings.enabled)
        #expect(c["targetBrightness"] as? Double == settings.targetBrightness)
        #expect(c["restorePolicy"] as? String == "ON_TARGET_EXIT")
        #expect(c["scheduledRestoreAfterMs"] is NSNull)
        #expect(ios["notificationValidityMs"] as? Int == settings.iosValidityMs)
        #expect(c["bannerVisibleMs"] as? Int == settings.bannerVisibleMs)
        let configuredTargets = c["targets"] as? [[String: Any]] ?? []
        #expect(configuredTargets.count == settings.targets.count)
        #expect(configuredTargets.first?["id"] as? String == settings.targets.first?.id)
        #expect(configuredTargets.first?["verifiedWording"] as? Bool == settings.targets.first?.verifiedWording)
        #expect(ios["validityUpperBoundInclusive"] as? Bool == true)
        #expect(ios["maxPendingCandidates"] as? Int == 1)
        #expect(android["entryConfirmationTimeoutMs"] as? Int == tuning.entryConfirmationTimeoutMs)
        #expect(android["foregroundObservationMaxAgeMs"] as? Int == tuning.foregroundObservationMaxAgeMs)
        #expect(c["operationResultTimeoutMs"] as? Int == tuning.operationResultTimeoutMs)
        #expect(android["systemSettingsTargetRaw"] as? Int == Levels.target(settings, .android))
        #expect(Int(((ios["ownershipToleranceNormalized"] as! Double) * 10_000).rounded()) == Levels.tolerance(.ios))
        #expect(android["ownershipToleranceNativeSteps"] as? Int == Levels.tolerance(.android))
        #expect(android["applyIosCandidateExpiry"] as? Bool == false)
        #expect(android["temporaryManualConsentDefault"] as? Bool == settings.androidTemporaryManualConsent)
        let v = c["settingsValidation"] as! [String: Any]
        #expect(v["targetBrightnessMin"] as? Double == SettingsValidation.targetRange.lowerBound)
        #expect(v["targetBrightnessMax"] as? Double == SettingsValidation.targetRange.upperBound)
        #expect((v["iosValidityMsMin"] as? NSNumber)?.doubleValue == SettingsValidation.iosValidityRangeMs.lowerBound)
        #expect((v["iosValidityMsMax"] as? NSNumber)?.doubleValue == SettingsValidation.iosValidityRangeMs.upperBound)
        #expect((v["bannerVisibleMsMin"] as? NSNumber)?.doubleValue == SettingsValidation.bannerRangeMs.lowerBound)
        #expect((v["bannerVisibleMsMax"] as? NSNumber)?.doubleValue == SettingsValidation.bannerRangeMs.upperBound)
        #expect(v["maxTargets"] as? Int == SettingsValidation.maxTargets)
        let fresh = RuntimeState(platform: .ios, installationId: "i", epoch: "e")
        #expect(fresh.readiness == .needsSetup)
        #expect(!fresh.effectiveEnabled)
    }

    @Test func targetLevels() {
        var s = Settings()
        #expect(Levels.target(s, .ios) == 1500)
        #expect(Levels.target(s, .android) == 38)
        s.targetBrightness = 0.01
        #expect(Levels.target(s, .android) == 3)
        s.targetBrightness = 1.0
        #expect(Levels.target(s, .android) == 255)
        #expect(Levels.target(s, .ios) == 10_000)
    }
}

@Suite struct ReducerRegressions {
    @Test func notificationGenerationsAreOpaqueAndLatestClassificationWins() {
        var state = RuntimeState(platform: .android, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil

        func event(_ kind: EventKind, _ at: Int) -> Event {
            Event(kind, at: at, epoch: "boot-1", installationId: "device-A")
        }
        func notification(_ generation: Int, _ classification: Classification) -> EventKind {
            .notificationUpdated(NotificationInfo(packageName: instagramPackage, personalProfile: true, key: "hmac-K",
                generation: generation, classification: classification, isGroupSummary: false))
        }

        (state, _) = reduce(state, event(notification(2, .reelShare), 1))
        (state, _) = reduce(state, event(notification(1, .nonReel), 2))
        #expect(state.androidCandidates.isEmpty)
        (state, _) = reduce(state, event(notification(-17, .reelShare), 3))
        #expect(state.androidCandidates == [AndroidCandidate(key: "hmac-K", generation: -17, observedAt: 3)])

        (state, _) = reduce(state, event(.notificationRemoved(key: "hmac-K", generation: 2, reason: .click), 4))
        #expect(state.label == "IDLE")
        #expect(state.session == nil)

        (state, _) = reduce(state, event(notification(-17, .reelShare), 5))
        (state, _) = reduce(state, event(.notificationRemoved(key: "hmac-K", generation: -17, reason: .click), 6))
        #expect(state.label == "WAITING_ENTRY")
    }

    @Test func invalidWriteReadbackCannotClaimBrightnessOwnership() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.targetBrightness = 0.995

        func event(_ kind: EventKind, _ at: Int) -> Event {
            Event(kind, at: at, epoch: "boot-1", installationId: "device-A")
        }

        (state, _) = reduce(state, event(.reelCandidateObserved, 1))
        (state, _) = reduce(state, event(.instagramEntryObserved, 2))
        let sessionId = state.session!.sessionId
        (state, _) = reduce(state, event(.brightnessObserved(sessionId: sessionId, purpose: .dim,
                                                              BrightnessReading(level: 10_000)), 3))
        let operationId = state.session!.opId!
        (state, _) = reduce(state, event(.snapshotPersisted(opId: operationId), 4))
        (state, _) = reduce(state, event(.operationIssued(opId: operationId), 5))
        (state, _) = reduce(state, event(.operationVerified(opId: operationId,
                                                            BrightnessReading(level: 10_050)), 6))

        #expect(state.session?.state == .recoveryRequired)
        #expect(state.session?.own == Ownership(level: false, mode: false))
        #expect(state.journal.first?.phase == .indeterminate)
    }

    /// iPhone 16 Pro, 2026-10-29: a banner dim to 15 % read back 20 % while iOS was still fading it. Taking that as
    /// "no effect" ended the session, the banner tap then started a new one from 20 %, and leaving Instagram
    /// restored 20 % instead of the 45 % the user had.
    @Test func bannerDimReadMidFadeKeepsTheOriginalBrightnessThroughTheTapAndExit() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.targetBrightness = 0.15
        state.settings.targets = [Target(id: instagramTargetId, label: "Instagram", entry: true, notification: true)]

        func apply(_ kind: EventKind, _ at: Int) {
            state = reduce(state, Event(kind, at: at, epoch: "boot-1", installationId: "device-A")).0
        }
        apply(.targetNotificationObserved(targetId: instagramTargetId), 0)
        let sessionId = state.session!.sessionId
        apply(.brightnessObserved(sessionId: sessionId, purpose: .dim, BrightnessReading(level: 4_500)), 1)
        let dim = state.session!.opId!
        apply(.snapshotPersisted(opId: dim), 2)
        apply(.operationIssued(opId: dim), 3)
        apply(.operationVerified(opId: dim, BrightnessReading(level: 2_000)), 2_200)
        #expect(state.session?.state == .dimmed)

        apply(.targetEntryObserved(targetId: instagramTargetId), 3_400)
        #expect(state.session?.sessionId == sessionId)
        apply(.targetExitObserved(targetId: instagramTargetId), 60_000)
        apply(.brightnessObserved(sessionId: sessionId, purpose: .restore, BrightnessReading(level: 1_500)), 60_001)
        #expect(state.journal.last?.type == .restore)
        #expect(state.journal.last?.patch.level == 4_500)
    }

    /// iPhone 16 Pro, 2026-10-29: Auto-Brightness raised the 15 % dim to 20–22 % within seconds inside Instagram.
    /// The exit took that for the user's own change and skipped the restore, so the screen stayed at 20 %.
    @Test(arguments: [(2_000, 3_000), (2_500, 3_000), (1_100, 3_000), (2_600, nil), (4_000, nil), (800, nil)])
    func exitAfterAutoBrightnessDriftStillRestores(exitReading: Int, restoredTo: Int?) {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.targetBrightness = 0.15
        state.settings.targets = [Target(id: "app.chat", label: "Chat", entry: true)]

        func apply(_ kind: EventKind, _ at: Int) {
            state = reduce(state, Event(kind, at: at, epoch: "boot-1", installationId: "device-A")).0
        }
        apply(.targetEntryObserved(targetId: "app.chat"), 0)
        let sessionId = state.session!.sessionId
        apply(.brightnessObserved(sessionId: sessionId, purpose: .dim, BrightnessReading(level: 3_000)), 1)
        let dim = state.session!.opId!
        apply(.snapshotPersisted(opId: dim), 2)
        apply(.operationIssued(opId: dim), 3)
        apply(.operationVerified(opId: dim, BrightnessReading(level: 1_500)), 1_000)
        #expect(state.session?.state == .dimmed)

        apply(.targetExitObserved(targetId: "app.chat"), 8_000)
        apply(.brightnessObserved(sessionId: sessionId, purpose: .restore, BrightnessReading(level: exitReading)), 8_001)
        if let restoredTo {
            #expect(state.journal.last?.type == .restore)
            #expect(state.journal.last?.patch.level == restoredTo)
        } else {
            #expect(state.journal.last?.type == .dim)
            #expect(state.session == nil)
        }
    }

    @Test func dimReadbackThatNeverLeftTheBaselineStillHadNoEffect() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.targetBrightness = 0.15
        state.settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]

        func apply(_ kind: EventKind, _ at: Int) {
            state = reduce(state, Event(kind, at: at, epoch: "boot-1", installationId: "device-A")).0
        }
        apply(.targetNotificationObserved(targetId: "app.chat"), 0)
        apply(.brightnessObserved(sessionId: state.session!.sessionId, purpose: .dim, BrightnessReading(level: 4_500)), 1)
        let dim = state.session!.opId!
        apply(.snapshotPersisted(opId: dim), 2)
        apply(.operationIssued(opId: dim), 3)
        apply(.operationVerified(opId: dim, BrightnessReading(level: 4_480)), 1_000)
        #expect(state.session == nil)
        #expect(state.journal.last?.phase == .failedNoEffect)
    }

    @Test func bannerTimeCountsFromWhenTheShortcutStarted() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.bannerVisibleMs = 7_000
        state.settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]

        func apply(_ kind: EventKind, _ at: Int) {
            state = reduce(state, Event(kind, at: at, epoch: "boot-1", installationId: "device-A")).0
        }
        // MolReel started 1.1 s after the shortcut that the banner triggered.
        apply(.targetNotificationObserved(targetId: "app.chat", shownAgoMs: 1_100), 10_000)
        #expect(state.notificationWindows.map(\.deadlineAt) == [15_900])
        // A future start time is not trusted: the whole banner time.
        apply(.targetNotificationObserved(targetId: "app.chat", shownAgoMs: -500), 20_000)
        #expect(state.notificationWindows.map(\.deadlineAt).suffix(1) == [27_000])
    }

    @Test func aRunHeldBackPastItsBannerDoesNotDim() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.bannerVisibleMs = 7_000
        state.settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]
        // iOS's Shortcuts rate limiter held the run 16 s (iPhone 12 Pro, 2026-10-31): the banner is long gone.
        state = reduce(state, Event(.targetNotificationObserved(targetId: "app.chat", shownAgoMs: 16_000),
                                    at: 30_000, epoch: "boot-1", installationId: "device-A")).0
        #expect(state.notificationWindows.isEmpty)
        #expect(state.session == nil)
        state = reduce(state, Event(.targetNotificationObserved(targetId: "app.chat", shownAgoMs: 7_000),
                                    at: 31_000, epoch: "boot-1", installationId: "device-A")).0
        #expect(state.notificationWindows.isEmpty)
        #expect(state.session == nil)
    }

    @Test func overlappingAndroidNotificationWindowsShareTheOpenDimOperation() {
        var state = RuntimeState(platform: .android, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]
        let harness = Harness(state: state, device: SimDevice(level: 153, mode: .manual))
        harness.policy.dimWrite = .holdBeforeIssue
        func posted(_ key: String) -> EventKind {
            .notificationUpdated(NotificationInfo(packageName: "app.chat", personalProfile: true,
                key: key, generation: 1, classification: .notRequired, isGroupSummary: false, targetId: "app.chat"))
        }

        harness.dispatch(posted("first"), at: 0)
        #expect(harness.state.session?.state == .preparing)
        #expect(harness.hasHeldOperation)
        harness.dispatch(posted("second"), at: 100)
        let operationIds = Set(harness.state.notificationWindows.map(\.operationId))
        #expect(operationIds.count == 1)
        #expect(operationIds.first! != nil)

        harness.release(.normal)
        #expect(harness.state.session?.state == .dimmed)
        #expect(harness.writes == ["BRIGHTNESS 38"])
    }

    @Test func notificationWindowOverflowIsBoundedAndLeaseEndIsConservative() {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        var settings = Settings()
        settings.bannerVisibleMs = 1_000
        settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]
        state.settings = settings

        func apply(_ kind: EventKind, _ at: Int) {
            state = reduce(state, Event(kind, at: at, epoch: "boot-1", installationId: "device-A")).0
        }
        for at in 0...maxNotificationWindows { apply(.targetNotificationObserved(targetId: "app.chat"), at) }

        #expect(state.notificationWindows.count == maxNotificationWindows + 1)
        #expect(state.notificationWindows.filter { !$0.overflow }.count == maxNotificationWindows)
        let overflow = state.notificationWindows.first { $0.overflow }!
        #expect(overflow.windowId == "overflow:app.chat")
        #expect(overflow.deadlineAt == 1_128)

        // The aggregate token cannot end another live banner early; its latest deadline is conservative.
        apply(.notificationWindowLeaseEnded(windowId: overflow.windowId), 500)
        #expect(state.notificationWindows.contains(where: { $0.windowId == overflow.windowId }))
        apply(.timeAdvanced, overflow.deadlineAt)
        #expect(state.notificationWindows.isEmpty)
    }

    @Test func partialNotificationDimRestoresOnceWithoutRetryingTheLiveWindow() {
        var state = RuntimeState(platform: .android, installationId: "device-A", epoch: "boot-1")
        state.readiness = .ready
        state.readinessReason = nil
        state.settings.androidTemporaryManualConsent = true
        state.settings.targets = [Target(id: "app.chat", label: "Chat", notification: true)]
        let harness = Harness(state: state, device: SimDevice(level: 153, mode: .auto))
        harness.policy.dimWrite = .modeOnly
        harness.dispatch(.notificationUpdated(NotificationInfo(packageName: "app.chat", personalProfile: true,
            key: "k1", generation: 1, classification: .notRequired, isGroupSummary: false, targetId: "app.chat")), at: 0)

        #expect(harness.state.session == nil)
        #expect(harness.state.notificationWindows.count == 1)
        #expect(harness.state.notificationDimSuppressed)
        #expect(harness.writes == ["MODE MANUAL", "MODE AUTO"])
    }
}

@Suite struct ClassifierFixtures {
    nonisolated(unsafe) static let cases: [[String: Any]] = (try? json("fixtures/classifier_cases.json")["cases"] as? [[String: Any]]) ?? []

    static func templates(verifiedOnly: Bool) throws -> [ReelTemplate] {
        (try json("fixtures/notification_templates.json")["templates"] as! [[String: Any]])
            .map { ReelTemplate(id: $0["id"] as! String, language: $0["language"] as! String,
                                pattern: $0["pattern"] as! String, verified: $0["verified"] as! Bool) }
            .filter { !verifiedOnly || $0.verified }
    }

    @Test func noTemplateIsVerifiedYet() throws {
        #expect(try Self.templates(verifiedOnly: true).isEmpty, "G0 has not recorded real notifications")
    }

    @Test(arguments: cases.indices)
    func classify(_ i: Int) throws {
        let c = Self.cases[i]
        let classifier = Classifier(templates: try Self.templates(verifiedOnly: c["verifiedOnly"] as? Bool ?? false))
        let content = NotificationContent(
            packageName: c["packageName"] as? String ?? instagramPackage,
            personalProfile: c["personalProfile"] as? Bool ?? true,
            isGroupSummary: c["isGroupSummary"] as? Bool ?? false,
            text: c["text"] as? String, bigText: c["bigText"] as? String,
            messages: c["messages"] as? [String] ?? [])
        #expect(classifier.classify(content).rawValue == c["expect"] as? String, "\(c["id"]!)")
    }
}

@Suite struct Diagnostics {
    static let day: Int64 = 24 * 60 * 60 * 1000

    /// TC-SYS-004: whichever of 200 records / 7 days is reached first.
    @Test func countLimit() {
        var log = DiagnosticLog()
        for i in 0..<250 { log.append(DiagnosticRecord(code: "E\(i)", sessionId: nil, wallClockMs: Int64(i)), nowMs: Int64(i)) }
        #expect(log.records.count == 200)
        #expect(log.records.first?.code == "E50")
    }

    @Test func ageLimitBoundary() {
        var log = DiagnosticLog()
        log.append(DiagnosticRecord(code: "old", sessionId: nil, wallClockMs: 0), nowMs: 0)
        log.append(DiagnosticRecord(code: "edge", sessionId: nil, wallClockMs: 1), nowMs: 1)
        log.prune(nowMs: 7 * Self.day + 1)
        #expect(log.records.map(\.code) == ["edge"])
    }

    /// The journal is not part of the diagnostic log, so log TTL can never delete an unfinished recovery.
    @Test func ttlDoesNotTouchRecoveryJournal() throws {
        let spec = scenarios.first { $0["id"] as? String == "DOMAIN:TC-REC-021" }!
        let r = try ScenarioRunner.run(spec)
        #expect(r.passed)
        var log = DiagnosticLog()
        log.prune(nowMs: 30 * Self.day)
        #expect(log.records.isEmpty)
    }
}

@Suite struct SettingsDimsTests {
    @Test func dimsOnlyWhenMasterAndAppAreOn() {
        var settings = Settings()
        settings.targets = [Target(id: "on", entry: true), Target(id: "off")]
        #expect(settings.dims(targetId: "on"))
        #expect(!settings.dims(targetId: "off"))
        #expect(!settings.dims(targetId: "unregistered"))
        settings.enabled = false
        #expect(!settings.dims(targetId: "on"))
    }
}

@Suite struct SettingsValidationTests {
    @Test(arguments: [Double.nan, -0.1, 0.0, 0.009, 1.0001, .infinity])
    func rejectsTarget(_ v: Double) {
        #expect(!SettingsValidation.problems(SettingsPatch(targetBrightness: v)).isEmpty)
    }

    @Test(arguments: [0.01, 0.15, 1.0])
    func acceptsTarget(_ v: Double) {
        #expect(SettingsValidation.problems(SettingsPatch(targetBrightness: v)).isEmpty)
    }

    @Test(arguments: [-1.0, 1.5, 300_001.0, .nan])
    func rejectsValidity(_ v: Double) {
        #expect(!SettingsValidation.problems(SettingsPatch(iosValidityMs: v)).isEmpty)
    }
}

@Suite struct MigrationTests {
    @Test func v1CandidatesWithoutTargetIdBecomeTheInstagramPreset() throws {
        let json = """
        {"platform":"IOS","installationId":"i","epoch":"e",
         "androidCandidates":[{"key":"k","generation":1,"observedAt":2}]}
        """
        let state = try JSONDecoder().decode(RuntimeState.self, from: Data(json.utf8))
        #expect(state.notificationCandidates == [NotificationCandidate(key: "k", generation: 1, observedAt: 2)])
        #expect(state.notificationCandidates.first?.targetId == instagramTargetId)
        #expect(state.settings.targets == [instagramTarget])
        #expect(state.pendingEntryTarget == nil)
    }

    @Test func schemaThreeDecodeDoesNotInferAnEntryHold() throws {
        var state = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1", at: 100)
        state.settings.targets = [Target(id: "app.chat", notification: true)]
        state.foregroundTarget = "app.chat"
        state.foregroundObservedAt = 100
        state.session = Session(sessionId: "legacy-click", state: .preparing, configRevision: 1,
                                targetLevel: 1_500, startedAt: 100, trigger: "legacy-click", baseline: nil,
                                applied: Patch(), own: Ownership(level: false, mode: false), stage: .reading,
                                opId: nil, waitingDeadline: nil, cleanupRequested: false, resetRequested: false,
                                targetId: "app.chat", startedBy: .legacyClick)
        let bytes = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(RuntimeState.self, from: bytes)
        #expect(decoded.entryHoldTarget == nil)
        #expect(decoded.notificationWindows.isEmpty)
    }
}
