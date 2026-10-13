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
        #expect(c["restorePolicy"] as? String == "ON_INSTAGRAM_EXIT")
        #expect(c["scheduledRestoreAfterMs"] is NSNull)
        #expect(ios["notificationValidityMs"] as? Int == settings.iosValidityMs)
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
