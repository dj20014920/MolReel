package app.reeldim.notify

import android.app.NotificationManager

/** Ranking is an eligibility estimate, never proof that SystemUI actually displayed a banner. */
object BannerPolicy {
    fun allows(
        importance: Int?, interruptionAllowed: Boolean, suppressedVisualEffects: Int,
        ambient: Boolean, suspended: Boolean,
    ): Boolean = importance != null && importance >= NotificationManager.IMPORTANCE_HIGH &&
        interruptionAllowed && !ambient && !suspended &&
        suppressedVisualEffects and NotificationManager.Policy.SUPPRESSED_EFFECT_PEEK == 0
}
