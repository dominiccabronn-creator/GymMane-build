package com.gymmane.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Foreground satellite fixes only. No cached/network positions, service or route file. */
class OutdoorGpsBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "gymmane/coach-gps")
    private val manager = activity.getSystemService(LocationManager::class.java)
    private var foreground = false
    private var watching = false
    private var listener: LocationListener? = null
    private var satellites: GnssStatus.Callback? = null
    private var used: Int? = null
    private var requestPending = false

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "watch" -> {
                        watching = true
                        refresh()
                    }
                    "stop" -> {
                        watching = false
                        unsubscribe()
                    }
                    "permission" -> if (foreground && watching && !requestPending) {
                        if (permitted()) {
                            refresh()
                        } else {
                            activity.requestPermissions(arrayOf(
                                Manifest.permission.ACCESS_COARSE_LOCATION,
                                Manifest.permission.ACCESS_FINE_LOCATION
                            ), REQUEST_GPS)
                            requestPending = true
                        }
                    }
                    "settings" -> if (foreground && watching) {
                        activity.startActivity(if (permitted()) Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                            else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", activity.packageName, null)))
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (_: RuntimeException) {
                result.error("gps", "GPS unavailable", null)
            }
        }
    }

    private fun permitted() = activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
        PackageManager.PERMISSION_GRANTED

    fun permissionResult(code: Int): Boolean {
        if (code != REQUEST_GPS) return false
        requestPending = false
        refresh()
        return true
    }

    fun resume() {
        foreground = true
        refresh()
    }

    fun pause() {
        foreground = false
        unsubscribe()
    }

    fun detach() {
        watching = false
        pause()
        channel.setMethodCallHandler(null)
    }

    private fun status(state: String) {
        channel.invokeMethod("update", mapOf("state" to state))
    }

    @SuppressLint("MissingPermission")
    private fun refresh() {
        unsubscribe()
        if (!foreground || !watching) return
        val gps = manager ?: return status("unavailable")
        try {
            if (LocationManager.GPS_PROVIDER !in gps.allProviders) return status("unavailable")
            if (!permitted()) return status("permission")
            if (!gps.isProviderEnabled(LocationManager.GPS_PROVIDER)) return status("disabled")
            status("searching")
            val started = SystemClock.elapsedRealtimeNanos()
            val updates = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    if (listener !== this || location.provider != LocationManager.GPS_PROVIDER ||
                        location.elapsedRealtimeNanos < started || !location.hasAccuracy()) return
                    val age = SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
                    if (age < 0) return
                    channel.invokeMethod("update", mapOf(
                        "state" to "fix", "latitude" to location.latitude,
                        "longitude" to location.longitude, "accuracy" to location.accuracy.toDouble(),
                        "time" to location.elapsedRealtimeNanos / 1_000_000L,
                        "age" to age / 1_000_000L, "satellites" to used,
                        "speed" to if (location.hasSpeed()) location.speed.toDouble() else null
                    ))
                }
                override fun onProviderDisabled(provider: String) {
                    if (listener === this) {
                        used = null
                        status("disabled")
                    }
                }
                override fun onProviderEnabled(provider: String) {
                    if (listener === this) refresh()
                }
                @Deprecated("Required before API 30")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
            }
            listener = updates
            gps.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, updates, Looper.getMainLooper())
            // Some devices provide fixes but no satellite count. The count alone never unlocks Start.
            val callback = object : GnssStatus.Callback() {
                override fun onSatelliteStatusChanged(status: GnssStatus) {
                    if (satellites === this) used = (0 until status.satelliteCount).count { status.usedInFix(it) }
                }
            }
            satellites = callback
            runCatching { gps.registerGnssStatusCallback(callback, Handler(Looper.getMainLooper())) }
        } catch (_: SecurityException) {
            unsubscribe()
            status("permission")
        } catch (_: RuntimeException) {
            unsubscribe()
            status("unavailable")
        }
    }

    private fun unsubscribe() {
        listener?.let { runCatching { manager?.removeUpdates(it) } }
        satellites?.let { runCatching { manager?.unregisterGnssStatusCallback(it) } }
        satellites = null
        listener = null
        used = null
    }

    private companion object {
        const val REQUEST_GPS = 5390
    }
}
