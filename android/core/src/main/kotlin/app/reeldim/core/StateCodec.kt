package app.reeldim.core

import org.json.JSONArray
import org.json.JSONObject

/** RuntimeState <-> JSON for the device-local store. org.json ships with Android; core only compiles against it. */
object StateCodec {
    const val SCHEMA = 3
    private val SUPPORTED_SCHEMAS = setOf(1, 2, SCHEMA)

    fun encode(s: RuntimeState): String = JSONObject().apply {
        put("platform", s.platform.name)
        put("installationId", s.installationId)
        put("epoch", s.epoch)
        put("settings", JSONObject().apply {
            put("enabled", s.settings.enabled)
            put("targetBrightness", s.settings.targetBrightness)
            put("iosValidityMs", s.settings.iosValidityMs)
            put("androidTemporaryManualConsent", s.settings.androidTemporaryManualConsent)
            put("bannerVisibleMs", s.settings.bannerVisibleMs)
            put("targets", JSONArray(s.settings.targets.map(::target)))
            put("revision", s.settings.revision)
        })
        put("readiness", s.readiness.name)
        putOpt("readinessReason", s.readinessReason)
        putOpt("foregroundTarget", s.foregroundTarget)
        putOpt("foregroundObservedAt", s.foregroundObservedAt)
        s.iosCandidate?.let { c ->
            put("iosCandidate", JSONObject().put("candidateId", c.candidateId).put("observedAt", c.observedAt)
                .put("epoch", c.epoch).put("installationId", c.installationId))
        }
        putOpt("pendingEntryTarget", s.pendingEntryTarget)
        putOpt("entryHoldTarget", s.entryHoldTarget)
        put("notificationDimSuppressed", s.notificationDimSuppressed)
        put("notificationWindows", JSONArray(s.notificationWindows.map(::notificationWindow)))
        put("notificationCandidates", JSONArray(s.notificationCandidates.map {
            JSONObject().put("targetId", it.targetId).put("key", it.key)
                .put("generation", it.generation).put("observedAt", it.observedAt)
        }))
        s.session?.let { put("session", session(it)) }
        put("journal", JSONArray(s.journal.map(::entry)))
        put("seq", s.seq)
        put("lastAt", s.lastAt)
    }.toString()

