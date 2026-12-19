package com.joetube.app

import com.joetube.joetube.R

import android.Manifest
import android.app.NotificationChannel
import android.app.PendingIntent
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.app.PictureInPictureParams
import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.os.StatFs
import android.util.Rational
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

// audio_service declares its own service in the manifest and hands the engine
// to it through this Activity. Extending plain FlutterActivity made the plugin
// throw "The Activity class declared in your AndroidManifest.xml is wrong" at
// every start, so the media session never bound and background playback died.
class MainActivity : AudioServiceActivity() {

    private val channelPrefix = "joetube"
    private val notificationPermissionCode = 4711
    private val storagePermissionCode = 4712
    private var pendingLink: String? = null
    private var pendingStorageResult: MethodChannel.Result? = null
    private var pendingLockResult: MethodChannel.Result? = null
    private val lockRequestCode = 4713

    /** A link opened with VIEW, or shared as text with SEND. */
    private fun currentLink(): String? {
        val incoming = intent ?: return null
        // A notification tap asks for a screen inside the app, not for a link.
        if (incoming.getStringExtra("joetube_route") == "settings") {
            return "joetube://settings"
        }
        if (incoming.getStringExtra("joetube_route") == "downloads") {
            val task = incoming.getStringExtra("joetube_task")
            return if (task.isNullOrBlank()) "joetube://downloads" else "joetube://downloads?task=$task"
        }
        if (incoming.action == android.content.Intent.ACTION_VIEW) {
            return incoming.data?.toString()
        }
        if (incoming.action == android.content.Intent.ACTION_SEND && incoming.type?.startsWith("text/") == true) {
            return incoming.getStringExtra(android.content.Intent.EXTRA_TEXT)?.trim()
        }
        return null
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val url = currentLink() ?: return
        pendingLink = url
        MethodChannel(flutterEngine!!.dartExecutor.binaryMessenger, "joetube/links").invokeMethod("open", url)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // The link that started the app is kept until Dart asks for it. Pushing
        // it after a fixed delay used to lose it whenever the UI was slower than
        // the timer, which on a cold start is most of the time.
        pendingLink = currentLink()
        MethodChannel(messenger, "joetube/links").setMethodCallHandler { call, result ->
            when (call.method) {
                "consume" -> {
                    val link = pendingLink
                    pendingLink = null
                    result.success(link)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "joetube/share").setMethodCallHandler { call, result ->
            when (call.method) {
                "shareFile" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank() || !java.io.File(path).exists()) {
                        result.success(false)
                    } else {
                        result.success(shareFile(path))
                    }
                }
                else -> result.notImplemented()
            }
        }

        val ytdlp = YtdlpBridge(applicationContext)
        MethodChannel(messenger, YtdlpBridge.METHOD_CHANNEL).setMethodCallHandler(ytdlp)
        EventChannel(messenger, YtdlpBridge.EVENT_CHANNEL).setStreamHandler(ytdlp)
        // Device-side diagnostics are a debug tool, and they cost real network
        // calls on the same single worker thread that downloads use: a release
        // build that ran them made the first download of the session wait for
        // a test stream to finish. They stay in debug builds only.
        if ((applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            ytdlp.diagnose()
        }

        MethodChannel(messenger, "$channelPrefix/lock").setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(deviceLockAvailable())
                "authenticate" -> requestDeviceLock(result)
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/network").setMethodCallHandler { call, result ->
            when (call.method) {
                // True when the current connection is a mobile data connection the
                // user may be paying for. "Wi-Fi only" is enforced with this.
                "isMetered" -> result.success(isMetered())
                // "wifi", "mobile" or "unknown": what the app actually sees.
                "transport" -> result.success(transport())
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/pip").setMethodCallHandler { call, result ->
            if (call.method == "enter") {
                result.success(enterPip())
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/notifications").setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val title = call.argument<String>("title") ?: "Joe Tube"
                    val body = call.argument<String>("body") ?: ""
                    val taskId = call.argument<String>("taskId") ?: ""
                    // Android 13+ drops every notification until the user grants
                    // POST_NOTIFICATIONS, so ask the first time we need it.
                    ensureNotificationPermission()
                    showNotification(title, body, taskId)
                    result.success(null)
                }
                // Removing a download removes its notification with it.
                "cancel" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    if (taskId.isNotEmpty()) {
                        val manager = getSystemService(android.app.NotificationManager::class.java)
                        manager?.cancel(taskId.hashCode())
                    }
                    result.success(null)
                }
                "state" -> result.success(notificationState())
                "request" -> {
                    ensureNotificationPermission()
                    result.success(notificationState())
                }
                "openSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Real battery numbers for the battery screen: the phone's own values,
        // never an invented percentage.
        MethodChannel(messenger, "$channelPrefix/battery").setMethodCallHandler { call, result ->
            if (call.method == "state") {
                result.success(batteryState())
            } else {
                result.notImplemented()
            }
        }

        // Installing an update the user agreed to: a content:// URI through the
        // app's own FileProvider, because a file:// URI is refused on Android 7+.
        MethodChannel(messenger, "$channelPrefix/updater").setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        result.success(installApk(File(path)))
                    }
                }
                "canInstall" -> result.success(canInstallPackages())
                // An APK signed by anybody else would be a different app
                // pretending to be this one: it is refused here, before the
                // system installer ever sees it.
                "sameSignature" -> {
                    val path = call.argument<String>("path")
                    result.success(path != null && sameSignatureAsUs(path))
                }
                else -> result.notImplemented()
            }
        }

        // The download queue's foreground notifications. Dart pushes the whole
        // queue; the service only renders it.
        val downloadChannel = MethodChannel(messenger, "$channelPrefix/downloads")
        DownloadService.pauseAll = {
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                downloadChannel.invokeMethod("pauseAll", null)
            }
        }
        downloadChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val items = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
                    if (items.isEmpty()) {
                        startService(
                            Intent(this, DownloadService::class.java).setAction(DownloadService.ACTION_STOP)
                        )
                    } else {
                        val array = org.json.JSONArray()
                        for (item in items) {
                            val entry = org.json.JSONObject()
                            for ((key, value) in item) {
                                entry.put(key, value ?: org.json.JSONObject.NULL)
                            }
                            array.put(entry)
                        }
                        DownloadService.start(this, array.toString())
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/storage").setMethodCallHandler { call, result ->
            when (call.method) {
                "freeBytes" -> {
                    val path = call.argument<String>("path") ?: filesDir.absolutePath
                    result.success(freeBytes(path))
                }
                // READ_MEDIA_VIDEO / READ_MEDIA_AUDIO on Android 13 and later,
                // READ_EXTERNAL_STORAGE up to Android 12. The app asks at the
                // moment it needs to read the user's media, never at start-up.
                "permissionState" -> result.success(storagePermissionState())
                "requestPermission" -> requestStoragePermission(result)
                "openAppSettings" -> {
                    openAppSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/audio_extract").setMethodCallHandler { call, result ->
            when (call.method) {
                "capabilities" -> result.success(
                    mapOf(
                        "engine" to "android-media-muxer",
                        "formats" to listOf("m4a", "aac"),
                        "note" to "Remuxes the existing AAC track to M4A without re-encoding."
                    )
                )
                "extractAudio" -> {
                    val input = call.argument<String>("input")
                    val output = call.argument<String>("output")
                    val format = call.argument<String>("format") ?: "m4a"
                    if (input == null || output == null) {
                        result.error("bad_args", "input and output are required", null)
                    } else {
                        try {
                            result.success(extractAudio(input, output, format))
                        } catch (error: Exception) {
                            result.error("extract_failed", error.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        return try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .build()
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
            false
        }
    }

    /** granted / denied / blocked, the three states the UI has to tell apart. */
    private fun transport(): String {
        return try {
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
            val network = manager.activeNetwork ?: return "unknown"
            val caps = manager.getNetworkCapabilities(network) ?: return "unknown"
            when {
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN) -> "vpn"
                else -> "unknown"
            }
        } catch (t: Throwable) {
            "unknown"
        }
    }

    /**
     * "metered", "unmetered" or "unknown". Unknown is its own answer: a failed
     * lookup used to read as "not metered", which let a "Wi-Fi only" download
     * spend the user's data allowance without ever saying so.
     */
    private fun isMetered(): String {
        return try {
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
            val network = manager.activeNetwork ?: return "unknown"
            val caps = manager.getNetworkCapabilities(network) ?: return "unknown"
            if (!caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                "unknown"
            } else if (caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_NOT_METERED)) {
                "unmetered"
            } else {
                "metered"
            }
        } catch (t: Throwable) {
            "unknown"
        }
    }

    private fun notificationState(): String {
        // Ask first, block second: on Android 13 and later areNotificationsEnabled
        // is already false while POST_NOTIFICATIONS has never been requested, and
        // calling that "blocked" made the app skip the request it needed to make.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            if (!granted) {
                return "denied"
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (!manager.areNotificationsEnabled()) {
                return "blocked"
            }
        }
        return "granted"
    }

    private fun ensureNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        try {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), notificationPermissionCode)
        } catch (t: Throwable) {
            android.util.Log.w("JOETUBE_NOTIFY", "permission request failed: ${t.message}")
        }
    }

    private fun openNotificationSettings() {
        try {
            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (t: Throwable) {
            try {
                startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        .setData(Uri.parse("package:$packageName"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Throwable) {
                // Nothing else to try.
            }
        }
    }

    private fun showNotification(title: String, body: String, taskId: String = "") {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "joetube_downloads"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                getString(R.string.done_channel_name),
                NotificationManager.IMPORTANCE_DEFAULT
            )
            channel.description = getString(R.string.done_channel_description)
            manager.createNotificationChannel(channel)
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(this)
        }
        builder.setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setAutoCancel(true)
        // Tapping opens the app on the downloads tab, where the row is.
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            putExtra("joetube_route", "downloads")
            if (taskId.isNotEmpty()) {
                putExtra("joetube_task", taskId)
            }
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        if (launch != null) {
            val pending = PendingIntent.getActivity(
                this,
                taskId.hashCode(),
                launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            builder.setContentIntent(pending)
            // The failed-download text tells people to sign in from Settings, so
            // the notification carries the way there.
            val settingsLaunch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                putExtra("joetube_route", "settings")
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            if (settingsLaunch != null) {
                val settingsPending = PendingIntent.getActivity(
                    this,
                    taskId.hashCode() + 7919,
                    settingsLaunch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                builder.addAction(0, "الإعدادات", settingsPending)
            }
        }
        try {
            manager.notify(if (taskId.isEmpty()) title.hashCode() else taskId.hashCode(), builder.build())
            android.util.Log.i("JOETUBE_NOTIFY", "posted title=$title state=${notificationState()}")
        } catch (t: Throwable) {
            android.util.Log.e("JOETUBE_NOTIFY", "post failed: ${t.javaClass.simpleName}: ${t.message}")
        }
    }

    private fun batteryState(): Map<String, Any?> {
        val manager = getSystemService(Context.BATTERY_SERVICE) as android.os.BatteryManager
        val intent = registerReceiver(null, android.content.IntentFilter(android.content.Intent.ACTION_BATTERY_CHANGED))
        val level = manager.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val status = intent?.getIntExtra(android.os.BatteryManager.EXTRA_STATUS, -1) ?: -1
        val charging = status == android.os.BatteryManager.BATTERY_STATUS_CHARGING ||
            status == android.os.BatteryManager.BATTERY_STATUS_FULL
        val temperature = (intent?.getIntExtra(android.os.BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0
        val voltage = (intent?.getIntExtra(android.os.BatteryManager.EXTRA_VOLTAGE, 0) ?: 0) / 1000.0
        val currentUa = manager.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CURRENT_NOW)
        return mapOf(
            "level" to level,
            "charging" to charging,
            "temperature" to temperature,
            "voltage" to voltage,
            "currentMa" to currentUa / 1000.0,
            "healthy" to (level >= 20 && temperature in 0.0..40.0 && voltage >= 3.3)
        )
    }

    /** True when the system will let this app hand an APK to the installer. */
    private fun canInstallPackages(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        return packageManager.canRequestPackageInstalls()
    }

    /**
     * Opens the system installer for the downloaded APK. Returns "needs_permission"
     * when the user still has to allow installs from Joe Tube, and sends them to
     * that switch instead of failing silently.
     */
    private fun installApk(file: File): String {
        if (!file.exists()) {
            return "missing_file"
        }
        if (!canInstallPackages()) {
            try {
                startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                        .setData(Uri.parse("package:$packageName"))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Throwable) {
                // The user can still find the switch by hand.
            }
            return "needs_permission"
        }
        return try {
            val uri = androidx.core.content.FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file
            )
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            "started"
        } catch (t: Throwable) {
            android.util.Log.e("JOETUBE_UPDATE", "install failed: ${t.javaClass.simpleName}: ${t.message}")
            "failed"
        }
    }

    /** granted / denied / permanently_denied, the three states the UI tells apart. */
    private fun storagePermissionState(): String {
        if (hasStoragePermission()) {
            return "granted"
        }
        val rationale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            storagePermissions().any { shouldShowRequestPermissionRationale(it) }
        } else {
            false
        }
        // The dialog only appears while the system still offers to show it. Once
        // it has been asked and refused for good, only the settings page helps.
        return if (!rationale && storageAskedBefore()) "permanently_denied" else "denied"
    }

    private fun storagePermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            arrayOf(Manifest.permission.READ_MEDIA_VIDEO, Manifest.permission.READ_MEDIA_AUDIO)
        } else {
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
    }

    private fun hasStoragePermission(): Boolean {
        return storagePermissions().all {
            checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun storageAskedBefore(): Boolean {
        return getSharedPreferences("joetube", Context.MODE_PRIVATE)
            .getBoolean("storage_permission_asked", false)
    }

    private fun requestStoragePermission(result: MethodChannel.Result) {
        if (hasStoragePermission()) {
            result.success("granted")
            return
        }
        // A second request while one is open: answer the older one with the
        // current state so the Dart future never hangs.
        pendingStorageResult?.success(storagePermissionState())
        pendingStorageResult = result
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            pendingStorageResult = null
            result.success(storagePermissionState())
            return
        }
        try {
            getSharedPreferences("joetube", Context.MODE_PRIVATE).edit()
                .putBoolean("storage_permission_asked", true)
                .apply()
            requestPermissions(storagePermissions(), storagePermissionCode)
        } catch (t: Throwable) {
            android.util.Log.w("JOETUBE_STORAGE", "permission request failed: ${t.message}")
            pendingStorageResult = null
            result.success(storagePermissionState())
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == storagePermissionCode) {
            val pending = pendingStorageResult
            pendingStorageResult = null
            android.util.Log.i("JOETUBE_STORAGE", "storage permission now ${storagePermissionState()}")
            pending?.success(storagePermissionState())
        }
        if (requestCode == notificationPermissionCode) {
            // The answer is logged and the state is re-read by the app: ignoring
            // the result left the settings row showing "not asked" forever.
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            android.util.Log.i("JOETUBE_NOTIFY", "notification permission granted=$granted")
        }
    }

    /**
     * The vault opens only after the phone's own lock says yes. The system
     * confirm-credential screen covers PIN, pattern, password and, on phones
     * where the lock is bound to it, the fingerprint - without the app ever
     * seeing the secret.
     */
    private fun deviceLockAvailable(): Boolean {
        return try {
            val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
            keyguard.isDeviceSecure
        } catch (t: Throwable) {
            false
        }
    }

    private fun requestDeviceLock(result: MethodChannel.Result) {
        try {
            val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
            if (!keyguard.isDeviceSecure) {
                // Nothing on the phone to ask for: the vault is not pretending
                // to be locked when the device itself is not.
                result.success(true)
                return
            }
            val intent = keyguard.createConfirmDeviceCredentialIntent(
                getString(R.string.vault_confirm_title),
                getString(R.string.vault_confirm_body)
            )
            if (intent == null) {
                // The system refused to build the prompt: that is a no, not a yes.
                result.success(false)
                return
            }
            pendingLockResult = result
            startActivityForResult(intent, lockRequestCode)
        } catch (t: Throwable) {
            pendingLockResult = null
            android.util.Log.w("JOETUBE_LOCK", "lock check failed: ${t.message}")
            result.success(false)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == lockRequestCode) {
            val pending = pendingLockResult
            pendingLockResult = null
            pending?.success(resultCode == android.app.Activity.RESULT_OK)
        }
    }

    private fun openAppSettings() {
        try {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Throwable) {
            // Nothing else to try.
        }
    }

    private fun freeBytes(path: String): Long {
        // A folder that cannot be stat'ed (an unmounted SD card, a picked URI)
        // is "unknown", not a crash in the middle of a storage screen.
        return try {
            StatFs(path).availableBytes
        } catch (t: Throwable) {
            android.util.Log.w("JOETUBE_STORAGE", "free space of $path failed: ${t.message}")
            -1L
        }
    }

    /**
     * Remuxes the first audio track into an MP4/M4A container. No transcoding is
     * attempted: if the track is not AAC the call fails with a clear message so
     * the UI can report that the format needs FFmpeg.
     */
    private fun extractAudio(inputPath: String, outputPath: String, format: String): String {
        if (format != "m4a" && format != "aac") {
            throw UnsupportedOperationException("Only M4A/AAC remuxing is available on device.")
        }
        val extractor = MediaExtractor()
        extractor.setDataSource(inputPath)
        var audioTrack = -1
        var inputFormat: MediaFormat? = null
        for (index in 0 until extractor.trackCount) {
            val formatInfo = extractor.getTrackFormat(index)
            val mime = formatInfo.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                audioTrack = index
                inputFormat = formatInfo
                break
            }
        }
        if (audioTrack < 0 || inputFormat == null) {
            extractor.release()
            throw IllegalStateException("The file has no audio track.")
        }
        extractor.selectTrack(audioTrack)
        val outputFile = File(outputPath)
        outputFile.parentFile?.mkdirs()
        if (outputFile.exists()) {
            outputFile.delete()
        }
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val outputTrack = muxer.addTrack(inputFormat)
        muxer.start()

        val bufferSize = inputFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE).coerceAtLeast(256 * 1024)
        val buffer = ByteBuffer.allocate(bufferSize)
        val info = MediaCodec.BufferInfo()
        var samples = 0
        while (true) {
            val size = extractor.readSampleData(buffer, 0)
            if (size < 0) {
                break
            }
            info.offset = 0
            info.size = size
            info.presentationTimeUs = extractor.sampleTime
            info.flags = if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
                MediaCodec.BUFFER_FLAG_KEY_FRAME
            } else {
                0
            }
            muxer.writeSampleData(outputTrack, buffer, info)
            extractor.advance()
            samples++
        }
        muxer.stop()
        muxer.release()
        extractor.release()
        if (samples == 0) {
            throw IllegalStateException("No audio samples were read.")
        }
        return outputPath
    }
    /** Opens the system chooser for one file the user already downloaded. */
    private fun shareFile(path: String): Boolean {
        return try {
            val file = java.io.File(path)
            val uri = androidx.core.content.FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )
            val mime = when (file.extension.lowercase()) {
                "mp4", "mkv", "webm" -> "video/*"
                "mp3", "m4a", "opus", "aac", "wav" -> "audio/*"
                else -> "*/*"
            }
            val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                type = mime
                putExtra(android.content.Intent.EXTRA_STREAM, uri)
                addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(android.content.Intent.createChooser(send, null))
            true
        } catch (error: Exception) {
            false
        }
    }

    /** True when the APK at [path] is signed with this app's own certificate. */
    private fun sameSignatureAsUs(path: String): Boolean {
        return try {
            val flags = android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES
            val archive = packageManager.getPackageArchiveInfo(path, flags) ?: return false
            val ours = packageManager.getPackageInfo(packageName, flags)
            val theirSigners = archive.signingInfo?.apkContentsSigners?.map { it.toCharsString() } ?: return false
            val ourSigners = ours.signingInfo?.apkContentsSigners?.map { it.toCharsString() } ?: return false
            theirSigners.isNotEmpty() && theirSigners == ourSigners
        } catch (error: Throwable) {
            android.util.Log.e("JOETUBE_UPDATE", "signature check failed: ${error.javaClass.simpleName}")
            false
        }
    }

}
