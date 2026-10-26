package app.reeldim

import android.app.Application
import app.reeldim.engine.Engine
import app.reeldim.engine.ForegroundWatcher
import app.reeldim.notify.NotificationKeyMaterial
import app.reeldim.notify.NotificationKeyStore

class ReelDimApplication : Application() {
    lateinit var engine: Engine
        private set

    private lateinit var notificationKey: NotificationKeyMaterial

    /** Per-installation secret for hashing notification keys; in the no-backup area. */
    val hmacKey: ByteArray get() = notificationKey.bytes
    val hasReliableNotificationKey: Boolean get() = notificationKey.persistent

    override fun onCreate() {
        super.onCreate()
        notificationKey = NotificationKeyStore.load(noBackupFilesDir)
        engine = Engine(this)
        val watcher = ForegroundWatcher(this, engine)
        engine.addListener(watcher::onState)
        watcher.onState(engine.state())
    }
}
