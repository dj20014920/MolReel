import Foundation

/// Per-app dimming rule mode selected by the user. One mode per app.
public enum AppMode: String, Codable, Sendable, CaseIterable {
    case open
    case keyword
    case away

    /// Modes beyond simple "dim every open" require an active Pro entitlement.
    public var requiresPro: Bool { self != .open }
}

/// Trigger/action events sent from iOS shortcuts (and legacy launchers) to `DimDecider`.
public enum DimEvent: String, Codable, Sendable {
    case notify
    case open
    case close
    case icon
    case legacyOpen
}

/// Output instruction returned by `DimDecider`: 0 = leave alone, 1 = dim, 2 = undim.
public enum DimAction: Double, Equatable, Sendable {
    case none = 0
    case dim = 1
    case undim = 2
}

/// Short grace window carrying a keyword match consumed on a home-screen icon tap into the immediate OS open trigger.
public struct IconGrace: Equatable, Sendable, Codable {
    public var targetId: String
    public var untilMs: Int

    public init(targetId: String, untilMs: Int) {
        self.targetId = targetId
        self.untilMs = untilMs
    }
}

/// Local per-app mode rules, per-app friend keywords, pending keyword candidates, and currently dimmed target id.
public struct AppRulesState: Equatable, Sendable, Codable {
    public static let maxKeywordsPerApp = 30
    public static let iconGraceMs = 10_000

    public var modes: [String: AppMode] = [:]
    public var keywordsByTarget: [String: [String]] = [:]
    public var candidates: Set<String> = []
    public var iconGrace: IconGrace? = nil
    public var activeDimmedTargetId: String? = nil

    public init(
        modes: [String: AppMode] = [:],
        keywordsByTarget: [String: [String]] = [:],
        candidates: Set<String> = [],
        iconGrace: IconGrace? = nil,
        activeDimmedTargetId: String? = nil
    ) {
        self.modes = modes.filter { $0.value != .open }
        var cleaned: [String: [String]] = [:]
        for (targetId, words) in keywordsByTarget {
            let list = Self.cleanKeywords(words)
            if !list.isEmpty { cleaned[targetId] = list }
        }
        self.keywordsByTarget = cleaned
        self.candidates = candidates
        self.iconGrace = iconGrace
        self.activeDimmedTargetId = activeDimmedTargetId
    }

    enum CodingKeys: String, CodingKey {
        case modes, keywordsByTarget, candidates, iconGrace, activeDimmedTargetId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawModes = try c.decodeIfPresent([String: AppMode].self, forKey: .modes) ?? [:]
        modes = rawModes.filter { $0.value != .open }
        let rawKeywords = try c.decodeIfPresent([String: [String]].self, forKey: .keywordsByTarget) ?? [:]
        var cleaned: [String: [String]] = [:]
        for (targetId, words) in rawKeywords {
            let list = Self.cleanKeywords(words)
            if !list.isEmpty { cleaned[targetId] = list }
        }
        keywordsByTarget = cleaned
        candidates = try c.decodeIfPresent(Set<String>.self, forKey: .candidates) ?? []
        iconGrace = try c.decodeIfPresent(IconGrace.self, forKey: .iconGrace)
        activeDimmedTargetId = try c.decodeIfPresent(String.self, forKey: .activeDimmedTargetId)
    }

    public func mode(for targetId: String) -> AppMode {
        modes[targetId] ?? .open
    }

    public func keywords(for targetId: String) -> [String] {
        keywordsByTarget[targetId] ?? []
    }

    public var awayTargetIds: Set<String> {
        Set(modes.compactMap { $0.value == .away ? $0.key : nil })
    }

    public var keywordTargetIds: Set<String> {
        Set(modes.compactMap { $0.value == .keyword ? $0.key : nil })
    }

    public var proOnlyTargetIds: Set<String> {
        Set(modes.compactMap { $0.value.requiresPro ? $0.key : nil })
    }

    public var hasAnyAwayApp: Bool {
        modes.values.contains(.away)
    }

    public var hasAnyKeywordApp: Bool {
        modes.values.contains(.keyword)
    }

