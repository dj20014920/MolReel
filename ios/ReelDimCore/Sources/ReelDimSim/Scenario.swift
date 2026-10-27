import Foundation
import ReelDimCore

/// Runs contracts/scenarios/*.json (format: contracts/scenario_format.md). android/core ScenarioRunner.kt is the twin.
public struct ScenarioResult {
    public var id: String
    public var cases: [String]
    public var failures: [String]
    public var trace: [String]

    public var passed: Bool { failures.isEmpty }
}

public enum ScenarioError: Error, CustomStringConvertible {
    case invalid(String)

    public var description: String {
        switch self {
        case .invalid(let m): m
        }
    }
}

public enum ScenarioRunner {
    public static let defaultInstallation = "device-A"
    public static let defaultEpoch = "boot-1"

    public static func loadAll(directory: URL) throws -> [[String: Any]] {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var all: [[String: Any]] = []
        for f in files {
            let root = try JSONSerialization.jsonObject(with: Data(contentsOf: f))
            guard let dict = root as? [String: Any], let list = dict["scenarios"] as? [[String: Any]] else {
                throw ScenarioError.invalid("\(f.lastPathComponent): expected {\"scenarios\": [...]}")
            }
            all += list
        }
        return all
    }

    public static func run(_ spec: [String: Any]) throws -> ScenarioResult {
        let id = try str(spec, "id")
        let platform = try enumValue(Platform.self, try str(spec, "platform"))
        let initial = spec["initial"] as? [String: Any] ?? [:]
        var state = RuntimeState(platform: platform, installationId: defaultInstallation, epoch: defaultEpoch)
        state.readiness = try enumValue(Readiness.self, initial["readiness"] as? String ?? "READY")
        state.readinessReason = state.readiness == .ready ? nil : "SCENARIO"
        if let s = initial["settings"] as? [String: Any] {
            if let v = s["enabled"] as? Bool { state.settings.enabled = v }
            if let v = s["androidTemporaryManualConsent"] as? Bool { state.settings.androidTemporaryManualConsent = v }
            if let v = s["targetBrightness"] as? Double { state.settings.targetBrightness = v }
            if let v = s["bannerVisibleMs"] as? Int { state.settings.bannerVisibleMs = v }
            if let v = s["targets"] as? [[String: Any]] { state.settings.targets = try targets(v) }
        }
        let dev = initial["device"] as? [String: Any] ?? [:]
        let device = SimDevice(level: dev["level"] as? Int ?? (platform == .ios ? 6000 : 153),
                               mode: try optionalMode(dev["mode"], platform: platform))
        if let seed = initial["seed"] as? [String: Any] {
            state = try applySeed(state, seed)
        }
        let h = Harness(state: state, device: device)
        var failures: [String] = []
        for (n, step) in ((spec["steps"] as? [[String: Any]]) ?? []).enumerated() {
            if let e = step["expect"] as? [String: Any] {
                failures += check(h, e).map { "step \(n): \($0)" }
            } else if let d = step["device"] as? [String: Any] {
                if let l = d["level"] as? Int { h.device.level = l }
                if d.keys.contains("mode") { h.device.mode = try optionalMode(d["mode"], platform: platform) }
            } else if let p = step["policy"] as? [String: Any] {
                try applyPolicy(h, p)
            } else if let r = step["release"] as? String {
                h.release(try enumValue(WriteOutcome.self, r))
            } else if step["event"] != nil {
                try dispatch(h, step)
            } else {
                throw ScenarioError.invalid("\(id) step \(n): unknown step")
            }
        }
        if let e = spec["expect"] as? [String: Any] { failures += check(h, e).map { "final: \($0)" } }
        return ScenarioResult(id: id, cases: spec["cases"] as? [String] ?? [id], failures: failures, trace: h.trace)
    }

    // MARK: - Steps

    static func dispatch(_ h: Harness, _ step: [String: Any]) throws {
        let name = try str(step, "event")
        let at = step["at"] as? Int
        let kind = try eventKind(name, step, h)
        let epoch = step["epoch"] as? String
        let inst = step["installationId"] as? String
        switch kind {
        case .processRestarted, .clockDiscontinuity:
            if let epoch { h.epoch = epoch }
            if let inst { h.installationId = inst }
            h.dispatch(kind, at: at)
        default:
            if epoch != nil || inst != nil {
                h.dispatchRaw(Event(kind, at: at ?? h.now, epoch: epoch ?? h.epoch, installationId: inst ?? h.installationId))
            } else {
                h.dispatch(kind, at: at)
            }
        }
    }

