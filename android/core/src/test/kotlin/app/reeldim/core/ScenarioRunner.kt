package app.reeldim.core

import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Runs every JSON file in contracts/scenarios (format: contracts/scenario_format.md). Twin of ios ReelDimSim/Scenario.swift. */
data class ScenarioResult(val id: String, val cases: List<String>, val failures: List<String>, val trace: List<String>) {
    val passed get() = failures.isEmpty()
}

object ScenarioRunner {
    private const val DEFAULT_INSTALLATION = "device-A"
    private const val DEFAULT_EPOCH = "boot-1"

    fun loadAll(dir: File): List<JSONObject> =
        dir.listFiles { f -> f.extension == "json" }!!.sortedBy { it.name }.flatMap { f ->
            val list = JSONObject(f.readText()).getJSONArray("scenarios")
            (0 until list.length()).map { list.getJSONObject(it) }
        }

    fun run(spec: JSONObject): ScenarioResult {
        val id = spec.getString("id")
        val platform = Platform.valueOf(spec.getString("platform"))
        val initial = spec.optJSONObject("initial") ?: JSONObject()
        val readiness = Readiness.valueOf(initial.optString("readiness", "READY"))
        var state = RuntimeState(platform, DEFAULT_INSTALLATION, DEFAULT_EPOCH).copy(
            readiness = readiness, readinessReason = if (readiness == Readiness.READY) null else "SCENARIO",
        )
        initial.optJSONObject("settings")?.let { s ->
            var settings = state.settings
            if (s.has("enabled")) settings = settings.copy(enabled = s.getBoolean("enabled"))
            if (s.has("androidTemporaryManualConsent")) {
                settings = settings.copy(androidTemporaryManualConsent = s.getBoolean("androidTemporaryManualConsent"))
            }
            if (s.has("targetBrightness")) settings = settings.copy(targetBrightness = s.getDouble("targetBrightness"))
            if (s.has("bannerVisibleMs")) settings = settings.copy(bannerVisibleMs = s.getInt("bannerVisibleMs"))
            if (s.has("targets")) settings = settings.copy(targets = targets(s.getJSONArray("targets")))
            state = state.copy(settings = settings)
        }
        val dev = initial.optJSONObject("device") ?: JSONObject()
        val device = SimDevice(
            if (dev.has("level")) dev.getInt("level") else if (platform == Platform.IOS) 6000 else 153,
            optionalMode(dev.opt("mode"), platform),
        )
        initial.optJSONObject("seed")?.let { state = applySeed(state, it) }
        val h = Harness(state, device)
        val failures = mutableListOf<String>()
        val steps = spec.optJSONArray("steps") ?: JSONArray()
        for (n in 0 until steps.length()) {
            val step = steps.getJSONObject(n)
            when {
                step.has("expect") -> failures += check(h, step.getJSONObject("expect")).map { "step $n: $it" }
                step.has("device") -> {
                    val d = step.getJSONObject("device")
                    if (d.has("level")) h.device.level = d.getInt("level")
                    if (d.has("mode")) h.device.mode = optionalMode(d.opt("mode"), platform)
                }
                step.has("policy") -> applyPolicy(h, step.getJSONObject("policy"))
                step.has("release") -> h.release(WriteOutcome.of(step.getString("release")))
                step.has("event") -> dispatch(h, step)
                else -> error("$id step $n: unknown step")
            }
        }
        spec.optJSONObject("expect")?.let { failures += check(h, it).map { f -> "final: $f" } }
        val cases = spec.optJSONArray("cases")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: listOf(id)
        return ScenarioResult(id, cases, failures, h.trace.toList())
    }

    private fun dispatch(h: Harness, step: JSONObject) {
        val at = if (step.has("at")) step.getLong("at") else null
        val kind = eventKind(step.getString("event"), step, h)
        val epoch = step.optString("epoch").ifEmpty { null }
        val inst = step.optString("installationId").ifEmpty { null }
        if (kind is EventKind.ProcessRestarted || kind is EventKind.ClockDiscontinuity) {
            epoch?.let { h.epoch = it }
            inst?.let { h.installationId = it }
            h.dispatch(kind, at)
        } else if (epoch != null || inst != null) {
            h.dispatchRaw(Event(kind, at ?: h.now, epoch ?: h.epoch, inst ?: h.installationId))
        } else {
            h.dispatch(kind, at)
        }
    }

