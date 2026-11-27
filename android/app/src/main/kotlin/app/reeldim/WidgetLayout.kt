package app.reeldim

import org.json.JSONArray

/**
 * What each of the widget's 8 tiles shows, as slot codes (the same on the iPhone): "auto", "all", "quiet", "add", "empty",
 * "app:<id>". A per-widget override also has "follow" (= use the app's layout for that tile). The small widget uses the
 * first 4 tiles, the medium one all 8. All "auto" (the default) draws today's widget: ALL, the apps in list order, "+",
 * and with Pro the going-out tile last. Pure, so the rules are host-testable.
 */
object WidgetLayout {
    const val COUNT = 8
    val DEFAULT: List<String> = List(COUNT) { "auto" }
    private val KINDS = setOf("auto", "all", "quiet", "add", "empty")

    private fun valid(code: String) = code in KINDS || (code.startsWith("app:") && code.length > 4)

    /** A layout is exactly 8 known codes; anything else (damaged, old, short) reads as the default, never a blank widget. */
    fun clean(codes: List<String>?): List<String> = if (codes != null && codes.size == COUNT && codes.all(::valid)) codes else DEFAULT

    fun isDefault(codes: List<String>) = codes == DEFAULT

    /** Per-widget codes laid over [base]; "follow" keeps the base tile. A damaged or missing override changes nothing. */
    fun overlaid(base: List<String>, overrides: List<String>?): List<String> {
        if (overrides == null || overrides.size != COUNT || !overrides.all { it == "follow" || valid(it) }) return base
        return base.indices.map { if (overrides[it] == "follow") base[it] else overrides[it] }
    }

    /**
     * What the first [count] tiles show: "all" | "quiet" | "add" | "empty" | "app:<id>". [apps] are the ids in list order,
     * [quiet] = Pro is on (the going-out tile fills the last automatic tile unless one was chosen by hand).
     */
    fun items(codes: List<String>, count: Int, apps: List<String>, quiet: Boolean): List<String> {
        // A tile naming an app that is no longer in the list behaves as automatic.
        val slots = clean(codes).take(count).map { if (it.startsWith("app:") && it.removePrefix("app:") !in apps) "auto" else it }.toMutableList()
        if (quiet && "quiet" !in slots) slots.lastIndexOf("auto").takeIf { it >= 0 }?.let { slots[it] = "quiet" }
        val chosen = slots.filter { it.startsWith("app:") }.toSet()
        val fill = ArrayDeque<String>()
        if ("all" !in slots) fill.add("all")
        apps.map { "app:$it" }.filter { it !in chosen }.forEach(fill::add)
        return slots.map { if (it == "auto") fill.removeFirstOrNull() ?: "add" else it }
    }

    fun encode(codes: List<String>): String = JSONArray(codes).toString()

    fun decode(text: String?): List<String> = clean(strings(text))

    /** An override of 8 known codes or "follow"; null when absent or damaged. */
    fun decodeOverride(text: String?): List<String>? =
        strings(text)?.takeIf { it.size == COUNT && it.all { c -> c == "follow" || valid(c) } }

    private fun strings(text: String?): List<String>? = runCatching {
        val a = JSONArray(text ?: return null)
        (0 until a.length()).map { a.getString(it) }
    }.getOrNull()
}
