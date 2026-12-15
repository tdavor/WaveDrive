package com.wavedrive.wavedrive

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.widget.Toast
import java.io.File
import java.lang.ref.WeakReference

// All event/confirmation handling runs on the main thread. The APK copy and
// session commit are performed on a worker thread. No installer is launched
// from a background receiver: confirmation waits for the phone UI to resume.
object WaveUpdateInstaller {
    private var foreground: WeakReference<Activity>? = null
    private var confirmation: Intent? = null
    private var sessionId: Int? = null
    private var completion: ((String?, Exception?) -> Unit)? = null
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())

    private fun finishRequest(status: String?, error: Exception?) {
        val callback = completion
        completion = null
        callback?.invoke(status, error)
    }
    var busy = false
        private set

    fun resume(activity: Activity) {
        clearFinishedSession(activity)
        foreground = WeakReference(activity)
        presentConfirmation()
    }

    fun pause(activity: Activity) {
        if (foreground?.get() === activity) foreground = null
    }

    private fun presentConfirmation() {
        val activity = foreground?.get() ?: return
        val intent = confirmation ?: return
        if (activity.isFinishing || activity.isDestroyed) return
        try {
            activity.startActivity(intent)
            confirmation = null
            finishRequest("installer", null)
        } catch (e: Exception) {
            android.util.Log.w("WaveDriveUpdate", "Confirmation deferred", e)
        }
    }

    fun clearFinishedSession(context: Context) {
        val id = sessionId ?: return
        if (runCatching { context.packageManager.packageInstaller.getSessionInfo(id) == null }.getOrDefault(false)) {
            busy = false; sessionId = null; confirmation = null
            finishRequest(null, IllegalStateException("Android installation session ended"))
        }
    }

    fun begin(activity: Activity, apk: File, complete: (String?, Exception?) -> Unit) {
        clearFinishedSession(activity)
        if (busy) {
            complete(null, IllegalStateException("Installation already in progress"))
            return
        }
        busy = true
        completion = complete
        val context = activity.applicationContext
        Thread {
            var id: Int? = null
            try {
                val installer = context.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(context.packageName)
                params.setSize(apk.length())
                if (Build.VERSION.SDK_INT >= 31) {
                    // Ask Android for an explicit, visible confirmation.
                    params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                }
                val created = installer.createSession(params)
                id = created
                // Set on the main thread before any result broadcast can arrive.
                activity.runOnUiThread { sessionId = created }
                installer.openSession(created).use { session ->
                    apk.inputStream().use { input ->
                        session.openWrite("base.apk", 0, apk.length()).use { output ->
                            input.copyTo(output)
                            session.fsync(output)
                        }
                    }
                    val callback = PendingIntent.getBroadcast(
                        context, created,
                        Intent(context, WaveUpdateResultReceiver::class.java),
                        PendingIntent.FLAG_UPDATE_CURRENT or
                            (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                    )
                    session.commit(callback.intentSender)
                }
                activity.runOnUiThread {
                    handler.postDelayed({
                        if (sessionId == created && completion != null) {
                            runCatching { installer.abandonSession(created) }
                            busy = false; sessionId = null; confirmation = null
                            finishRequest(null, IllegalStateException("Android installer did not respond"))
                        }
                    }, 60000L)
                }
            } catch (e: Exception) {
                id?.let { runCatching { context.packageManager.packageInstaller.abandonSession(it) } }
                activity.runOnUiThread {
                    busy = false
                    sessionId = null
                    confirmation = null
                    finishRequest(null, e)
                }
            }
        }.start()
    }

    fun receive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        if (id < 0 || (sessionId != null && id != sessionId)) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            @Suppress("DEPRECATION")
            val next = if (Build.VERSION.SDK_INT >= 33)
                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
            else intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (next != null) {
                sessionId = id
                busy = true
                confirmation = next
                presentConfirmation()
                return
            }
        }
        busy = false
        confirmation = null
        sessionId = null
        val detail = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
        if (status == PackageInstaller.STATUS_SUCCESS) finishRequest("installed", null)
        else finishRequest(null, IllegalStateException(detail ?: "Android installation status $status"))
        if (status != PackageInstaller.STATUS_SUCCESS &&
            status != PackageInstaller.STATUS_FAILURE_ABORTED) {
            android.util.Log.w("WaveDriveUpdate", "Installation status: " + status)
            val lang = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.language", "en")
            val message = when (lang) {
                "sv" -> "Uppdateringen kunde inte installeras"
                "hr" -> "Nadogradnja nije instalirana"
                else -> "Update could not be installed"
            }
            Toast.makeText(context, if (detail.isNullOrBlank()) message else "$message: $detail", Toast.LENGTH_LONG).show()
        }
    }
}

class WaveUpdateResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WaveUpdateInstaller.receive(context, intent)
    }
}
