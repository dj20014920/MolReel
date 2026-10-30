package app.reeldim.core

import kotlin.math.abs
import kotlin.math.floor

object SettingsValidation {
    const val TARGET_MIN = 0.01
    const val TARGET_MAX = 1.0
    const val IOS_VALIDITY_MAX_MS = 300_000.0
    const val BANNER_MIN_MS = 1_000.0
    const val BANNER_MAX_MS = 8_000.0
    const val MAX_TARGETS = 20

    /** Returns the list of invalid field names; empty means the patch is acceptable as a whole. */
    fun problems(p: SettingsPatch): List<String> {
        val bad = mutableListOf<String>()
        p.targetBrightness?.let { if (!(it.isFinite() && it >= TARGET_MIN && it <= TARGET_MAX)) bad += "targetBrightness" }
        p.iosValidityMs?.let {
            if (!(it.isFinite() && it == truncate(it) && it >= 0.0 && it <= IOS_VALIDITY_MAX_MS)) bad += "iosValidityMs"
        }
        p.bannerVisibleMs?.let {
            if (!(it.isFinite() && it == truncate(it) && it >= BANNER_MIN_MS && it <= BANNER_MAX_MS)) bad += "bannerVisibleMs"
        }
        p.targets?.let { targets ->
            val ids = targets.map { it.id }
            if (targets.size > MAX_TARGETS || ids.any { it.isBlank() } || ids.toSet().size != ids.size) bad += "targets"
            for (t in targets) {
                // Reels is an Instagram-only trigger; it may be combined with the generic ones.
                if (t.verifiedWording && t.id != INSTAGRAM_TARGET_ID) bad += "targets"
            }
        }
        return bad.distinct()
    }

    private fun truncate(x: Double) = if (x < 0) -floor(-x) else floor(x)
}

object Levels {
    fun target(settings: Settings, platform: Platform): Int = when (platform) {
        Platform.IOS -> floor(settings.targetBrightness * 10_000 + 0.5).toInt()
        Platform.ANDROID -> floor(settings.targetBrightness * 255 + 0.5).toInt().coerceIn(1, 255)
    }

    fun tolerance(platform: Platform): Int = if (platform == Platform.IOS) 100 else 1

    /**
     * iOS Auto-Brightness keeps moving the level after our write (iPhone 16 Pro, 2026-10-29: 15 % crept to 22 % in
     * 8 s inside Instagram; darker rooms pull it down). Up to 10 points above our dim (never past the user's own
     * level) or 5 below is that drift, not the user. A bigger move is the user's slider (TC-REC-011); when drift
     * itself goes that far, the screen is already near the user's level.
     */
    fun userChangedLevel(now: Int, applied: Int, baseline: Int?, platform: Platform): Boolean {
        val tol = tolerance(platform)
        if (platform != Platform.IOS || baseline == null || baseline <= applied) return abs(now - applied) > tol
        return now < applied - 500 || now > minOf(applied + 1_000, baseline + tol)
    }

    internal fun isValid(o: BrightnessReading, platform: Platform): Boolean = when (platform) {
        Platform.IOS -> o.level in 0..10_000 && o.mode == null
        Platform.ANDROID -> o.level in 0..255 && o.mode != null
    }
}

data class Reduction(val state: RuntimeState, val commands: List<Command>)

fun reduce(state: RuntimeState, event: Event, tuning: Tuning = Tuning()): Reduction {
    val r = Reducer(state, tuning, event.at)
    r.handle(event)
    r.pruneJournal()
    return Reduction(r.s, r.out)
}

private sealed class OpResult {
    data class Verified(val obs: BrightnessReading) : OpResult()
    data class NoEffect(val obs: BrightnessReading?) : OpResult()
    data object Indeterminate : OpResult()
}

internal class Reducer(var s: RuntimeState, private val tuning: Tuning, private val at: Long) {
    val out = mutableListOf<Command>()

    private val session: Session get() = s.session!!

    private fun setSession(f: Session.() -> Session) {
        s = s.copy(session = s.session!!.f())
    }

    private fun setOp(i: Int, f: JournalEntry.() -> JournalEntry) {
        s = s.copy(journal = s.journal.toMutableList().also { it[i] = it[i].f() })
    }

    private fun targetOf(id: String): Target? = s.target(id)

    // Entry point

    fun handle(e: Event) {
        when (val k = e.kind) {
            is EventKind.ProcessRestarted -> {
                processRestarted(e, k.foregroundTarget)
                maybeStartPendingEntry()
                maybeStartPendingNotification()
                return
            }
            is EventKind.ClockDiscontinuity -> if (e.installationId == s.installationId) return clockDiscontinuity(e)
            else -> {}
        }
        if (e.installationId != s.installationId) return diag("FOREIGN_EVENT_IGNORED")
        if (e.epoch != s.epoch) return diag("STALE_EPOCH_EVENT_IGNORED")
        s = s.copy(lastAt = maxOf(s.lastAt, e.at))
        advanceTime()

        when (val k = e.kind) {
            is EventKind.ReelCandidateObserved -> reelCandidateObserved()
            is EventKind.NotificationUpdated -> notificationUpdated(k.info)
            is EventKind.NotificationRemoved -> notificationRemoved(k.key, k.generation, k.reason, k.targetId)
            is EventKind.TargetEntryObserved -> targetEntry(k.targetId)
            is EventKind.TargetExitObserved -> targetExit(k.targetId)
            is EventKind.TargetNotificationObserved -> targetNotificationObserved(k.targetId)
            is EventKind.NotificationWindowEnded -> notificationWindowEnded(k.sessionId)
            is EventKind.NotificationWindowLeaseEnded -> notificationWindowLeaseEnded(k.windowId)
            is EventKind.OtherAppForegroundConfirmed -> exitObserved(lock = false)
            is EventKind.ScreenLockObserved -> exitObserved(lock = true)
            is EventKind.SettingsChanged -> settingsChanged(k.patch)
            is EventKind.CapabilityChanged -> capabilityChanged(k.readiness, k.reason)
            is EventKind.BrightnessObserved -> brightnessObserved(k.sessionId, k.purpose, k.observation)
            is EventKind.ExternalSettingChangeObserved -> externalChange(k.observation)
            is EventKind.SnapshotPersisted -> persisted(k.opId, snapshot = true)
            is EventKind.JournalPersisted -> persisted(k.opId, snapshot = false)
            is EventKind.SnapshotPersistFailed -> persistFailed(k.opId, snapshot = true)
            is EventKind.JournalPersistFailed -> persistFailed(k.opId, snapshot = false)
            is EventKind.OperationIssued -> operationIssued(k.opId)
            is EventKind.OperationVerified -> operationResult(k.opId, OpResult.Verified(k.observation))
            is EventKind.OperationFailedNoEffect -> operationResult(k.opId, OpResult.NoEffect(k.observation))
            is EventKind.OperationIndeterminate -> operationResult(k.opId, OpResult.Indeterminate)
            is EventKind.TimeAdvanced -> {}
            is EventKind.ManualRestoreRequested -> manualRestore(reset = false)
            is EventKind.RecoveryDismissed -> recoveryDismissed()
            is EventKind.DataResetRequested -> dataReset()
            is EventKind.ProcessRestarted, is EventKind.ClockDiscontinuity -> diag("FOREIGN_EVENT_IGNORED")
        }
        maybeStartPendingEntry()
        maybeStartPendingNotification()
    }

    // Time