    static func eventKind(_ name: String, _ s: [String: Any], _ h: Harness) throws -> EventKind {
        let platform = h.state.platform
        func observation() throws -> BrightnessReading {
            if let level = s["level"] as? Int {
                return BrightnessReading(level: level, mode: try optionalMode(s["mode"], platform: platform))
            }
            return BrightnessReading(level: h.device.level, mode: h.device.mode)
        }
        switch name {
        case "REEL_CANDIDATE_OBSERVED": return .reelCandidateObserved
        case "NOTIFICATION_UPDATED":
            let pkg = s["packageName"] as? String ?? instagramTargetId
            return .notificationUpdated(NotificationInfo(
                packageName: pkg,
                personalProfile: s["personalProfile"] as? Bool ?? true,
                key: try str(s, "key"), generation: s["generation"] as? Int ?? 1,
                classification: try enumValue(Classification.self, s["classification"] as? String ?? "REEL_SHARE"),
                isGroupSummary: s["isGroupSummary"] as? Bool ?? false,
                targetId: s["targetId"] as? String ?? pkg))
        case "NOTIFICATION_REMOVED":
            return .notificationRemoved(key: try str(s, "key"), generation: s["generation"] as? Int ?? 1,
                                        reason: try enumValue(RemovalReason.self, try str(s, "reason")),
                                        targetId: s["targetId"] as? String ?? "")
        case "INSTAGRAM_ENTRY_OBSERVED": return .instagramEntryObserved
        case "INSTAGRAM_EXIT_OBSERVED": return .instagramExitObserved
        case "TARGET_ENTRY_OBSERVED":
            return .targetEntryObserved(targetId: s["targetId"] as? String ?? s["packageName"] as? String ?? instagramTargetId)
        case "TARGET_EXIT_OBSERVED":
            return .targetExitObserved(targetId: s["targetId"] as? String ?? s["packageName"] as? String ?? instagramTargetId)
        case "TARGET_NOTIFICATION_OBSERVED":
            return .targetNotificationObserved(targetId: s["targetId"] as? String ?? s["packageName"] as? String ?? instagramTargetId)
        case "NOTIFICATION_WINDOW_ENDED":
            return .notificationWindowEnded(sessionId: try str(s, "session"))
        case "NOTIFICATION_WINDOW_LEASE_ENDED":
            return .notificationWindowLeaseEnded(windowId: try str(s, "window"))
        case "OTHER_APP_FOREGROUND_CONFIRMED": return .otherAppForegroundConfirmed
        case "SCREEN_LOCK_OBSERVED": return .screenLockObserved
        case "SETTINGS_CHANGED":
            return .settingsChanged(SettingsPatch(
                enabled: s["enabled"] as? Bool, targetBrightness: try double(s["targetBrightness"]),
                iosValidityMs: try double(s["iosValidityMs"]),
                androidTemporaryManualConsent: s["androidTemporaryManualConsent"] as? Bool,
                bannerVisibleMs: try double(s["bannerVisibleMs"]),
                targets: (s["targets"] as? [[String: Any]]).map(targets)))
        case "CAPABILITY_CHANGED":
            return .capabilityChanged(try enumValue(Readiness.self, try str(s, "readiness")), reason: s["reason"] as? String)
        case "EXTERNAL_SETTING_CHANGE_OBSERVED": return .externalSettingChangeObserved(try observation())
        case "OPERATION_VERIFIED": return .operationVerified(opId: try str(s, "op"), try observation())
        case "OPERATION_FAILED_NO_EFFECT": return .operationFailedNoEffect(opId: try str(s, "op"), try observation())
        case "OPERATION_INDETERMINATE": return .operationIndeterminate(opId: try str(s, "op"))
        case "OPERATION_ISSUED": return .operationIssued(opId: try str(s, "op"))
        case "PROCESS_RESTARTED":
            if let fg = s["foregroundTarget"] as? String { return .processRestarted(foregroundTarget: fg) }
            let fg = s["instagramForeground"]
            return .processRestarted(instagramForeground: fg is NSNull || fg == nil ? nil : fg as? Bool)
        case "CLOCK_DISCONTINUITY": return .clockDiscontinuity
        case "TIME_ADVANCED": return .timeAdvanced
        case "MANUAL_RESTORE_REQUESTED": return .manualRestoreRequested
        case "RECOVERY_DISMISSED": return .recoveryDismissed
        case "DATA_RESET_REQUESTED": return .dataResetRequested
        default: throw ScenarioError.invalid("unsupported scenario event \(name)")
        }
    }

    static func applyPolicy(_ h: Harness, _ p: [String: Any]) throws {
        if let v = p["readFails"] as? Bool { h.policy.readFails = v }
        if let v = p["snapshotPersistFails"] as? Bool { h.policy.snapshotPersistFails = v }
        if let v = p["journalPersistFails"] as? Bool { h.policy.journalPersistFails = v }
        if let v = p["dimWrite"] as? String { h.policy.dimWrite = try enumValue(WriteOutcome.self, v) }
        if let v = p["restoreWrite"] as? String { h.policy.restoreWrite = try enumValue(WriteOutcome.self, v) }
        if let v = p["overrideLevel"] as? Int { h.policy.overrideLevel = v }
    }

