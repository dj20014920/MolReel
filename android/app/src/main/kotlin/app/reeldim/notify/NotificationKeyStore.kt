package app.reeldim.notify

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.security.SecureRandom

internal data class NotificationKeyMaterial(val bytes: ByteArray, val persistent: Boolean)

/** Keep HMAC key failures out of the notification callback and fail readiness closed. */
internal object NotificationKeyStore {
    private const val FILE_NAME = "notification-key-secret"
    private const val KEY_BYTES = 32

    fun load(noBackupDirectory: File, generateKey: () -> ByteArray? = ::randomKey): NotificationKeyMaterial {
        return try {
            if (!noBackupDirectory.exists() && !noBackupDirectory.mkdirs()) throw IOException("key directory unavailable")
            val file = File(noBackupDirectory, FILE_NAME)
            if (file.exists()) {
                val existing = file.readBytes()
                if (existing.size == KEY_BYTES) return NotificationKeyMaterial(existing, persistent = true)
            }
            val ephemeral = generateKey()?.takeIf { it.size == KEY_BYTES }
                ?: return NotificationKeyMaterial(ByteArray(KEY_BYTES), persistent = false)

            val temporary = File(noBackupDirectory, "$FILE_NAME.pending")
            FileOutputStream(temporary).use { output ->
                output.write(ephemeral)
                output.fd.sync()
            }
            if (file.exists() && !file.delete()) throw IOException("key replacement refused")
            if (!temporary.renameTo(file)) throw IOException("key rename refused")
            val persisted = file.readBytes()
            if (!persisted.contentEquals(ephemeral)) throw IOException("key read-back mismatch")
            NotificationKeyMaterial(persisted, persistent = true)
        } catch (_: Exception) {
            // This key keeps callbacks safe to process, but readiness prevents it from authorizing a dim.
            NotificationKeyMaterial(generateKey()?.takeIf { it.size == KEY_BYTES } ?: ByteArray(KEY_BYTES), persistent = false)
        }
    }

    private fun randomKey(): ByteArray? = try {
        ByteArray(KEY_BYTES).also { bytes ->
            SecureRandom().nextBytes(bytes)
        }
    } catch (_: RuntimeException) {
        null
    }
}
