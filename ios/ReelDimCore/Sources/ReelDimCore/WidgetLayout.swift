import Foundation

/// What the user put in one widget tile. `auto` is "fill it the way the widget always did".
public enum WidgetSlot: Equatable, Sendable, Hashable {
    case auto, all, app(String), quiet, add, empty

    private static let appPrefix = "app:"

    /// The stored form, shared with Android: "auto", "all", "quiet", "add", "empty" or "app:<target id>".
    public init?(code: String) {
        switch code {
        case "auto": self = .auto
        case "all": self = .all
        case "quiet": self = .quiet
        case "add": self = .add
        case "empty": self = .empty
        default:
            guard code.hasPrefix(Self.appPrefix), code.count > Self.appPrefix.count else { return nil }
            self = .app(String(code.dropFirst(Self.appPrefix.count)))
        }
    }

    public var code: String {
        switch self {
        case .auto: "auto"
        case .all: "all"
        case .quiet: "quiet"
        case .add: "add"
        case .empty: "empty"
        case .app(let id): Self.appPrefix + id
        }
    }
}

/// What a tile ends up showing.
public enum WidgetItem: Equatable, Sendable {
    case all, app(String), quiet, add, empty
}

/// The user's widget: eight slots, two rows of four. The small widget uses the first four.
/// Anything unreadable is the default (all automatic), so a damaged file can never blank the widget.
public struct WidgetLayout: Equatable, Sendable, Codable {
    public static let count = 8

    public private(set) var slots: [WidgetSlot]

    public init() { slots = Array(repeating: .auto, count: Self.count) }

    public init(codes: [String]) {
        let parsed = codes.compactMap(WidgetSlot.init(code:))
        slots = parsed.count == Self.count && codes.count == Self.count ? parsed : WidgetLayout().slots
    }

    public init(from decoder: Decoder) throws {
        self.init(codes: (try? decoder.singleValueContainer().decode([String].self)) ?? [])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(codes)
    }

    public var codes: [String] { slots.map(\.code) }

    public var isDefault: Bool { self == WidgetLayout() }

    public mutating func set(_ slot: WidgetSlot, at index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index] = slot
    }

    /// One widget's own choices on top of this layout. nil = that slot follows this layout.
    public func overlaid(by overrides: [WidgetSlot?]) -> WidgetLayout {
        guard overrides.count == Self.count else { return self }
        var result = self
        for (index, slot) in overrides.enumerated() { if let slot { result.slots[index] = slot } }
        return result
    }

    /// The first `count` tiles. `apps` are the target ids in list order; `quiet` says the going-out switch may appear
    /// on its own (Pro). Chosen slots keep their place; automatic ones are filled the way the widget always was:
    /// ALL, the apps in order, "+" in what is left, and the going-out switch last.
    public func items(count: Int, apps: [String], quiet: Bool) -> [WidgetItem] {
        let known = Set(apps)
        // An app that was removed from the list frees its slot.
        let shown = slots.prefix(count).map { slot -> WidgetSlot in
            if case .app(let id) = slot, !known.contains(id) { return .auto }
            return slot
        }
        let chosenApps = Set(shown.compactMap { slot -> String? in
            if case .app(let id) = slot { return id }
            return nil
        })
        var fill: [WidgetItem] = shown.contains(.all) ? [] : [.all]
        fill += apps.filter { !chosenApps.contains($0) }.map { .app($0) }
        let quietIndex = quiet && !shown.contains(.quiet) ? shown.lastIndex(of: .auto) : nil

        var next = fill.makeIterator()
        return shown.enumerated().map { index, slot in
            switch slot {
            case .auto: index == quietIndex ? .quiet : next.next() ?? .add
            case .all: .all
            case .app(let id): .app(id)
            case .quiet: .quiet
            case .add: .add
            case .empty: .empty
            }
        }
    }
}
