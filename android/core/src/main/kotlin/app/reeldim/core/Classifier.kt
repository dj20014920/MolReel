package app.reeldim.core

import java.text.Normalizer
import java.util.Locale

/** Structured fields an adapter could read from a posted notification. Never persisted. */
data class NotificationContent(
    val packageName: String,
    val personalProfile: Boolean = true,
    val isGroupSummary: Boolean = false,
    val text: String? = null,
    val bigText: String? = null,
    /** MessagingStyle message bodies, oldest first. */
    val messages: List<String> = emptyList(),
)

/**
 * `pattern` is matched against normalized text; `{*}` stands for one or more characters (e.g. a sender name,
 * which is never itself evidence of a reel).
 */
data class ReelTemplate(val id: String, val language: String, val pattern: String, val verified: Boolean)

/** Production passes only verified templates; an empty list classifies nothing as a reel. */
class Classifier(templates: List<ReelTemplate>) {
    private val patterns: List<List<IntArray>> = templates.map { t ->
        normalize(t.pattern).split("{*}").map { scalars(it) }
    }

    fun classify(n: NotificationContent): Classification {
        if (n.packageName != INSTAGRAM_PACKAGE || !n.personalProfile) return Classification.NON_REEL
        if (n.isGroupSummary) return Classification.GROUP_AMBIGUOUS
        val bodies = (if (n.messages.isEmpty()) listOf(n.bigText ?: n.text ?: "") else n.messages)
            .map(::normalize).filter { it.isNotEmpty() }
        val latest = bodies.lastOrNull() ?: return Classification.UNKNOWN
        val latestClass = classifyText(latest)
        if (latestClass != Classification.REEL_SHARE) return latestClass
        // A conversation mixing a reel with other messages is not proof that the tap was for the reel.
        return if (bodies.dropLast(1).all { classifyText(it) == Classification.REEL_SHARE }) {
            Classification.REEL_SHARE
        } else {
            Classification.GROUP_AMBIGUOUS
        }
    }

    internal fun classifyText(normalized: String): Classification {
        val text = scalars(normalized)
        if (patterns.any { glob(it, text) }) return Classification.REEL_SHARE
        return if (detectLanguage(text) in SUPPORTED_LANGUAGES) Classification.NON_REEL else Classification.UNKNOWN
    }

    companion object {
        val SUPPORTED_LANGUAGES = setOf("ko", "en")

        /** A registration suggestion, not a verified template until the user confirms it. */
        fun registrationPattern(sender: String?, notification: NotificationContent): String? {
            if (notification.packageName != INSTAGRAM_PACKAGE || !notification.personalProfile || notification.isGroupSummary) return null
            val bodies = (if (notification.messages.isEmpty()) listOf(notification.bigText ?: notification.text ?: "") else notification.messages)
                .map(::normalize)
                // Instagram may prefix the text with an empty thumbnail; later empty/mixed messages remain ambiguous.
                .dropWhile { it.isEmpty() }
            val body = bodies.lastOrNull()?.takeIf { it.isNotEmpty() } ?: return null
            if (bodies.any { it != body } || "{*}" in body) return null
            // Observed Galaxy notification: the sender is only in EXTRA_TITLE, not the body.
            // Keep this literal; a sender wildcard would require characters that are not present.
            if (body == "회원님에게 릴스를 보냈습니다") return body
            val name = sender?.let(::normalize)?.takeIf { it.isNotEmpty() } ?: return null
            return if (name in body) body.replace(name, "{*}").takeIf { it != "{*}" } else null
        }

        private val WHITESPACE: Set<Int> =
            setOf(0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000) +
                (0x2000..0x200A)

        /** NFKC, lowercase, collapsed whitespace — identical to the Swift Classifier.normalize. */
        fun normalize(s: String): String {
            val folded = Normalizer.normalize(s, Normalizer.Form.NFKC).lowercase(Locale.ROOT)
            val out = StringBuilder()
            var pendingSpace = false
            folded.codePoints().forEach { cp ->
                if (cp in WHITESPACE) {
                    pendingSpace = out.isNotEmpty()
                } else {
                    if (pendingSpace) out.append(' ')
                    pendingSpace = false
                    out.appendCodePoint(cp)
                }
            }
            return out.toString()
        }

        internal fun scalars(s: String): IntArray = s.codePoints().toArray()

        private fun isHangul(v: Int) = v in 0xAC00..0xD7A3 || v in 0x1100..0x11FF || v in 0x3130..0x318F

        /** "ko" if any Hangul, "en" if only ASCII with at least one Latin letter, otherwise unknown. */
        internal fun detectLanguage(text: IntArray): String? {
            if (text.any(::isHangul)) return "ko"
            if (text.all { it < 0x80 } && text.any { it in 0x61..0x7A }) return "en"
            return null
        }

        /** Full-string match; each wildcard between literal parts consumes at least one scalar. */
        internal fun glob(parts: List<IntArray>, text: IntArray): Boolean {
            fun eq(from: Int, part: IntArray) = from >= 0 && from + part.size <= text.size &&
                part.indices.all { text[from + it] == part[it] }

            fun match(p: Int, from: Int): Boolean {
                val part = parts[p]
                if (p == parts.size - 1) {
                    return text.size - from >= part.size && eq(text.size - part.size, part) &&
                        (if (p == 0) text.size == part.size else text.size - part.size >= from)
                }
                if (p == 0) {
                    if (!eq(0, part)) return false
                    return match(1, part.size + 1)
                }
                var i = from
                while (i + part.size <= text.size) {
                    if (eq(i, part) && match(p + 1, i + part.size + 1)) return true
                    i += 1
                }
                return false
            }
            return match(0, 0)
        }
    }
}
