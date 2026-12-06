package app.reeldim

/** Pure keyword matching and notification-click session tracking, host-testable without Android. */
object KeywordMatcher {
    const val MAX_KEYWORDS = 30
    const val CLICK_TTL_MS = 60_000L
    const val SUMMARY_CANCEL_GRACE_MS = 2_000L

    fun clean(list: List<String>): List<String> {
        val seen = HashSet<String>()
        val out = ArrayList<String>(minOf(list.size, MAX_KEYWORDS))
        for (raw in list) {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) continue
            val key = trimmed.lowercase()
            if (seen.add(key)) {
                out.add(trimmed)
                if (out.size >= MAX_KEYWORDS) break
            }
        }
        return out
    }

    fun matches(texts: List<CharSequence?>, keywords: List<String>): Boolean {
        if (keywords.isEmpty()) return false
        for (raw in texts) {
            if (raw.isNullOrBlank()) continue
            val text = raw.toString()
            if (keywords.any { text.contains(it, ignoreCase = true) }) return true
        }
        return false
    }
}

class KeywordClickTracker {
    private data class MatchedNotification(val pkg: String, val groupKey: String?)

    private val matched = LinkedHashMap<String, MatchedNotification>()
    private val armedClicks = LinkedHashMap<String, Long>()
    private val recentSummaryCanceled = LinkedHashMap<Pair<String, String?>, Long>()
    private var activeSessionPkg: String? = null

    fun onNotificationPosted(
        key: String,
        pkg: String,
        texts: List<CharSequence?>,
        keywords: List<String>,
        watchedPkgs: Set<String>,
        groupKey: String? = null,
    ) {
        if (pkg !in watchedPkgs || keywords.isEmpty()) {
            matched.remove(key)
            return
        }
        if (KeywordMatcher.matches(texts, keywords)) {
            if (matched.size >= MAX_TRACKED && key !in matched) {
                matched.keys.firstOrNull()?.let { matched.remove(it) }
            }
            matched[key] = MatchedNotification(pkg, groupKey)
        } else {
            matched.remove(key)
        }
    }

    /**
     * Returns true only when the user actually tapped a keyword-matched notification
     * (or tapped a group summary in the same notification group).
     */
    fun onNotificationRemoved(
        key: String,
        pkg: String,
        isClick: Boolean,
        isGroupSummary: Boolean,
        nowMs: Long,
        groupKey: String? = null,
        isGroupSummaryCanceled: Boolean = false,
        allowArming: Boolean = true,
    ): Boolean {
        val removed = matched.remove(key)
        if (!allowArming) return false

        val resolvedGroup = groupKey ?: removed?.groupKey
        if (isGroupSummaryCanceled && !isClick) {
            if (removed != null) {
                pruneSummaryCanceled(nowMs)
                recentSummaryCanceled[pkg to resolvedGroup] = nowMs
            }
            return false
        }

        val exactMatch = removed != null
        val summaryMatch = isGroupSummary && isClick && (
            matched.values.any { it.pkg == pkg && it.groupKey == resolvedGroup } ||
                consumeRecentSummaryCancel(pkg, resolvedGroup, nowMs)
            )
        if (isClick && (exactMatch || summaryMatch)) {
            armedClicks[pkg] = nowMs + KeywordMatcher.CLICK_TTL_MS
            return true
        }
        return false
    }

    fun hasArmedClick(pkg: String, nowMs: Long): Boolean {
        pruneExpiredClicks(nowMs)
        val until = armedClicks[pkg] ?: return false
        return nowMs <= until
    }

    /** Called when an app's activity comes to the front. Returns whether this visit should dim. */
    fun onAppEntered(pkg: String, nowMs: Long): Boolean {
        if (hasArmedClick(pkg, nowMs)) {
            armedClicks.remove(pkg)
            activeSessionPkg = pkg
            return true
        }
        if (activeSessionPkg == pkg) return true
        activeSessionPkg = null
        return false
    }

    fun onAppLeft(newPkg: String?) {
        if (newPkg != activeSessionPkg) activeSessionPkg = null
    }

    fun onForegroundClick(pkg: String, nowMs: Long): Boolean {
        if (!hasArmedClick(pkg, nowMs)) return false
        armedClicks.remove(pkg)
        activeSessionPkg = pkg
        return true
    }

    fun isSessionActive(pkg: String): Boolean = activeSessionPkg == pkg

    fun clearPackage(pkg: String, clearSession: Boolean = true) {
        val it = matched.entries.iterator()
        while (it.hasNext()) {
            if (it.next().value.pkg == pkg) it.remove()
        }
        val cancelIt = recentSummaryCanceled.entries.iterator()
        while (cancelIt.hasNext()) {
            if (cancelIt.next().key.first == pkg) cancelIt.remove()
        }
        armedClicks.remove(pkg)
        if (clearSession && activeSessionPkg == pkg) {
            activeSessionPkg = null
        }
    }