    /** `schema` comes from the store row; v1/v2 migration must never be inferred for v3 snapshots. */
    fun decode(text: String, schema: Int = SCHEMA): RuntimeState {
        require(accepts(schema)) { "unknown runtime schema $schema" }
        val o = JSONObject(text)
        val st = o.getJSONObject("settings")
        val targetBrightness = st.getDouble("targetBrightness")
        val iosValidityMs = st.getDouble("iosValidityMs")
        val bannerVisibleMs = if (st.has("bannerVisibleMs")) st.getDouble("bannerVisibleMs") else 3_000.0
        val settingsRevision = st.getInt("revision")
        val targets = st.optJSONArray("targets")?.let { a -> (0 until a.length()).map { target(a.getJSONObject(it)) } }
            ?: listOf(INSTAGRAM_TARGET)
        if (SettingsValidation.problems(
                SettingsPatch(
                    targetBrightness = targetBrightness, iosValidityMs = iosValidityMs,
                    bannerVisibleMs = bannerVisibleMs, targets = targets,
                ),
            ).isNotEmpty() || settingsRevision < 1
        ) {
            throw IllegalArgumentException("invalid persisted settings")
        }
        val candidates = o.optJSONArray("notificationCandidates")?.let { a ->
            (0 until a.length()).map { notificationCandidate(a.getJSONObject(it)) }
        } ?: o.optJSONArray("androidCandidates")?.let { a ->
            (0 until a.length()).map {
                val c = a.getJSONObject(it)
                NotificationCandidate(INSTAGRAM_TARGET_ID, c.getString("key"), c.getInt("generation"), c.getLong("observedAt"))
            }
        } ?: emptyList()
        val journalJson = o.getJSONArray("journal")
        val journal = (0 until journalJson.length()).map { entry(journalJson.getJSONObject(it)) }
        val decodedSession = o.optJSONObject("session")?.let(::session)
        var windows = o.optJSONArray("notificationWindows")?.let { a ->
            (0 until a.length()).map { notificationWindow(a.getJSONObject(it)) }
        } ?: emptyList()
        var migratedSession = decodedSession
        if (schema < SCHEMA && windows.isEmpty() && decodedSession != null && decodedSession.startedBy == SessionTrigger.NOTIFICATION &&
            decodedSession.state != SessionState.RESTORING && decodedSession.state != SessionState.RECOVERY_REQUIRED &&
            decodedSession.state != SessionState.BYPASSED
        ) {
            val id = "legacy:${decodedSession.sessionId}"
            val dimOp = journal.lastOrNull { it.sessionId == decodedSession.sessionId && it.type == OpType.DIM }?.opId
            windows = listOf(
                NotificationWindow(
                    windowId = id,
                    targetId = decodedSession.targetId,
                    deadlineAt = decodedSession.restoreDeadline ?: (o.optLong("lastAt") + bannerVisibleMs.toLong()),
                    key = decodedSession.notificationKey,
                    operationId = dimOp,
                    legacySessionId = decodedSession.sessionId,
                ),
            )
            migratedSession = decodedSession.copy(notificationWindowId = id)
        }
        val foregroundTarget = when {
            o.has("foregroundTarget") -> o.optStringOrNull("foregroundTarget")
            o.has("instagramForeground") && !o.isNull("instagramForeground") ->
                if (o.getBoolean("instagramForeground")) INSTAGRAM_TARGET_ID else NO_TARGET
            else -> null
        }
        val savedEntryHold = o.optStringOrNull("entryHoldTarget")
            ?: migratedSession?.takeIf { schema < SCHEMA &&
                it.state != SessionState.RESTORING && it.state != SessionState.RECOVERY_REQUIRED &&
                    (it.startedBy == SessionTrigger.ENTRY ||
                        (it.startedBy == SessionTrigger.LEGACY_CLICK && foregroundTarget == it.targetId))
            }?.targetId
        if (windows.size > MAX_NOTIFICATION_WINDOWS + SettingsValidation.MAX_TARGETS ||
            windows.map { it.windowId }.toSet().size != windows.size ||
            windows.any { it.windowId.isBlank() || it.targetId.isBlank() || it.deadlineAt < 0L }
        ) throw IllegalArgumentException("invalid persisted notification windows")
        return RuntimeState(
            platform = Platform.valueOf(o.getString("platform")),
            installationId = o.getString("installationId"),
            epoch = o.getString("epoch"),
            settings = Settings(
                enabled = st.getBoolean("enabled"),
                targetBrightness = targetBrightness,
                iosValidityMs = iosValidityMs.toInt(),
                androidTemporaryManualConsent = st.getBoolean("androidTemporaryManualConsent"),
                bannerVisibleMs = bannerVisibleMs.toInt(),
                targets = targets.sortedBy { it.id },
                revision = settingsRevision,
            ),
            readiness = Readiness.valueOf(o.getString("readiness")),
            readinessReason = o.optStringOrNull("readinessReason"),
            foregroundTarget = foregroundTarget,
            foregroundObservedAt = if (o.has("foregroundObservedAt")) o.getLong("foregroundObservedAt") else null,
            iosCandidate = o.optJSONObject("iosCandidate")?.let {
                IosCandidate(it.getString("candidateId"), it.getLong("observedAt"), it.getString("epoch"), it.getString("installationId"))
            },
            notificationCandidates = candidates,
            pendingEntryTarget = o.optStringOrNull("pendingEntryTarget"),
            entryHoldTarget = savedEntryHold,
            notificationDimSuppressed = o.optBoolean("notificationDimSuppressed", false),
            notificationWindows = windows,
            session = migratedSession,
            journal = journal,
            seq = o.getInt("seq"),
            lastAt = o.getLong("lastAt"),
        )
    }

    private fun target(t: Target) = JSONObject().put("id", t.id).put("label", t.label)
        .put("entry", t.entry).put("notification", t.notification).put("verifiedWording", t.verifiedWording)

    private fun target(o: JSONObject) = Target(
        id = o.getString("id"),
        label = o.optString("label", o.getString("id")),
        entry = o.optBoolean("entry", false),
        notification = o.optBoolean("notification", false),
        verifiedWording = o.optBoolean("verifiedWording", false),
    )

    private fun notificationCandidate(o: JSONObject) = NotificationCandidate(
        targetId = o.optString("targetId", INSTAGRAM_TARGET_ID),
        key = o.getString("key"),
        generation = o.getInt("generation"),
        observedAt = o.getLong("observedAt"),
    )

    private fun reading(r: BrightnessReading) = JSONObject().put("level", r.level).putOpt("mode", r.mode?.name)

    private fun reading(o: JSONObject?) = o?.let { BrightnessReading(it.getInt("level"), it.optStringOrNull("mode")?.let(BrightnessMode::valueOf)) }

    private fun patch(p: Patch) = JSONObject().putOpt("level", p.level).putOpt("mode", p.mode?.name)

    private fun patch(o: JSONObject) =
        Patch(if (o.has("level")) o.getInt("level") else null, o.optStringOrNull("mode")?.let(BrightnessMode::valueOf))