    /// Seeds a session that is already DIMMED (used where the precondition cannot be reached through
    /// public events without contradicting another rule, e.g. OFF with a dimmed session still pending).
    static func applySeed(_ state: RuntimeState, _ seed: [String: Any]) throws -> RuntimeState {
        guard let d = seed["dimmedSession"] as? [String: Any] else { throw ScenarioError.invalid("unknown seed") }
        var s = state
        let platform = s.platform
        let baseline = BrightnessReading(level: d["baselineLevel"] as! Int, mode: try optionalMode(d["baselineMode"], platform: platform))
        let applied = Patch(level: d["appliedLevel"] as? Int,
                            mode: try optionalMode(d["appliedMode"], platform: platform, allowNil: true))
        let targetId = d["targetId"] as? String ?? instagramTargetId
        let startedBy = SessionTrigger(rawValue: d["startedBy"] as? String ?? "ENTRY") ?? .entry
        let windowId = "seed-window"
        s.seq = 2
        s.session = Session(sessionId: "s1", state: .dimmed, configRevision: s.settings.revision,
                            targetLevel: Levels.target(s.settings, platform), startedAt: 0, trigger: "seed",
                            baseline: baseline, applied: applied,
                            own: Ownership(level: applied.level != nil, mode: applied.mode != nil), stage: nil,
                            opId: nil, waitingDeadline: nil, cleanupRequested: false, resetRequested: false,
                            targetId: targetId,
                            startedBy: startedBy,
                            notificationKey: d["notificationKey"] as? String,
                            restoreDeadline: d["restoreDeadline"] as? Int,
                            notificationWindowId: startedBy == .notification ? windowId : nil)
        s.journal = [JournalEntry(opId: "o2", sessionId: "s1", configRevision: s.settings.revision, type: .dim,
                                  preimage: baseline, patch: applied, phase: .committed, issuedAt: 0,
                                  observed: BrightnessReading(level: applied.level ?? baseline.level, mode: applied.mode ?? baseline.mode),
                                  manual: false)]
        if let fg = d["foregroundTarget"] as? String {
            s.foregroundTarget = fg
        } else if let fg = d["instagramForeground"] as? Bool {
            s.foregroundTarget = fg ? instagramTargetId : noTarget
        }
        if startedBy == .notification {
            s.notificationWindows = [NotificationWindow(windowId: windowId, targetId: targetId,
                deadlineAt: s.session?.restoreDeadline ?? s.settings.bannerVisibleMs,
                key: s.session?.notificationKey, operationId: "o2", legacySessionId: "s1")]
        }
        if startedBy == .entry || (startedBy == .legacyClick && s.foregroundTarget == targetId) {
            s.entryHoldTarget = targetId
        }
        return s
    }

    // MARK: - Expectations

