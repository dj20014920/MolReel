package app.reeldim.notify

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationKeyStoreTest {
    @Test
    fun keyIsWrittenAndReusedFromTheNoBackupDirectory() {
        val directory = Files.createTempDirectory("notification-key-").toFile()
        try {
            val first = NotificationKeyStore.load(directory)
            val second = NotificationKeyStore.load(directory)

            assertTrue(first.persistent)
            assertTrue(second.persistent)
            assertEquals(32, first.bytes.size)
            assertArrayEquals(first.bytes, second.bytes)
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun unavailableDirectoryReturnsEphemeralKeyWithoutThrowing() {
        val parent = Files.createTempDirectory("notification-key-blocked-").toFile()
        try {
            val directory = File(parent, "not-a-directory").apply { writeText("block") }
            val material = NotificationKeyStore.load(directory)

            assertFalse(material.persistent)
            assertEquals(32, material.bytes.size)
        } finally {
            parent.deleteRecursively()
        }
    }

    @Test
    fun unavailableSecureRandomNeverPersistsAPlaceholderKey() {
        val directory = Files.createTempDirectory("notification-key-random-").toFile()
        try {
            val material = NotificationKeyStore.load(directory) { null }

            assertFalse(material.persistent)
            assertEquals(32, material.bytes.size)
            assertFalse(File(directory, "notification-key-secret").exists())
        } finally {
            directory.deleteRecursively()
        }
    }
}