    private fun eventKind(name: String, s: JSONObject, h: Harness): EventKind {
        val platform = h.state.platform
        fun observation(): BrightnessReading =
            if (s.has("level")) BrightnessReading(s.getInt("level"), optionalMode(s.opt("mode"), platform))
            else BrightnessReading(h.device.level, h.device.mode)
        fun bool(k: String): Boolean? = if (s.has(k) && !s.isNull(k)) s.getBoolean(k) else null
        return when (name) {
            "REEL_CANDIDATE_OBSERVED" -> EventKind.ReelCandidateObserved
            "NOTIFICATION_UPDATED" -> {
                val pkg = s.optString("packageName", INSTAGRAM_TARGET_ID)
                EventKind.NotificationUpdated(
                    NotificationInfo(
                        packageName = pkg,
                        personalProfile = s.optBoolean("personalProfile", true),
                        key = s.getString("key"), generation = s.optInt("generation", 1),
                        classification = Classification.valueOf(s.optString("classification", "REEL_SHARE")),
                        isGroupSummary = s.optBoolean("isGroupSummary", false),
                        targetId = s.optString("targetId", pkg),
                    ),
                )
            }
            "NOTIFICATION_REMOVED" -> EventKind.NotificationRemoved(
                s.getString("key"), s.optInt("generation", 1), RemovalReason.valueOf(s.getString("reason")),
                s.optString("targetId", ""),
            )
            // v1 aliases
            "INSTAGRAM_ENTRY_OBSERVED" -> EventKind.TargetEntryObserved(INSTAGRAM_TARGET_ID)
            "INSTAGRAM_EXIT_OBSERVED" -> EventKind.TargetExitObserved(INSTAGRAM_TARGET_ID)
            "TARGET_ENTRY_OBSERVED" -> EventKind.TargetEntryObserved(s.optString("targetId", s.optString("packageName", INSTAGRAM_TARGET_ID)))
            "TARGET_EXIT_OBSERVED" -> EventKind.TargetExitObserved(s.optString("targetId", s.optString("packageName", INSTAGRAM_TARGET_ID)))
            "TARGET_NOTIFICATION_OBSERVED" -> EventKind.TargetNotificationObserved(s.optString("targetId", s.optString("packageName", INSTAGRAM_TARGET_ID)))
            "NOTIFICATION_WINDOW_ENDED" -> EventKind.NotificationWindowEnded(s.getString("session"))
            "NOTIFICATION_WINDOW_LEASE_ENDED" -> EventKind.NotificationWindowLeaseEnded(s.getString("window"))
            "OTHER_APP_FOREGROUND_CONFIRMED" -> EventKind.OtherAppForegroundConfirmed
            "SCREEN_LOCK_OBSERVED" -> EventKind.ScreenLockObserved
            "SETTINGS_CHANGED" -> EventKind.SettingsChanged(
                SettingsPatch(
                    enabled = bool("enabled"), targetBrightness = double(s.opt("targetBrightness")),
                    iosValidityMs = double(s.opt("iosValidityMs")),
                    androidTemporaryManualConsent = bool("androidTemporaryManualConsent"),
                    bannerVisibleMs = double(s.opt("bannerVisibleMs")),
                    targets = if (s.has("targets")) targets(s.getJSONArray("targets")) else null,
                ),
            )
            "CAPABILITY_CHANGED" -> EventKind.CapabilityChanged(
                Readiness.valueOf(s.getString("readiness")), s.optString("reason").ifEmpty { null },
            )
            "EXTERNAL_SETTING_CHANGE_OBSERVED" -> EventKind.ExternalSettingChangeObserved(observation())
            "OPERATION_VERIFIED" -> EventKind.OperationVerified(s.getString("op"), observation())
            "OPERATION_FAILED_NO_EFFECT" -> EventKind.OperationFailedNoEffect(s.getString("op"), observation())
            "OPERATION_INDETERMINATE" -> EventKind.OperationIndeterminate(s.getString("op"))
            "OPERATION_ISSUED" -> EventKind.OperationIssued(s.getString("op"))
            "PROCESS_RESTARTED" -> {
                val fg = s.opt("foregroundTarget")
                EventKind.ProcessRestarted(
                    when {
                        fg is String -> fg
                        s.has("instagramForeground") && !s.isNull("instagramForeground") ->
                            if (s.getBoolean("instagramForeground")) INSTAGRAM_TARGET_ID else NO_TARGET
                        else -> null
                    },
                )
            }
            "CLOCK_DISCONTINUITY" -> EventKind.ClockDiscontinuity
            "TIME_ADVANCED" -> EventKind.TimeAdvanced
            "MANUAL_RESTORE_REQUESTED" -> EventKind.ManualRestoreRequested
            "RECOVERY_DISMISSED" -> EventKind.RecoveryDismissed
            "DATA_RESET_REQUESTED" -> EventKind.DataResetRequested
            else -> error("unsupported scenario event $name")
        }
    }

