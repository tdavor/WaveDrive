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
    private var preparingInstall = false
    private val updatePrefs get() = getSharedPreferences("wavedrive_verified_update", MODE_PRIVATE)
    @Suppress("DEPRECATION")
    private fun installedFromPlay(): Boolean = try {
        val source = if (Build.VERSION.SDK_INT >= 30) packageManager.getInstallSourceInfo(packageName).installingPackageName else packageManager.getInstallerPackageName(packageName)
        source == "com.android.vending"
    } catch (_: Exception) { false }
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
        // After a successful replacement, remove only the downloaded APK;
        // never clear the application's preferences or listening history.
        @Suppress("DEPRECATION")
        val installed = packageManager.getPackageInfo(packageName, 0).versionName
        if (!downloading && !preparingInstall && !WaveUpdateInstaller.busy && installed == updatePrefs.getString("version", null)) {
            apkFile.delete()
            updatePrefs.edit().clear().apply()
        }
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
                prepareInstall { _, error ->
                    if (error != null) updateFailure()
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
                            "version" to info.versionName, "fromPlay" to installedFromPlay()))
                    }
                    "download" -> {
                        WaveUpdateInstaller.clearFinishedSession(this)
                        val address = call.argument<String>("url") ?: ""
                        val version = call.argument<String>("version")?.removePrefix("v") ?: ""
                        val size = call.argument<Number>("size")?.toLong()
                        val digest = call.argument<String>("sha256")
                        val validVersion = version.matches(Regex("[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}"))
                        val allowedUrls = listOf("arm64", "arm32", "x86_64").map { "https://github.com/tdavor/WaveDrive/releases/download/v$version/WaveDrive-v$version-$it.apk" }
                        if (installedFromPlay()) {
                            result.error("PLAY", "Google Play manages updates", null)
                        } else if (downloading || preparingInstall || WaveUpdateInstaller.busy) {
                            result.error("BUSY", "Download already running", null)
                        } else if (!validVersion || address !in allowedUrls || size == null || size !in 1L..(250L*1024*1024) || (digest != null && !digest.matches(Regex("[0-9a-f]{64}")))) {
                            result.error("URL", "Unexpected update source", null)
                        } else {
                            downloading = true
                            Thread {
                                try {
                                    if (runCatching { verify(apkFile, version, size, digest) }.isSuccess) {
                                        rememberVerified(version, size, digest)
                                        runOnUiThread { downloading = false; result.success(true) }
                                        return@Thread
                                    }
                                    apkFile.parentFile?.mkdirs()
                                    val temp = File(apkFile.parentFile, "download.apk")
                                    try {
                                        val started = android.os.SystemClock.elapsedRealtime()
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
                                                            check(total <= size) { "APK larger than release asset" }
                                                            check(android.os.SystemClock.elapsedRealtime() - started <= 5*60*1000L) { "Download timed out" }
                                                            out.write(buffer, 0, n)
                                                        }
                                                    }
                                                }
                                                done = true
                                                break
                                            } finally { connection.disconnect() }
                                        }
                                        check(done) { "Too many redirects" }
                                        verify(temp, version, size, digest)
                                        apkFile.delete()
                                        check(temp.renameTo(apkFile)) { "Cannot store update" }
                                        rememberVerified(version, size, digest)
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
                            check(!installedFromPlay()) { "Google Play manages updates" }
                            check(updatePrefs.contains("version")) { "Download a verified update first" }
                            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                // Android requires the initial source permission; resume automatically
                                // after the user grants it, without a second WaveDrive button.
                                startActivityForResult(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")), updatePermissionRequest)
                                result.success("permission")
                            } else {
                                prepareInstall { status, error ->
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

    private fun rememberVerified(version: String, size: Long, digest: String?) {
        check(updatePrefs.edit().putString("version", version).putLong("size", size).putString("sha256", digest).commit())
    }

    private fun prepareInstall(complete: (String?, Exception?) -> Unit) {
        WaveUpdateInstaller.clearFinishedSession(this)
        if (installedFromPlay()) {
            complete(null, IllegalStateException("Google Play manages updates"))
            return
        }
        if (preparingInstall || downloading || WaveUpdateInstaller.busy) {
            complete(null, IllegalStateException("Update already in progress"))
            return
        }
        preparingInstall = true
        Thread {
            try {
                val version = updatePrefs.getString("version", null) ?: error("No verified update")
                verify(apkFile, version, updatePrefs.getLong("size", -1L), updatePrefs.getString("sha256", null))
                runOnUiThread {
                    preparingInstall = false
                    WaveUpdateInstaller.begin(this, apkFile, complete)
                }
            } catch (e: Exception) {
                runOnUiThread { preparingInstall = false; complete(null, e) }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun verify(file: File, expectedVersion: String, expectedSize: Long, digest: String?) {
        require(file.isFile && expectedSize > 0 && file.length() == expectedSize) { "Update file size differs" }
        if (digest != null) {
            val sha = java.security.MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buffer = ByteArray(65536)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    sha.update(buffer, 0, count)
                }
            }
            val actual = sha.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
            check(actual == digest) { "Update checksum differs" }
        }
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES or (if (Build.VERSION.SDK_INT < 30) PackageManager.GET_SIGNATURES else 0) else PackageManager.GET_SIGNATURES
        val installed = packageManager.getPackageInfo(packageName, flags)
        val archive = packageManager.getPackageArchiveInfo(file.absolutePath, flags) ?: error("Invalid APK")
        check(archive.packageName == packageName) { "Wrong application package" }
        check(archive.versionName == expectedVersion) { "Wrong update version" }
        val oldCode = if (Build.VERSION.SDK_INT >= 28) installed.longVersionCode else installed.versionCode.toLong()
        val newCode = if (Build.VERSION.SDK_INT >= 28) archive.longVersionCode else archive.versionCode.toLong()
        check(newCode > oldCode) { "APK is not newer" }
        val installedSignatures = (if (Build.VERSION.SDK_INT >= 28) installed.signingInfo?.apkContentsSigners else installed.signatures)?.map { it.toCharsString() }?.toSet().orEmpty()
        val archiveSignatures = (if (Build.VERSION.SDK_INT >= 28) archive.signingInfo?.apkContentsSigners else archive.signatures)?.map { it.toCharsString() }?.toSet().orEmpty()
        check(installedSignatures.isNotEmpty() && installedSignatures == archiveSignatures) { "APK signing certificate differs" }
    }
}
