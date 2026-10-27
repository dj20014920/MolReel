package app.reeldim.core

/** SplitMix64 — bit-for-bit twin of ios ReelDimSim/Fuzz.swift. */
class SplitMix64(seed: Long) {
    private var state = seed

    fun next(): Long {
        state += 0x9E3779B97F4A7C15uL.toLong()
        var z = state
        z = (z xor (z ushr 30)) * 0xBF58476D1CE4E5B9uL.toLong()
        z = (z xor (z ushr 27)) * 0x94D049BB133111EBuL.toLong()
        return z xor (z ushr 31)
    }

    fun int(n: Int): Int = java.lang.Long.remainderUnsigned(next(), n.toLong()).toInt()

    fun <T> pick(xs: List<T>): T = xs[int(xs.size)]
}

const val FNV_OFFSET = -0x340d631b7bdddcdbL // 0xCBF29CE484222325

fun fnv1a64(s: String, seed: Long = FNV_OFFSET): Long {
    var h = seed
    for (b in s.toByteArray(Charsets.UTF_8)) {
        h = h xor (b.toLong() and 0xFF)
        h *= 0x100000001B3L
    }
    return h
}

fun hex(v: Long): String = java.lang.Long.toHexString(v).padStart(16, '0')

class FuzzOutcome(val digest: Long, val steps: Int, val violations: List<String>, val transitions: List<String>)

/**
 * Generates one random history and checks INV-01…INV-12 after every reducer step.
 * `notificationsOnly` drops every entry/click trigger so that INV-01 can demand zero writes.
 */
