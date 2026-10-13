package app.reeldim.core

/** What the simulated OS does with an operation's writes. Mirrors ios ReelDimSim/Harness.swift. */
enum class WriteOutcome(val raw: String) {
    NORMAL("normal"), NO_EFFECT("noEffect"), SILENT_NO_EFFECT("silentNoEffect"), MODE_ONLY("modeOnly"),
    EXTERNAL_OVERRIDE("externalOverride"), INDETERMINATE("indeterminate"), LOST("lost"), HOLD("hold"),
    HOLD_BEFORE_ISSUE("holdBeforeIssue");

    companion object {
        fun of(raw: String) = entries.firstOrNull { it.raw == raw } ?: error("bad WriteOutcome '$raw'")
    }
}

class Policy {
    var readFails = false
    var snapshotPersistFails = false
    var journalPersistFails = false
    var dimWrite = WriteOutcome.NORMAL
    var restoreWrite = WriteOutcome.NORMAL
    var overrideLevel = 0
}

data class SimDevice(var level: Int, var mode: BrightnessMode?) {
    val observation get() = BrightnessReading(level, mode)
}

class Harness(initial: RuntimeState, val device: SimDevice, private val tuning: Tuning = Tuning()) {
    var state: RuntimeState = initial
        private set
    val policy = Policy()
    var now: Long = initial.lastAt
        private set
    var epoch: String = initial.epoch
    var installationId: String = initial.installationId

    val trace = mutableListOf<String>()
    val labels = mutableListOf<String>()
    val commands = mutableListOf<Command>()
    val writes = mutableListOf<String>()

    /** Called after every reducer step with (before, event, after, commands). */
    var observer: ((RuntimeState, Event, RuntimeState, List<Command>) -> Unit)? = null

    private val queue = ArrayDeque<Event>()
    private val heldIssue = ArrayDeque<String>()
    private val heldWrites = ArrayDeque<Pair<String, List<Command>>>()
    private val outcomeOverride = mutableMapOf<String, WriteOutcome>()

    val hasHeldOperation: Boolean get() = heldIssue.isNotEmpty() || heldWrites.isNotEmpty()

    fun dispatch(kind: EventKind, at: Long? = null) {
        if (at != null) now = at
        queue.addLast(Event(kind, now, epoch, installationId))
        drain()
    }

    /** Feed an event exactly as given (used for foreign-installation / stale-epoch inputs). */
    fun dispatchRaw(event: Event) {
        now = event.at
        queue.addLast(event)
        drain()
    }

    fun release(outcome: WriteOutcome) {
        if (heldWrites.isNotEmpty()) {
            val (op, cmds) = heldWrites.removeFirst()
            perform(op, cmds, outcome)
        } else if (heldIssue.isNotEmpty()) {
            val op = heldIssue.removeFirst()
            outcomeOverride[op] = outcome
            enqueue(EventKind.OperationIssued(op))
        }
        drain()
    }

    private fun enqueue(kind: EventKind) {
        queue.addLast(Event(kind, now, epoch, installationId))
    }

    private fun drain() {
        while (queue.isNotEmpty()) {
            val event = queue.removeFirst()
            val before = state
            val (next, cmds) = reduce(state, event, tuning)
            state = next
            observer?.invoke(before, event, next, cmds)
            if (event.kind is EventKind.ProcessRestarted || event.kind is EventKind.ClockDiscontinuity) {
                epoch = state.epoch
                installationId = state.installationId
            }
            commands += cmds
            labels += state.label
            trace += event.canonical + " | " + cmds.joinToString("; ") { it.canonical } + " | " + state.canonical
            execute(cmds)
        }
    }

    private fun outcomeFor(opId: String): WriteOutcome =
        outcomeOverride[opId]
            ?: if (state.journal.firstOrNull { it.opId == opId }?.type == OpType.RESTORE) policy.restoreWrite else policy.dimWrite

    private fun execute(cmds: List<Command>) {
        val batches = mutableListOf<Pair<String, MutableList<Command>>>()
        for (c in cmds) {
            when (c) {
                is Command.ReadBrightness ->
                    enqueue(EventKind.BrightnessObserved(c.sessionId, c.purpose, if (policy.readFails) null else device.observation))
                is Command.PersistSnapshot ->
                    enqueue(if (policy.snapshotPersistFails) EventKind.SnapshotPersistFailed(c.opId) else EventKind.SnapshotPersisted(c.opId))
                is Command.PersistJournal ->
                    enqueue(if (policy.journalPersistFails) EventKind.JournalPersistFailed(c.opId) else EventKind.JournalPersisted(c.opId))
                is Command.IssueOperation ->
                    if (outcomeFor(c.opId) == WriteOutcome.HOLD_BEFORE_ISSUE) heldIssue.addLast(c.opId)
                    else enqueue(EventKind.OperationIssued(c.opId))
                is Command.WriteBrightness, is Command.WriteAutoBrightnessMode -> {
                    val op = if (c is Command.WriteBrightness) c.opId else (c as Command.WriteAutoBrightnessMode).opId
                    val batch = batches.firstOrNull { it.first == op }
                    if (batch != null) batch.second += c else batches += op to mutableListOf(c)
                }
                else -> {}
            }
        }
        for ((op, writesOfOp) in batches) perform(op, writesOfOp, outcomeFor(op))
    }

    private fun apply(cmds: List<Command>, modeOnly: Boolean = false) {
        for (c in cmds) {
            if (c is Command.WriteBrightness && !modeOnly) {
                device.level = c.level
                writes += "BRIGHTNESS ${c.level}"
            } else if (c is Command.WriteAutoBrightnessMode) {
                device.mode = c.mode
                writes += "MODE ${c.mode.name}"
            }
        }
    }

    private fun perform(opId: String, cmds: List<Command>, outcome: WriteOutcome) {
        when (outcome) {
            WriteOutcome.HOLD -> heldWrites.addLast(opId to cmds)
            WriteOutcome.NORMAL, WriteOutcome.HOLD_BEFORE_ISSUE -> {
                apply(cmds)
                enqueue(EventKind.OperationVerified(opId, device.observation))
            }
            WriteOutcome.NO_EFFECT -> enqueue(EventKind.OperationFailedNoEffect(opId, device.observation))
            WriteOutcome.SILENT_NO_EFFECT -> enqueue(EventKind.OperationVerified(opId, device.observation))
            WriteOutcome.MODE_ONLY -> {
                apply(cmds, modeOnly = true)
                enqueue(EventKind.OperationVerified(opId, device.observation))
            }
            WriteOutcome.EXTERNAL_OVERRIDE -> {
                apply(cmds)
                device.level = policy.overrideLevel
                enqueue(EventKind.OperationVerified(opId, device.observation))
            }
            WriteOutcome.INDETERMINATE -> {
                apply(cmds)
                enqueue(EventKind.OperationIndeterminate(opId))
            }
            WriteOutcome.LOST -> apply(cmds)
        }
    }
}