    public static func cleanKeywords(_ list: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in list {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                out.append(trimmed)
                if out.count >= maxKeywordsPerApp { break }
            }
        }
        return out
    }

    public func matches(targetId: String, texts: [String?]) -> Bool {
        let words = keywords(for: targetId)
        guard !words.isEmpty else { return false }
        for raw in texts {
            guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { continue }
            if words.contains(where: { text.localizedCaseInsensitiveContains($0) }) {
                return true
            }
        }
        return false
    }

    public mutating func setMode(targetId: String, mode: AppMode) {
        let changed = self.mode(for: targetId) != mode
        if mode == .open {
            modes.removeValue(forKey: targetId)
        } else {
            modes[targetId] = mode
        }
        if changed {
            clearPending(targetId: targetId)
        }
    }

    public mutating func setKeywords(targetId: String, keywords: [String]) {
        let old = self.keywords(for: targetId)
        let cleaned = Self.cleanKeywords(keywords)
        if cleaned == old { return }
        if cleaned.isEmpty {
            keywordsByTarget.removeValue(forKey: targetId)
        } else {
            keywordsByTarget[targetId] = cleaned
        }
        // Removing or editing any existing keyword invalidates pending candidates (P5); pure addition preserves them.
        let preservedExisting = old.allSatisfy { prev in
            cleaned.contains { $0.lowercased() == prev.lowercased() }
        }
        if !preservedExisting {
            clearPending(targetId: targetId)
        }
    }

    public mutating func addKeyword(targetId: String, raw: String) {
        setKeywords(targetId: targetId, keywords: keywords(for: targetId) + [raw])
    }

    public mutating func removeKeyword(targetId: String, raw: String) {
        let target = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let next = keywords(for: targetId).filter { $0.lowercased() != target }
        setKeywords(targetId: targetId, keywords: next)
    }

    public mutating func clearPending(targetId: String) {
        candidates.remove(targetId)
        if iconGrace?.targetId == targetId {
            iconGrace = nil
        }
    }

    public mutating func clearAllPending() {
        candidates.removeAll()
        iconGrace = nil
    }

    public mutating func removeTarget(_ targetId: String) {
        modes.removeValue(forKey: targetId)
        keywordsByTarget.removeValue(forKey: targetId)
        clearPending(targetId: targetId)
        if activeDimmedTargetId == targetId {
            activeDimmedTargetId = nil
        }
    }

    /// One-time migration from legacy global `awayOnly` to per-app `.away` mode.
    @discardableResult
    public mutating func migrateAwayOnly(pro: inout ProState, settings: Settings, nowMs: Int) -> Bool {
        guard pro.awayOnly else { return false }
        if pro.hasPro(at: nowMs) {
            for target in settings.targets where mode(for: target.id) == .open {
                modes[target.id] = .away
            }
        }
        pro.awayOnly = false
        return true
    }
}

/// Pure cross-mode dimming decider shared by every shortcut intent and unit tests.
public enum DimDecider {
    public static func decide(
        event: DimEvent,
        targetId: String,
        texts: [String?] = [],
        settings: Settings,
        pro: ProState,
        rules: inout AppRulesState,
        nowMs: Int
    ) -> DimAction {
        switch event {
        case .close:
            if rules.iconGrace?.targetId == targetId {
                rules.iconGrace = nil
            }
            if rules.activeDimmedTargetId == targetId {
                rules.activeDimmedTargetId = nil
                return .undim
            }
            return .none

        case .notify:
            guard settings.dims(targetId: targetId),
                  rules.mode(for: targetId) == .keyword,
                  pro.hasPro(at: nowMs),
                  pro.allowsTarget(settings, targetId: targetId, proOnlyIds: rules.proOnlyTargetIds, at: nowMs) else {
                rules.clearPending(targetId: targetId)
                return .none
            }
            guard rules.matches(targetId: targetId, texts: texts) else { return .none }
            rules.candidates.insert(targetId)
            return .none

        case .open, .icon, .legacyOpen:
            let mode = rules.mode(for: targetId)
            let hasPro = pro.hasPro(at: nowMs)
            let allowed = pro.allowsTarget(settings, targetId: targetId, proOnlyIds: rules.proOnlyTargetIds, at: nowMs)
            guard allowed else {
                rules.clearPending(targetId: targetId)
                return .none
            }

            switch mode {
            case .open:
                if event != .legacyOpen { rules.activeDimmedTargetId = targetId }
                return .dim

            case .away:
                guard hasPro && pro.place != .home else { return .none }
                if event != .legacyOpen { rules.activeDimmedTargetId = targetId }
                return .dim

            case .keyword:
                guard hasPro else {
                    rules.clearPending(targetId: targetId)
                    return .none
                }
                if event == .open,
                   let grace = rules.iconGrace,
                   grace.targetId == targetId,
                   nowMs <= grace.untilMs,
                   nowMs >= grace.untilMs - AppRulesState.iconGraceMs - 5_000 {
                    rules.iconGrace = nil
                    if pro.place == .home { return .none }
                    rules.activeDimmedTargetId = targetId
                    return .dim
                }
                if rules.iconGrace?.targetId == targetId {
                    rules.iconGrace = nil
                }
                guard !rules.keywords(for: targetId).isEmpty else {
                    rules.candidates.remove(targetId)
                    return .none
                }
                guard rules.candidates.remove(targetId) != nil else {
                    return .none
                }
                if pro.place == .home {
                    return .none
                }
                if event == .icon {
                    rules.iconGrace = IconGrace(targetId: targetId, untilMs: nowMs + AppRulesState.iconGraceMs)
                }
                if event != .legacyOpen { rules.activeDimmedTargetId = targetId }
                return .dim
            }
        }
    }
}
