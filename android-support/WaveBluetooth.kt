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
import org.json.JSONObject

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
    private fun profiles(c: Context): JSONObject {
        val p = prefs(c)
        val raw = p.getString("profiles", null)
        if (raw != null) return JSONObject(raw)
        // Migrate the original single-device preference on first save.
        val result = JSONObject()
        val address = p.getString("address", null)
        if (address != null && p.getBoolean("enabled", false))
            result.put(address, JSONObject().put("stop", false))
        return result
    }
    fun read(c: Context): Map<String, Any?> = mapOf(
        "allowed" to allowed(c), "profiles" to profiles(c).toString(),
        "devices" to runCatching { devices(c) }.getOrDefault(emptyList())
    )
    fun save(c: Context, enabled: Boolean, address: String?, station: String?, stop: Boolean): Boolean {
        if (address == null || !BluetoothAdapter.checkBluetoothAddress(address)) return false
        val all = profiles(c)
        if (enabled) {
            if (!allowed(c) || devices(c).none { it["address"] == address }) return false
            if (station != null && !RadioAlarm.validStation(station)) return false
            all.put(address, JSONObject().put("stop", stop).put("station", station))
        } else all.remove(address)
        prefs(c).edit().putString("profiles", all.toString()).remove("enabled").remove("address").apply()
        return true
    }

    fun reset(c: Context) {
        prefs(c).edit().remove("active").remove("token").apply()
    }
    fun current(c: Context, raw: String) =
        prefs(c).getString("token", null) == JSONObject(raw).getString("token")

    fun event(c: Context, intent: Intent): Pair<String, String>? {
        if (!allowed(c)) return null
        if (intent.action != BluetoothA2dp.ACTION_CONNECTION_STATE_CHANGED &&
            intent.action != "android.bluetooth.action.LE_AUDIO_CONNECTION_STATE_CHANGED") return null
        @Suppress("DEPRECATION")
        val device = if (Build.VERSION.SDK_INT >= 33)
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        else intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
        val address = device?.address ?: return null
        val p = prefs(c)
        val active = p.getString("active", null)
        val profile = profiles(c).optJSONObject(address)
        val action = when (intent.getIntExtra(BluetoothProfile.EXTRA_STATE, -1)) {
            BluetoothProfile.STATE_CONNECTED -> {
                if (active == address || profile == null || device.bondState != BluetoothDevice.BOND_BONDED) return null
                "car"
            }
            BluetoothProfile.STATE_DISCONNECTED -> {
                if (active != address) return null
                "detach"
            }
            else -> return null
        }
        val token = java.util.UUID.randomUUID().toString()
        p.edit().putString("active", if (action == "car") address else null)
            .putString("token", token).apply()
        return action to (profile ?: JSONObject()).put("address", address).put("token", token).toString()
    }
}

class WaveBluetoothReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val (action, payload) = runCatching { WaveBluetooth.event(context, intent) }.getOrNull() ?: return
        val pending = goAsync()
        try { RadioCommands.send(context, action, payload) { pending.finish() } }
        catch (_: Exception) { pending.finish() }
    }
}
