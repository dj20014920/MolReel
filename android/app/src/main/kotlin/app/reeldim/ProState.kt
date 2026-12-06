package app.reeldim

import org.json.JSONObject

enum class Place { UNKNOWN, HOME, AWAY }

/** The last thing home mode did, for the one status line on the screen. */
enum class HomeEvent { LEFT, LEFT_MUTED, LEFT_SILENT, LEFT_VIBRATE, LEFT_DND, ARRIVED, ARRIVED_RESTORED }

/**
 * What "quiet when I go out" does besides turning the media volume to 0 (which every mode does).
 * SILENT and VIBRATE are the ringer mode, DND is Do Not Disturb.
 */
enum class LeaveMode { SOUND, SILENT, VIBRATE, DND }

/** Ringer mode (-1) / Do Not Disturb filter (-1) to set; -1 leaves it alone. */
data class PhoneStep(val state: ProState, val ringer: Int = -1, val filter: Int = -1)

/** A new state and the media volume (index) to set: -1 = leave the sound alone. */
data class Step(val state: ProState, val volume: Int)

/**
 * Paid state and the Pro settings, pure so the rules are host-testable. Kept beside the app list, not in it: the store
 * answers "what did the user pay for", the list answers "what did the user switch on", and [dims] combines them.
 * Times are epoch milliseconds, volumes are AudioManager STREAM_MUSIC indexes. Same rules as the iPhone's Pro.swift.
 */