    private fun applyPolicy(h: Harness, p: JSONObject) {
        if (p.has("readFails")) h.policy.readFails = p.getBoolean("readFails")
        if (p.has("snapshotPersistFails")) h.policy.snapshotPersistFails = p.getBoolean("snapshotPersistFails")
        if (p.has("journalPersistFails")) h.policy.journalPersistFails = p.getBoolean("journalPersistFails")
        if (p.has("dimWrite")) h.policy.dimWrite = WriteOutcome.of(p.getString("dimWrite"))
        if (p.has("restoreWrite")) h.policy.restoreWrite = WriteOutcome.of(p.getString("restoreWrite"))
        if (p.has("overrideLevel")) h.policy.overrideLevel = p.getInt("overrideLevel")
    }

    /** Seeds a session that is already DIMMED (see the Swift twin for why). */
    private fun applySeed(state: RuntimeState, seed: JSONObject): RuntimeState {
        val d = seed.getJSONObject("dimmedSession")
        val platform = state.platform
        val baseline = BrightnessReading(d.getInt("baselineLevel"), optionalMode(d.opt("baselineMode"), platform))
        val applied = Patch(
            if (d.has("appliedLevel")) d.getInt("appliedLevel") else null,
            optionalMode(d.opt("appliedMode"), platform, allowNull = true),
        )
        val targetId = d.optString("targetId", INSTAGRAM_TARGET_ID)
        val startedBy = d.optString("startedBy").ifEmpty { SessionTrigger.ENTRY.name }.let(SessionTrigger::valueOf)
        val windowId = "seed-window"
        val session = Session(
            "s1", SessionState.DIMMED, state.settings.revision, Levels.target(state.settings, platform), 0, "seed",
            baseline, applied, Ownership(applied.level != null, applied.mode != null), null, null, null,
            cleanupRequested = false, resetRequested = false,
            targetId = targetId,
            startedBy = startedBy,
            notificationKey = if (d.has("notificationKey") && !d.isNull("notificationKey")) d.getString("notificationKey") else null,
            restoreDeadline = if (d.has("restoreDeadline")) d.getLong("restoreDeadline") else null,
            notificationWindowId = if (startedBy == SessionTrigger.NOTIFICATION) windowId else null,
        )
        val entry = JournalEntry(
            "o2", "s1", state.settings.revision, OpType.DIM, baseline, applied, OpPhase.COMMITTED, 0,
            BrightnessReading(applied.level ?: baseline.level, applied.mode ?: baseline.mode), manual = false,
        )
        val foreground = when {
            d.has("foregroundTarget") && !d.isNull("foregroundTarget") -> d.getString("foregroundTarget")
            d.has("instagramForeground") && !d.isNull("instagramForeground") ->
                if (d.getBoolean("instagramForeground")) INSTAGRAM_TARGET_ID else NO_TARGET
            else -> null
        }
        val windows = if (startedBy == SessionTrigger.NOTIFICATION) listOf(
            NotificationWindow(windowId, targetId, session.restoreDeadline ?: state.settings.bannerVisibleMs.toLong(),
                key = session.notificationKey, operationId = "o2", legacySessionId = session.sessionId),
        ) else emptyList()
        val entryHold = if (startedBy == SessionTrigger.ENTRY ||
            (startedBy == SessionTrigger.LEGACY_CLICK && foreground == targetId)
        ) targetId else null
        return state.copy(
            seq = 2, session = session, journal = listOf(entry), foregroundTarget = foreground,
            entryHoldTarget = entryHold, notificationWindows = windows,
        )
    }

