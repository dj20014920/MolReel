package app.reeldim.core

/**
 * Local diagnostic history: result codes and random session ids only — no notification text,
 * names, links or tokens (FR-14). Retention is whichever limit is hit first: 200 records or 7 days.
 * Recovery journal entries live in RuntimeState and are never pruned by this TTL.
 */
data class DiagnosticRecord(val code: String, val sessionId: String?, val wallClockMs: Long)

class DiagnosticLog(records: List<DiagnosticRecord> = emptyList()) {
    private val items = records.toMutableList()
    val records: List<DiagnosticRecord> get() = items.toList()

    fun append(record: DiagnosticRecord, nowMs: Long) {
        items += record
        prune(nowMs)
    }

    fun prune(nowMs: Long) {
        items.removeAll { nowMs - it.wallClockMs > MAX_AGE_MS }
        if (items.size > MAX_EVENTS) repeat(items.size - MAX_EVENTS) { items.removeAt(0) }
    }

    companion object {
        const val MAX_EVENTS = 200
        const val MAX_AGE_MS = 7L * 24 * 60 * 60 * 1000
    }
}
