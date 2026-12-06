package app.reeldim

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.util.Log
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices

/**
 * Home mode: a 150 m circle around the place the user saved, watched by Google Play services (no map, no API key).
 * The coordinates stay in [Prefs]; they are never sent anywhere. Pro only.
 */
object HomeMode {
    private const val TAG = "MolReelHome"
    private const val FENCE_ID = "home"
    private const val RADIUS_M = 150f

    fun fineGranted(context: Context) = granted(context, Manifest.permission.ACCESS_FINE_LOCATION)
    fun alwaysGranted(context: Context) = granted(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION)

    private fun granted(context: Context, permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, HomeFenceReceiver::class.java),
        // Play services fills in the transition, so Android 12+ requires this one to be mutable.
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
    )

    /**
     * Watches home while it is set, Pro is on and both location permissions are given; otherwise stops watching.
     * Geofences are dropped on reboot, so the app and the service call this whenever they start (no BOOT permission).
     */
    @SuppressLint("MissingPermission") // checked just above
    fun sync(context: Context) {
        val app = context.applicationContext
        val prefs = Prefs(app)
        val client = LocationServices.getGeofencingClient(app)
        val home = prefs.home
        if (home == null || !fineGranted(app) || !alwaysGranted(app) || !prefs.pro.hasPro(System.currentTimeMillis())) {
            client.removeGeofences(pending(app))
            if (home != null && (!fineGranted(app) || !alwaysGranted(app)) && prefs.pro.place != Place.UNKNOWN) {
                prefs.pro = prefs.pro.copy(place = Place.UNKNOWN)
            }
            return
        }
        val fence = Geofence.Builder()
            .setRequestId(FENCE_ID)
            .setCircularRegion(home.first, home.second, RADIUS_M)
            .setExpirationDuration(Geofence.NEVER_EXPIRE)
            .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_ENTER or Geofence.GEOFENCE_TRANSITION_EXIT)
            .build()
        // No initial trigger: registering again (every app start) must not report "arrived" while the user is at home.
        client.addGeofences(GeofencingRequest.Builder().setInitialTrigger(0).addGeofence(fence).build(), pending(app))
            .addOnFailureListener { Log.w(TAG, "geofence not added: ${it.message}") }
    }

    /** The saved place becomes home, and the user is there right now. */
    fun setHome(context: Context, lat: Double, lon: Double) {
        val prefs = Prefs(context)
        prefs.home = lat to lon
        prefs.pro = prefs.pro.copy(place = Place.HOME)
        sync(context)
    }

    fun onTransition(context: Context, transition: Int) {
        when (transition) {
            Geofence.GEOFENCE_TRANSITION_EXIT -> leave(context)
            Geofence.GEOFENCE_TRANSITION_ENTER -> arrive(context)
        }
    }

    fun leave(context: Context) {
        val prefs = Prefs(context)
        val before = prefs.pro
        val now = System.currentTimeMillis()
        val step = before.leaveHome(music(context).getStreamVolume(AudioManager.STREAM_MUSIC), now)
        // Nothing was muted if the system ignored the change, so nothing is remembered and the line says only "left home".
        var state = if (step.volume < 0 || setVolume(context, step.volume)) step.state
        else step.state.copy(savedVolume = before.savedVolume, lastEvent = HomeEvent.LEFT)
        val phone = state.leavePhone(music(context).ringerMode, filter(context), now)
        // Same rule for the ringer mode and Do Not Disturb: only a change the system took is remembered and reported.
        if ((phone.ringer >= 0 || phone.filter >= 0) && applyPhone(context, phone)) state = phone.state.copy(lastEvent = phone.state.leaveEvent())
        prefs.pro = state
    }

    fun arrive(context: Context) {
        val prefs = Prefs(context)
        val before = prefs.pro
        val now = System.currentTimeMillis()
        val step = before.arriveHome(music(context).getStreamVolume(AudioManager.STREAM_MUSIC), now)
        // Ignored: keep the remembered volume for the next arrival instead of losing it.
        var state = if (step.volume < 0 || setVolume(context, step.volume)) step.state
        else step.state.copy(savedVolume = before.savedVolume, lastEvent = HomeEvent.ARRIVED)
        val phone = state.arrivePhone(music(context).ringerMode, filter(context))
        if (phone.ringer >= 0 || phone.filter >= 0) {
            if (applyPhone(context, phone)) state = phone.state.copy(lastEvent = HomeEvent.ARRIVED_RESTORED)
            else state = phone.state.copy(appliedMode = state.appliedMode, savedRinger = state.savedRinger)
        } else state = phone.state
        prefs.pro = state
    }

    /** Do Not Disturb access, which silent mode and Do Not Disturb need (see [needsAccess]). */
    fun accessGranted(context: Context) = context.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted

    fun needsAccess(mode: LeaveMode) = mode == LeaveMode.SILENT || mode == LeaveMode.DND

    private fun filter(context: Context) = context.getSystemService(NotificationManager::class.java).currentInterruptionFilter

    /** Sets what [phone] asks for and reports whether the phone really is in that state afterwards. */
    private fun applyPhone(context: Context, phone: PhoneStep): Boolean {
        val ok = runCatching {
            if (phone.ringer >= 0) {
                val audio = music(context)
                audio.ringerMode = phone.ringer
                audio.ringerMode == phone.ringer
            } else {
                val nm = context.getSystemService(NotificationManager::class.java)
                nm.setInterruptionFilter(phone.filter)
                // Do Not Disturb "on" is any filter but ALL; after putting it back it must be ALL.
                (nm.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL) == (phone.filter != NotificationManager.INTERRUPTION_FILTER_ALL)
            }
        }.getOrDefault(false) // SecurityException without Do Not Disturb access
        Log.i(TAG, "phone mode ringer=${phone.ringer} filter=${phone.filter} -> ${if (ok) "taken" else "ignored"}")
        return ok
    }

    private fun music(context: Context) = context.getSystemService(AudioManager::class.java)

    /**
     * Media volume only: ringer and alarms are never touched, and no volume bar is shown. False if the system did not
     * take it: Android 17 silently ignores volume changes from an app with no visible screen and no foreground service,
     * and MolReel's running accessibility service is what makes it count as one (tested on Android 17, target 36 and 37).
     */
    private fun setVolume(context: Context, index: Int): Boolean {
        val audio = music(context)
        val target = index.coerceIn(0, audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC))
        val before = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        val after = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
        Log.i(TAG, "music volume $before -> $after (asked $target)")
        return after == target
    }
}

/** Receives the geofence's enter and exit from Google Play services, even while the app is closed. */
class HomeFenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (!event.hasError()) HomeMode.onTransition(context, event.geofenceTransition)
    }
}
