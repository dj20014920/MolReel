package app.reeldim.notify

import app.reeldim.core.Classification
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** A notification provider's Person.key, NOT an Instagram account ID. Only its keyed digest is retained. */
data class SenderIdentity(val digest: String, val label: String)

data class SenderSelection(val selectedOnly: Boolean = false, val sender: SenderIdentity? = null, val generation: String)

data class SenderEvidence(val sender: SenderIdentity?, val generation: String)

/** Pure boundary policy; titles/display-name equality alone never authorize selected-only mode. */
object SenderPolicy {
    fun identity(
        personalProfile: Boolean,
        groupSummary: Boolean,
        groupConversation: Boolean?,
        conversationTitle: String?,
        title: String?,
        people: List<Pair<String?, String?>>,
        secret: ByteArray,
    ): SenderIdentity? {
        if (!personalProfile || groupSummary || groupConversation != false || !conversationTitle.isNullOrBlank() || people.isEmpty()) return null
        val unique = people.distinct().singleOrNull() ?: return null
        val key = unique.first?.takeIf { it.isNotBlank() && it.length <= 512 } ?: return null
        val label = unique.second?.takeIf { it.isNotBlank() && it.length <= 100 && it.none(Char::isISOControl) } ?: return null
        // Some providers synthesize keys from display names; those cannot distinguish duplicate names.
        if (key == label || title != label || secret.size != 32) return null
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(secret, "HmacSHA256"))
        val digest = mac.doFinal("sender-v1\u0000com.instagram.android\u0000personal\u0000$key".toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
        return SenderIdentity(digest, label)
    }

    fun permits(selection: SenderSelection, evidence: SenderEvidence?): Boolean {
        if (evidence != null && evidence.generation != selection.generation) return false
        if (!selection.selectedOnly) return true
        val selected = selection.sender ?: return false
        return evidence?.sender == selected && valid(selected)
    }

    fun valid(sender: SenderIdentity): Boolean =
        sender.digest.matches(Regex("[0-9a-f]{64}")) && sender.label.isNotBlank() &&
            sender.label.length <= 100 && sender.label.none(Char::isISOControl)

    fun classification(original: Classification, selection: SenderSelection, evidence: SenderEvidence?): Classification =
        if (permits(selection, evidence)) original else Classification.UNKNOWN
}