fun fuzzHistory(seed: Long, steps: Int = 60, notificationsOnly: Boolean = false): FuzzOutcome {
    val rng = SplitMix64(seed)
    val platform = if (seed % 2 == 0L) Platform.IOS else Platform.ANDROID
    val consent = rng.int(2) == 0
    val genericTargets = listOf(
        Target("app.fuzz.a", entry = true, notification = true),
        Target("app.fuzz.b", entry = true, notification = true),
    )
    val state = RuntimeState(platform, "device-A", "boot-1").copy(
        readiness = Readiness.READY, readinessReason = null,
        settings = Settings(androidTemporaryManualConsent = consent, targets = (listOf(INSTAGRAM_TARGET) + genericTargets).sortedBy { it.id }),
    )
    val levels = if (platform == Platform.IOS) listOf(1000, 1500, 1600, 6000, 10000) else listOf(20, 38, 39, 153, 255)
    val level = rng.pick(levels)
    val device = SimDevice(level, if (platform == Platform.IOS) null else rng.pick(listOf(BrightnessMode.AUTO, BrightnessMode.MANUAL)))
    val h = Harness(state, device)
    val monitor = InvariantMonitor()
    val transitions = mutableListOf<String>()
    h.observer = { before, event, after, cmds ->
        monitor.check(before, event, after, cmds)
        transitions += "${before.label}>${after.label}"
    }

    val outcomes = listOf(
        WriteOutcome.NORMAL, WriteOutcome.NORMAL, WriteOutcome.NORMAL, WriteOutcome.NO_EFFECT,
        WriteOutcome.SILENT_NO_EFFECT, WriteOutcome.MODE_ONLY, WriteOutcome.EXTERNAL_OVERRIDE,
        WriteOutcome.INDETERMINATE, WriteOutcome.LOST, WriteOutcome.HOLD, WriteOutcome.HOLD_BEFORE_ISSUE,
    )
    var t = 0L
    var epochN = 1
    repeat(steps) {
        t += rng.pick(listOf<Long>(0, 1, 250, 500, 500, 2_000, 2_000, 10_000, 10_001, 44_999, 45_000, 45_001, 60_000))
        when (rng.int(24)) {
            0, 1, 2 -> if (platform == Platform.IOS) {
                if (!notificationsOnly && rng.int(3) == 0) {
                    h.dispatch(EventKind.TargetNotificationObserved(rng.pick(genericTargets).id), t)
                } else h.dispatch(EventKind.ReelCandidateObserved, t)
            } else {
                if (!notificationsOnly && rng.int(4) == 0) {
                    val target = rng.pick(genericTargets)
                    val key = rng.int(4)
                    val generation = rng.pick(listOf(0, 1, -17))
                    h.dispatch(EventKind.NotificationUpdated(
                        NotificationInfo(target.id, true, "g$key", generation, Classification.NOT_REQUIRED, false, target.id),
                    ), t)
                } else {
                    val key = rng.int(3)
                    val pkg = if (rng.int(8) == 0) "com.example.other" else INSTAGRAM_PACKAGE
                    val generation = rng.pick(listOf(0, 0, 1))
                    val cls = rng.pick(
                        listOf(
                            Classification.REEL_SHARE, Classification.REEL_SHARE, Classification.NON_REEL,
                            Classification.UNKNOWN, Classification.GROUP_AMBIGUOUS,
                        ),
                    )
                    val summary = rng.int(6) == 0
                    h.dispatch(EventKind.NotificationUpdated(NotificationInfo(pkg, true, "k$key", generation, cls, summary)), t)
                }
            }
            3, 4, 5 -> if (notificationsOnly) {
                h.dispatch(EventKind.TimeAdvanced, t)
            } else if (platform == Platform.ANDROID && h.state.session?.state != SessionState.WAITING_ENTRY && rng.int(2) == 0) {
                if (h.state.notificationWindows.any { it.key != null } && rng.int(2) == 0) {
                    val w = rng.pick(h.state.notificationWindows.filter { it.key != null })
                    val generation = if (rng.int(4) == 0) w.generation!! + 1 else w.generation!!
                    h.dispatch(EventKind.NotificationRemoved(
                        w.key!!, generation,
                        rng.pick(listOf(RemovalReason.CLICK, RemovalReason.CANCEL, RemovalReason.CANCEL_ALL, RemovalReason.APP_CANCEL)),
                        w.targetId,
                    ), t)
                } else {
                    val candidates = h.state.androidCandidates
                    var key = "k${rng.int(3)}"
                    val generation: Int
                    if (candidates.isNotEmpty() && rng.int(4) != 0) {
                        val c = rng.pick(candidates)
                        key = c.key
                        generation = c.generation
                    } else {
                        generation = rng.pick(listOf(0, 0, 1))
                    }
                    val reason = rng.pick(
                        listOf(
                            RemovalReason.CLICK, RemovalReason.CLICK, RemovalReason.CLICK,
                            RemovalReason.CANCEL, RemovalReason.CANCEL_ALL, RemovalReason.APP_CANCEL,
                        ),
                    )
                    h.dispatch(EventKind.NotificationRemoved(key, generation, reason), t)
                }
            } else {
                if (rng.int(2) == 0) h.dispatch(EventKind.TargetEntryObserved(rng.pick(genericTargets).id), t)
                else h.dispatch(EventKind.InstagramEntryObserved, t)
            }
            6, 7 -> if (notificationsOnly) {
                h.dispatch(EventKind.TimeAdvanced, t)
            } else {
                val lock = rng.int(5) == 0
                h.dispatch(
                    when {
                        lock -> EventKind.ScreenLockObserved
                        rng.int(3) == 0 -> EventKind.TargetExitObserved(rng.pick(genericTargets).id)
                        platform == Platform.IOS -> EventKind.InstagramExitObserved
                        else -> EventKind.OtherAppForegroundConfirmed
                    },
                    t,
                )
            }
            8 -> h.dispatch(EventKind.TimeAdvanced, t)
            9, 10 -> {
                h.device.level = rng.pick(levels)
                if (platform == Platform.ANDROID) {
                    if (rng.int(3) == 0) h.device.mode = rng.pick(listOf(BrightnessMode.AUTO, BrightnessMode.MANUAL))
                    h.dispatch(EventKind.ExternalSettingChangeObserved(BrightnessReading(h.device.level, h.device.mode)), t)
                }
            }
            11 -> h.dispatch(EventKind.SettingsChanged(SettingsPatch(enabled = rng.int(4) != 0)), t)
            12 -> {
                val patches = listOf(
                    SettingsPatch(targetBrightness = Double.NaN), SettingsPatch(targetBrightness = -0.1),
                    SettingsPatch(targetBrightness = 1.5), SettingsPatch(iosValidityMs = -1.0),
                    SettingsPatch(iosValidityMs = 1.5), SettingsPatch(targetBrightness = 0.2),
                    SettingsPatch(androidTemporaryManualConsent = true),
                )
                h.dispatch(EventKind.SettingsChanged(rng.pick(patches)), t)
            }
            13 -> {
                val r = rng.pick(
                    listOf(
                        Readiness.READY, Readiness.READY, Readiness.READY, Readiness.READY,
                        Readiness.DEGRADED, Readiness.NEEDS_SETUP,
                    ),
                )
                h.dispatch(EventKind.CapabilityChanged(r, if (r == Readiness.READY) null else "FUZZ"), t)
            }
            14 -> h.dispatch(EventKind.ProcessRestarted(when (rng.int(3)) {
                0 -> rng.pick(genericTargets).id
                1 -> NO_TARGET
                else -> null
            }), t)
            15 -> {
                epochN += 1
                h.epoch = "boot-$epochN"
                if (rng.int(2) == 0) {
                    t = rng.int(1_000).toLong()
                    h.dispatch(EventKind.ProcessRestarted(null), t)
                } else {
                    h.dispatch(EventKind.ClockDiscontinuity, t)
                }
            }
            16 -> h.dispatch(
                rng.pick(listOf(EventKind.ManualRestoreRequested, EventKind.RecoveryDismissed, EventKind.DataResetRequested)), t,
            )
            17, 18 -> if (h.hasHeldOperation) {
                h.release(rng.pick(outcomes.filter { it != WriteOutcome.HOLD && it != WriteOutcome.HOLD_BEFORE_ISSUE }))
            } else {
                h.dispatch(EventKind.TimeAdvanced, t)
            }
            19 -> {
                val op = "o${rng.int(maxOf(h.state.seq, 1)) + 1}"
                h.dispatch(
                    rng.pick(
                        listOf(
                            EventKind.OperationVerified(op, BrightnessReading(h.device.level, h.device.mode)),
                            EventKind.OperationIndeterminate(op), EventKind.OperationIssued(op),
                        ),
                    ),
                    t,
                )
            }
            20 -> h.dispatchRaw(Event(EventKind.InstagramEntryObserved, t, h.epoch, "device-B"))
            21 -> if (!notificationsOnly && h.state.notificationWindows.isNotEmpty() && rng.int(3) == 0) {
                val w = rng.pick(h.state.notificationWindows)
                h.dispatch(EventKind.NotificationWindowLeaseEnded(w.windowId), t)
            } else h.dispatch(EventKind.TimeAdvanced, t)
            22 -> if (!notificationsOnly) {
                if (platform == Platform.IOS) h.dispatch(EventKind.TargetNotificationObserved(rng.pick(genericTargets).id), t)
                else {
                    val target = rng.pick(genericTargets)
                    h.dispatch(EventKind.NotificationUpdated(NotificationInfo(
                        target.id, true, "b${rng.int(3)}", rng.pick(listOf(0, 1, -17)), Classification.NOT_REQUIRED, false, target.id,
                    )), t)
                }
            } else h.dispatch(EventKind.TimeAdvanced, t)
            else -> {
                h.policy.readFails = rng.int(10) == 0
                h.policy.snapshotPersistFails = rng.int(10) == 0
                h.policy.journalPersistFails = rng.int(10) == 0
                h.policy.dimWrite = rng.pick(outcomes)
                h.policy.restoreWrite = rng.pick(outcomes)
                h.policy.overrideLevel = rng.pick(levels)
            }
        }
    }
    val violations = monitor.violations.toMutableList()
    if (notificationsOnly && h.writes.isNotEmpty()) violations += "INV-01 writes without entry: ${h.writes}"
    return FuzzOutcome(fnv1a64(h.trace.joinToString("\n")), h.trace.size, violations.map { "seed $seed: $it" }, transitions)
}

