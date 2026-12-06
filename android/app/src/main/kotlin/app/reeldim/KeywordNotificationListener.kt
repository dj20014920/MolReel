package app.reeldim

import android.app.Notification
import android.app.Person
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Parcelable
import android.os.SystemClock
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Watches notifications only for registered keyword-mode apps, checks them in memory against the user's local
 * keyword list, and notifies [DimService] only when the user actually taps a matched notification (`REASON_CLICK`).
 * Notification text is never saved or sent anywhere.
 */
class KeywordNotificationListener : NotificationListenerService() {
    private lateinit var prefs: Prefs
    private val main = Handler(Looper.getMainLooper())
    @Volatile
    private var rules: Map<String, List<String>> = emptyMap()
    @Volatile
    private var active: Boolean = false
    private var connected: Boolean = false
    private var rebindAttempt: Int = 0

    private val onPrefs = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == null || key in RELEVANT_KEYS) {
            refreshRules(rescan = connected)
        }
    }

    private fun refreshRules(rescan: Boolean = true) {
        val nextRules = prefs.activeKeywordRules()
        val changed = nextRules != rules
        rules = nextRules
        active = nextRules.isNotEmpty()
        KeywordBridge.pruneToWatched(nextRules.keys)
        if (rescan && changed) {
            rescanActiveNotifications()
        }
    }

    private fun rescanActiveNotifications() {
        KeywordBridge.clearMatchesOnly()
        val currentRules = rules
        if (!active || currentRules.isEmpty()) return
        runCatching { activeNotifications }.getOrNull()?.forEach { sbn ->
            val kws = currentRules[sbn.packageName] ?: return@forEach
            KeywordBridge.onNotificationPosted(
                key = sbn.key,
                pkg = sbn.packageName,
                texts = extractTexts(sbn),
                keywords = kws,
                watchedPkgs = currentRules.keys,
                groupKey = sbn.groupKey,
            )
        }
    }

    override fun onListenerConnected() {
        connected = true
        rebindAttempt = 0
        main.removeCallbacksAndMessages(null)
        prefs = Prefs(this)
        prefs.listen(onPrefs)
        refreshRules(rescan = true)
    }

    override fun onListenerDisconnected() {
        connected = false
        active = false
        rules = emptyMap()
        KeywordBridge.clearMatchesOnly()
        val delayMs = REBIND_DELAYS_MS.getOrElse(rebindAttempt) { REBIND_DELAYS_MS.last() }
        rebindAttempt++
        main.postDelayed({
            runCatching { requestRebind(component(this)) }
        }, delayMs)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap?) {
        if (!::prefs.isInitialized || !active) return
        val currentRules = rules
        val kws = currentRules[sbn.packageName] ?: return
        if (kws.isEmpty()) return
        KeywordBridge.onNotificationPosted(
            key = sbn.key,
            pkg = sbn.packageName,
            texts = extractTexts(sbn),
            keywords = kws,
            watchedPkgs = currentRules.keys,
            groupKey = sbn.groupKey,
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification, rankingMap: RankingMap?, reason: Int) {
        if (!::prefs.isInitialized) return
        val pkg = sbn.packageName
        val currentRules = rules
        val kws = currentRules[pkg]
        val isClick = reason == REASON_CLICK
        val isGroupSummaryCanceled = reason == REASON_GROUP_SUMMARY_CANCELED
        val isSummary = (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0
        val suppressedAtHome = DimDecider.suppressKeywordAtHome(prefs.pro, System.currentTimeMillis())
        val allowArming = active && !kws.isNullOrEmpty() && !suppressedAtHome
        KeywordBridge.onNotificationRemoved(
            key = sbn.key,
            pkg = pkg,
            isClick = isClick,
            isGroupSummary = isSummary,
            nowMs = SystemClock.elapsedRealtime(),
            groupKey = sbn.groupKey,
            isGroupSummaryCanceled = isGroupSummaryCanceled,
            allowArming = allowArming,
        )
    }

    override fun onDestroy() {
        connected = false
        main.removeCallbacksAndMessages(null)
        if (::prefs.isInitialized) prefs.stopListening(onPrefs)
        KeywordBridge.clearMatchesOnly()
        super.onDestroy()
    }

    private fun extractTexts(sbn: StatusBarNotification): List<CharSequence?> {
        val extras: Bundle = sbn.notification.extras ?: return emptyList()
        val texts = ArrayList<CharSequence?>(10)
        texts.add(extras.getCharSequence(Notification.EXTRA_TITLE))
        texts.add(extras.getCharSequence(Notification.EXTRA_TITLE_BIG))
        texts.add(extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE))
        texts.add(extras.getCharSequence(Notification.EXTRA_SUB_TEXT))
        texts.add(extras.getCharSequence(Notification.EXTRA_TEXT))
        texts.add(extras.getCharSequence(Notification.EXTRA_BIG_TEXT))
        extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach { texts.add(it) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            @Suppress("DEPRECATION")
            val selfPerson: Person? = extras.getParcelable(Notification.EXTRA_MESSAGING_PERSON)
            @Suppress("DEPRECATION")
            val rawMessages: Array<out Parcelable>? = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
            Notification.MessagingStyle.Message.getMessagesFromBundleArray(rawMessages).forEach { msg ->
                if (!isSelfPerson(msg.senderPerson, selfPerson)) {
                    texts.add(msg.senderPerson?.name)
                    texts.add(msg.text)
                }
            }
        }
        return texts
    }

    private fun isSelfPerson(sender: Person?, self: Person?): Boolean {
        if (sender == null || self == null) return false
        if (!sender.key.isNullOrEmpty() && sender.key == self.key) return true
        return sender.key.isNullOrEmpty() && self.key.isNullOrEmpty() &&
            !sender.name.isNullOrEmpty() && sender.name == self.name
    }

    companion object {
        private val REBIND_DELAYS_MS = longArrayOf(1_000L, 3_000L, 10_000L)
        private val RELEVANT_KEYS = setOf(
            Prefs.APPS,
            Prefs.OFF,
            Prefs.ENABLED,
            Prefs.CONSENT,
            Prefs.NOTIFY_CONSENT,
            Prefs.APP_MODES,
            Prefs.APP_KEYWORDS,
            Prefs.PRO,
        )

        fun component(context: Context) = ComponentName(context, KeywordNotificationListener::class.java)

        /** On in Settings › Notification access. */
        fun isOn(context: Context): Boolean {
            val on = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
            val me = component(context)
            return on.split(':').any { ComponentName.unflattenFromString(it) == me }
        }
    }
}
