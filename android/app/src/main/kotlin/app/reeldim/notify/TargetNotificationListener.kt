package app.reeldim.notify

import android.app.Notification
import android.content.ComponentName
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Parcelable
import android.os.PowerManager
import android.os.Process
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import app.reeldim.ReelDimApplication
import app.reeldim.core.Classifier
import app.reeldim.core.Classification
import app.reeldim.core.EventKind
import app.reeldim.core.NotificationContent
import app.reeldim.core.NotificationInfo
import app.reeldim.core.Readiness
import app.reeldim.core.RemovalReason
import app.reeldim.core.Target
import app.reeldim.engine.AndroidEnvironmentContext
import app.reeldim.engine.Capability
import app.reeldim.engine.EnvironmentObservation
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Multi-target notification listener.
 *
 * Verified-wording targets (the Instagram preset) keep the original candidate/click path and read the body only
 * to classify a reel share. Generic targets contribute only package name, key, and generation; their notification
 * text is never read. See 01 §5.3–5.4 and 03 §notification triggers.
 */
open class TargetNotificationListener : NotificationListenerService() {
    private val app get() = application as ReelDimApplication
    private val handler = Handler(Looper.getMainLooper())

    override fun onListenerConnected() {
        connected = true
        Capability.refresh(this, app.engine)
        val targets = app.engine.state().settings.targets
        // Rebuild verified-wording candidates from what is active now; generic targets must not re-dim on reconnect.
        activeNotifications?.forEach { sbn ->
            val target = targets.firstOrNull { it.id == sbn.packageName } ?: return@forEach
            if (target.verifiedWording) posted(sbn, fromActiveList = true)
        }
    }

    override fun onListenerDisconnected() {
        connected = false
        Capability.refresh(this, app.engine)
        // The system does not always rebind on its own; retry once, then let the setup screen guide the user.
        handler.postDelayed({
            runCatching { requestRebind(ComponentName(this, ReelListener::class.java)) }
        }, 1_000)
    }

    override fun onDestroy() {
        connected = false
        handler.removeCallbacksAndMessages(null)
        Capability.refresh(this, app.engine)
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap?) = posted(sbn, rankingMap)

    override fun onNotificationRemoved(sbn: StatusBarNotification, rankingMap: RankingMap?, reason: Int) {
        val target = app.engine.state().settings.targets.firstOrNull { it.id == sbn.packageName } ?: return
        // Restoration must run even when readiness is not READY, so the removal path skips the capability gate.
        if (target.verifiedWording) Capability.refresh(this, app.engine)
        app.engine.dispatch(
            EventKind.NotificationRemoved(keyOf(sbn), generationOf(sbn), reasonOf(reason), sbn.packageName),
        )
    }

    private fun posted(sbn: StatusBarNotification, rankingMap: RankingMap? = null, fromActiveList: Boolean = false) {
        val target = app.engine.state().settings.targets.firstOrNull { it.id == sbn.packageName } ?: return
        if (target.verifiedWording) postedVerified(sbn, target, fromActiveList) else postedGeneric(sbn, rankingMap, fromActiveList)
    }

    /** Any heads-up notification from the selected app starts a banner-window dim; content is not inspected. */
    private fun postedGeneric(sbn: StatusBarNotification, rankingMap: RankingMap?, fromActiveList: Boolean) {
        if (fromActiveList) return
        if (!isInteractive()) return
        if (!showsHeadsUp(sbn, rankingMap)) return
        if (app.engine.persistenceUnavailable) return
        if (app.engine.state().readiness != Readiness.READY) {
            Capability.refresh(this, app.engine)
            if (app.engine.state().readiness != Readiness.READY) return
        }
        app.engine.dispatch(
            EventKind.NotificationUpdated(
                NotificationInfo(
                    packageName = sbn.packageName,
                    personalProfile = sbn.user == Process.myUserHandle(),
                    key = keyOf(sbn),
                    generation = generationOf(sbn),
                    classification = Classification.NOT_REQUIRED,
                    isGroupSummary = sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
                    targetId = sbn.packageName,
                ),
            ),
        )
    }

    private fun postedVerified(sbn: StatusBarNotification, target: Target, fromActiveList: Boolean) {
        val observation = Capability.refresh(this, app.engine)
        if (observation == EnvironmentObservation.CHANGED || observation == EnvironmentObservation.LEGACY_UNVERIFIABLE) {
            RecentNotifications.clear()
        }
        if (observation == EnvironmentObservation.UNAVAILABLE) return
        val environment = AndroidEnvironmentContext.capture(this, app.engine.installationId) ?: return
        val proofGeneration = app.engine.environmentProofGeneration(environment) ?: return
        val extras = sbn.notification.extras
        val selection = app.engine.senderSelection()
        if (app.engine.persistenceUnavailable) return
        val sender = senderOf(sbn)
        val content = NotificationContent(
            packageName = sbn.packageName,
            personalProfile = sbn.user == Process.myUserHandle(),
            isGroupSummary = sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
            text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            messages = messages(extras),
        )
        if (!fromActiveList || observation !in REVALIDATION_OBSERVATIONS) {
            RecentNotifications.remember(
                extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(), content,
                environment.key(), proofGeneration, sender, selection.generation,
            )
        }
        if (app.engine.persistenceUnavailable || app.engine.state().readiness != Readiness.READY) return
        val verifiedTemplates = app.engine.templates(environment).filter { it.verified }
        val classification = Classifier(verifiedTemplates).classify(content)
        app.engine.dispatch(
            EventKind.NotificationUpdated(
                NotificationInfo(
                    sbn.packageName, content.personalProfile, keyOf(sbn), generationOf(sbn),
                    classification, content.isGroupSummary, target.id,
                ),
            ),
            senderEvidence = SenderEvidence(sender, selection.generation),
        )
    }

