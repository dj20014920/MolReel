import Foundation

/// Structured fields an adapter could read from a posted notification. Never persisted.
public struct NotificationContent: Sendable {
    public var packageName: String
    public var personalProfile: Bool
    public var isGroupSummary: Bool
    public var text: String?
    public var bigText: String?
    /// MessagingStyle message bodies, oldest first.
    public var messages: [String]

    public init(packageName: String, personalProfile: Bool = true, isGroupSummary: Bool = false,
                text: String? = nil, bigText: String? = nil, messages: [String] = []) {
        self.packageName = packageName
        self.personalProfile = personalProfile
        self.isGroupSummary = isGroupSummary
        self.text = text
        self.bigText = bigText
        self.messages = messages
    }
}

/// `pattern` is matched against normalized text; `{*}` stands for one or more characters (e.g. a sender name,
/// which is never itself evidence of a reel).
public struct ReelTemplate: Sendable {
    public var id: String
    public var language: String
    public var pattern: String
    public var verified: Bool

    public init(id: String, language: String, pattern: String, verified: Bool) {
        self.id = id
        self.language = language
        self.pattern = pattern
        self.verified = verified
    }
}

public struct Classifier: Sendable {
    public static let supportedLanguages: Set<String> = ["ko", "en"]
    private let patterns: [[[UInt32]]]

    /// Production passes only verified templates; an empty list classifies nothing as a reel.
    public init(templates: [ReelTemplate]) {
        patterns = templates.map { t in
            Classifier.normalize(t.pattern).components(separatedBy: "{*}").map { Classifier.scalars($0) }
        }
    }

    public func classify(_ n: NotificationContent) -> Classification {
        guard n.packageName == instagramPackage, n.personalProfile else { return .nonReel }
        if n.isGroupSummary { return .groupAmbiguous }
        let bodies = (n.messages.isEmpty ? [n.bigText ?? n.text ?? ""] : n.messages)
            .map(Classifier.normalize).filter { !$0.isEmpty }
        guard let latest = bodies.last else { return .unknown }
        let latestClass = classifyText(latest)
        guard latestClass == .reelShare else { return latestClass }
        // A conversation mixing a reel with other messages is not proof that the tap was for the reel.
        return bodies.dropLast().allSatisfy { classifyText($0) == .reelShare } ? .reelShare : .groupAmbiguous
    }

    func classifyText(_ normalized: String) -> Classification {
        let text = Classifier.scalars(normalized)
        if patterns.contains(where: { Classifier.glob($0, text) }) { return .reelShare }
        return Classifier.detectLanguage(text).map { Classifier.supportedLanguages.contains($0) } == true ? .nonReel : .unknown
    }

    // MARK: - Normalization (NFKC, lowercase, collapsed whitespace)

    static let whitespace: Set<UInt32> = Set(
        [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000]
            + Array(0x2000...0x200A))

    public static func normalize(_ s: String) -> String {
        let folded = s.precomposedStringWithCompatibilityMapping.lowercased()
        var out = String.UnicodeScalarView()
        var pendingSpace = false
        for scalar in folded.unicodeScalars {
            if whitespace.contains(scalar.value) {
                pendingSpace = !out.isEmpty
            } else {
                if pendingSpace { out.append(" ") }
                pendingSpace = false
                out.append(scalar)
            }
        }
        return String(out)
    }

    static func scalars(_ s: String) -> [UInt32] { s.unicodeScalars.map(\.value) }

    static func isHangul(_ v: UInt32) -> Bool {
        (0xAC00...0xD7A3).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v)
    }

    /// "ko" if any Hangul, "en" if only ASCII with at least one Latin letter, otherwise unknown.
    static func detectLanguage(_ text: [UInt32]) -> String? {
        if text.contains(where: isHangul) { return "ko" }
        if text.allSatisfy({ $0 < 0x80 }) && text.contains(where: { (0x61...0x7A).contains($0) }) { return "en" }
        return nil
    }

    /// Full-string match; each wildcard between literal parts consumes at least one scalar.
    static func glob(_ parts: [[UInt32]], _ text: [UInt32]) -> Bool {
        func match(_ p: Int, _ from: Int) -> Bool {
            let part = parts[p]
            if p == parts.count - 1 {
                return text.count - from >= part.count && Array(text[(text.count - part.count)...]) == part
                    && (p == 0 ? text.count == part.count : text.count - part.count >= from)
            }
            if p == 0 {
                guard text.count >= part.count, Array(text[..<part.count]) == part else { return false }
                return match(1, part.count + 1)
            }
            var i = from
            while i + part.count <= text.count {
                if Array(text[i..<(i + part.count)]) == part, match(p + 1, i + part.count + 1) { return true }
                i += 1
            }
            return false
        }
        return match(0, 0)
    }
}