    fun pruneToWatched(watchedPkgs: Set<String>) {
        val it = matched.entries.iterator()
        while (it.hasNext()) {
            if (it.next().value.pkg !in watchedPkgs) it.remove()
        }
        val cancelIt = recentSummaryCanceled.entries.iterator()
        while (cancelIt.hasNext()) {
            if (cancelIt.next().key.first !in watchedPkgs) cancelIt.remove()
        }
        val clickIt = armedClicks.entries.iterator()
        while (clickIt.hasNext()) {
            if (clickIt.next().key !in watchedPkgs) clickIt.remove()
        }
        if (activeSessionPkg != null && activeSessionPkg !in watchedPkgs) {
            activeSessionPkg = null
        }
    }

    fun clearMatchesOnly() {
        matched.clear()
        recentSummaryCanceled.clear()
    }

    fun clear() {
        matched.clear()
        armedClicks.clear()
        recentSummaryCanceled.clear()
        activeSessionPkg = null
    }

    private fun pruneExpiredClicks(nowMs: Long) {
        val it = armedClicks.entries.iterator()
        while (it.hasNext()) {
            if (nowMs > it.next().value) it.remove()
        }
    }

    private fun pruneSummaryCanceled(nowMs: Long) {
        val it = recentSummaryCanceled.entries.iterator()
        while (it.hasNext()) {
            if (nowMs - it.next().value > KeywordMatcher.SUMMARY_CANCEL_GRACE_MS) it.remove()
        }
    }

    private fun consumeRecentSummaryCancel(pkg: String, groupKey: String?, nowMs: Long): Boolean {
        pruneSummaryCanceled(nowMs)
        val ts = recentSummaryCanceled.remove(pkg to groupKey) ?: return false
        return nowMs - ts <= KeywordMatcher.SUMMARY_CANCEL_GRACE_MS
    }

    companion object {
        private const val MAX_TRACKED = 200
    }
}

/** Main-process bridge between [KeywordNotificationListener] and [DimService]. */
object KeywordBridge {
    private val lock = Any()
    private val tracker = KeywordClickTracker()
    @Volatile
    private var clickListener: ((String) -> Unit)? = null

    fun setClickListener(listener: ((String) -> Unit)?) {
        clickListener = listener
    }

    fun onNotificationPosted(
        key: String,
        pkg: String,
        texts: List<CharSequence?>,
        keywords: List<String>,
        watchedPkgs: Set<String>,
        groupKey: String? = null,
    ) = synchronized(lock) {
        tracker.onNotificationPosted(key, pkg, texts, keywords, watchedPkgs, groupKey)
    }

    fun onNotificationRemoved(
        key: String,
        pkg: String,
        isClick: Boolean,
        isGroupSummary: Boolean,
        nowMs: Long,
        groupKey: String? = null,
        isGroupSummaryCanceled: Boolean = false,
        allowArming: Boolean = true,
    ): Boolean {
        val armed = synchronized(lock) {
            tracker.onNotificationRemoved(
                key = key,
                pkg = pkg,
                isClick = isClick,
                isGroupSummary = isGroupSummary,
                nowMs = nowMs,
                groupKey = groupKey,
                isGroupSummaryCanceled = isGroupSummaryCanceled,
                allowArming = allowArming,
            )
        }
        if (armed) clickListener?.invoke(pkg)
        return armed
    }

    fun hasArmedClick(pkg: String, nowMs: Long): Boolean = synchronized(lock) {
        tracker.hasArmedClick(pkg, nowMs)
    }

    fun onAppEntered(pkg: String, nowMs: Long): Boolean = synchronized(lock) {
        tracker.onAppEntered(pkg, nowMs)
    }

    fun onAppLeft(newPkg: String?) = synchronized(lock) {
        tracker.onAppLeft(newPkg)
    }

    fun onForegroundClick(pkg: String, nowMs: Long): Boolean = synchronized(lock) {
        tracker.onForegroundClick(pkg, nowMs)
    }

    fun isSessionActive(pkg: String): Boolean = synchronized(lock) {
        tracker.isSessionActive(pkg)
    }

    fun clearPackage(pkg: String, clearSession: Boolean = true) = synchronized(lock) {
        tracker.clearPackage(pkg, clearSession)
    }

    fun pruneToWatched(watchedPkgs: Set<String>) = synchronized(lock) {
        tracker.pruneToWatched(watchedPkgs)
    }

    fun clearMatchesOnly() = synchronized(lock) {
        tracker.clearMatchesOnly()
    }

    fun clear() = synchronized(lock) {
        tracker.clear()
    }
}
