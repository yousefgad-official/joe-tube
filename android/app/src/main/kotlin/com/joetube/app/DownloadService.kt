package com.joetube.app

import com.joetube.joetube.R

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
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
        const val MAX_INDIVIDUAL_NOTIFICATIONS = 3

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

    /** The notification ids this service owns, so it never cancels someone else's. */
    private val posted = HashSet<Int>()

    /**
     * Notifications are built and posted on their own thread. A queue of 100
     * downloads used to build 100 notifications on the main thread on every
     * progress tick, which is exactly the work that makes a phone stutter.
     */
    private var worker: HandlerThread? = null
    private var workerHandler: Handler? = null
    private var foregroundStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createChannel()
        val thread = HandlerThread("joetube-download-notifications")
        thread.start()
        worker = thread
        workerHandler = Handler(thread.looper)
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
        // The summary notification is what keeps the service in the foreground,
        // and Android wants it up before the command returns: exactly once.
        if (!foregroundStarted) {
            startForeground(SUMMARY_ID, summary(items.length()))
            foregroundStarted = true
        }
        workerHandler?.post { render(items) } ?: render(items)
        return START_NOT_STICKY
    }

    /**
     * One notification per running download is useful for three files and noise
     * for a hundred: the three furthest along get their own notification and the
     * rest are counted in the summary.
     */
    private fun render(items: JSONArray) {
        val rows = ArrayList<JSONObject>(items.length())
        for (index in 0 until items.length()) {
            items.optJSONObject(index)?.let { rows.add(it) }
        }
        rows.sortByDescending { it.optInt("percent", 0) }
        val shown = rows.take(MAX_INDIVIDUAL_NOTIFICATIONS)
        val live = HashSet<Int>()
        for (item in shown) {
            val id = notificationId(item.optString("id"))
            live.add(id)
            try {
                manager.notify(id, progressNotification(item))
            } catch (t: Throwable) {
                android.util.Log.w("JOETUBE_DL_SVC", "notify failed: ${t.message}")
            }
        }
        for (id in posted) {
            if (!live.contains(id)) {
                manager.cancel(id)
            }
        }
        posted.clear()
        posted.addAll(live)
        if (foregroundStarted) {
            try {
                manager.notify(SUMMARY_ID, summary(rows.size, rows.size - shown.size))
            } catch (t: Throwable) {
                android.util.Log.w("JOETUBE_DL_SVC", "summary failed: ${t.message}")
            }
        }
    }

    private fun stopEverything() {
        // `posted` belongs to the notification thread: touching it from here
        // while that thread is rendering is how a set ends up modified twice.
        val cleanup = Runnable {
            // Only this service's own notifications: cancelAll also removed the
            // playback notification and anything else the app was showing.
            for (id in posted) {
                manager.cancel(id)
            }
            posted.clear()
            manager.cancel(SUMMARY_ID)
        }
        val handler = workerHandler
        if (handler == null) {
            cleanup.run()
        } else {
            handler.post(cleanup)
        }
        foregroundStarted = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        worker?.quitSafely()
        worker = null
        workerHandler = null
        super.onDestroy()
    }

    /**
     * Stable ids handed out in order. Hashing the task id could give two tasks
     * the same notification, and one download would overwrite the other.
     */
    private val idByTask = HashMap<String, Int>()
    private var nextNotificationId = 5000

    private fun notificationId(taskId: String): Int {
        return idByTask.getOrPut(taskId) { nextNotificationId++ }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.download_channel_name),
            NotificationManager.IMPORTANCE_LOW
        )
        channel.description = getString(R.string.download_channel_description)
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
        val status = if (merging) {
            getString(R.string.download_merging)
        } else {
            getString(R.string.download_percent, percent)
        }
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

    private fun summary(count: Int, hidden: Int = 0): Notification {
        val pauseIntent = PendingIntent.getBroadcast(
            this,
            1,
            Intent(this, DownloadActionReceiver::class.java).setAction(DownloadActionReceiver.ACTION_PAUSE_ALL),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val b = builder()
            .setContentTitle("Joe Tube")
            .setContentText(
                if (hidden > 0) {
                    getString(R.string.download_summary_count_hidden, count, hidden)
                } else {
                    getString(R.string.download_summary_count, count)
                }
            )
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(
                Notification.Action.Builder(null, getString(R.string.download_pause_all), pauseIntent).build()
            )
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