    private fun isInteractive(): Boolean =
        getSystemService(PowerManager::class.java)?.isInteractive ?: true

    /**
     * The trigger is "a banner appears". Android exposes no banner callback, so require a channel that can show a
     * heads-up notification and exclude ongoing/foreground-service/group-summary notifications. Ranking belongs
     * to the posting package; NotificationManager.getNotificationChannel would query our own package instead.
     * Unknown rankings fail closed. Even a permitted ranking is only a banner eligibility estimate.
     */
    private fun showsHeadsUp(sbn: StatusBarNotification, rankingMap: RankingMap?): Boolean {
        if (sbn.isOngoing) return false
        val flags = sbn.notification.flags
        if (flags and Notification.FLAG_FOREGROUND_SERVICE != 0) return false
        if (flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        val ranking = Ranking()
        if (rankingMap?.getRanking(sbn.key, ranking) != true) return false
        return BannerPolicy.allows(
            ranking.importance, ranking.matchesInterruptionFilter(), ranking.suppressedVisualEffects,
            ranking.isAmbient, ranking.isSuspended,
        )
    }

    private fun senderOf(sbn: StatusBarNotification): SenderIdentity? =
        notificationSender(sbn.notification, sbn.user == Process.myUserHandle(), app.hmacKey)

    @Suppress("DEPRECATION")
    private fun messages(extras: Bundle): List<String> =
        (extras.getParcelableArray(Notification.EXTRA_MESSAGES) ?: emptyArray<Parcelable>())
            .mapNotNull { (it as? Bundle)?.getCharSequence("text")?.toString() }

    /** Raw notification keys can contain account identifiers, so only a local HMAC is kept (01 §4.1). */
    private fun keyOf(sbn: StatusBarNotification): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(app.hmacKey, "HmacSHA256"))
        return mac.doFinal(sbn.key.toByteArray()).joinToString("") { "%02x".format(it) }.take(32)
    }

    /** Changes when the app re-posts under the same key, so a stale classification cannot be clicked. */
    private fun generationOf(sbn: StatusBarNotification): Int = notificationGeneration(sbn.postTime, sbn.notification.`when`)

    private fun reasonOf(reason: Int): RemovalReason = when (reason) {
        REASON_CLICK -> RemovalReason.CLICK
        REASON_CANCEL -> RemovalReason.CANCEL
        REASON_CANCEL_ALL -> RemovalReason.CANCEL_ALL
        REASON_APP_CANCEL, REASON_APP_CANCEL_ALL -> RemovalReason.APP_CANCEL
        REASON_GROUP_SUMMARY_CANCELED -> RemovalReason.GROUP_SUMMARY_CANCELED
        else -> RemovalReason.OTHER
    }

    companion object {
        private val REVALIDATION_OBSERVATIONS = setOf(
            EnvironmentObservation.CHANGED,
            EnvironmentObservation.REVALIDATION_PENDING,
            EnvironmentObservation.LEGACY_UNVERIFIABLE,
        )

        @Volatile
        var connected = false
            private set
    }
}

/** Public Android notification fields only; a title is never promoted to account identity. */
@Suppress("DEPRECATION")
fun notificationSender(notification: Notification, personalProfile: Boolean, secret: ByteArray): SenderIdentity? =
    if (android.os.Build.VERSION.SDK_INT < 30) null else try {
        val extras = notification.extras
        if (extras.getString(Notification.EXTRA_TEMPLATE) != Notification.MessagingStyle::class.java.name) null
        else SenderPolicy.identity(
            personalProfile = personalProfile,
            groupSummary = notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
            groupConversation = extras.get(Notification.EXTRA_IS_GROUP_CONVERSATION) as? Boolean,
            conversationTitle = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)?.toString(),
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            people = Notification.MessagingStyle.Message.getMessagesFromBundleArray(
                extras.getParcelableArray(Notification.EXTRA_MESSAGES) ?: emptyArray<Parcelable>(),
            ).map { it.senderPerson?.let { person -> person.key to person.name?.toString() } ?: (null to null) },
            secret = secret,
        )
    } catch (_: RuntimeException) {
        null
    }

/**
 * The last few Instagram notifications, in memory only and never persisted (FR-14), so the user can point at
 * a real reel-share notification and register its wording with the sender removed.
 */
object RecentNotifications {
    data class Item(
        val sender: String?,
        val content: NotificationContent,
        val environmentKey: String,
        val proofGeneration: String,
        val senderIdentity: SenderIdentity? = null,
        val selectionGeneration: String = "",
    )

    private const val LIMIT = 5
    private val items = ArrayDeque<Item>()

    @Synchronized
    fun remember(
        sender: String?,
        content: NotificationContent,
        environmentKey: String,
        proofGeneration: String,
        senderIdentity: SenderIdentity? = null,
        selectionGeneration: String = "",
    ) {
        items.addFirst(Item(sender, content, environmentKey, proofGeneration, senderIdentity, selectionGeneration))
        while (items.size > LIMIT) items.removeLast()
    }

    @Synchronized
    fun snapshot(): List<Item> = items.toList()

    @Synchronized
    fun clear() = items.clear()

    /** Use the same body selection as classification; never persist the title/sender. */
    fun template(item: Item): String? = Classifier.registrationPattern(item.sender, item.content)
}
