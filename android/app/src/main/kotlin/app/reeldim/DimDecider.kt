package app.reeldim

enum class AppMode(val raw: String) {
    OPEN("open"),
    KEYWORD("keyword"),
    AWAY("away");

    companion object {
        fun fromRaw(raw: String?): AppMode = entries.firstOrNull { it.raw == raw } ?: OPEN
    }
}

/** Pure per-app dimming decision for Android. */
object DimDecider {
    fun shouldDim(
        enabled: Boolean,
        activeIds: List<String>,
        appId: String,
        mode: AppMode,
        pro: ProState,
        nowMs: Long,
        awayIds: Set<String>,
        keywordSessionActive: Boolean,
        hasKeywords: Boolean = true,
    ): Boolean {
        if (!enabled) return false
        if (!pro.allowsTarget(activeIds, appId, nowMs, awayIds)) return false
        return when (mode) {
            AppMode.OPEN -> !(pro.awayOnly && pro.hasPro(nowMs) && pro.place == Place.HOME)
            AppMode.AWAY -> pro.place != Place.HOME
            AppMode.KEYWORD -> {
                if (!hasKeywords) return false
                if (pro.hasPro(nowMs) && pro.place == Place.HOME) return false
                keywordSessionActive
            }
        }
    }

    /** Policy A1: keyword notifications are ignored for active Pro users while at home. */
    fun suppressKeywordAtHome(pro: ProState, nowMs: Long): Boolean =
        pro.hasPro(nowMs) && pro.place == Place.HOME
}
