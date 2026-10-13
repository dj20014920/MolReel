package app.reeldim.core

import org.json.JSONArray
import org.json.JSONObject

/** RuntimeState <-> JSON for the device-local store. org.json ships with Android; core only compiles against it. */
object StateCodec {
    const val SCHEMA = 1

    fun encode(s: RuntimeState): String = JSONObject().apply {
        put("platform", s.platform.name)
        put("installationId", s.installationId)
        put("epoch", s.epoch)
        put("settings", JSONObject().apply {
            put("enabled", s.settings.enabled)
            put("targetBrightness", s.settings.targetBrightness)
            put("iosValidityMs", s.settings.iosValidityMs)
            put("androidTemporaryManualConsent", s.settings.androidTemporaryManualConsent)
            put("revision", s.settings.revision)
        })
        put("readiness", s.readiness.name)
        putOpt("readinessReason", s.readinessReason)
        putOpt("instagramForeground", s.instagramForeground)
        putOpt("foregroundObservedAt", s.foregroundObservedAt)
        s.iosCandidate?.let { c ->
            put("iosCandidate", JSONObject().put("candidateId", c.candidateId).put("observedAt", c.observedAt)
                .put("epoch", c.epoch).put("installationId", c.installationId))
        }
        put("androidCandidates", JSONArray(s.androidCandidates.map {
            JSONObject().put("key", it.key).put("generation", it.generation).put("observedAt", it.observedAt)
        }))
        s.session?.let { put("session", session(it)) }
        put("journal", JSONArray(s.journal.map(::entry)))
        put("seq", s.seq)
        put("lastAt", s.lastAt)
    }.toString()

    fun decode(text: String): RuntimeState {
        val o = JSONObject(text)
        val st = o.getJSONObject("settings")
        val candidates = o.getJSONArray("androidCandidates")
        val journal = o.getJSONArray("journal")
        return RuntimeState(
            platform = Platform.valueOf(o.getString("platform")),
            installationId = o.getString("installationId"),
            epoch = o.getString("epoch"),
            settings = Settings(
                enabled = st.getBoolean("enabled"),
                targetBrightness = st.getDouble("targetBrightness"),
                iosValidityMs = st.getInt("iosValidityMs"),
                androidTemporaryManualConsent = st.getBoolean("androidTemporaryManualConsent"),
                revision = st.getInt("revision"),
            ),
            readiness = Readiness.valueOf(o.getString("readiness")),
            readinessReason = o.optStringOrNull("readinessReason"),
            instagramForeground = if (o.has("instagramForeground")) o.getBoolean("instagramForeground") else null,
            foregroundObservedAt = if (o.has("foregroundObservedAt")) o.getLong("foregroundObservedAt") else null,
            iosCandidate = o.optJSONObject("iosCandidate")?.let {
                IosCandidate(it.getString("candidateId"), it.getLong("observedAt"), it.getString("epoch"), it.getString("installationId"))
            },
            androidCandidates = (0 until candidates.length()).map { candidates.getJSONObject(it) }.map {
                AndroidCandidate(it.getString("key"), it.getInt("generation"), it.getLong("observedAt"))
            },
            session = o.optJSONObject("session")?.let(::session),
            journal = (0 until journal.length()).map { entry(journal.getJSONObject(it)) },
            seq = o.getInt("seq"),
            lastAt = o.getLong("lastAt"),
        )
    }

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
}
