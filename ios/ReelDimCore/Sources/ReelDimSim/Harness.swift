import ReelDimCore

/// What the simulated OS does with an operation's writes. Mirrors android/core Harness.kt.
public enum WriteOutcome: String, Sendable {
    case normal              // writes land, read-back reported (OPERATION_VERIFIED)
    case noEffect            // nothing lands, executor knows it failed (OPERATION_FAILED_NO_EFFECT)
    case silentNoEffect      // nothing lands, OS still reports success; read-back tells the truth
    case modeOnly            // only the auto-brightness mode write lands
    case externalOverride    // writes land, then someone else sets overrideLevel before read-back
    case indeterminate       // writes land, result unknown (OPERATION_INDETERMINATE)
    case lost                // writes land, process dies before any result is reported
    case hold                // OPERATION_ISSUED accepted, OS call stalls until release
    case holdBeforeIssue     // executor stalls before the validation gate until release
}

public struct Policy: Sendable {
    public var readFails = false
    public var snapshotPersistFails = false
    public var journalPersistFails = false
    public var dimWrite = WriteOutcome.normal
    public var restoreWrite = WriteOutcome.normal
    public var overrideLevel = 0

    public init() {}
}

public struct SimDevice: Equatable, Sendable {
    public var level: Int
    public var mode: BrightnessMode?

    public init(level: Int, mode: BrightnessMode?) {
        self.level = level
        self.mode = mode
    }

    var observation: BrightnessReading { BrightnessReading(level: level, mode: mode) }
}

public final class Harness {
    public private(set) var state: RuntimeState
    public var device: SimDevice
    public var policy = Policy()
    public let tuning: Tuning
    public private(set) var now = 0
    public var epoch: String
    public var installationId: String

    public private(set) var trace: [String] = []
    public private(set) var labels: [String] = []
    public private(set) var commands: [Command] = []
    public private(set) var writes: [String] = []
    /// Called after every reducer step with (before, event, after, commands).
    public var observer: ((RuntimeState, Event, RuntimeState, [Command]) -> Void)?

    private var queue: [Event] = []
    private var heldIssue: [String] = []
    private var heldWrites: [(opId: String, writes: [Command])] = []
    private var outcomeOverride: [String: WriteOutcome] = [:]

    public init(state: RuntimeState, device: SimDevice, tuning: Tuning = Tuning()) {
        self.state = state
        self.device = device
        self.tuning = tuning
        self.epoch = state.epoch
        self.installationId = state.installationId
        self.now = state.lastAt
    }

    public var hasHeldOperation: Bool { !heldIssue.isEmpty || !heldWrites.isEmpty }

    public func dispatch(_ kind: EventKind, at: Int? = nil) {
        if let at { now = at }
        queue.append(Event(kind, at: now, epoch: epoch, installationId: installationId))
        drain()
    }

    /// Feed an event exactly as given (used for foreign-installation / stale-epoch inputs).
    public func dispatchRaw(_ event: Event) {
        now = event.at
        queue.append(event)
        drain()
    }

    public func release(_ outcome: WriteOutcome) {
        if !heldWrites.isEmpty {
            let held = heldWrites.removeFirst()
            perform(held.opId, held.writes, outcome)
        } else if !heldIssue.isEmpty {
            let op = heldIssue.removeFirst()
            outcomeOverride[op] = outcome
            enqueue(.operationIssued(opId: op))
        }
        drain()
    }

    private func enqueue(_ kind: EventKind) {
        queue.append(Event(kind, at: now, epoch: epoch, installationId: installationId))
    }

    private func drain() {
        while !queue.isEmpty {
            let event = queue.removeFirst()
            let before = state
            let (next, cmds) = reduce(state, event, tuning: tuning)
            state = next
            observer?(before, event, next, cmds)
            if isLifecycle(event) {
                epoch = state.epoch
                installationId = state.installationId
            }
            commands += cmds
            labels.append(state.label)
            trace.append(event.canonical + " | " + cmds.map(\.canonical).joined(separator: "; ") + " | " + state.canonical)
            execute(cmds)
        }
    }

    private func isLifecycle(_ e: Event) -> Bool {
        switch e.kind {
        case .processRestarted, .clockDiscontinuity: true
        default: false
        }
    }

    private func outcome(for opId: String) -> WriteOutcome {
        if let o = outcomeOverride[opId] { return o }
        return state.journal.first { $0.opId == opId }?.type == .restore ? policy.restoreWrite : policy.dimWrite
    }

    private func execute(_ cmds: [Command]) {
        var batches: [(opId: String, writes: [Command])] = []
        for c in cmds {
            switch c {
            case .readBrightness(let sid, let purpose):
                enqueue(.brightnessObserved(sessionId: sid, purpose: purpose,
                                            policy.readFails ? nil : device.observation))
            case .persistSnapshot(let op, _, _):
                enqueue(policy.snapshotPersistFails ? .snapshotPersistFailed(opId: op) : .snapshotPersisted(opId: op))
            case .persistJournal(let op, _):
                enqueue(policy.journalPersistFails ? .journalPersistFailed(opId: op) : .journalPersisted(opId: op))
            case .issueOperation(let op):
                if outcome(for: op) == .holdBeforeIssue {
                    heldIssue.append(op)
                } else {
                    enqueue(.operationIssued(opId: op))
                }
            case .writeBrightness(let op, _), .writeAutoBrightnessMode(let op, _):
                if let i = batches.firstIndex(where: { $0.opId == op }) {
                    batches[i].writes.append(c)
                } else {
                    batches.append((op, [c]))
                }
            case .showRecoveryStatus, .recordDiagnostic, .wipeRuntimeData:
                break
            }
        }
        for b in batches { perform(b.opId, b.writes, outcome(for: b.opId)) }
    }

    private func apply(_ cmds: [Command], modeOnly: Bool = false) {
        for c in cmds {
            switch c {
            case .writeBrightness(_, let level) where !modeOnly:
                device.level = level
                writes.append("BRIGHTNESS \(level)")
            case .writeAutoBrightnessMode(_, let mode):
                device.mode = mode
                writes.append("MODE \(mode.rawValue)")
            default:
                break
            }
        }
    }

    private func perform(_ opId: String, _ cmds: [Command], _ outcome: WriteOutcome) {
        switch outcome {
        case .hold:
            heldWrites.append((opId, cmds))
        case .normal, .holdBeforeIssue:
            apply(cmds)
            enqueue(.operationVerified(opId: opId, device.observation))
        case .noEffect:
            enqueue(.operationFailedNoEffect(opId: opId, device.observation))
        case .silentNoEffect:
            enqueue(.operationVerified(opId: opId, device.observation))
        case .modeOnly:
            apply(cmds, modeOnly: true)
            enqueue(.operationVerified(opId: opId, device.observation))
        case .externalOverride:
            apply(cmds)
            device.level = policy.overrideLevel
            enqueue(.operationVerified(opId: opId, device.observation))
        case .indeterminate:
            apply(cmds)
            enqueue(.operationIndeterminate(opId: opId))
        case .lost:
            apply(cmds)
        }
    }
}
