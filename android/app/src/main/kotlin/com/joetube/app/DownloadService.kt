package com.joetube.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import org.json.JSONArray
import org.json.JSONObject

/**
 * One notification per running download, with a live percentage, a live speed and
 * a single "pause all" action.
 *
 * It runs as a foreground service so Android does not freeze the queue while the
 * screen is off. The app pushes the whole queue on every change; this service
 * only renders it, so the state never has two sources of truth.
 */
class DownloadService : Service() {

    companion object {
        const val CHANNEL_ID = "joetube_downloads_active"
        const val SUMMARY_ID = 4001
        const val ACTION_UPDATE = "com.joetube.app.DOWNLOAD_UPDATE"
        const val ACTION_STOP = "com.joetube.app.DOWNLOAD_STOP"
        const val EXTRA_PAYLOAD = "payload"

        /** Set by MainActivity so "pause all" can reach the download engine. */
        @Volatile
        var pauseAll: (() -> Unit)? = null

        fun start(context: Context, payload: String) {
            val intent = Intent(context, DownloadService::class.java)
                .setAction(ACTION_UPDATE)
                .putExtra(EXTRA_PAYLOAD, payload)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                android.util.Log.w("JOETUBE_DL_SVC", "could not start: ${t.message}")
            }
        }
    }

    private lateinit var manager: NotificationManager

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopEverything()
            return START_NOT_STICKY
        }
        val payload = intent?.getStringExtra(EXTRA_PAYLOAD) ?: ""
        val items = try {
            JSONArray(payload)
        } catch (t: Throwable) {
            JSONArray()
        }
        if (items.length() == 0) {
            stopEverything()
            return START_NOT_STICKY
        }
        // The summary notification is what keeps the service in the foreground.
        startForeground(SUMMARY_ID, summary(items.length()))
        val live = HashSet<Int>()
        for (index in 0 until items.length()) {
            val item = items.optJSONObject(index) ?: continue
            val id = notificationId(item.optString("id"))
            live.add(id)
            manager.notify(id, progressNotification(item))
        }
        return START_NOT_STICKY
    }

    private fun stopEverything() {
        manager.cancelAll()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun notificationId(taskId: String): Int = 5000 + (taskId.hashCode() and 0xFFFF)

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Joe Tube downloads",
            NotificationManager.IMPORTANCE_LOW
        )
        channel.description = "Running downloads, their progress and their speed"
        channel.setShowBadge(false)
        manager.createNotificationChannel(channel)
    }

    private fun builder(): Notification.Builder {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
    }

    private fun openAppIntent(): PendingIntent? {
        return try {
            val launch = packageManager.getLaunchIntentForPackage(packageName)
            PendingIntent.getActivity(
                this,
                0,
                launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        } catch (t: Throwable) {
            null
        }
    }

    private fun progressNotification(item: JSONObject): Notification {
        val title = item.optString("title", "Joe Tube")
        val percent = item.optInt("percent", 0)
        val speed = item.optString("speed", "")
        val bytes = item.optString("bytes", "")
        val merging = item.optBoolean("merging", false)
        val status = if (merging) "جارِ التحويل/الدمج" else "$percent%"
        val detail = if (merging || speed.isEmpty()) bytes else "$speed · $bytes"
        val b = builder()
            .setContentTitle(title)
            .setContentText(if (detail.isEmpty()) status else "$status · $detail")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, percent.coerceIn(0, 100), merging)
        openAppIntent()?.let { b.setContentIntent(it) }
        return b.build()
    }

    private fun summary(count: Int): Notification {
        val pauseIntent = PendingIntent.getBroadcast(
            this,
            1,
            Intent(this, DownloadActionReceiver::class.java).setAction(DownloadActionReceiver.ACTION_PAUSE_ALL),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = builder()
            .setContentTitle("Joe Tube")
            .setContentText("$count تنزيل شغال")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, "إيقاف الكل مؤقتًا", pauseIntent).build())
        openAppIntent()?.let { b.setContentIntent(it) }
        return b.build()
    }
}

/** Receives the notification's "pause all" action and hands it to the engine. */
class DownloadActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_PAUSE_ALL = "com.joetube.app.DOWNLOAD_PAUSE_ALL"
    }

    override fun onReceive(context: Context?, intent: Intent?) {
        if (intent?.action == ACTION_PAUSE_ALL) {
            DownloadService.pauseAll?.invoke()
        }
    }
}
