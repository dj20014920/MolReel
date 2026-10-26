package app.reeldim.notify

import java.nio.ByteBuffer
import java.security.MessageDigest

/** Equality token, not a sequence number. XOR would collapse every postTime == when pair to zero. */
internal fun notificationGeneration(postTime: Long, whenTime: Long): Int {
    val timestamps = ByteBuffer.allocate(16).putLong(postTime).putLong(whenTime).array()
    return ByteBuffer.wrap(MessageDigest.getInstance("SHA-256").digest(timestamps)).int
}
