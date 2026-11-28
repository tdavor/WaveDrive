package com.wavedrive.wavedrive

import android.Manifest
import android.bluetooth.BluetoothA2dp
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock

object WaveBluetooth {
    private fun prefs(c: Context) = c.getSharedPreferences("wavedrive_bluetooth", Context.MODE_PRIVATE)
    fun allowed(c: Context) = Build.VERSION.SDK_INT < 31 ||
        c.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    fun devices(c: Context): List<Map<String, String>> {
        if (!allowed(c)) return emptyList()
        val adapter = (c.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter ?: return emptyList()
        return adapter.bondedDevices.map { mapOf("name" to (it.name ?: it.address), "address" to it.address) }
            .sortedBy { it["name"] }
    }
    fun read(c: Context): Map<String, Any?> = mapOf(
        "allowed" to allowed(c), "enabled" to prefs(c).getBoolean("enabled", false),
        "address" to prefs(c).getString("address", null),
        "devices" to runCatching { devices(c) }.getOrDefault(emptyList())
    )
    fun save(c: Context, enabled: Boolean, address: String?): Boolean {
        if (enabled && (!allowed(c) || address == null || !BluetoothAdapter.checkBluetoothAddress(address) ||
                devices(c).none { it["address"] == address })) return false
        prefs(c).edit().putBoolean("enabled", enabled).putString("address", address).apply()
        return true
    }
    private var lastConnection = -10000L
    fun accepts(c: Context, intent: Intent): Boolean {
        if (!allowed(c) || !prefs(c).getBoolean("enabled", false)) return false
        if (intent.action != BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED &&
            intent.action != "android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED") return false
        if (intent.getIntExtra(BluetoothProfile.EXTRA_STATE, -1) != BluetoothProfile.STATE_CONNECTED) return false
        if (intent.getIntExtra(BluetoothProfile.EXTRA_PREVIOUS_STATE, -1) == BluetoothProfile.STATE_CONNECTED) return false
        @Suppress("DEPRECATION")
        val device = if (Build.VERSION.SDK_INT >= 33)
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        else intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
        if (device == null || device.address != prefs(c).getString("address", null) ||
            device.bondState != BluetoothDevice.BOND_BONDED) return false
        val now = SystemClock.elapsedRealtime()
        if (now - lastConnection < 10000) return false
        lastConnection = now
        return true
    }
}

class WaveBluetoothReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!runCatching { WaveBluetooth.accepts(context, intent) }.getOrDefault(false)) return
        val pending = goAsync()
        // Best effort: Android/OEM background service limits may prevent cold playback.
        // Never start an activity or change device Bluetooth settings.
        try { RadioCommands.send(context, "resume", null) { pending.finish() } }
        catch (e: Exception) {
            android.util.Log.w("WaveDrive", "Bluetooth playback unavailable", e)
            pending.finish()
        }
    }
}
