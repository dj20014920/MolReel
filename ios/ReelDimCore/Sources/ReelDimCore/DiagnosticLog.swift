/// Local diagnostic history: result codes and random session ids only — no notification text,
/// names, links or tokens (FR-14). Retention is whichever limit is hit first: 200 records or 7 days.
/// Recovery journal entries live in RuntimeState and are never pruned by this TTL.
public struct DiagnosticRecord: Equatable, Sendable {
    public var code: String
    public var sessionId: String?
    public var wallClockMs: Int64

    public init(code: String, sessionId: String?, wallClockMs: Int64) {
        self.code = code
        self.sessionId = sessionId
        self.wallClockMs = wallClockMs
    }
}

public struct DiagnosticLog: Equatable, Sendable {
    public static let maxEvents = 200
    public static let maxAgeMs: Int64 = 7 * 24 * 60 * 60 * 1000

    public private(set) var records: [DiagnosticRecord] = []

    public init(records: [DiagnosticRecord] = []) {
        self.records = records
    }

    public mutating func append(_ record: DiagnosticRecord, nowMs: Int64) {
        records.append(record)
        prune(nowMs: nowMs)
    }

    public mutating func prune(nowMs: Int64) {
        records.removeAll { nowMs - $0.wallClockMs > Self.maxAgeMs }
        if records.count > Self.maxEvents { records.removeFirst(records.count - Self.maxEvents) }
    }
}
