package com.gymmane.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/** User-initiated foreground session, including while the screen is locked. */
class SovereignHeartService : Service() {
    private val engine get() = SovereignHeartBridge.get(applicationContext)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "sovereign.stop") {
            engine.serviceEnded()
            stopSelf()
            return START_NOT_STICKY
        }
        val channel = "sovereign_recording"
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(channel, "Sovereign workout recording", NotificationManager.IMPORTANCE_LOW))
        val stop = PendingIntent.getService(this, 5388,
            Intent(this, SovereignHeartService::class.java).setAction("sovereign.stop"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val open = PendingIntent.getActivity(this, 5389, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = Notification.Builder(this, channel)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("GymMane Sovereign")
            .setContentText("Înregistrare puls activă · date locale")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, "Oprește", stop).build())
            .build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(5388, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else startForeground(5388, notification)
        if (!engine.active()) stopSelf()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        engine.serviceEnded()
        super.onDestroy()
    }
}