class InvariantMonitor {
    val violations = mutableListOf<String>()
    private val baselines = mutableMapOf<String, BrightnessReading>()
    private val usedTriggers = mutableSetOf<String>()

    fun check(before: RuntimeState, event: Event, after: RuntimeState, cmds: List<Command>) {
        fun fail(s: String) {
            violations += "$s @ ${event.canonical}"
        }
        val writes = cmds.filter { it.isOsWrite }
        val lifecycle = event.kind is EventKind.ProcessRestarted || event.kind is EventKind.ClockDiscontinuity

        // INV-12: foreign-installation input never drives OS work.
        if (event.installationId != before.installationId && !lifecycle && cmds.any { it !is Command.RecordDiagnostic }) {
            fail("INV-12 foreign event produced commands")
        }
        // INV-10: elapsed time alone never restores or re-dims.
        val notificationDeadlineExpired = before.notificationWindows.any {
            event.at > it.deadlineAt || (it.overflow && event.at >= it.deadlineAt)
        }
        val sessionDeadlineExpired = before.session?.let { session ->
            (session.state == SessionState.WAITING_ENTRY && session.waitingDeadline?.let { event.at > it } == true) ||
                (session.stage == Stage.ISSUED && session.opId?.let { id ->
                    before.journal.firstOrNull { it.opId == id }?.issuedAt?.let {
                        event.at - it > Tuning().operationResultTimeoutMs
                    }
                } == true)
        } == true
        val timeDrivenSessionTransition = notificationDeadlineExpired || sessionDeadlineExpired
        if (event.kind is EventKind.TimeAdvanced && !notificationDeadlineExpired &&
            (writes.isNotEmpty() || cmds.any { it is Command.ReadBrightness && it.purpose == ReadPurpose.RESTORE })
        ) {
            fail("INV-10 time-only event caused OS work")
        }
        // INV-03: one session (by construction) and at most one unresolved operation.
        if (after.journal.count { it.phase.isOpen } > 1) fail("INV-03 more than one open operation")

        for (w in writes) {
            if (w !is Command.WriteBrightness) continue
            val op = after.journal.firstOrNull { it.opId == w.opId } ?: continue
            if (op.type == OpType.DIM) {
                // INV-02: never request more than observed right before dimming.
                op.preimage?.let { if (w.level > it.level) fail("INV-02 dim level ${w.level} > observed ${it.level}") }
                // INV-07: new dimming only while ON and READY.
                if (!(after.settings.enabled && after.readiness == Readiness.READY)) fail("INV-07 dim write while not enabled")
            } else if (!op.manual && before.session != null && !before.session.own.level) {
                // INV-09: released brightness ownership is never written back automatically.
                fail("INV-09 restore wrote a released field")
            }
        }
        if (cmds.any { it is Command.ReadBrightness && it.purpose == ReadPurpose.DIM } &&
            !(after.settings.enabled && after.readiness == Readiness.READY)
        ) {
            fail("INV-07 dim started while not effectively enabled")
        }

        val s = after.session
        if (s != null) {
            // INV-04: baseline is immutable for the life of a session.
            s.baseline?.let { b ->
                val old = baselines[s.sessionId]
                if (old != null && old != b) fail("INV-04 baseline changed")
                baselines[s.sessionId] = b
            }
            // INV-05: BYPASSED never owns an operation.
            if (s.state == SessionState.BYPASSED && after.journal.any { it.sessionId == s.sessionId }) {
                fail("INV-05 bypassed session has operations")
            }
            // INV-06: one candidate starts at most one session.
            if (before.session?.sessionId != s.sessionId) {
                if (s.trigger in usedTriggers && s.trigger.startsWith("c")) fail("INV-06 candidate reused")
                usedTriggers += s.trigger
            }
        }

        // INV-08 / INV-11: results for operations.
        val opId = when (val k = event.kind) {
            is EventKind.OperationVerified -> k.opId
            is EventKind.OperationFailedNoEffect -> k.opId
            is EventKind.OperationIndeterminate -> k.opId
            else -> null
        }
        val op = opId?.let { id -> before.journal.firstOrNull { it.opId == id } }
        if (op != null) {
            if (before.session != null && op.sessionId != before.session.sessionId && !timeDrivenSessionTransition &&
                before.session != after.session) {
                fail("INV-08 foreign result changed the live session")
            }
            val closed = after.journal.firstOrNull { it.opId == op.opId }
            if (op.type == OpType.RESTORE && before.session != null && op.sessionId == before.session.sessionId &&
                !timeDrivenSessionTransition && after.session == null &&
                closed != null && closed.phase != OpPhase.COMMITTED
            ) {
                fail("INV-11 session closed without a confirmed restore (${closed.phase.name}); " +
                    "timeDriven=$timeDrivenSessionTransition before={${before.canonical}} after={${after.canonical}}")
            }
        }
    }
}
