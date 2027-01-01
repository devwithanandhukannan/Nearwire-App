package io.github.devwithanandhukannan.nearwire

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Keeps the process, and with it the receiver, alive while other apps are on
 * screen. Android requires a visible notification for this.
 */
class NearWireService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("background", "Running in background", NotificationManager.IMPORTANCE_MIN),
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val note = Notification.Builder(this, "background")
            .setSmallIcon(R.drawable.ic_stat_wire)
            .setContentTitle("NearWire is ready to receive")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(1000, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(1000, note)
        }
        // Without the activity there is no app to receive into, so do not restart.
        return START_NOT_STICKY
    }

    /** Swiping the app away ends the receiver, so the notification goes too. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
    }
}