    /** Deadlines are evaluated lazily from event time; there is no background timer. */
    private fun advanceTime() {
        val c = s.iosCandidate
        if (c != null && at - c.observedAt > s.settings.iosValidityMs) {
            s = s.copy(iosCandidate = null)
            diag("CANDIDATE_EXPIRED")
        }
        val expired = s.notificationWindows.filter { at > it.deadlineAt || (it.overflow && at >= it.deadlineAt) }
        if (expired.isNotEmpty()) {
            s = s.copy(notificationWindows = s.notificationWindows.filterNot { it in expired })
            diag("BANNER_HIDDEN")
            reconcileSessionHold("BANNER_HIDDEN")
        }
        val current = s.session ?: return
        val deadline = current.waitingDeadline
        if (current.state == SessionState.WAITING_ENTRY && deadline != null && at > deadline) {
            endSession("ENTRY_NOT_CONFIRMED")
            return
        }
        val opId = current.opId
        val i = opId?.let { opIndex(it) }
        val issuedAt = i?.let { s.journal[it].issuedAt }
        if (current.stage == Stage.ISSUED && i != null && issuedAt != null && at - issuedAt > tuning.operationResultTimeoutMs) {
            setOp(i) { copy(phase = OpPhase.INDETERMINATE) }
            toRecovery("OPERATION_RESULT_TIMEOUT")
        }
    }

    // Candidates

    private fun reelCandidateObserved() {
        if (s.platform != Platform.IOS) return diag("PLATFORM_EVENT_IGNORED")
        if (!s.effectiveEnabled) return diag("CANDIDATE_IGNORED_NOT_READY")
        // With Instagram's own banner trigger on, that banner session may already be running when the
        // Reels shortcut arrives. The candidate must survive it so a later tap still dims.
        val bannerSession = s.session?.startedBy == SessionTrigger.NOTIFICATION &&
            s.target(INSTAGRAM_TARGET_ID)?.notification == true
        if (s.session != null && !bannerSession) return diag("CANDIDATE_IGNORED_ACTIVE_SESSION")
        if (s.foregroundTarget == INSTAGRAM_TARGET_ID) return diag("LATE_CANDIDATE")
        val id = nextId("c")
        s = s.copy(iosCandidate = IosCandidate(id, at, s.epoch, s.installationId))
        diag("CANDIDATE_RECORDED")
    }

    private fun notificationUpdated(n: NotificationInfo) {
        if (s.platform != Platform.ANDROID) return diag("PLATFORM_EVENT_IGNORED")
        val target = targetOf(n.targetId) ?: return diag("NOTIFICATION_NOT_TARGET")
        if (target.verifiedWording) {
            legacyNotificationUpdated(n, target)
            // Reels and the banner trigger are independent; without the banner trigger Reels is all there is.
            if (!target.notification) return
        }
        if (n.packageName != target.id || n.key.isBlank()) return diag("NOTIFICATION_NOT_TARGET")
        if (!target.notification) {
            // The app is selected but its notification trigger is off: nothing to track.
            return diag("NOTIFICATION_IGNORED_NOT_CONFIGURED")
        }
        if (!s.effectiveEnabled) return diag("CANDIDATE_IGNORED_NOT_READY")
        val windowId = upsertAndroidWindow(n)
        attachOpenNotificationDimToWindows()
        diag("NOTIFICATION_WINDOW_RECORDED")
        preserveDimForNewWindow()
        if (s.notificationDimSuppressed) return diag("NOTIFICATION_DIM_SUPPRESSED")
        if (s.session == null) maybeStartPendingNotification(windowId)
        else diag("NOTIFICATION_DURING_SESSION")
    }

    /** Legacy Instagram: the notification only arms a candidate; a click plus entry dims. */
    private fun legacyNotificationUpdated(n: NotificationInfo, target: Target) {
        if (n.packageName != target.id || !n.personalProfile) return diag("NOTIFICATION_NOT_TARGET")
        s = s.copy(notificationCandidates = s.notificationCandidates.filter { it.key != n.key })
        if (n.classification != Classification.REEL_SHARE || n.isGroupSummary) {
            return diag(if (n.isGroupSummary) "NOTIFICATION_GROUP_AMBIGUOUS" else "NOTIFICATION_NOT_REEL_${n.classification.name}")
        }
        if (!s.effectiveEnabled) return diag("CANDIDATE_IGNORED_NOT_READY")
        s = s.copy(
            notificationCandidates = (s.notificationCandidates + NotificationCandidate(target.id, n.key, n.generation, at))
                .sortedWith(compareBy({ it.key }, { it.targetId })),
        )
        diag("CANDIDATE_RECORDED")
    }

    private fun notificationRemoved(key: String, generation: Int, reason: RemovalReason, targetId: String) {
        if (s.platform != Platform.ANDROID) return diag("PLATFORM_EVENT_IGNORED")
        val targetHint = activeRemovalTarget(targetId, key, generation)
        if (targetHint != null) {
            removeAndroidWindow(targetHint, key, generation)
            // The banner window owns this click; a Reels candidate for the same notification is used up.
            s = s.copy(notificationCandidates = s.notificationCandidates.filter { it.key != key })
            if (reason == RemovalReason.CLICK) promoteEntryHold(targetHint)
            reconcileSessionHold(if (reason == RemovalReason.CLICK) "NOTIFICATION_CLICK" else "NOTIFICATION_REMOVED")
            return
        }
        val candidate = s.notificationCandidates.firstOrNull { it.key == key }
        s = s.copy(notificationCandidates = s.notificationCandidates.filter { it.key != key })

        val current = s.session
        if (reason != RemovalReason.CLICK) return
        if (candidate == null || candidate.generation != generation) return diag("CLICK_NOT_REEL_CANDIDATE")
        val target = targetOf(candidate.targetId) ?: return diag("NOTIFICATION_NOT_TARGET")
        // Generic apps dim on entry; the click itself is not a legacy reel confirmation.
        if (!target.verifiedWording) return diag("CLICK_WITHOUT_LEGACY_TARGET")
        if (s.session != null) return diag("CLICK_DURING_SESSION")
        if (!s.effectiveEnabled) return diag("CLICK_IGNORED_NOT_READY")
        if (!noOpenOperation()) return diag("BLOCKED_BY_OPEN_OPERATION")
        openSession(SessionState.WAITING_ENTRY, target.id, SessionTrigger.LEGACY_CLICK, key)
        setSession { copy(waitingDeadline = at + tuning.entryConfirmationTimeoutMs) }
        diag("CLICK_ACCEPTED")
        val seen = s.foregroundObservedAt
        if (s.foregroundTarget == target.id && seen != null && at - seen <= tuning.foregroundObservationMaxAgeMs) {
            s = s.copy(entryHoldTarget = target.id)
            setSession { copy(startedBy = SessionTrigger.ENTRY, notificationKey = null) }
            beginPreparing()
        }
    }

    // Entry / exit