    private fun check(h: Harness, e: JSONObject): List<String> {
        val f = mutableListOf<String>()
        val s = h.state
        fun <T> eq(key: String, actual: T, expected: T) {
            if (actual != expected) f += "$key: expected $expected, got $actual"
        }
        fun strings(k: String) = e.getJSONArray(k).let { a -> (0 until a.length()).map { a.getString(it) } }
        if (e.has("state")) eq("state", s.label, e.getString("state"))
        if (e.has("readiness")) eq("readiness", s.readiness.name, e.getString("readiness"))
        if (e.has("enabled")) eq("enabled", s.settings.enabled, e.getBoolean("enabled"))
        if (e.has("revision")) eq("revision", s.settings.revision, e.getInt("revision"))
        if (e.has("targetBrightness")) eq("targetBrightness", s.settings.targetBrightness, e.getDouble("targetBrightness"))
        if (e.has("iosValidityMs")) eq("iosValidityMs", s.settings.iosValidityMs, e.getInt("iosValidityMs"))
        if (e.has("bannerVisibleMs")) eq("bannerVisibleMs", s.settings.bannerVisibleMs, e.getInt("bannerVisibleMs"))
        if (e.has("targets")) eq("targets", s.settings.targets.map { it.id }, strings("targets"))
        if (e.has("candidates")) eq("candidates", (if (s.iosCandidate == null) 0 else 1) + s.notificationCandidates.size, e.getInt("candidates"))
        if (e.has("candidateKeys")) eq("candidateKeys", s.notificationCandidates.map { it.key }, strings("candidateKeys"))
        if (e.has("foregroundTarget")) {
            eq("foregroundTarget", s.foregroundTarget ?: "-", if (e.isNull("foregroundTarget")) "-" else e.getString("foregroundTarget"))
        }
        if (e.has("sessionTargetId")) eq("sessionTargetId", s.session?.targetId ?: "-", e.getString("sessionTargetId"))
        if (e.has("entryHoldTarget")) eq("entryHoldTarget", s.entryHoldTarget ?: "-", e.getString("entryHoldTarget"))
        if (e.has("notificationWindowCount")) eq("notificationWindowCount", s.notificationWindows.size, e.getInt("notificationWindowCount"))
        if (e.has("notificationWindowIds")) eq("notificationWindowIds", s.notificationWindows.map { it.windowId }, strings("notificationWindowIds"))
        if (e.has("notificationDimSuppressed")) eq("notificationDimSuppressed", s.notificationDimSuppressed, e.getBoolean("notificationDimSuppressed"))
        if (e.has("baselineLevel")) {
            eq("baselineLevel", s.session?.baseline?.level ?: -1, if (e.isNull("baselineLevel")) -1 else e.getInt("baselineLevel"))
        }
        if (e.has("sessionRevision")) eq("sessionRevision", s.session?.configRevision ?: -1, e.getInt("sessionRevision"))
        if (e.has("sessionTarget")) eq("sessionTarget", s.session?.targetLevel ?: -1, e.getInt("sessionTarget"))
        if (e.has("writes")) eq("writes", h.writes.toList(), strings("writes"))
        if (e.has("writeCount")) eq("writeCount", h.writes.size, e.getInt("writeCount"))
        e.optJSONObject("device")?.let { d ->
            if (d.has("level")) eq("device.level", h.device.level, d.getInt("level"))
            if (d.has("mode")) eq("device.mode", h.device.mode?.name ?: "-", if (d.isNull("mode")) "-" else d.getString("mode"))
        }
        if (e.has("visited")) strings("visited").filter { it !in h.labels }.forEach { f += "visited: $it never reached (${h.labels})" }
        if (e.has("notVisited")) strings("notVisited").filter { it in h.labels }.forEach { f += "notVisited: $it was reached" }
        val codes = h.commands.filterIsInstance<Command.RecordDiagnostic>().map { it.code }
        if (e.has("diagnostics")) strings("diagnostics").filter { it !in codes }.forEach { f += "diagnostics: missing $it ($codes)" }
        if (e.has("noDiagnostics")) strings("noDiagnostics").filter { it in codes }.forEach { f += "noDiagnostics: $it present" }
        if (e.has("journal")) eq("journal", s.journal.map { "${it.type.name}:${it.phase.name}" }, strings("journal"))
        val canon = h.commands.map { it.canonical }
        if (e.has("commands")) strings("commands").filter { c -> canon.none { it.startsWith(c) } }.forEach { f += "commands: missing $it" }
        if (e.has("noCommands")) strings("noCommands").filter { c -> canon.any { it.startsWith(c) } }.forEach { f += "noCommands: $it present" }
        if (e.has("reads")) eq("reads", canon.count { it.startsWith("READ_BRIGHTNESS") }, e.getInt("reads"))
        if (e.has("snapshots")) eq("snapshots", canon.count { it.startsWith("PERSIST_SNAPSHOT") }, e.getInt("snapshots"))
        return f
    }

    private fun targets(a: JSONArray): List<Target> = (0 until a.length()).map { i ->
        val t = a.getJSONObject(i)
        Target(
            id = t.getString("id"),
            label = t.optString("label", t.getString("id")),
            entry = t.optBoolean("entry", false),
            notification = t.optBoolean("notification", false),
            verifiedWording = t.optBoolean("verifiedWording", false),
        )
    }.sortedBy { it.id }

    private fun double(v: Any?): Double? = when (v) {
        null, JSONObject.NULL -> null
        "NaN" -> Double.NaN
        "Inf" -> Double.POSITIVE_INFINITY
        "-Inf" -> Double.NEGATIVE_INFINITY
        is Number -> v.toDouble()
        else -> error("bad number $v")
    }

    private fun optionalMode(v: Any?, platform: Platform, allowNull: Boolean = false): BrightnessMode? = when {
        v is String -> BrightnessMode.valueOf(v)
        platform == Platform.ANDROID && !allowNull -> BrightnessMode.MANUAL
        else -> null
    }
}
