package app.reeldim.core

/** Durable ownership data for the explicit, temporary brightness preview. */
data class BrightnessTestSnapshot(
    val original: BrightnessReading,
    val installationId: String?,
    val epoch: String?,
    val targetLevel: Int?,
)

enum class BrightnessTestRestoreDecision { REFUSE, ALREADY_RESTORED, RESTORE }

/** Only restores a preview automatically when the current value still matches a value it could have written. */
object BrightnessTestRecoveryPolicy {
    fun decide(
        snapshot: BrightnessTestSnapshot,
        current: BrightnessReading?,
        installationId: String,
        epoch: String,
        manuallyApproved: Boolean = false,
    ): BrightnessTestRestoreDecision {
        val original = snapshot.original
        if (snapshot.installationId != installationId || original.level !in 0..255 || original.mode == null) {
            return BrightnessTestRestoreDecision.REFUSE
        }
        if (current == null) return BrightnessTestRestoreDecision.REFUSE
        if (current == original) return BrightnessTestRestoreDecision.ALREADY_RESTORED
        if (manuallyApproved) return BrightnessTestRestoreDecision.RESTORE
        if (snapshot.epoch != epoch) return BrightnessTestRestoreDecision.REFUSE

        val target = snapshot.targetLevel?.takeIf { it in 0..255 } ?: return BrightnessTestRestoreDecision.REFUSE
        val expectedMode = if (original.level > target) BrightnessMode.MANUAL else original.mode
        return if (current == BrightnessReading(target, expectedMode)) {
            BrightnessTestRestoreDecision.RESTORE
        } else {
            BrightnessTestRestoreDecision.REFUSE
        }
    }
}
