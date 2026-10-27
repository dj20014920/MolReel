package app.reeldim.core

import java.util.Locale

// Canonical text forms. ios/ReelDimCore must produce byte-identical strings (TC-SYS-010).

/** NaN/Inf by name, everything else with six decimals — identical to the Swift String(format: "%.6f"). */
fun canonicalDouble(x: Double): String = when {
    x.isNaN() -> "NaN"
    x.isInfinite() -> if (x > 0) "Inf" else "-Inf"
    else -> String.format(Locale.ROOT, "%.6f", x)
}

private fun flag(b: Boolean) = if (b) "1" else "0"
private fun opt(b: Boolean?) = b?.let(::flag) ?: "-"

val BrightnessReading.canonical: String get() = "$level/${mode?.name ?: "-"}"

val Patch.canonical: String get() = "${level?.toString() ?: "-"}/${mode?.name ?: "-"}"

val Target.canonical: String
    get() = "$id:${flag(entry)}${flag(notification)}${flag(verifiedWording)}"

val Command.canonical: String
    get() = when (this) {
        is Command.ReadBrightness -> "READ_BRIGHTNESS session=$sessionId purpose=${purpose.name}"
        is Command.PersistSnapshot -> "PERSIST_SNAPSHOT op=$opId session=$sessionId baseline=${baseline.canonical}"
        is Command.PersistJournal -> "PERSIST_JOURNAL op=$opId session=$sessionId"
        is Command.IssueOperation -> "ISSUE_OPERATION op=$opId"
        is Command.WriteBrightness -> "WRITE_BRIGHTNESS op=$opId level=$level"
        is Command.WriteAutoBrightnessMode -> "WRITE_AUTO_BRIGHTNESS_MODE op=$opId mode=${mode.name}"
        is Command.ShowRecoveryStatus -> "SHOW_RECOVERY_STATUS reason=$reason"
        is Command.RecordDiagnostic -> "RECORD_DIAGNOSTIC code=$code session=${sessionId ?: "-"}"
        is Command.WipeRuntimeData -> "WIPE_RUNTIME_DATA"
    }

val RuntimeState.canonical: String
    get() {
        val parts = mutableListOf(
            "label=$label",
            "readiness=${readiness.name}",
            "rev=${settings.revision}",
            "enabled=${flag(settings.enabled)}",
            "epoch=$epoch",
            "fg=${foregroundTarget?.ifEmpty { "-" } ?: "?"}",
            "banner=${settings.bannerVisibleMs}",
            "targets=${settings.targets.joinToString(",") { it.canonical }}",
            "ios_cand=${iosCandidate?.let { "${it.candidateId}@${it.observedAt}" } ?: "-"}",
            "cand=${notificationCandidates.joinToString(",") { "${it.targetId}:${it.key}#${it.generation}" }}",
            "pending=${pendingEntryTarget ?: "-"}",
            "entry=${entryHoldTarget ?: "-"}",
            "suppressed=${flag(notificationDimSuppressed)}",
            "windows=${notificationWindows.joinToString(",") { w ->
                "${w.windowId}:${w.targetId}:${w.key ?: "-"}#${w.generation?.toString() ?: "-"}@${w.deadlineAt}:op=${w.operationId ?: "-"}" +
                    if (w.overflow) ":overflow" else ""
            }}",
        )
        val s = session
        parts += if (s != null) {
            "session=${s.sessionId}:${s.state.name} stage=${s.stage?.name ?: "-"} rev=${s.configRevision} " +
                "target=${s.targetLevel} tgt=${s.targetId} by=${s.startedBy.name} " +
                "base=${s.baseline?.canonical ?: "-"} applied=${s.applied.canonical} " +
                "own=${flag(s.own.level)}${flag(s.own.mode)} op=${s.opId ?: "-"} " +
                "nkey=${s.notificationKey ?: "-"} rdeadline=${s.restoreDeadline ?: "-"} nwindow=${s.notificationWindowId ?: "-"} " +
                "cleanup=${flag(s.cleanupRequested)} reset=${flag(s.resetRequested)}"
        } else {
            "session=-"
        }
        parts += "journal=" + journal.joinToString(",") { "${it.opId}:${it.type.name}:${it.phase.name}" }
        return parts.joinToString(" ")
    }

val Event.canonical: String
    get() {
        val head = "${kind.name} at=$at epoch=$epoch inst=$installationId"
        fun obs(o: BrightnessReading?) = o?.canonical ?: "FAIL"
        return when (val k = kind) {
            is EventKind.NotificationUpdated -> head + " key=${k.info.key} gen=${k.info.generation} " +
                "class=${k.info.classification.name} pkg=${k.info.packageName} tgt=${k.info.targetId} " +
                "personal=${opt(k.info.personalProfile)} summary=${opt(k.info.isGroupSummary)}"
            is EventKind.NotificationRemoved -> head + " key=${k.key} gen=${k.generation} reason=${k.reason.name} tgt=${k.targetId.ifEmpty { "-" }}"
            is EventKind.TargetEntryObserved -> head + " tgt=${k.targetId}"
            is EventKind.TargetExitObserved -> head + " tgt=${k.targetId}"
            is EventKind.TargetNotificationObserved -> head + " tgt=${k.targetId}"
            is EventKind.NotificationWindowEnded -> head + " session=${k.sessionId}"
            is EventKind.NotificationWindowLeaseEnded -> head + " window=${k.windowId}"
            is EventKind.SettingsChanged -> head + " enabled=${opt(k.patch.enabled)} " +
                "target=${k.patch.targetBrightness?.let(::canonicalDouble) ?: "-"} " +
                "validity=${k.patch.iosValidityMs?.let(::canonicalDouble) ?: "-"} " +
                "consent=${opt(k.patch.androidTemporaryManualConsent)} " +
                "banner=${k.patch.bannerVisibleMs?.let(::canonicalDouble) ?: "-"} " +
                "targets=${k.patch.targets?.joinToString(",") { it.canonical } ?: "-"}"
            is EventKind.CapabilityChanged -> head + " readiness=${k.readiness.name} reason=${k.reason ?: "-"}"
            is EventKind.BrightnessObserved -> head + " session=${k.sessionId} purpose=${k.purpose.name} obs=${obs(k.observation)}"
            is EventKind.ExternalSettingChangeObserved -> head + " obs=${obs(k.observation)}"
            is EventKind.SnapshotPersisted -> head + " op=${k.opId}"
            is EventKind.SnapshotPersistFailed -> head + " op=${k.opId}"
            is EventKind.JournalPersisted -> head + " op=${k.opId}"
            is EventKind.JournalPersistFailed -> head + " op=${k.opId}"
            is EventKind.OperationIssued -> head + " op=${k.opId}"
            is EventKind.OperationIndeterminate -> head + " op=${k.opId}"
            is EventKind.OperationVerified -> head + " op=${k.opId} obs=${obs(k.observation)}"
            is EventKind.OperationFailedNoEffect -> head + " op=${k.opId} obs=${k.observation?.canonical ?: "-"}"
            is EventKind.ProcessRestarted -> head + " fg=${k.foregroundTarget?.ifEmpty { "-" } ?: "?"}"
            else -> head
        }
    }
