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
            "fg=${instagramForeground?.let(::flag) ?: "?"}",
            "ios_cand=${iosCandidate?.let { "${it.candidateId}@${it.observedAt}" } ?: "-"}",
            "and_cand=${androidCandidates.joinToString(",") { "${it.key}#${it.generation}" }}",
        )
        val s = session
        parts += if (s != null) {
            "session=${s.sessionId}:${s.state.name} stage=${s.stage?.name ?: "-"} rev=${s.configRevision} " +
                "target=${s.targetLevel} base=${s.baseline?.canonical ?: "-"} applied=${s.applied.canonical} " +
                "own=${flag(s.own.level)}${flag(s.own.mode)} op=${s.opId ?: "-"} cleanup=${flag(s.cleanupRequested)} " +
                "reset=${flag(s.resetRequested)}"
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
                "class=${k.info.classification.name} pkg=${k.info.packageName} " +
                "personal=${opt(k.info.personalProfile)} summary=${opt(k.info.isGroupSummary)}"
            is EventKind.NotificationRemoved -> head + " key=${k.key} gen=${k.generation} reason=${k.reason.name}"
            is EventKind.SettingsChanged -> head + " enabled=${opt(k.patch.enabled)} " +
                "target=${k.patch.targetBrightness?.let(::canonicalDouble) ?: "-"} " +
                "validity=${k.patch.iosValidityMs?.let(::canonicalDouble) ?: "-"} " +
                "consent=${opt(k.patch.androidTemporaryManualConsent)}"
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
            is EventKind.ProcessRestarted -> head + " fg=${k.instagramForeground?.let(::flag) ?: "?"}"
            else -> head
        }
    }