    private fun targetEntry(targetId: String) {
        val target = targetOf(targetId)
        s = s.copy(foregroundTarget = targetId, foregroundObservedAt = at)
        if (target == null) return diag("TARGET_NOT_CONFIGURED")
        val promotesWindow = s.notificationWindows.any { it.targetId == targetId }
        if (!target.entry && !target.verifiedWording && !promotesWindow) return diag("ENTRY_IGNORED_NOT_CONFIGURED")

        val current = s.session
        if (current != null) {
            if (current.targetId != targetId) {
                if (s.effectiveEnabled && (target.entry || target.verifiedWording || promotesWindow)) {
                    s = s.copy(entryHoldTarget = targetId, pendingEntryTarget = targetId)
                } else {
                    s = s.copy(entryHoldTarget = null, pendingEntryTarget = null)
                }
                return cleanup("TARGET_SWITCH")
            }
            s = s.copy(pendingEntryTarget = null)
            s = s.copy(entryHoldTarget = targetId)
            // A verified iOS target consumes its candidate on entry whatever happens next.
            if (target.verifiedWording && s.platform == Platform.IOS) s = s.copy(iosCandidate = null)
            if (current.startedBy == SessionTrigger.NOTIFICATION) {
                promoteNotificationSession()
                return
            }
            if (current.state == SessionState.RESTORING) {
                if (!cancelUnissuedRestore()) {
                    s = s.copy(pendingEntryTarget = targetId)
                    return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
                }
                setSession { copy(startedBy = SessionTrigger.ENTRY, notificationKey = null, restoreDeadline = null) }
                return diag("RESTORE_CANCELLED_ENTRY_RESUMED")
            }
            setSession { copy(startedBy = SessionTrigger.ENTRY, notificationKey = null, restoreDeadline = null) }
            when {
                current.state == SessionState.WAITING_ENTRY -> beginPreparing()
                current.state == SessionState.RECOVERY_REQUIRED ->
                    out += Command.ShowRecoveryStatus("PENDING_RECOVERY")
                else -> diag("ENTRY_DURING_SESSION")
            }
            return
        }

        if (s.pendingEntryTarget == targetId) s = s.copy(pendingEntryTarget = null)
        // Reels alone needs its candidate. "When opened" or a live banner already covers this entry.
        if (target.verifiedWording && !target.entry && !promotesWindow) return verifiedEntry(target)
        if (target.verifiedWording && s.platform == Platform.IOS) s = s.copy(iosCandidate = null)
        if (!s.effectiveEnabled) return diag("ENTRY_IGNORED_NOT_READY")
        if (!target.entry && !promotesWindow) return diag("ENTRY_IGNORED_NOT_CONFIGURED")
        if (!noOpenOperation()) return diag("BLOCKED_BY_OPEN_OPERATION")
        s = s.copy(entryHoldTarget = targetId)
        openSession(SessionState.PREPARING, target.id, SessionTrigger.ENTRY, null)
        diag("ENTRY_DIM_ACCEPTED")
        beginPreparing()
    }

    private fun verifiedEntry(target: Target) {
        if (s.platform == Platform.ANDROID) return diag("ENTRY_WITHOUT_CLICK")
        // Every candidate recorded before this entry is used up by it, whatever the outcome.
        val candidate = s.iosCandidate
        s = s.copy(iosCandidate = null)
        if (candidate == null) return diag("ENTRY_WITHOUT_CANDIDATE")
        if (candidate.installationId != s.installationId || candidate.epoch != s.epoch) return diag("CANDIDATE_FOREIGN")
        val age = at - candidate.observedAt
        if (age < 0) return diag("CLOCK_ORDER_ERROR")
        if (age > s.settings.iosValidityMs) return diag("CANDIDATE_EXPIRED")
        if (!s.effectiveEnabled) return diag("ENTRY_IGNORED_NOT_READY")
        if (!noOpenOperation()) return diag("BLOCKED_BY_OPEN_OPERATION")
        s = s.copy(entryHoldTarget = target.id)
        openSession(SessionState.PREPARING, target.id, SessionTrigger.LEGACY_CLICK, candidate.candidateId)
        beginPreparing()
    }

    private fun targetExit(targetId: String) {
        if (s.entryHoldTarget == targetId) s = s.copy(entryHoldTarget = null)
        if (s.pendingEntryTarget == targetId) s = s.copy(pendingEntryTarget = null)
        if (s.foregroundTarget == targetId) s = s.copy(foregroundTarget = NO_TARGET, foregroundObservedAt = at)
        val current = s.session
        if (current != null && current.targetId != targetId) {
            reconcileSessionHold("EXIT")
            return diag("EXIT_OTHER_TARGET")
        }
        if (s.session?.state == SessionState.RESTORING) return diag("DUPLICATE_EXIT")
        reconcileSessionHold("EXIT")
    }

    private fun exitObserved(lock: Boolean) {
        s = s.copy(foregroundTarget = null, foregroundObservedAt = at)
        if (lock) {
            s = s.copy(
                entryHoldTarget = null,
                pendingEntryTarget = null,
                notificationWindows = emptyList(),
                notificationDimSuppressed = false,
            )
        } else {
            s = s.copy(entryHoldTarget = null, pendingEntryTarget = null)
        }
        val current = s.session ?: return
        when (current.state) {
            // Another app is expected in front until the target finishes launching; only a lock cancels.
            SessionState.WAITING_ENTRY -> if (lock) endSession("ENTRY_CANCELLED_SCREEN_LOCK")
            SessionState.PREPARING, SessionState.DIMMED, SessionState.USER_CONTROLLED, SessionState.BYPASSED ->
                reconcileSessionHold(if (lock) "SCREEN_LOCK" else "EXIT")
            SessionState.RESTORING -> diag("DUPLICATE_EXIT")
            SessionState.RECOVERY_REQUIRED -> out += Command.ShowRecoveryStatus("PENDING_RECOVERY")
        }
    }

    /** Exit / OFF / lock: release whatever the session holds without starting anything new. */
    private fun cleanup(cause: String) {
        val current = s.session ?: return
        when (current.state) {
            SessionState.WAITING_ENTRY -> endSession("${cause}_BEFORE_ENTRY")
            SessionState.PREPARING -> if (current.stage == Stage.ISSUED) {
                setSession { copy(cleanupRequested = true) }
                diag("${cause}_DURING_ISSUED_OPERATION")
            } else {
                endSession("${cause}_BEFORE_DIM")
            }
            SessionState.DIMMED, SessionState.USER_CONTROLLED -> startRestore()
            SessionState.BYPASSED -> endSession("${cause}_BYPASSED")
            SessionState.RESTORING, SessionState.RECOVERY_REQUIRED -> {}
        }
    }

    // Notification-only triggers

    private fun targetNotificationObserved(targetId: String) {
        val target = targetOf(targetId) ?: return diag("TARGET_NOT_CONFIGURED")
        if (!target.notification) return diag("NOTIFICATION_IGNORED_NOT_CONFIGURED")
        if (!s.effectiveEnabled) return diag("CANDIDATE_IGNORED_NOT_READY")
        val windowId = addIosWindow(target.id)
        attachOpenNotificationDimToWindows()
        diag("NOTIFICATION_WINDOW_RECORDED")
        preserveDimForNewWindow()
        if (s.notificationDimSuppressed) return diag("NOTIFICATION_DIM_SUPPRESSED")
        if (s.session == null) maybeStartPendingNotification(windowId)
        else diag("NOTIFICATION_DURING_SESSION")
    }

