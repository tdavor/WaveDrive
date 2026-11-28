package com.wavedrive.wavedrive

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.app.ActivityManager
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import javax.net.ssl.HttpsURLConnection

class MainActivity : AudioServiceActivity() {
    private val channelName = "wavedrive/update"
    private var downloading = false
    private val updatePermissionRequest = 9051
    private val speechRequest = 9052
    private val bluetoothRequest = 9053
    private var speechResult: MethodChannel.Result? = null
    private var bluetoothResult: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == bluetoothRequest) {
            bluetoothResult?.success(WaveBluetooth.allowed(this))
            bluetoothResult = null
        }
    }
    private val apkFile get() = File(cacheDir, "updates/wavedrive.apk")

    override fun onResume() {
        super.onResume()
        WaveUpdateInstaller.resume(this)
    }

    override fun onPause() {
        WaveUpdateInstaller.pause(this)
        super.onPause()
    }

    @Deprecated("Android permission settings return through the activity result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == speechRequest) {
            val result = speechResult
            speechResult = null
            result?.success(if (resultCode == RESULT_OK) data?.getStringArrayListExtra(android.speech.RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() else null)
            return
        }
        if (requestCode == updatePermissionRequest && Build.VERSION.SDK_INT >= 26 &&
            packageManager.canRequestPackageInstalls()) {
            try {
                verify(apkFile)
                WaveUpdateInstaller.begin(this, apkFile) { _, error ->
                    if (error != null) {
                        android.util.Log.e("WaveDriveUpdate", "Update failed", error)
                        updateFailure()
                    }
                }
            } catch (e: Exception) {
                android.util.Log.e("WaveDriveUpdate", "Update failed", e)
                updateFailure()
            }
        }
    }

    private fun updateFailure() {
        val lang = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            .getString("flutter.language", "en")
        val message = when (lang) {
            "sv" -> "Uppdateringen kunde inte installeras"
            "hr" -> "Nadogradnja nije instalirana"
            else -> "Update could not be installed"
        }
        android.widget.Toast.makeText(this, message, android.widget.Toast.LENGTH_LONG).show()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speechSearch" -> {
                        if (speechResult != null) {
                            result.error("BUSY", "Voice search already open", null)
                        } else {
                            try {
                                val locale = when (call.argument<String>("language")) {
                                    "sv" -> "sv-SE"
                                    "hr" -> "hr-HR"
                                    else -> "en-US"
                                }
                                val intent = Intent(android.speech.RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                                    .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE_MODEL, android.speech.RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                                    .putExtra(android.speech.RecognizerIntent.EXTRA_LANGUAGE, locale)
                                    .putExtra(android.speech.RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                                speechResult = result
                                startActivityForResult(intent, speechRequest)
                            } catch (e: Exception) {
                                speechResult = null
                                result.error("SPEECH", e.message, null)
                            }
                        }
                    }
                    "bluetoothRead" -> result.success(WaveBluetooth.read(this))
                    "bluetoothPermission" -> {
                        if (WaveBluetooth.allowed(this)) result.success(true)
                        else if (bluetoothResult != null) result.error("BUSY", "Permission request active", null)
                        else {
                            bluetoothResult = result
                            try {
                                requestPermissions(arrayOf(android.Manifest.permission.BLUETOOTH_CONNECT), bluetoothRequest)
                            } catch (e: Exception) {
                                bluetoothResult = null
                                result.error("BLUETOOTH", e.message, null)
                            }
                        }
                    }
                    "bluetoothSave" -> {
                        try {
                            result.success(WaveBluetooth.save(this, call.argument<Boolean>("enabled") ?: false, call.argument<String>("address")))
                        } catch (e: Exception) { result.error("BLUETOOTH", e.message, null) }
                    }
                    "alarmRead" -> result.success(RadioAlarm.read(this))
                    "alarmPermission" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= 31 && !RadioAlarm.allowed(this))
                                startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                            result.success(true)
                        } catch (e: Exception) { result.error("ALARM", e.message, null) }
                    }
                    "alarmSave" -> {
                        try {
                            result.success(RadioAlarm.save(this, call.argument<Boolean>("enabled") ?: false,
                                call.argument<Int>("hour") ?: 7, call.argument<Int>("minute") ?: 0,
                                call.argument<Int>("days") ?: 127, call.argument<String>("station")))
                        } catch (e: Exception) { result.error("ALARM", e.message, null) }
                    }
                    "batteryStatus" -> {
                        val power = getSystemService(POWER_SERVICE) as PowerManager
                        val activity = getSystemService(ACTIVITY_SERVICE) as ActivityManager
                        result.success(mapOf(
                            "exempt" to (Build.VERSION.SDK_INT < 23 || power.isIgnoringBatteryOptimizations(packageName)),
                            "restricted" to (Build.VERSION.SDK_INT >= 28 && activity.isBackgroundRestricted)
                        ))
                    }
                    "batterySettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS", e.message, null)
                        }
                    }
                    "device" -> {
                        @Suppress("DEPRECATION")
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(mapOf("abi" to Build.SUPPORTED_ABIS.firstOrNull(),
                            "version" to info.versionName))
                    }
                    "download" -> {
                        val address = call.argument<String>("url") ?: ""
                        val version = call.argument<String>("version")?.removePrefix("v") ?: ""
                        if (downloading || WaveUpdateInstaller.busy) {
                            result.error("BUSY", "Download already running", null)
                        } else if (!address.startsWith("https://github.com/tdavor/WaveDrive/releases/download/") || version.isEmpty()) {
                            result.error("URL", "Unexpected update source", null)
                        } else {
                            downloading = true
                            Thread {
                                try {
                                    if (runCatching { verify(apkFile, version) }.isSuccess) {
                                        runOnUiThread { downloading = false; result.success(true) }
                                        return@Thread
                                    }
                                    apkFile.parentFile?.mkdirs()
                                    val temp = File(apkFile.parentFile, "download.apk")
                                    try {
                                        var url = URL(address)
                                        var done = false
                                        for (i in 0..5) {
                                            require(url.protocol == "https" && (url.host == "github.com" || url.host == "release-assets.githubusercontent.com" || url.host == "objects.githubusercontent.com"))
                                            val connection = url.openConnection() as HttpsURLConnection
                                            connection.instanceFollowRedirects = false
                                            connection.connectTimeout = 15000
                                            connection.readTimeout = 30000
                                            try {
                                                val status = connection.responseCode
                                                if (status in 300..399) {
                                                    url = URL(url, connection.getHeaderField("Location") ?: error("Missing redirect"))
                                                    continue
                                                }
                                                check(status == 200) { "HTTP $status" }
                                                connection.inputStream.use { input ->
                                                    temp.outputStream().use { out ->
                                                        val buffer = ByteArray(65536)
                                                        var total = 0L
                                                        while (true) {
                                                            val n = input.read(buffer)
                                                            if (n < 0) break
                                                            total += n
                                                            check(total <= 250L * 1024 * 1024) { "APK too large" }
                                                            out.write(buffer, 0, n)
                                                        }
                                                    }
                                                }
                                                done = true
                                                break
                                            } finally { connection.disconnect() }
                                        }
                                        check(done) { "Too many redirects" }
                                        verify(temp, version)
                                        apkFile.delete()
                                        check(temp.renameTo(apkFile)) { "Cannot store update" }
                                    } finally { temp.delete() }
                                    runOnUiThread { downloading = false; result.success(true) }
                                } catch (e: Exception) {
                                    runOnUiThread { downloading = false; result.error("DOWNLOAD", e.message, null) }
                                }
                            }.start()
                        }
                    }
                    "install" -> {
                        try {
                            verify(apkFile)
                            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                // Android requires the initial source permission; resume automatically
                                // after the user grants it, without a second WaveDrive button.
                                startActivityForResult(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")), updatePermissionRequest)
                                result.success("permission")
                            } else {
                                WaveUpdateInstaller.begin(this, apkFile) { status, error ->
                                    if (error == null) result.success(status)
                                    else result.error("INSTALL", error.message, null)
                                }
                            }
                        } catch (e: Exception) { result.error("INSTALL", e.message, null) }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun verify(file: File, expectedVersion: String? = null) {
        require(file.isFile) { "Update file missing" }
        val installed = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
        val archive = packageManager.getPackageArchiveInfo(file.absolutePath, PackageManager.GET_SIGNATURES)
            ?: error("Invalid APK")
        check(archive.packageName == packageName) { "Wrong application package" }
        check(expectedVersion == null || archive.versionName == expectedVersion) { "Wrong update version" }
        val oldCode = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode else installed.versionCode.toLong()
        val newCode = if (Build.VERSION.SDK_INT >= 28) archive.longVersionCode else archive.versionCode.toLong()
        check(newCode > oldCode) { "APK is not newer" }
        val installedSignatures = installed.signatures?.map { it.toCharsString() }?.toSet().orEmpty()
        val archiveSignatures = archive.signatures?.map { it.toCharsString() }?.toSet().orEmpty()
        check(installedSignatures.isNotEmpty() && installedSignatures == archiveSignatures) { "APK signing certificate differs" }
    }
}
