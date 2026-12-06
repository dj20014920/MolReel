import Foundation

public enum Place: String, Codable, Sendable { case unknown, home, away }

/// The last thing home mode did, for the one status line on the screen.
public enum HomeEvent: String, Codable, Sendable { case left, leftMuted, arrived, arrivedRestored }

/// How quiet the phone goes when the user leaves home. Media sound is switched off in every mode; the other two
/// also change the whole phone. Only the Shortcuts app can do any of it: MolReel just answers which one.
public enum LeaveMode: String, Codable, Sendable, CaseIterable {
    /// Videos and music only.
    case media
    /// The phone's silent mode (ringer off; vibration follows the phone's own setting).
    case silent
    /// Do Not Disturb.
    case dnd

    /// The number the shortcut branches on. 0 is "leave the phone's mode alone".
    public var code: Double {
        switch self {
        case .media: 0
        case .silent: 1
        case .dnd: 2
        }
    }
}

/// Paid state and the Pro settings. Kept beside the ledger, not in it: the store answers "what did the user pay for",
/// the ledger answers "what did the user switch on", and `dims` is the one place that combines them.
public struct ProState: Equatable, Sendable, Codable {
    public static let trialMs = 7 * 86_400_000
    private static let dayMs = 86_400_000

    /// Lifetime purchase.
    public var owned = false
    /// Purchase date of the free trial product. It lives on the store account, so reinstalling cannot move it.
    public var trialStartedAt: Int?
    /// Latest time ever seen. A clock set back cannot reopen an ended trial.
    public var latestSeenAt = 0
    /// The one app that keeps working without Pro. nil = the first app that is switched on.
    public var freeTargetId: String?
    public var awayOnly = false
    /// "Go quiet when I leave home", on or off. The widget flips this without touching the chosen mode.
    public var muteOnLeave = false
    public var leaveMode = LeaveMode.media
    /// The phone mode MolReel asked for on leaving, so arriving undoes exactly that and nothing the user set.
    public var appliedMode: LeaveMode?
    public var restoreOnArrive = true
    public var place = Place.unknown
    /// Media volume (0–1) from before MolReel muted it on leaving home.
    public var savedVolume: Double?
    public var lastEvent: HomeEvent?
    public var lastEventAt: Int?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case owned, trialStartedAt, latestSeenAt, freeTargetId, awayOnly, muteOnLeave, restoreOnArrive, place
        case leaveMode, appliedMode
        case savedVolume, lastEvent, lastEventAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        owned = try c.decodeIfPresent(Bool.self, forKey: .owned) ?? false
        trialStartedAt = try c.decodeIfPresent(Int.self, forKey: .trialStartedAt)
        latestSeenAt = try c.decodeIfPresent(Int.self, forKey: .latestSeenAt) ?? 0
        freeTargetId = try c.decodeIfPresent(String.self, forKey: .freeTargetId)
        awayOnly = try c.decodeIfPresent(Bool.self, forKey: .awayOnly) ?? false
        muteOnLeave = try c.decodeIfPresent(Bool.self, forKey: .muteOnLeave) ?? false
        restoreOnArrive = try c.decodeIfPresent(Bool.self, forKey: .restoreOnArrive) ?? true
        leaveMode = (try? c.decodeIfPresent(LeaveMode.self, forKey: .leaveMode)) ?? .media
        appliedMode = try? c.decodeIfPresent(LeaveMode.self, forKey: .appliedMode)
        place = (try? c.decodeIfPresent(Place.self, forKey: .place)) ?? .unknown
        savedVolume = try c.decodeIfPresent(Double.self, forKey: .savedVolume)
        lastEvent = try? c.decodeIfPresent(HomeEvent.self, forKey: .lastEvent)
        lastEventAt = try c.decodeIfPresent(Int.self, forKey: .lastEventAt)
    }

    private func clock(_ now: Int) -> Int { max(now, latestSeenAt) }

    public var trialUsed: Bool { trialStartedAt != nil }

    public func hasPro(at now: Int) -> Bool {
        if owned { return true }
        guard let start = trialStartedAt else { return false }
        return clock(now) < start + Self.trialMs
    }

    /// Days left in a running trial, rounded up (7 on the first day, 1 on the last). nil when there is none to show.
    public func trialDaysLeft(at now: Int) -> Int? {
        guard !owned, let start = trialStartedAt else { return nil }
        let left = start + Self.trialMs - clock(now)
        return left > 0 ? (left + Self.dayMs - 1) / Self.dayMs : nil
    }

    /// The app that works without Pro: the chosen one while it is still switched on (and not Pro-only), else the first one that is.
    public func freeTarget(in settings: Settings, excluding proOnlyIds: Set<String> = []) -> String? {
        let on = settings.targets.filter { $0.entry && !proOnlyIds.contains($0.id) }.map(\.id)
        if let chosen = freeTargetId, on.contains(chosen) { return chosen }
        return on.first
    }

    /// True when Pro or the single free-tier allowance permits this target.
    public func allowsTarget(_ settings: Settings, targetId: String, proOnlyIds: Set<String> = [], at now: Int) -> Bool {
        guard settings.dims(targetId: targetId) else { return false }
        if hasPro(at: now) { return true }
        guard !proOnlyIds.contains(targetId) else { return false }
        return targetId == freeTarget(in: settings, excluding: proOnlyIds)
    }

    /// The single answer every shortcut, widget and screen uses.
    public func dims(_ settings: Settings, targetId: String, at now: Int) -> Bool {
        guard settings.dims(targetId: targetId) else { return false }
        guard hasPro(at: now) else { return targetId == freeTarget(in: settings) }
        // An unknown place dims: when in doubt, cover the screen.
        return !(awayOnly && place == .home)
    }

    /// Switched on by the user but not working because Pro is missing.
    public func locked(_ settings: Settings, targetId: String, proOnlyIds: Set<String> = [], at now: Int) -> Bool {
        !hasPro(at: now) && settings.targets.contains { $0.id == targetId && $0.entry }
            && (proOnlyIds.contains(targetId) || targetId != freeTarget(in: settings, excluding: proOnlyIds))
    }

    /// Without Pro and another app is the working one (or this one uses a Pro-only mode): cannot be switched on freely.
    public func gated(_ settings: Settings, targetId: String, proOnlyIds: Set<String> = [], at now: Int) -> Bool {
        guard !hasPro(at: now) else { return false }
        if proOnlyIds.contains(targetId) { return true }
        guard let free = freeTarget(in: settings, excluding: proOnlyIds) else { return false }
        return free != targetId
    }

    /// Move the high-water mark. Returns true when it moved far enough to be worth saving.
    public mutating func see(_ now: Int) -> Bool {
        guard now > latestSeenAt + 3_600_000 else { return false }
        latestSeenAt = now
        return true
    }

    /// Leaving home. Returns the volume the shortcut must set, or -1 to leave the sound alone.
    public mutating func leaveHome(volume: Double?, at now: Int) -> Double {
        _ = see(now)
        place = .away
        lastEventAt = now
        guard hasPro(at: now), muteOnLeave else { lastEvent = .left; return -1 }
        lastEvent = .leftMuted
        // A second "left" (iOS can repeat it) must not replace the remembered volume with the muted one.
        if let volume, volume > 0.001 {
            if savedVolume == nil { savedVolume = volume }
            return 0
        }
        return volume == nil ? 0 : -1
    }

    /// Arriving home. Returns the volume to put back, or -1. Sound the user turned up outside is left as it is.
    public mutating func arriveHome(volume: Double?, at now: Int) -> Double {
        _ = see(now)
        place = .home
        lastEventAt = now
        lastEvent = .arrived
        guard let saved = savedVolume else { return -1 }
        savedVolume = nil
        guard restoreOnArrive, (volume ?? 0) <= 0.001 else { return -1 }
        lastEvent = .arrivedRestored
        return saved
    }

    /// Asked by the "leaving" shortcut right after `leaveHome`: which phone mode to switch on (`LeaveMode.code`),
    /// or 0 for none. Remembered so that arriving switches the same one off.
    public mutating func leavePhoneMode(at now: Int) -> Double {
        guard hasPro(at: now), muteOnLeave, leaveMode != .media else { return 0 }
        appliedMode = leaveMode
        return leaveMode.code
    }

    /// Asked by the "arriving" shortcut right after `arriveHome`: which phone mode to switch off, or 0 for none.
    /// Only a mode MolReel switched on is switched off; a phone the user keeps silent stays silent.
    public mutating func arrivePhoneMode(at now: Int) -> Double {
        guard let applied = appliedMode else { return 0 }
        appliedMode = nil
        return restoreOnArrive ? applied.code : 0
    }
}
