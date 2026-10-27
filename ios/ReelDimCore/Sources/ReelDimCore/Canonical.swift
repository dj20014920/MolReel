// Canonical text forms. android/core must produce byte-identical strings (TC-SYS-010).

extension Command {
    public var canonical: String {
        switch self {
        case .readBrightness(let sid, let purpose): "READ_BRIGHTNESS session=\(sid) purpose=\(purpose.rawValue)"
        case .persistSnapshot(let op, let sid, let b): "PERSIST_SNAPSHOT op=\(op) session=\(sid) baseline=\(b.canonical)"
        case .persistJournal(let op, let sid): "PERSIST_JOURNAL op=\(op) session=\(sid)"
        case .issueOperation(let op): "ISSUE_OPERATION op=\(op)"
        case .writeBrightness(let op, let level): "WRITE_BRIGHTNESS op=\(op) level=\(level)"
        case .writeAutoBrightnessMode(let op, let mode): "WRITE_AUTO_BRIGHTNESS_MODE op=\(op) mode=\(mode.rawValue)"
        case .showRecoveryStatus(let reason): "SHOW_RECOVERY_STATUS reason=\(reason)"
        case .recordDiagnostic(let code, let sid): "RECORD_DIAGNOSTIC code=\(code) session=\(sid ?? "-")"
        case .wipeRuntimeData: "WIPE_RUNTIME_DATA"
        }
    }
}

extension BrightnessReading {
    public var canonical: String { "\(level)/\(mode?.rawValue ?? "-")" }
}

extension Patch {
    public var canonical: String { "\(level.map(String.init) ?? "-")/\(mode?.rawValue ?? "-")" }
}

extension Target {
    public var canonical: String {
        "\(id):\(flag(entry))\(flag(notification))\(flag(verifiedWording))"
    }
}

private func flag(_ b: Bool) -> String { b ? "1" : "0" }

extension RuntimeState {
    public var canonical: String {
        let windows = notificationWindows.map { w in
            "\(w.windowId):\(w.targetId):\(w.key ?? "-")#\(w.generation.map(String.init) ?? "-")@\(w.deadlineAt):op=\(w.operationId ?? "-")"
                + (w.overflow ? ":overflow" : "")
        }.joined(separator: ",")
        var parts = [
            "label=\(label)",
            "readiness=\(readiness.rawValue)",
            "rev=\(settings.revision)",
            "enabled=\(flag(settings.enabled))",
            "epoch=\(epoch)",
            "fg=\(foregroundTarget.map { $0.isEmpty ? "-" : $0 } ?? "?")",
            "banner=\(settings.bannerVisibleMs)",
            "targets=\(settings.targets.map(\.canonical).joined(separator: ","))",
            "ios_cand=\(iosCandidate.map { "\($0.candidateId)@\($0.observedAt)" } ?? "-")",
            "cand=\(notificationCandidates.map { "\($0.targetId):\($0.key)#\($0.generation)" }.joined(separator: ","))",
            "pending=\(pendingEntryTarget ?? "-")",
            "entry=\(entryHoldTarget ?? "-")",
            "suppressed=\(flag(notificationDimSuppressed))",
            "windows=\(windows)",
        ]
        if let s = session {
            parts.append(
                "session=\(s.sessionId):\(s.state.rawValue) stage=\(s.stage?.rawValue ?? "-") rev=\(s.configRevision) "
                    + "target=\(s.targetLevel) tgt=\(s.targetId) by=\(s.startedBy.rawValue) "
                    + "base=\(s.baseline?.canonical ?? "-") applied=\(s.applied.canonical) "
                    + "own=\(flag(s.own.level))\(flag(s.own.mode)) op=\(s.opId ?? "-") "
                    + "nkey=\(s.notificationKey ?? "-") rdeadline=\(s.restoreDeadline.map(String.init) ?? "-") nwindow=\(s.notificationWindowId ?? "-") "
                    + "cleanup=\(flag(s.cleanupRequested)) reset=\(flag(s.resetRequested))")
        } else {
            parts.append("session=-")
        }
        parts.append("journal=" + journal.map { "\($0.opId):\($0.type.rawValue):\($0.phase.rawValue)" }.joined(separator: ","))
        return parts.joined(separator: " ")
    }
}