    private fun notificationWindowEnded(sessionId: String) {
        val legacyWindow = s.notificationWindows.firstOrNull { it.legacySessionId == sessionId }
        if (legacyWindow != null) {
            if (legacyWindow.overflow) return diag("OVERFLOW_WINDOW_END_IGNORED")
            s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.windowId == legacyWindow.windowId })
            reconcileSessionHold("BANNER_HIDDEN")
            return
        }
        val current = s.session ?: return diag("NO_SESSION")
        if (current.sessionId != sessionId) return diag("STALE_SESSION_TOKEN")
        if (current.startedBy != SessionTrigger.NOTIFICATION) return diag("NOTIFICATION_WINDOW_CANCELLED")
        val ownedWindow = s.notificationWindows.firstOrNull { it.windowId == current.notificationWindowId }
        if (ownedWindow?.overflow == true) return diag("OVERFLOW_WINDOW_END_IGNORED")
        s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.windowId == current.notificationWindowId })
        reconcileSessionHold("BANNER_HIDDEN")
    }

    private fun notificationWindowLeaseEnded(windowId: String) {
        val window = s.notificationWindows.firstOrNull { it.windowId == windowId } ?: return diag("STALE_WINDOW_TOKEN")
        if (window.overflow) return diag("OVERFLOW_WINDOW_END_IGNORED")
        s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.windowId == windowId })
        reconcileSessionHold("BANNER_HIDDEN")
    }

    private fun promoteNotificationSession() {
        if (s.session?.startedBy != SessionTrigger.NOTIFICATION) return diag("NOT_NOTIFICATION_SESSION")
        val targetId = session.targetId
        s = s.copy(entryHoldTarget = targetId)
        if (session.state == SessionState.RESTORING) {
            if (!cancelUnissuedRestore()) {
                s = s.copy(pendingEntryTarget = targetId)
                return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
            }
        }
        setSession { copy(startedBy = SessionTrigger.ENTRY, notificationKey = null, restoreDeadline = null) }
        consumeBannersOnEntry(targetId)
        diag("NOTIFICATION_CLICK_PROMOTED")
    }

    private fun addIosWindow(targetId: String): String {
        val id = nextId("w")
        addBoundedWindow(NotificationWindow(id, targetId, deadlineAt()))
        return if (s.notificationWindows.any { it.windowId == id }) id else "overflow:$targetId"
    }

    private fun upsertAndroidWindow(n: NotificationInfo): String {
        val deadline = deadlineAt()
        val old = s.notificationWindows.firstOrNull { !it.overflow && it.targetId == n.targetId && it.key == n.key }
        if (old != null && old.generation == n.generation) {
            s = s.copy(notificationWindows = s.notificationWindows.map {
                if (it.windowId == old.windowId) it.copy(deadlineAt = deadline) else it
            })
            return old.windowId
        }
        val id = nextId("w")
        val updated = NotificationWindow(id, n.targetId, deadline, key = n.key, generation = n.generation)
        val base = if (old == null) s.notificationWindows else s.notificationWindows.filterNot { it.windowId == old.windowId }
        s = s.copy(notificationWindows = base)
        addBoundedWindow(updated)
        return if (s.notificationWindows.any { it.windowId == id }) id else "overflow:${n.targetId}"
    }

    private fun addBoundedWindow(window: NotificationWindow) {
        if (window.overflow) return
        val normalCount = s.notificationWindows.count { !it.overflow }
        if (normalCount < MAX_NOTIFICATION_WINDOWS) {
            s = s.copy(notificationWindows = s.notificationWindows + window)
            return
        }
        val overflowId = "overflow:${window.targetId}"
        val existing = s.notificationWindows.firstOrNull { it.overflow && it.targetId == window.targetId }
        val overflow = existing?.copy(deadlineAt = maxOf(existing.deadlineAt, window.deadlineAt))
            ?: NotificationWindow(overflowId, window.targetId, window.deadlineAt, overflow = true)
        s = s.copy(
            notificationWindows = s.notificationWindows.filterNot { it.windowId == overflowId } + overflow,
        )
    }

    private fun deadlineAt(): Long {
        val duration = s.settings.bannerVisibleMs.toLong()
        return if (at > Long.MAX_VALUE - duration) Long.MAX_VALUE else at + duration
    }

    private fun activeRemovalTarget(targetId: String, key: String, generation: Int): String? =
        s.notificationWindows.firstOrNull { window ->
            !window.overflow && window.key == key && (window.generation == generation || window.generation == null) &&
                (targetId.isEmpty() || window.targetId == targetId)
        }?.targetId

    private fun removeAndroidWindow(targetId: String, key: String, generation: Int) {
        val matches = s.notificationWindows.filter {
            !it.overflow && it.targetId == targetId && it.key == key && (it.generation == generation || it.generation == null)
        }.map { it.windowId }.toSet()
        if (matches.isNotEmpty()) s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.windowId in matches })
    }

    private fun removeTargetWindows(targetId: String) {
        s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.targetId == targetId })
    }

    private fun promoteEntryHold(targetId: String) {
        s = s.copy(entryHoldTarget = targetId, foregroundTarget = targetId, foregroundObservedAt = at)
        val current = s.session
        if (current == null) {
            s = s.copy(pendingEntryTarget = targetId)
            return
        }
        if (current.targetId != targetId) {
            s = s.copy(pendingEntryTarget = targetId)
            cleanup("TARGET_SWITCH")
            return
        }
        if (current.state == SessionState.RESTORING) {
            if (!cancelUnissuedRestore()) {
                s = s.copy(pendingEntryTarget = targetId)
                return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
            }
            s = s.copy(pendingEntryTarget = null)
        }
        s = s.copy(pendingEntryTarget = null)
        setSession { copy(startedBy = SessionTrigger.ENTRY, notificationKey = null, restoreDeadline = null) }
        consumeBannersOnEntry(targetId)
        diag("NOTIFICATION_CLICK_PROMOTED")
    }

    /** Reuse the current applied dim if restore has not crossed its write gate. */
    /** Opening the app takes over that app's banners: leaving it restores; another app's banner keeps its own hold. */
    private fun consumeBannersOnEntry(targetId: String) {
        s = s.copy(notificationWindows = s.notificationWindows.filterNot { it.targetId == targetId })
    }

    private fun cancelUnissuedRestore(): Boolean {
        val current = s.session ?: return false
        if (current.state != SessionState.RESTORING || current.stage == Stage.ISSUED) return false
        val index = current.opId?.let { opIndex(it) }
        if (index != null && s.journal[index].manual) return false
        cancelPreparedOperation()
        setSession { copy(state = SessionState.DIMMED, stage = null, opId = null, restoreDeadline = null) }
        return true
    }

    private fun preserveDimForNewWindow() {
        val current = s.session ?: return
        if (s.notificationDimSuppressed || current.state != SessionState.RESTORING) return
        if (cancelUnissuedRestore()) diag("RESTORE_CANCELLED_NEW_NOTIFICATION")
    }

    /** Any still-live notification lease may carry the one unresolved dim operation's token. */
    private fun attachOpenNotificationDimToWindows() {
        val current = s.session ?: return
        if (current.notificationWindowId == null) return
        val opId = current.opId ?: return
        val op = s.journal.firstOrNull { it.opId == opId } ?: return
        if (op.type != OpType.DIM || !op.phase.isOpen) return
        s = s.copy(notificationWindows = s.notificationWindows.map { it.copy(operationId = opId) })
    }

    private fun hasHoldFor(current: Session): Boolean {
        if (s.pendingEntryTarget != null && s.pendingEntryTarget != current.targetId) return false
        if (s.entryHoldTarget == current.targetId) return true
        return s.notificationWindows.isNotEmpty()
    }

    private fun reconcileSessionHold(cause: String) {
        val current = s.session ?: return resetSuppressionIfIdle()
        if (current.state == SessionState.WAITING_ENTRY || current.state == SessionState.RECOVERY_REQUIRED) {
            resetSuppressionIfIdle()
            return
        }
        if (hasHoldFor(current)) return
        when (current.state) {
            SessionState.PREPARING -> if (current.stage == Stage.ISSUED) {
                setSession { copy(cleanupRequested = true) }
                diag("${cause}_DURING_ISSUED_OPERATION")
            } else endSession("${cause}_BEFORE_DIM")
            SessionState.DIMMED, SessionState.USER_CONTROLLED -> cleanup(cause)
            SessionState.BYPASSED -> endSession("${cause}_BYPASSED")
            SessionState.RESTORING -> {}
            SessionState.WAITING_ENTRY, SessionState.RECOVERY_REQUIRED -> {}
        }
    }

    private fun maybeStartPendingNotification(preferredWindowId: String? = null) {
        if (s.session != null) return
        if (s.pendingEntryTarget != null) return
        val entry = s.entryHoldTarget
        if (entry != null) {
            s = s.copy(pendingEntryTarget = entry)
            return
        }
        if (s.notificationDimSuppressed) {
            resetSuppressionIfIdle()
            if (s.notificationDimSuppressed) return
        }
        if (!s.effectiveEnabled || !noOpenOperation()) return
        val active = s.notificationWindows.filter { window ->
            at <= window.deadlineAt && s.target(window.targetId)?.notification == true
        }
        val window = active.firstOrNull { it.windowId == preferredWindowId }
            ?: active.minWithOrNull(compareBy<NotificationWindow>({ it.deadlineAt }, { it.windowId }))
            ?: return
        openSession(SessionState.PREPARING, window.targetId, SessionTrigger.NOTIFICATION, window.key)
        setSession { copy(notificationWindowId = window.windowId, restoreDeadline = active.minOf { it.deadlineAt }) }
        diag("NOTIFICATION_DIM_ACCEPTED")
        beginPreparing()
    }

    private fun resetSuppressionIfIdle() {
        if (s.notificationDimSuppressed && s.entryHoldTarget == null && s.pendingEntryTarget == null && s.notificationWindows.isEmpty()) {
            s = s.copy(notificationDimSuppressed = false)
        }
    }

    // Settings & capability

    private fun settingsChanged(p: SettingsPatch) {
        val bad = SettingsValidation.problems(p)
        if (bad.isNotEmpty()) return diag("SETTINGS_REJECTED_" + bad.joinToString("_"))
        var next = s.settings
        p.enabled?.let { next = next.copy(enabled = it) }
        p.targetBrightness?.let { next = next.copy(targetBrightness = it) }
        p.iosValidityMs?.let { next = next.copy(iosValidityMs = it.toInt()) }
        p.androidTemporaryManualConsent?.let { next = next.copy(androidTemporaryManualConsent = it) }
        p.bannerVisibleMs?.let { next = next.copy(bannerVisibleMs = it.toInt()) }
        p.targets?.let { next = next.copy(targets = it.sortedBy { target -> target.id }) }
        if (next == s.settings) return
        val turnedOff = s.settings.enabled && !next.enabled
        s = s.copy(settings = next.copy(revision = s.settings.revision + 1))
        diag("SETTINGS_APPLIED")

        // Drop candidates for apps the user removed.
        s = s.copy(notificationCandidates = s.notificationCandidates.filter { c -> s.target(c.targetId) != null })
        s = s.copy(notificationWindows = s.notificationWindows.filter { w ->
            val configured = s.target(w.targetId)
            configured != null && configured.notification
        })
        if (s.target(INSTAGRAM_TARGET_ID)?.verifiedWording != true) s = s.copy(iosCandidate = null)

        if (turnedOff) {
            s = s.copy(
                pendingEntryTarget = null,
                entryHoldTarget = null,
                notificationWindows = emptyList(),
                notificationDimSuppressed = false,
            )
            clearCandidates()
            cleanup("OFF")
            return
        }
        val pendingTarget = s.pendingEntryTarget
        if (pendingTarget != null && s.target(pendingTarget) == null) {
            s = s.copy(pendingEntryTarget = null)
        }
        val heldTarget = s.entryHoldTarget?.let(::targetOf)
        if (s.entryHoldTarget != null && (heldTarget == null ||
                (!heldTarget.entry && !heldTarget.notification && !heldTarget.verifiedWording))) {
            s = s.copy(entryHoldTarget = null)
        }
        val current = s.session ?: return
        val target = s.target(current.targetId)
        if (target == null || (!target.entry && !target.notification && !target.verifiedWording)) {
            cleanup("TARGET_REMOVED")
        } else {
            reconcileSessionHold("TARGET_CONFIGURATION_CHANGED")
        }
    }

    private fun capabilityChanged(readiness: Readiness, reason: String?) {
        s = s.copy(readiness = readiness, readinessReason = reason)
        // An entry that arrived while not ready cannot be trusted later; the user can re-enter.
        if (readiness != Readiness.READY) s = s.copy(pendingEntryTarget = null)
        diag("READINESS_${readiness.name}")
        if (readiness == Readiness.READY) return
        s = s.copy(
            entryHoldTarget = null,
            pendingEntryTarget = null,
            notificationWindows = emptyList(),
            notificationDimSuppressed = false,
        )
        clearCandidates()
        // Losing foreground observation means we can no longer promise exit restoration; release what we hold now.
        // Legacy entry sessions can still exit through the watcher after an NLS disconnect (TC-AND-018).
        // Banner sessions lost their leases above; release ownership now instead of losing their timer.
        val observationLost = reason == "USAGE_ACCESS" || reason == "USAGE_QUERY_FAILED" ||
            reason?.contains("MONITORING") == true || s.session?.startedBy == SessionTrigger.NOTIFICATION
        val active = s.session
        if (observationLost && active != null &&
            (active.state == SessionState.DIMMED || active.state == SessionState.USER_CONTROLLED)
        ) {
            diag("NOT_READY_RESTORE")
            startRestore()
            return
        }
        val current = s.session
        if (current != null && (current.state == SessionState.WAITING_ENTRY ||
                (current.state == SessionState.PREPARING && current.stage != Stage.ISSUED))
        ) {
            endSession("NOT_READY_BEFORE_DIM")
        }
    }

    // Dim path

    private fun beginPreparing() {
        setSession { copy(state = SessionState.PREPARING, stage = Stage.READING, waitingDeadline = null) }
        out += Command.ReadBrightness(session.sessionId, ReadPurpose.DIM)
    }

    private fun brightnessObserved(sid: String, purpose: ReadPurpose, obs: BrightnessReading?) {
        val current = s.session
        if (current == null || current.sessionId != sid || current.stage != Stage.READING) return diag("STALE_READ_IGNORED")
        if (current.state == SessionState.PREPARING && purpose == ReadPurpose.DIM) {
            if (obs == null || !Levels.isValid(obs, s.platform)) {
                s = s.copy(readiness = Readiness.DEGRADED, readinessReason = "BRIGHTNESS_READ_FAILED")
                return endSession("BRIGHTNESS_READ_FAILED")
            }
            if (obs.level <= current.targetLevel) {
                s = s.copy(notificationDimSuppressed = true)
                setSession { copy(state = SessionState.BYPASSED, stage = null) }
                diag("BYPASSED_ALREADY_AT_OR_BELOW_TARGET")
                if (s.entryHoldTarget == null) endSession("BYPASSED_NOTIFICATION")
                return
            }
            val autoMode = s.platform == Platform.ANDROID && obs.mode == BrightnessMode.AUTO
            if (autoMode && !s.settings.androidTemporaryManualConsent) return endSession("AUTO_MODE_CONSENT_REQUIRED")
            val op = newOp(OpType.DIM, obs, Patch(current.targetLevel, if (autoMode) BrightnessMode.MANUAL else null), manual = false)
            setSession { copy(baseline = obs, stage = Stage.PERSISTING, opId = op) }
            out += Command.PersistSnapshot(op, sid, obs)
        } else if (current.state == SessionState.RESTORING && purpose == ReadPurpose.RESTORE) {
            if (obs == null || !Levels.isValid(obs, s.platform)) return toRecovery("RESTORE_READ_FAILED")
            releaseExternallyChangedFields(obs)
            val updated = session
            val patch = Patch(
                level = if (updated.own.level) updated.baseline?.level else null,
                mode = if (updated.own.mode) updated.baseline?.mode else null,
            )
            if (patch.isEmpty) return endSession("RESTORE_SKIPPED_EXTERNAL_CHANGE")
            val op = newOp(OpType.RESTORE, obs, patch, manual = false)
            setSession { copy(stage = Stage.PERSISTING, opId = op) }
            out += Command.PersistJournal(op, sid)
        } else {
            diag("STALE_READ_IGNORED")
        }
    }

    private fun persisted(opId: String, snapshot: Boolean) {
        val current = s.session
        if (current == null || current.opId != opId || current.stage != Stage.PERSISTING ||
            current.state != (if (snapshot) SessionState.PREPARING else SessionState.RESTORING)
        ) return diag("STALE_PERSIST_ACK")
        setSession { copy(stage = Stage.AWAITING_ISSUE) }
        out += Command.IssueOperation(opId)
    }

    private fun persistFailed(opId: String, snapshot: Boolean) {
        val current = s.session
        if (current == null || current.opId != opId || current.stage != Stage.PERSISTING) return diag("STALE_PERSIST_ACK")
        opIndex(opId)?.let { i -> setOp(i) { copy(phase = OpPhase.CANCELLED) } }
        if (snapshot) {
            s = s.copy(readiness = Readiness.DEGRADED, readinessReason = "SNAPSHOT_PERSIST_FAILED")
            endSession("SNAPSHOT_PERSIST_FAILED")
        } else {
            toRecovery("JOURNAL_PERSIST_FAILED")
        }
    }

    /** The validation gate right before the OS write (App Intent ValidateOperation). */
    private fun operationIssued(opId: String) {
        val i = opIndex(opId) ?: return diag("UNKNOWN_OPERATION")
        val current = s.session
        if (s.journal[i].phase != OpPhase.PREPARED || current == null || current.opId != opId || current.stage != Stage.AWAITING_ISSUE) {
            if (s.journal[i].phase == OpPhase.PREPARED) setOp(i) { copy(phase = OpPhase.CANCELLED) }
            return diag("OPERATION_VALIDATION_REJECTED")
        }
        setOp(i) { copy(phase = OpPhase.ISSUED, issuedAt = at) }
        setSession { copy(stage = Stage.ISSUED) }
        val patch = s.journal[i].patch
        when (s.journal[i].type) {
            OpType.DIM -> {
                patch.mode?.let { out += Command.WriteAutoBrightnessMode(opId, it) }
                patch.level?.let { out += Command.WriteBrightness(opId, it) }
            }
            OpType.RESTORE -> {
                patch.level?.let { out += Command.WriteBrightness(opId, it) }
                patch.mode?.let { out += Command.WriteAutoBrightnessMode(opId, it) }
            }
        }
    }

    private fun operationResult(opId: String, result: OpResult) {
        val i = opIndex(opId) ?: return diag("UNKNOWN_OPERATION")
        if (s.journal[i].phase != OpPhase.ISSUED) {
            if (s.journal[i].observed == null && result is OpResult.Verified) setOp(i) { copy(observed = result.obs) }
            return diag("LATE_OR_DUPLICATE_RESULT")
        }
        val current = s.session
        if (current == null || current.opId != opId) {
            // A result for an operation that no longer belongs to the live session: ledger only.
            setOp(i) { copy(phase = OpPhase.INDETERMINATE) }
            return diag("FOREIGN_SESSION_RESULT")
        }
        val op = s.journal[i]
        when (result) {
            is OpResult.Indeterminate -> {
                setOp(i) { copy(phase = OpPhase.INDETERMINATE) }
                toRecovery("OPERATION_INDETERMINATE")
            }
            is OpResult.NoEffect -> {
                setOp(i) { copy(phase = OpPhase.FAILED_NO_EFFECT, observed = result.obs) }
                if (op.type == OpType.DIM) endSession("DIM_FAILED_NO_EFFECT")
                else toRecovery(if (op.manual) "MANUAL_RESTORE_FAILED" else "RESTORE_FAILED")
            }
            is OpResult.Verified -> {
                if (!Levels.isValid(result.obs, s.platform)) {
                    setOp(i) { copy(phase = OpPhase.INDETERMINATE) }
                    return toRecovery("OPERATION_RESULT_INVALID_OBSERVATION")
                }
                setOp(i) { copy(observed = result.obs) }
                if (op.type == OpType.DIM) dimVerified(i, result.obs, current) else restoreVerified(i, result.obs, current)
            }
        }
    }

    private fun dimVerified(i: Int, obs: BrightnessReading, current: Session) {
        val patch = s.journal[i].patch
        val tol = Levels.tolerance(s.platform)
        // iOS fades a write and delays rapid repeats, so the readback can land part-way (20 % on the way to 15 %,
        // iPhone 16 Pro). A reading that left the baseline toward the target is this write still arriving.
        val levelTook = patch.level?.let { target ->
            abs(obs.level - target) <= tol || current.baseline?.let { base ->
                abs(obs.level - base.level) > tol && obs.level in minOf(base.level, target)..maxOf(base.level, target)
            } == true
        } ?: false
        val modeTook = patch.mode?.let { obs.mode == it } ?: false
        if (!levelTook && !modeTook) {
            setOp(i) { copy(phase = OpPhase.FAILED_NO_EFFECT) }
            return endSession("DIM_NO_EFFECT_OBSERVED")
        }
        setOp(i) { copy(phase = OpPhase.COMMITTED) }
        setSession {
            copy(
                applied = Patch(if (levelTook) patch.level else null, if (modeTook) patch.mode else null),
                own = Ownership(levelTook, modeTook), opId = null, stage = null,
            )
        }
        val complete = levelTook == (patch.level != null) && modeTook == (patch.mode != null)
        if (!complete) {
            if (current.startedBy == SessionTrigger.NOTIFICATION) {
                // A live banner must not spin through repeated dim/restore attempts after a partial write.
                s = s.copy(notificationDimSuppressed = true)
            }
            diag("DIM_PARTIAL")
            startRestore()
        } else if (current.cleanupRequested || !hasHoldFor(current)) {
            diag("DIM_APPLIED_AFTER_CLEANUP_REQUEST")
            startRestore()
        } else {
            setSession { copy(state = SessionState.DIMMED) }
            if (current.startedBy == SessionTrigger.NOTIFICATION) {
                // Kept for older adapters; active lease deadlines live on RuntimeState.
                val deadline = s.notificationWindows.minOfOrNull { it.deadlineAt }
                setSession { copy(restoreDeadline = deadline) }
            }
            diag("DIM_APPLIED")
        }
    }

    // Restore path

    private fun startRestore() {
        val current = s.session ?: return
        if (!current.own.level && !current.own.mode) return endSession("RESTORE_SKIPPED_EXTERNAL_CHANGE")
        setSession { copy(state = SessionState.RESTORING, stage = Stage.READING, opId = null, restoreDeadline = null) }
        out += Command.ReadBrightness(current.sessionId, ReadPurpose.RESTORE)
    }

    private fun externalChange(obs: BrightnessReading) {
        val current = s.session ?: return
        if ((current.state != SessionState.DIMMED && current.state != SessionState.USER_CONTROLLED) ||
            !Levels.isValid(obs, s.platform)
        ) return
        releaseExternallyChangedFields(obs)
    }

    /**
     * Field-level ownership: a field whose current value no longer matches what we applied
     * was changed by someone else and is never written back automatically.
     */
    private fun releaseExternallyChangedFields(obs: BrightnessReading) {
        var current = s.session ?: return
        val appliedLevel = current.applied.level
        if (current.own.level && appliedLevel != null &&
            Levels.userChangedLevel(obs.level, appliedLevel, current.baseline?.level, s.platform)) {
            current = current.copy(own = current.own.copy(level = false))
            s = s.copy(notificationDimSuppressed = true)
            diag("OWNERSHIP_RELEASED_LEVEL")
        }
        val appliedMode = current.applied.mode
        if (current.own.mode && appliedMode != null && obs.mode != appliedMode) {
            current = current.copy(own = current.own.copy(mode = false))
            s = s.copy(notificationDimSuppressed = true)
            diag("OWNERSHIP_RELEASED_MODE")
        }
        if (!current.own.level && current.state == SessionState.DIMMED) current = current.copy(state = SessionState.USER_CONTROLLED)
        s = s.copy(session = current)
    }

    private fun restoreVerified(i: Int, obs: BrightnessReading, current: Session) {
        val op = s.journal[i]
        val tol = Levels.tolerance(s.platform)
        val dimPatch = dimPatchOf(current)
        var restored = true
        var stuck = false
        op.patch.level?.let { target ->
            if (abs(obs.level - target) > tol) {
                restored = false
                val applied = current.applied.level ?: dimPatch.level
                if (op.manual || (applied?.let { abs(obs.level - it) <= tol } ?: true)) stuck = true
            }
        }
        op.patch.mode?.let { target ->
            if (obs.mode != target) {
                restored = false
                val applied = current.applied.mode ?: dimPatch.mode
                if (op.manual || applied == null || obs.mode == applied) stuck = true
            }
        }
        if (restored) {
            setOp(i) { copy(phase = OpPhase.COMMITTED) }
            return endSession(if (op.manual) "MANUAL_RESTORE_DONE" else "RESTORED")
        }
        if (stuck) {
            setOp(i) { copy(phase = OpPhase.FAILED_NO_EFFECT) }
            return toRecovery(if (op.manual) "MANUAL_RESTORE_NOT_CONFIRMED" else "RESTORE_NOT_EFFECTIVE")
        }
        // Every unrestored field now holds a third value: someone else changed it after our write.
        setOp(i) { copy(phase = OpPhase.COMMITTED) }
        setSession { copy(state = SessionState.USER_CONTROLLED) }
        endSession("RESTORE_SUPERSEDED_BY_EXTERNAL_CHANGE")
    }

    private fun manualRestore(reset: Boolean) {
        val current = s.session
        if (current == null) {
            out += Command.ShowRecoveryStatus("NO_SNAPSHOT")
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        if (current.state != SessionState.DIMMED && current.state != SessionState.USER_CONTROLLED &&
            current.state != SessionState.RECOVERY_REQUIRED
        ) {
            if (current.stage == Stage.ISSUED || current.state == SessionState.RESTORING) {
                out += Command.ShowRecoveryStatus("OPERATION_IN_PROGRESS")
                return diag("MANUAL_RESTORE_BUSY")
            }
            out += Command.ShowRecoveryStatus("NO_SNAPSHOT")
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        val baseline = current.baseline
        if (baseline == null) {
            out += Command.ShowRecoveryStatus("NO_SNAPSHOT")
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        // The user asked explicitly: ownership is not re-checked, but only fields we may have changed are written.
        val touched = dimPatchOf(current)
        val patch = Patch(
            level = if ((current.applied.level ?: touched.level) != null) baseline.level else null,
            mode = if ((current.applied.mode ?: touched.mode) != null) baseline.mode else null,
        )
        if (patch.isEmpty) {
            out += Command.ShowRecoveryStatus("NO_SNAPSHOT")
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        s = s.copy(
            pendingEntryTarget = null,
            notificationWindows = emptyList(),
            notificationDimSuppressed = s.entryHoldTarget != null,
        )
        val op = newOp(OpType.RESTORE, null, patch, manual = true)
        setSession { copy(state = SessionState.RESTORING, stage = Stage.PERSISTING, opId = op, resetRequested = reset) }
        diag("MANUAL_RESTORE_STARTED")
        out += Command.PersistJournal(op, current.sessionId)
    }

    private fun recoveryDismissed() {
        if (s.session?.state != SessionState.RECOVERY_REQUIRED) return diag("NOTHING_TO_DISMISS")
        s = s.copy(entryHoldTarget = null, pendingEntryTarget = null, notificationWindows = emptyList(), notificationDimSuppressed = false)
        endSession("RECOVERY_DISMISSED_BY_USER")
    }

    private fun dataReset() {
        val current = s.session ?: return wipe()
        s = s.copy(entryHoldTarget = null, pendingEntryTarget = null, notificationWindows = emptyList(), notificationDimSuppressed = false)
        when (current.state) {
            SessionState.DIMMED, SessionState.USER_CONTROLLED -> {
                setSession { copy(resetRequested = true) }
                diag("RESET_WAITS_FOR_RESTORE")
                startRestore()
            }
            SessionState.RECOVERY_REQUIRED -> manualRestore(reset = true)
            SessionState.WAITING_ENTRY, SessionState.BYPASSED -> {
                endSession("RESET")
                wipe()
            }
            SessionState.PREPARING, SessionState.RESTORING ->
                if (current.state == SessionState.PREPARING && current.stage != Stage.ISSUED) {
                    endSession("RESET")
                    wipe()
                } else {
                    out += Command.ShowRecoveryStatus("OPERATION_IN_PROGRESS")
                    diag("RESET_DEFERRED_OPERATION_IN_PROGRESS")
                }
        }
    }

    private fun wipe() {
        s = RuntimeState(
            platform = s.platform, installationId = s.installationId, epoch = s.epoch, lastAt = s.lastAt,
            settings = Settings(revision = s.settings.revision + 1), seq = s.seq, readinessReason = "DATA_RESET",
        )
        out += Command.WipeRuntimeData
        diag("DATA_RESET_DONE")
    }

    // Process & clock lifecycle

    private fun processRestarted(e: Event, foreground: String?) {
        if (e.installationId != s.installationId) {
            // Runtime state restored from another device (backup/sync) is never used (FR-15).
            s = RuntimeState(
                platform = s.platform, installationId = e.installationId, epoch = e.epoch, lastAt = e.at,
                settings = s.settings, seq = s.seq, readinessReason = "INSTALLATION_CHANGED",
            )
            out += Command.WipeRuntimeData
            return diag("FOREIGN_RUNTIME_DISCARDED")
        }
        if (e.epoch != s.epoch) {
            s = s.copy(
                epoch = e.epoch, lastAt = e.at, foregroundTarget = null, foregroundObservedAt = null,
                pendingEntryTarget = null, entryHoldTarget = null, notificationWindows = emptyList(),
                notificationDimSuppressed = false,
            )
            clearCandidates()
            val current = s.session ?: return diag("REBOOT_DETECTED")
            when {
                current.state == SessionState.WAITING_ENTRY || current.state == SessionState.BYPASSED -> endSession("REBOOT_DETECTED")
                current.state == SessionState.PREPARING && current.stage != Stage.ISSUED -> endSession("REBOOT_DETECTED")
                current.state == SessionState.RECOVERY_REQUIRED -> out += Command.ShowRecoveryStatus("PENDING_RECOVERY")
                else -> {
                    markOpenOperationIndeterminate()
                    toRecovery("REBOOT_WITH_OPEN_SESSION")
                }
            }
            return
        }
        s = s.copy(lastAt = maxOf(s.lastAt, e.at))
        advanceTime()
        if (foreground != null) {
            s = s.copy(foregroundTarget = foreground, foregroundObservedAt = e.at)
            if (s.entryHoldTarget != null && s.entryHoldTarget != foreground) {
                s = s.copy(entryHoldTarget = null, pendingEntryTarget = null)
            }
        }
        val current = s.session ?: return diag("PROCESS_RESTARTED")
        when (current.state) {
            SessionState.WAITING_ENTRY -> {}
            SessionState.PREPARING, SessionState.RESTORING ->
                if (current.stage == Stage.ISSUED) {
                    markOpenOperationIndeterminate()
                    toRecovery("PROCESS_RESTART_DURING_OPERATION")
                } else if (current.state == SessionState.PREPARING) {
                    endSession("PROCESS_RESTART_BEFORE_DIM")
                } else {
                    cancelPreparedOperation()
                    startRestore()
                }
            SessionState.DIMMED, SessionState.USER_CONTROLLED ->
                if (foreground != null && foreground != current.targetId) reconcileSessionHold("RESTART_FOREGROUND_CHANGED")
                else if (foreground == null) diag("RESTART_FOREGROUND_UNKNOWN")
            SessionState.BYPASSED ->
                if (foreground != null && foreground != current.targetId) endSession("EXIT_BYPASSED")
            SessionState.RECOVERY_REQUIRED -> out += Command.ShowRecoveryStatus("PENDING_RECOVERY")
        }
    }

    private fun clockDiscontinuity(e: Event) {
        s = s.copy(
            epoch = e.epoch, lastAt = e.at, pendingEntryTarget = null, entryHoldTarget = null,
            notificationWindows = emptyList(), notificationDimSuppressed = false,
        )
        clearCandidates()
        if (s.session?.state == SessionState.WAITING_ENTRY) endSession("CLOCK_DISCONTINUITY")
        // Re-base in-flight timers on the new clock instead of comparing across epochs.
        val i = s.session?.opId?.let { opIndex(it) }
        if (i != null && s.journal[i].phase == OpPhase.ISSUED) setOp(i) { copy(issuedAt = e.at) }
        reconcileSessionHold("CLOCK_DISCONTINUITY")
        diag("CLOCK_DISCONTINUITY")
    }

    /**
     * A second target's entry can arrive while the first session is still restoring. Once that restore ends,
     * start the pending target here so the core, not each adapter, owns the transition.
     */
    private fun maybeStartPendingEntry() {
        val pending = s.pendingEntryTarget ?: return
        if (s.session != null) return
        if (s.foregroundTarget != pending) {
            s = s.copy(pendingEntryTarget = null)
            return
        }
        // Reels alone cannot start from a queued entry: its candidate was consumed by that entry.
        val target = s.target(pending)
        val hasWindow = s.notificationWindows.any { it.targetId == pending }
        if (target == null || !(target.entry || (target.notification && (!target.verifiedWording || hasWindow)))) {
            s = s.copy(pendingEntryTarget = null)
            return
        }
        if (!s.effectiveEnabled || !noOpenOperation()) return
        s = s.copy(pendingEntryTarget = null)
        openSession(SessionState.PREPARING, pending, SessionTrigger.ENTRY, null)
        diag("PENDING_ENTRY_STARTED")
        beginPreparing()
    }

    // Helpers

    /** Two steps on purpose: nextId() mutates seq, and a copy receiver is evaluated before its arguments. */
    private fun openSession(state: SessionState, targetId: String, startedBy: SessionTrigger, notificationKey: String?): Session {
        val created = newSession(state, targetId, startedBy, notificationKey)
        s = s.copy(session = created)
        return created
    }

    private fun newSession(state: SessionState, targetId: String, startedBy: SessionTrigger, notificationKey: String?): Session = Session(
        sessionId = nextId("s"), state = state, configRevision = s.settings.revision,
        targetLevel = Levels.target(s.settings, s.platform), startedAt = at, trigger = notificationKey ?: targetId,
        baseline = null, applied = Patch(), own = Ownership(level = false, mode = false), stage = null,
        opId = null, waitingDeadline = null, cleanupRequested = false, resetRequested = false,
        targetId = targetId, startedBy = startedBy, notificationKey = notificationKey, restoreDeadline = null,
    )

    private fun newOp(type: OpType, preimage: BrightnessReading?, patch: Patch, manual: Boolean): String {
        val id = nextId("o")
        s = s.copy(
            journal = s.journal + JournalEntry(
                id, session.sessionId, session.configRevision, type, preimage, patch,
                OpPhase.PREPARED, null, null, manual,
            ),
        )
        if (type == OpType.DIM && session.notificationWindowId != null) {
            s = s.copy(notificationWindows = s.notificationWindows.map { it.copy(operationId = id) })
        }
        return id
    }

    private fun nextId(prefix: String): String {
        s = s.copy(seq = s.seq + 1)
        return "$prefix${s.seq}"
    }

    private fun opIndex(opId: String): Int? = s.journal.indexOfFirst { it.opId == opId }.takeIf { it >= 0 }

    private fun noOpenOperation(): Boolean = s.journal.none { it.phase.isOpen }

    private fun dimPatchOf(current: Session): Patch =
        s.journal.lastOrNull { it.sessionId == current.sessionId && it.type == OpType.DIM }?.patch ?: Patch()

    private fun clearCandidates() {
        s = s.copy(iosCandidate = null, notificationCandidates = emptyList())
    }

    private fun cancelPreparedOperation() {
        val i = s.session?.opId?.let { opIndex(it) } ?: return
        if (s.journal[i].phase == OpPhase.PREPARED) setOp(i) { copy(phase = OpPhase.CANCELLED) }
    }

    private fun markOpenOperationIndeterminate() {
        val i = s.session?.opId?.let { opIndex(it) } ?: return
        if (s.journal[i].phase == OpPhase.ISSUED) setOp(i) { copy(phase = OpPhase.INDETERMINATE) }
        if (s.journal[i].phase == OpPhase.PREPARED) setOp(i) { copy(phase = OpPhase.CANCELLED) }
    }

    private fun endSession(code: String) {
        val current = s.session ?: return
        cancelPreparedOperation()
        diag(code)
        if (current.startedBy == SessionTrigger.NOTIFICATION && s.notificationWindows.isNotEmpty() && code != "RESTORED") {
            s = s.copy(notificationDimSuppressed = true)
        }
        s = s.copy(session = null)
        if (current.resetRequested) wipe() else resetSuppressionIfIdle()
    }

    private fun toRecovery(code: String) {
        if (s.session == null) return
        setSession { copy(state = SessionState.RECOVERY_REQUIRED, stage = null, resetRequested = false) }
        diag(code)
        out += Command.ShowRecoveryStatus(code)
    }

    private fun diag(code: String) {
        out += Command.RecordDiagnostic(code, s.session?.sessionId)
    }

    /** Keep every open entry and the live session's entries; keep a bounded tail of closed history. */
    fun pruneJournal() {
        val live = s.session?.sessionId
        val closed = s.journal.indices.filter { !s.journal[it].phase.isOpen && s.journal[it].sessionId != live }
        val drop = closed.dropLast(tuning.closedJournalRetention).toSet()
        if (drop.isNotEmpty()) s = s.copy(journal = s.journal.filterIndexed { i, _ -> i !in drop })
    }
}
