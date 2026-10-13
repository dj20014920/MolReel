package app.reeldim.notify

import android.app.Notification
import android.os.Bundle
import android.os.Parcelable
import android.os.Process
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import app.reeldim.ReelDimApplication
import app.reeldim.core.Classifier
import app.reeldim.core.EventKind
import app.reeldim.core.INSTAGRAM_PACKAGE
import app.reeldim.core.NotificationContent
import app.reeldim.core.NotificationInfo
import app.reeldim.core.RemovalReason
import app.reeldim.engine.Capability
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Posted notifications only update candidates; only a removal with REASON_CLICK for the same key and
 * generation can start a session (01 §5.4). Other apps' notifications are never read.
 */
class ReelListener : NotificationListenerService() {
    private val app get() = application as ReelDimApplication

    override fun onListenerConnected() {
        connected = true
        Capability.refresh(this, app.engine)
        // Rebuild candidates from what is active now; past clicks are never replayed (TC-AND-019).
        activeNotifications?.forEach(::posted)
    }

    override fun onListenerDisconnected() {
        connected = false
        Capability.refresh(this, app.engine)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = posted(sbn)

    override fun onNotificationRemoved(sbn: StatusBarNotification, rankingMap: RankingMap?, reason: Int) {
        if (sbn.packageName != INSTAGRAM_PACKAGE) return
        app.engine.dispatch(EventKind.NotificationRemoved(keyOf(sbn), generationOf(sbn), reasonOf(reason)))
    }

    private fun posted(sbn: StatusBarNotification) {
        if (sbn.packageName != INSTAGRAM_PACKAGE) return
        val extras = sbn.notification.extras
        val content = NotificationContent(
            packageName = sbn.packageName,
            personalProfile = sbn.user == Process.myUserHandle(),
            isGroupSummary = sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0,
            text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            messages = messages(extras),
        )
        RecentNotifications.remember(extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(), content)
        val classification = Classifier(app.engine.storage.templates()).classify(content)
        app.engine.dispatch(
            EventKind.NotificationUpdated(
                NotificationInfo(sbn.packageName, content.personalProfile, keyOf(sbn), generationOf(sbn), classification, content.isGroupSummary),
            ),
        )
    }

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

    /** Changes when Instagram re-posts under the same key, so a stale classification cannot be clicked. */
    private fun generationOf(sbn: StatusBarNotification): Int = (sbn.postTime xor sbn.notification.`when`).hashCode()

    private fun reasonOf(reason: Int): RemovalReason = when (reason) {
        REASON_CLICK -> RemovalReason.CLICK
        REASON_CANCEL -> RemovalReason.CANCEL
        REASON_CANCEL_ALL -> RemovalReason.CANCEL_ALL
        REASON_APP_CANCEL, REASON_APP_CANCEL_ALL -> RemovalReason.APP_CANCEL
        REASON_GROUP_SUMMARY_CANCELED -> RemovalReason.GROUP_SUMMARY_CANCELED
        else -> RemovalReason.OTHER
    }

    companion object {
        @Volatile
        var connected = false
            private set
    }
}

/**
 * The last few Instagram notifications, in memory only and never persisted (FR-14), so the user can point at
 * a real reel-share notification and register its wording with the sender removed.
 */
object RecentNotifications {
    data class Item(val sender: String?, val content: NotificationContent)

    private const val LIMIT = 5
    private val items = ArrayDeque<Item>()

    @Synchronized
    fun remember(sender: String?, content: NotificationContent) {
        items.addFirst(Item(sender, content))
        while (items.size > LIMIT) items.removeLast()
    }

    @Synchronized
    fun snapshot(): List<Item> = items.toList()

    /** Normalized body with every occurrence of the sender replaced by the wildcard. */
    fun template(item: Item): String? {
        val body = Classifier.normalize(item.content.bigText ?: item.content.text ?: item.content.messages.lastOrNull() ?: return null)
        val sender = item.sender?.let(Classifier::normalize)?.takeIf { it.isNotEmpty() } ?: return null
        if (sender !in body) return null
        return body.replace(sender, "{*}")
    }
}
