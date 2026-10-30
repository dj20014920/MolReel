import Foundation

/// NaN/Inf by name, everything else with six decimals — identical to Kotlin's String.format(Locale.ROOT, "%.6f").
public func canonicalDouble(_ x: Double) -> String {
    if x.isNaN { return "NaN" }
    if x.isInfinite { return x > 0 ? "Inf" : "-Inf" }
    return String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), x)
}

extension Event {
    public var canonical: String {
        let head = "\(kind.name) at=\(at) epoch=\(epoch) inst=\(installationId)"
        func obs(_ o: BrightnessReading?) -> String { o?.canonical ?? "FAIL" }
        func opt(_ b: Bool?) -> String { b.map { $0 ? "1" : "0" } ?? "-" }
        switch kind {
        case .notificationUpdated(let n):
            return head + " key=\(n.key) gen=\(n.generation) class=\(n.classification.rawValue) pkg=\(n.packageName)"
                + " tgt=\(n.targetId) personal=\(opt(n.personalProfile)) summary=\(opt(n.isGroupSummary))"
        case .notificationRemoved(let key, let gen, let reason, let targetId):
            return head + " key=\(key) gen=\(gen) reason=\(reason.rawValue) tgt=\(targetId.isEmpty ? "-" : targetId)"
        case .targetEntryObserved(let id), .targetExitObserved(let id), .targetNotificationObserved(let id, 0):
            return head + " tgt=\(id)"
        case .targetNotificationObserved(let id, let shownAgo):
            return head + " tgt=\(id) shown=\(shownAgo)"
        case .notificationWindowEnded(let sid):
            return head + " session=\(sid)"
        case .notificationWindowLeaseEnded(let windowId):
            return head + " window=\(windowId)"
        case .settingsChanged(let p):
            let targets = p.targets.map { $0.map(\.canonical).joined(separator: ",") } ?? "-"
            return head + " enabled=\(opt(p.enabled)) target=\(p.targetBrightness.map(canonicalDouble) ?? "-")"
                + " validity=\(p.iosValidityMs.map(canonicalDouble) ?? "-")"
                + " consent=\(opt(p.androidTemporaryManualConsent))"
                + " banner=\(p.bannerVisibleMs.map(canonicalDouble) ?? "-") targets=\(targets)"
        case .capabilityChanged(let r, let reason):
            return head + " readiness=\(r.rawValue) reason=\(reason ?? "-")"
        case .brightnessObserved(let sid, let purpose, let o):
            return head + " session=\(sid) purpose=\(purpose.rawValue) obs=\(obs(o))"
        case .externalSettingChangeObserved(let o):
            return head + " obs=\(obs(o))"
        case .snapshotPersisted(let op), .snapshotPersistFailed(let op), .journalPersisted(let op),
             .journalPersistFailed(let op), .operationIssued(let op), .operationIndeterminate(let op):
            return head + " op=\(op)"
        case .operationVerified(let op, let o):
            return head + " op=\(op) obs=\(obs(o))"
        case .operationFailedNoEffect(let op, let o):
            return head + " op=\(op) obs=\(o.map(\.canonical) ?? "-")"
        case .processRestarted(let fg):
            return head + " fg=\(fg.map { $0.isEmpty ? "-" : $0 } ?? "?")"
        default:
            return head
        }
    }
}
