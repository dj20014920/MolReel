package app.reeldim

import android.content.Context
import android.util.Log
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData

/**
 * Keeps the day the free trial started in Google Block Store, which outlives uninstalling the app (when the phone's
 * Google backup is on), so deleting and reinstalling cannot start another trial. Nothing is sent by MolReel itself.
 * Without Google Play services, or with backup off, the value is simply not there and the app's own copy is used.
 */
object TrialStore {
    private const val TAG = "MolReelTrial"
    private const val KEY = "app.reeldim.trial_start"

    /** The stored start, or null when there is none or Play services cannot answer. */
    fun read(context: Context, onResult: (Long?) -> Unit) {
        val request = RetrieveBytesRequest.Builder().setKeys(listOf(KEY)).build()
        Blockstore.getClient(context.applicationContext).retrieveBytes(request)
            .addOnSuccessListener { onResult(it.blockstoreDataMap[KEY]?.bytes?.let { b -> String(b).toLongOrNull() }) }
            .addOnFailureListener { onResult(null) }
    }

    fun write(context: Context, start: Long) {
        val data = StoreBytesData.Builder().setKey(KEY).setBytes(start.toString().toByteArray()).build()
        Blockstore.getClient(context.applicationContext).storeBytes(data)
            .addOnSuccessListener { Log.i(TAG, "trial start stored ($it bytes)") }
            .addOnFailureListener { Log.w(TAG, "trial start not stored: ${it.message}") }
    }
}