    private fun session(s: Session) = JSONObject().apply {
        put("sessionId", s.sessionId)
        put("state", s.state.name)
        put("configRevision", s.configRevision)
        put("targetLevel", s.targetLevel)
        put("startedAt", s.startedAt)
        put("trigger", s.trigger)
        s.baseline?.let { put("baseline", reading(it)) }
        put("applied", patch(s.applied))
        put("ownLevel", s.own.level)
        put("ownMode", s.own.mode)
        putOpt("stage", s.stage?.name)
        putOpt("opId", s.opId)
        putOpt("waitingDeadline", s.waitingDeadline)
        put("cleanupRequested", s.cleanupRequested)
        put("resetRequested", s.resetRequested)
        put("targetId", s.targetId)
        put("startedBy", s.startedBy.name)
        putOpt("notificationKey", s.notificationKey)
        putOpt("restoreDeadline", s.restoreDeadline)
        putOpt("notificationWindowId", s.notificationWindowId)
    }

    private fun session(o: JSONObject) = Session(
        sessionId = o.getString("sessionId"),
        state = SessionState.valueOf(o.getString("state")),
        configRevision = o.getInt("configRevision"),
        targetLevel = o.getInt("targetLevel"),
        startedAt = o.getLong("startedAt"),
        trigger = o.getString("trigger"),
        baseline = reading(o.optJSONObject("baseline")),
        applied = patch(o.getJSONObject("applied")),
        own = Ownership(o.getBoolean("ownLevel"), o.getBoolean("ownMode")),
        stage = o.optStringOrNull("stage")?.let(Stage::valueOf),
        opId = o.optStringOrNull("opId"),
        waitingDeadline = if (o.has("waitingDeadline")) o.getLong("waitingDeadline") else null,
        cleanupRequested = o.getBoolean("cleanupRequested"),
        resetRequested = o.getBoolean("resetRequested"),
        targetId = o.optString("targetId", INSTAGRAM_TARGET_ID),
        startedBy = o.optStringOrNull("startedBy")?.let(SessionTrigger::valueOf) ?: SessionTrigger.LEGACY_CLICK,
        notificationKey = o.optStringOrNull("notificationKey"),
        restoreDeadline = if (o.has("restoreDeadline")) o.getLong("restoreDeadline") else null,
        notificationWindowId = o.optStringOrNull("notificationWindowId"),
    )

    private fun notificationWindow(w: NotificationWindow) = JSONObject().apply {
        put("windowId", w.windowId)
        put("targetId", w.targetId)
        put("deadlineAt", w.deadlineAt)
        putOpt("key", w.key)
        putOpt("generation", w.generation)
        putOpt("operationId", w.operationId)
        putOpt("legacySessionId", w.legacySessionId)
        put("overflow", w.overflow)
    }

    private fun notificationWindow(o: JSONObject) = NotificationWindow(
        windowId = o.getString("windowId"),
        targetId = o.getString("targetId"),
        deadlineAt = o.getLong("deadlineAt"),
        key = o.optStringOrNull("key"),
        generation = if (o.has("generation") && !o.isNull("generation")) o.getInt("generation") else null,
        operationId = o.optStringOrNull("operationId"),
        legacySessionId = o.optStringOrNull("legacySessionId"),
        overflow = o.optBoolean("overflow", false),
    )

    private fun entry(e: JournalEntry) = JSONObject().apply {
        put("opId", e.opId)
        put("sessionId", e.sessionId)
        put("configRevision", e.configRevision)
        put("type", e.type.name)
        e.preimage?.let { put("preimage", reading(it)) }
        put("patch", patch(e.patch))
        put("phase", e.phase.name)
        putOpt("issuedAt", e.issuedAt)
        e.observed?.let { put("observed", reading(it)) }
        put("manual", e.manual)
    }

    private fun entry(o: JSONObject) = JournalEntry(
        opId = o.getString("opId"),
        sessionId = o.getString("sessionId"),
        configRevision = o.getInt("configRevision"),
        type = OpType.valueOf(o.getString("type")),
        preimage = reading(o.optJSONObject("preimage")),
        patch = patch(o.getJSONObject("patch")),
        phase = OpPhase.valueOf(o.getString("phase")),
        issuedAt = if (o.has("issuedAt")) o.getLong("issuedAt") else null,
        observed = reading(o.optJSONObject("observed")),
        manual = o.getBoolean("manual"),
    )

    private fun JSONObject.optStringOrNull(key: String): String? = if (has(key) && !isNull(key)) getString(key) else null

    /** Schema versions this build can decode. Unknown schemas must fail closed (TC-SYS-006). */
    fun accepts(schema: Int): Boolean = schema in SUPPORTED_SCHEMAS
}