    static func check(_ h: Harness, _ e: [String: Any]) -> [String] {
        var f: [String] = []
        let s = h.state
        func eq<T: Equatable>(_ key: String, _ actual: T, _ expected: T) {
            if actual != expected { f.append("\(key): expected \(expected), got \(actual)") }
        }
        if let v = e["state"] as? String { eq("state", s.label, v) }
        if let v = e["readiness"] as? String { eq("readiness", s.readiness.rawValue, v) }
        if let v = e["enabled"] as? Bool { eq("enabled", s.settings.enabled, v) }
        if let v = e["revision"] as? Int { eq("revision", s.settings.revision, v) }
        if let v = e["targetBrightness"] as? Double { eq("targetBrightness", s.settings.targetBrightness, v) }
        if let v = e["iosValidityMs"] as? Int { eq("iosValidityMs", s.settings.iosValidityMs, v) }
        if let v = e["bannerVisibleMs"] as? Int { eq("bannerVisibleMs", s.settings.bannerVisibleMs, v) }
        if let v = e["targets"] as? [String] { eq("targets", s.settings.targets.map(\.id), v) }
        if let v = e["candidates"] as? Int {
            eq("candidates", (s.iosCandidate == nil ? 0 : 1) + s.notificationCandidates.count, v)
        }
        if let v = e["candidateKeys"] as? [String] { eq("candidateKeys", s.notificationCandidates.map(\.key), v) }
        if e.keys.contains("foregroundTarget") {
            eq("foregroundTarget", s.foregroundTarget ?? "-", e["foregroundTarget"] as? String ?? "-")
        }
        if let v = e["sessionTargetId"] as? String { eq("sessionTargetId", s.session?.targetId ?? "-", v) }
        if let v = e["entryHoldTarget"] as? String { eq("entryHoldTarget", s.entryHoldTarget ?? "-", v) }
        if let v = e["notificationWindowCount"] as? Int { eq("notificationWindowCount", s.notificationWindows.count, v) }
        if let v = e["notificationWindowIds"] as? [String] { eq("notificationWindowIds", s.notificationWindows.map(\.windowId), v) }
        if let v = e["notificationDimSuppressed"] as? Bool { eq("notificationDimSuppressed", s.notificationDimSuppressed, v) }
        if e.keys.contains("baselineLevel") {
            eq("baselineLevel", s.session?.baseline?.level ?? -1, e["baselineLevel"] as? Int ?? -1)
        }
        if let v = e["sessionRevision"] as? Int { eq("sessionRevision", s.session?.configRevision ?? -1, v) }
        if let v = e["sessionTarget"] as? Int { eq("sessionTarget", s.session?.targetLevel ?? -1, v) }
        if let v = e["writes"] as? [String] { eq("writes", h.writes, v) }
        if let v = e["writeCount"] as? Int { eq("writeCount", h.writes.count, v) }
        if let d = e["device"] as? [String: Any] {
            if let l = d["level"] as? Int { eq("device.level", h.device.level, l) }
            if d.keys.contains("mode") { eq("device.mode", h.device.mode?.rawValue ?? "-", d["mode"] as? String ?? "-") }
        }
        if let v = e["visited"] as? [String] {
            for label in v where !h.labels.contains(label) { f.append("visited: \(label) never reached (\(h.labels))") }
        }
        if let v = e["notVisited"] as? [String] {
            for label in v where h.labels.contains(label) { f.append("notVisited: \(label) was reached") }
        }
        let codes = h.commands.compactMap { c -> String? in
            if case .recordDiagnostic(let code, _) = c { return code }
            return nil
        }
        if let v = e["diagnostics"] as? [String] {
            for code in v where !codes.contains(code) { f.append("diagnostics: missing \(code) (\(codes))") }
        }
        if let v = e["noDiagnostics"] as? [String] {
            for code in v where codes.contains(code) { f.append("noDiagnostics: \(code) present") }
        }
        if let v = e["journal"] as? [String] {
            eq("journal", s.journal.map { "\($0.type.rawValue):\($0.phase.rawValue)" }, v)
        }
        let canon = h.commands.map(\.canonical)
        if let v = e["commands"] as? [String] {
            for c in v where !canon.contains(where: { $0.hasPrefix(c) }) { f.append("commands: missing \(c)") }
        }
        if let v = e["noCommands"] as? [String] {
            for c in v where canon.contains(where: { $0.hasPrefix(c) }) { f.append("noCommands: \(c) present") }
        }
        if let v = e["reads"] as? Int {
            eq("reads", canon.filter { $0.hasPrefix("READ_BRIGHTNESS") }.count, v)
        }
        if let v = e["snapshots"] as? Int {
            eq("snapshots", canon.filter { $0.hasPrefix("PERSIST_SNAPSHOT") }.count, v)
        }
        return f
    }

    static func targets(_ a: [[String: Any]]) -> [Target] {
        a.map { t in
            Target(id: t["id"] as? String ?? "",
                   label: t["label"] as? String,
                   entry: t["entry"] as? Bool ?? false,
                   notification: t["notification"] as? Bool ?? false,
                   verifiedWording: t["verifiedWording"] as? Bool ?? false)
        }.sorted { $0.id < $1.id }
    }

    // MARK: - JSON helpers

    static func str(_ d: [String: Any], _ k: String) throws -> String {
        guard let v = d[k] as? String else { throw ScenarioError.invalid("missing string '\(k)'") }
        return v
    }

    static func double(_ v: Any?) throws -> Double? {
        switch v {
        case nil, is NSNull: return nil
        case let s as String:
            switch s {
            case "NaN": return .nan
            case "Inf": return .infinity
            case "-Inf": return -.infinity
            default: throw ScenarioError.invalid("bad number \(s)")
            }
        case let n as NSNumber: return n.doubleValue
        default: throw ScenarioError.invalid("bad number")
        }
    }

    static func enumValue<T: RawRepresentable>(_ t: T.Type, _ raw: String) throws -> T where T.RawValue == String {
        guard let v = T(rawValue: raw) else { throw ScenarioError.invalid("bad \(T.self) '\(raw)'") }
        return v
    }

    static func optionalMode(_ v: Any?, platform: Platform, allowNil: Bool = false) throws -> BrightnessMode? {
        if let s = v as? String { return try enumValue(BrightnessMode.self, s) }
        if platform == .android && !allowNil { return .manual }
        return nil
    }
}
