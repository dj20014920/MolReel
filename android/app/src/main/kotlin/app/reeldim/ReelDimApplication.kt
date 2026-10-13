package app.reeldim

import android.app.Application
import app.reeldim.engine.Engine
import app.reeldim.engine.ForegroundWatcher
import java.io.File
import java.security.SecureRandom

class ReelDimApplication : Application() {
    lateinit var engine: Engine
        private set

    /** Per-installation secret for hashing notification keys; in the no-backup area. */
    val hmacKey: ByteArray by lazy {
        val file = File(noBackupFilesDir, "notification-key-secret")
        if (file.exists()) file.readBytes() else ByteArray(32).also { SecureRandom().nextBytes(it); file.writeBytes(it) }
    }

    override fun onCreate() {
        super.onCreate()
        engine = Engine(this)
        val watcher = ForegroundWatcher(this, engine)
        engine.addListener(watcher::onState)
        watcher.onState(engine.state())
    }
}