data class ProState(
    /** Lifetime purchase. */
    val owned: Boolean = false,
    /** When the free trial started; it is kept in Google Block Store too, so reinstalling cannot move it. */
    val trialStartedAt: Long? = null,
    /** Latest time ever seen. A clock set back cannot reopen an ended trial. */
    val latestSeenAt: Long = 0,
    /** The one app that keeps working without Pro. null = the first app that is switched on. */
    val freeTargetId: String? = null,
    val awayOnly: Boolean = false,
    val muteOnLeave: Boolean = false,
    val restoreOnArrive: Boolean = true,
    val place: Place = Place.UNKNOWN,
    /** Media volume from before MolReel muted it on leaving home. */
    val savedVolume: Int? = null,
    val lastEvent: HomeEvent? = null,
    val lastEventAt: Long? = null,
    val leaveMode: LeaveMode = LeaveMode.SOUND,
    /** The phone mode MolReel switched on when leaving; only that one is switched off on arriving. */
    val appliedMode: LeaveMode? = null,
    /** Ringer mode from before MolReel changed it (AudioManager.RINGER_MODE_*). */
    val savedRinger: Int? = null,
) {
    private fun clock(now: Long) = maxOf(now, latestSeenAt)

    val trialUsed: Boolean get() = trialStartedAt != null

    fun hasPro(now: Long): Boolean {
        if (owned) return true
        val start = trialStartedAt ?: return false
        return clock(now) < start + TRIAL_MS
    }

    /** Days left in a running trial, rounded up (7 on the first day, 1 on the last). null when there is none to show. */
    fun trialDaysLeft(now: Long): Int? {
        val start = trialStartedAt?.takeIf { !owned } ?: return null
        val left = start + TRIAL_MS - clock(now)
        return if (left > 0) ((left + DAY_MS - 1) / DAY_MS).toInt() else null
    }

    /** When the running trial next changes what the screen shows (a day passes or it ends); null when nothing is running. */
    fun nextTrialChange(now: Long): Long? {
        val days = trialDaysLeft(now) ?: return null
        return trialStartedAt!! + TRIAL_MS - (days - 1) * DAY_MS
    }

    /** The app that works without Pro: the chosen non-Pro-only one while it is still switched on, else the first non-Pro-only one that is. */
    fun freeTarget(on: List<String>, proOnlyIds: Set<String> = emptySet()): String? {
        val eligible = on.filterNot { it in proOnlyIds }
        return freeTargetId?.takeIf { it in eligible } ?: eligible.firstOrNull()
    }

    /** Whether Pro (or the one free slot) allows [id] at all before per-app mode checks. */
    fun allowsTarget(on: List<String>, id: String, now: Long, proOnlyIds: Set<String> = emptySet()): Boolean {
        if (id !in on) return false
        if (!hasPro(now)) return id !in proOnlyIds && id == freeTarget(on, proOnlyIds)
        return true
    }

    /** The single answer for "does this app dim?" (the master switch is checked by [DimRule.onWindow]). */
    fun dims(
        on: List<String>,
        id: String,
        now: Long,
        awayIds: Set<String> = emptySet(),
        proOnlyIds: Set<String> = awayIds,
    ): Boolean {
        if (!allowsTarget(on, id, now, proOnlyIds)) return false
        // An unknown place dims: when in doubt, cover the screen.
        return !(hasPro(now) && (awayOnly || id in awayIds) && place == Place.HOME)
    }

    /** Switched on by the user but not working because Pro is missing. */
    fun locked(on: List<String>, id: String, now: Long, proOnlyIds: Set<String> = emptySet()): Boolean =
        id in on && gated(on, id, now, proOnlyIds)

    /** Without Pro and either this is a Pro-only app or another app is the working one: this app cannot be switched on (or is waiting, if it is on). */
    fun gated(on: List<String>, id: String, now: Long, proOnlyIds: Set<String> = emptySet()): Boolean =
        !hasPro(now) && (id in proOnlyIds || freeTarget(on, proOnlyIds).let { it != null && it != id })

    /** Moves the high-water mark; returns the same object when it did not move far enough to be worth saving. */
    fun seen(now: Long): ProState = if (now > latestSeenAt + HOUR_MS) copy(latestSeenAt = now) else this

    /** Leaving home. [Step.volume] is what to set, or -1 to leave the sound alone. */
    fun leaveHome(volume: Int?, now: Long): Step {
        val s = seen(now).copy(place = Place.AWAY, lastEventAt = now)
        if (!s.hasPro(now) || !s.muteOnLeave) return Step(s.copy(lastEvent = HomeEvent.LEFT), -1)
        val muted = s.copy(lastEvent = HomeEvent.LEFT_MUTED)
        // A second "left" (it can repeat) must not replace the remembered volume with the muted one.
        if (volume != null && volume > 0) return Step(if (s.savedVolume == null) muted.copy(savedVolume = volume) else muted, 0)
        return Step(muted, if (volume == null) 0 else -1)
    }

    /** Arriving home. [Step.volume] is what to put back, or -1. Sound the user turned up outside is left as it is. */
    fun arriveHome(volume: Int?, now: Long): Step {
        val s = seen(now).copy(place = Place.HOME, lastEventAt = now, lastEvent = HomeEvent.ARRIVED)
        val saved = s.savedVolume ?: return Step(s, -1)
        val forgot = s.copy(savedVolume = null)
        if (!s.restoreOnArrive || (volume ?: 0) > 0) return Step(forgot, -1)
        return Step(forgot.copy(lastEvent = HomeEvent.ARRIVED_RESTORED), saved)
    }

    /**
     * Leaving home, after [leaveHome]: the ringer mode / Do Not Disturb to switch on, from the phone's current state.
     * A phone already quiet in that way is left alone and is not remembered, so arriving never undoes the user's own choice.
     */
    fun leavePhone(ringer: Int, filter: Int, now: Long): PhoneStep {
        if (!hasPro(now) || !muteOnLeave || leaveMode == LeaveMode.SOUND) return PhoneStep(this)
        if (leaveMode == LeaveMode.DND) {
            return if (filter != FILTER_ALL) PhoneStep(this) else PhoneStep(copy(appliedMode = LeaveMode.DND), filter = FILTER_PRIORITY)
        }
        val target = ringerOf(leaveMode)
        if (ringer == target) return PhoneStep(this)
        // A second "left" must not replace the remembered ringer mode with the one MolReel set.
        return PhoneStep(if (appliedMode == null) copy(appliedMode = leaveMode, savedRinger = ringer) else this, ringer = target)
    }

    /**
     * Arriving home: what to put back. Only if the phone is still in the state MolReel made; anything the user changed
     * while out stays. Needs no Pro, and "put it back" must be on.
     */
    fun arrivePhone(ringer: Int, filter: Int): PhoneStep {
        val applied = appliedMode ?: return PhoneStep(this)
        val forgot = copy(appliedMode = null, savedRinger = null)
        if (!restoreOnArrive) return PhoneStep(forgot)
        return if (applied == LeaveMode.DND) {
            if (filter != FILTER_ALL) PhoneStep(forgot, filter = FILTER_ALL) else PhoneStep(forgot)
        } else {
            val saved = savedRinger
            if (saved != null && ringer == ringerOf(applied)) PhoneStep(forgot, ringer = saved) else PhoneStep(forgot)
        }
    }

    /** The status line for the phone mode just switched on, or null. */
    fun leaveEvent(): HomeEvent? = when (appliedMode) {
        LeaveMode.SILENT -> HomeEvent.LEFT_SILENT
        LeaveMode.VIBRATE -> HomeEvent.LEFT_VIBRATE
        LeaveMode.DND -> HomeEvent.LEFT_DND
        else -> null
    }

    fun encode(): String = JSONObject().apply {
        put("owned", owned)
        trialStartedAt?.let { put("trialStartedAt", it) }
        put("latestSeenAt", latestSeenAt)
        freeTargetId?.let { put("freeTargetId", it) }
        put("awayOnly", awayOnly)
        put("muteOnLeave", muteOnLeave)
        put("restoreOnArrive", restoreOnArrive)
        put("place", place.name.lowercase())
        savedVolume?.let { put("savedVolume", it) }
        lastEvent?.let { put("lastEvent", it.name.lowercase()) }
        lastEventAt?.let { put("lastEventAt", it) }
        put("leaveMode", leaveMode.name.lowercase())
        appliedMode?.let { put("appliedMode", it.name.lowercase()) }
        savedRinger?.let { put("savedRinger", it) }
    }.toString()

    companion object {
        const val TRIAL_MS = 7 * 86_400_000L
        private const val DAY_MS = 86_400_000L
        private const val HOUR_MS = 3_600_000L
        // AudioManager.RINGER_MODE_SILENT / _VIBRATE and NotificationManager.INTERRUPTION_FILTER_ALL / _PRIORITY.
        private const val FILTER_ALL = 1
        private const val FILTER_PRIORITY = 2
        private fun ringerOf(mode: LeaveMode) = if (mode == LeaveMode.SILENT) 0 else 1

        /** Anything missing or unreadable falls back to the default, so an old or damaged file never locks the user out of the app. */
        fun decode(text: String?): ProState = runCatching {
            val o = JSONObject(text ?: return ProState())
            ProState(
                owned = o.optBoolean("owned", false),
                trialStartedAt = if (o.has("trialStartedAt")) o.getLong("trialStartedAt") else null,
                latestSeenAt = o.optLong("latestSeenAt", 0),
                freeTargetId = o.optString("freeTargetId").ifEmpty { null },
                awayOnly = o.optBoolean("awayOnly", false),
                muteOnLeave = o.optBoolean("muteOnLeave", false),
                restoreOnArrive = o.optBoolean("restoreOnArrive", true),
                place = enumOrNull<Place>(o.optString("place")) ?: Place.UNKNOWN,
                savedVolume = if (o.has("savedVolume")) o.getInt("savedVolume") else null,
                lastEvent = enumOrNull<HomeEvent>(o.optString("lastEvent")),
                lastEventAt = if (o.has("lastEventAt")) o.getLong("lastEventAt") else null,
                leaveMode = enumOrNull<LeaveMode>(o.optString("leaveMode")) ?: LeaveMode.SOUND,
                appliedMode = enumOrNull<LeaveMode>(o.optString("appliedMode")),
                savedRinger = if (o.has("savedRinger")) o.getInt("savedRinger") else null,
            )
        }.getOrDefault(ProState())

        private inline fun <reified E : Enum<E>> enumOrNull(name: String): E? =
            enumValues<E>().firstOrNull { it.name.equals(name, ignoreCase = true) }
    }
}
