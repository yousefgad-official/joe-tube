package com.joetube.app

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.provider.MediaStore
import android.os.Looper
import android.util.Log
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

/**
 * Bridge between Dart and the bundled yt-dlp (youtubedl-android).
 *
 * Downloads run on a small fixed pool and everything else (version, search,
 * extract) on a single thread: yt-dlp is one Python process per call
 * and the library tracks them by id, so a queue must not serialise behind the
 * screen that is waiting for a search. Results are posted back to the main
 * thread because MethodChannel.Result must be answered there.
 */
class YtdlpBridge(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val TAG = "JOETUBE_YTDLP"
        const val METHOD_CHANNEL = "joetube/ytdlp"
        const val EVENT_CHANNEL = "joetube/ytdlp/progress"

        const val VIDEO_SELECTOR = "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b"
        // m4a/AAC first: it plays in every player and library. webm/opus is the
        // fallback for a source that offers nothing else.
        const val AUDIO_SELECTOR = "ba[ext=m4a]/ba[ext=mp4]/ba"
        const val DEFAULT_DOWNLOAD_THREADS = 3

        /**
         * A hard ceiling on yt-dlp processes, whatever the setting says: each
         * one is a full Python interpreter, and a hundred of them is an
         * out-of-memory kill, not a faster queue.
         */
        const val MAX_DOWNLOAD_THREADS = 8
    }

    /**
     * Downloads run on their own small pool so a queue of 100 does not serialise
     * behind one thread, and search/extract keep a separate thread so a long
     * download never blocks the screen that is waiting for a search result.
     * yt-dlp itself is safe to run concurrently: the library keeps one process
     * per call and tracks them by id.
     */
    @Volatile
    private var downloadPool = Executors.newFixedThreadPool(DEFAULT_DOWNLOAD_THREADS)
    private val pool = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var initialized = false
    private var ready = false
    private var quickjsPath: String? = null
    private var quickjsScanned = false
    private var lastUpdate: String = "unknown"
    /** Guards the counters below; never held across a yt-dlp call. */
    private val engineLock = Any()
    private val engineExecutor = Executors.newSingleThreadExecutor()
    private var activeCalls = 0
    private var engineUpdating = false
    private var engineScheduled = false
    private var engineVersion: String = "unknown"
    private var engineUpdatedAt: Long = 0L

    /**
     * Initialise once, and never wait on the network here.
     *
     * The engine update used to run inside this gate, so the first search of a
     * cold start waited on a download. It now runs on its own thread, minutes
     * after the first screens are up, and only when nothing is running: the
     * swap must not happen under a live call (the library replaces the yt-dlp
     * zip, and a process started mid-swap dies with "zipimport.ZipImportError").
     * A call that arrives during a swap waits for it and says how long it
     * waited, so the number is in the log instead of being guessed.
     */
    @Synchronized
    private fun initOnce() {
        if (ready) {
            return
        }
        if (!initialized) {
            YoutubeDL.getInstance().init(context)
            initialized = true
            val startedAt = System.currentTimeMillis()
            Log.i(TAG, "yt-dlp initialised")
            engineVersion = runWithTimeout(30_000L, "VERSION") { safeVersion() } ?: "timeout"
            engineUpdatedAt = context.getSharedPreferences("joetube", Context.MODE_PRIVATE)
                .getLong("ytdlp_update_at", 0L)
            Log.i(TAG, "ENGINE version=$engineVersion updated_at=$engineUpdatedAt wait_ms=0")
            // Every step here is bounded: any one of them can stall on a phone.
            // A stalled step is skipped and logged instead of freezing the player.
            Log.i(TAG, "FFMPEG init=${runWithTimeout(15_000L, "FFMPEG") { initFfmpeg() } ?: "timeout"}")
            Log.i(TAG, "JS verify=${runWithTimeout(15_000L, "JS") { verifyJs() } ?: "timeout"}")
            Log.i(TAG, "PERF init_done ms=${System.currentTimeMillis() - startedAt}")
            scheduleEngineUpdate()
        }
        val waitingSince = System.currentTimeMillis()
        while (true) {
            val swapping = synchronized(engineLock) { engineUpdating }
            if (!swapping) {
                break
            }
            try {
                Thread.sleep(100L)
            } catch (e: InterruptedException) {
                Thread.currentThread().interrupt()
                break
            }
        }
        val waited = System.currentTimeMillis() - waitingSince
        if (waited > 50L) {
            Log.i(TAG, "ENGINE waited_on_swap_ms=$waited")
        }
        ready = true
    }

    /**
     * One update a day at most, on its own thread, and only when the app is
     * quiet. A failed or skipped update leaves the bundled engine in place, so
     * nothing here can stop a search.
     */
    private fun scheduleEngineUpdate() {
        synchronized(engineLock) {
            if (engineScheduled) {
                return
            }
            engineScheduled = true
        }
        engineExecutor.execute {
            try {
                // Long enough that the first screens and their searches are done.
                Thread.sleep(120_000L)
                val prefs = context.getSharedPreferences("joetube", Context.MODE_PRIVATE)
                val lastAt = prefs.getLong("ytdlp_update_at", 0L)
                if (lastAt > 0L && System.currentTimeMillis() - lastAt < 24L * 60L * 60L * 1000L) {
                    Log.i(TAG, "ENGINE version=$engineVersion updated_at=$lastAt wait_ms=0 note=recent")
                    return@execute
                }
                var waited = 0L
                while (waited < 300_000L) {
                    val busy = synchronized(engineLock) { activeCalls }
                    if (busy == 0) {
                        break
                    }
                    Thread.sleep(2_000L)
                    waited += 2_000L
                }
                synchronized(engineLock) { engineUpdating = true }
                try {
                    lastUpdate = updateYtdlp()
                    if (lastUpdate.startsWith("ok")) {
                        engineVersion = safeVersion()
                        engineUpdatedAt = System.currentTimeMillis()
                        prefs.edit().putLong("ytdlp_update_at", engineUpdatedAt).apply()
                    }
                    Log.i(TAG, "ENGINE version=$engineVersion updated_at=$engineUpdatedAt wait_ms=$waited result=$lastUpdate")
                } finally {
                    synchronized(engineLock) { engineUpdating = false }
                }
            } catch (t: Throwable) {
                synchronized(engineLock) { engineUpdating = false }
                Log.e(TAG, "ENGINE update failed: ${t.javaClass.simpleName}: ${t.message}")
            }
        }
    }

    /** Count a call so the update never swaps the zip under it. */
    private fun enterCall() {
        synchronized(engineLock) { activeCalls++ }
    }

    private fun exitCall() {
        synchronized(engineLock) { if (activeCalls > 0) activeCalls-- }
    }

    /**
     * yt-dlp needs the ffmpeg package initialised before it can merge separate
     * video and audio streams. Without this the packaged binary is executed
     * directly and dies with "library libavdevice.so.61 not found".
     */
    private fun initFfmpeg(): String = try {
        val clazz = Class.forName("com.yausername.ffmpeg.FFmpeg")
        val instance = clazz.getMethod("getInstance").invoke(null)
        clazz.getMethod("init", Context::class.java).invoke(instance, context)
        "ok"
    } catch (t: Throwable) {
        "failed: ${t.javaClass.simpleName}: ${t.message}"
    }

    /** Runs [block] on its own thread and gives up after [millis]. */
    private fun <T> runWithTimeout(millis: Long, label: String, block: () -> T): T? {
        var value: T? = null
        val worker = Thread {
            try {
                value = block()
            } catch (t: Throwable) {
                Log.e(TAG, "$label failed: ${t.javaClass.simpleName}: ${t.message}")
            }
        }
        worker.isDaemon = true
        worker.start()
        worker.join(millis)
        if (worker.isAlive) {
            Log.e(TAG, "$label still running after ${millis}ms, giving up on it")
            return null
        }
        return value
    }

    private fun safeVersion(): String = try {
        versionRaw()
    } catch (t: Throwable) {
        "unknown: ${t.message}"
    }

    private fun versionRaw(): String {
        val request = YoutubeDLRequest("")
        request.addOption("--no-warnings")
        request.addOption("--version")
        return YoutubeDL.getInstance().execute(request).out?.trim() ?: ""
    }

    /**
     * Ask the library to replace its bundled yt-dlp with the latest release.
     * The library exposes this as a Kotlin object call, so no reflection is
     * needed: reflection was tried first and only ever produced noise.
     */
    private fun updateYtdlp(): String {
        return try {
            val status = YoutubeDL.updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
            val version = safeVersion()
            Log.i(TAG, "UPDATE done status=$status version=$version")
            "ok: $status version=$version"
        } catch (t: Throwable) {
            Log.e(TAG, "UPDATE failed: ${t.javaClass.simpleName}: ${t.message}", t)
            "failed: ${t.javaClass.simpleName}: ${t.message}"
        }
    }

    /** Disable the bundled QuickJS if yt-dlp refuses the runtime flag. */
    private fun verifyJs(): String {
        val path = quickjs() ?: return "none"
        return try {
            val request = YoutubeDLRequest("")
            request.addOption("--no-warnings")
            request.addOption("--js-runtimes", "quickjs:$path")
            request.addOption("--version")
            val response = YoutubeDL.getInstance().execute(request)
            if (response.exitCode == 0) {
                "ok"
            } else {
                quickjsPath = null
                "disabled exit=${response.exitCode}"
            }
        } catch (t: Throwable) {
            quickjsPath = null
            "disabled ${t.message?.take(140)}"
        }
    }

    /** Timed checks logged on every launch, so a device log alone is evidence. */
    fun diagnose() {
        Thread {
            try {
                initOnce()
                Log.i(TAG, "DIAG init ok")
            } catch (t: Throwable) {
                Log.e(TAG, "DIAG init failed: ${t.javaClass.simpleName}: ${t.message}", t)
                return@Thread
            }
            val checks = listOf(
                "version" to "",
                "direct_mp4" to "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8",
                "youtube" to "https://www.youtube.com/watch?v=aqz-KE-bpKQ",
            )
            for ((label, url) in checks) {
                try {
                    val request = YoutubeDLRequest(url)
                    request.addOption("--no-warnings")
                    when (label) {
                        "version" -> request.addOption("--version")
                        else -> {
                            request.addOption("--no-playlist")
                            request.addOption("-f", "best")
                            request.addOption("-g")
                        }
                    }
                    val startedAt = System.currentTimeMillis()
                    val response = YoutubeDL.getInstance().execute(request)
                    logResponse(label, response, startedAt)
                } catch (t: Throwable) {
                    Log.e(TAG, "DIAG $label failed: ${t.javaClass.simpleName}: ${t.message}", t)
                }
            }
            Log.i(TAG, "DIAG done")
        }.start()
    }

    private fun logResponse(label: String, response: com.yausername.youtubedl_android.YoutubeDLResponse, startedAt: Long) {
        val ms = System.currentTimeMillis() - startedAt
        val out = (response.out ?: "").trim()
        val err = (response.err ?: "").trim()
        Log.i(TAG, "RESULT $label exit=${response.exitCode} ms=$ms")
        if (out.isNotEmpty()) {
            Log.i(TAG, "STDOUT $label ${out.take(400).replace("\n", " | ")}")
        }
        if (err.isNotEmpty()) {
            Log.i(TAG, "STDERR $label ${err.take(700).replace("\n", " | ")}")
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "version" -> pool.execute {
                try {
                    // The warm-up calls this first thing after the first frame.
                    // It used to skip initOnce(), so yt-dlp answered "instance
                    // not initialized", the warm-up did nothing, and the first
                    // search still paid the whole initialisation itself.
                    initOnce()
                    // initOnce already ran a version, so this returns it instead
                    // of running yt-dlp a second time and keeping the pool busy.
                    val known = engineVersion
                    ok(
                        result,
                        if (known.isNotEmpty() && known != "unknown" && known != "timeout") {
                            known
                        } else {
                            versionRaw()
                        },
                    )
                } catch (t: Throwable) {
                    fail(result, t)
                }
            }

            "probe" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.error("bad_args", "url is required", null)
                    return
                }
                pool.execute {
                    try {
                        ok(result, probe(url))
                    } catch (t: Throwable) {
                        fail(result, t)
                    }
                }
            }

            "extract" -> {
                val url = call.argument<String>("url")
                val audioOnly = call.argument<Boolean>("audioOnly") ?: false
                if (url.isNullOrBlank()) {
                    result.error("bad_args", "url is required", null)
                    return
                }
                pool.execute {
                    try {
                        ok(result, extract(url, audioOnly))
                    } catch (t: Throwable) {
                        fail(result, t)
                    }
                }
            }

            "search" -> {
                val query = call.argument<String>("query")
                val limit = call.argument<Int>("limit") ?: 20
                if (query.isNullOrBlank()) {
                    result.error("bad_args", "query is required", null)
                    return
                }
                pool.execute {
                    try {
                        ok(result, search(query, limit))
                    } catch (t: Throwable) {
                        fail(result, t)
                    }
                }
            }

            "setConcurrency" -> {
                val value = call.argument<Int>("value") ?: DEFAULT_DOWNLOAD_THREADS
                try {
                    ok(result, setConcurrency(value))
                } catch (t: Throwable) {
                    fail(result, t)
                }
            }

            "download" -> {
                val url = call.argument<String>("url")
                val dir = call.argument<String>("dir")
                val audioOnly = call.argument<Boolean>("audioOnly") ?: false
                val playlist = call.argument<Boolean>("playlist") ?: false
                if (url.isNullOrBlank() || dir.isNullOrBlank()) {
                    result.error("bad_args", "url and dir are required", null)
                    return
                }
                val taskId = call.argument<String>("taskId") ?: url.hashCode().toString()
                downloadPool.execute {
                    try {
                        ok(result, download(url, dir, audioOnly, playlist, taskId))
                    } catch (t: Throwable) {
                        fail(result, t)
                    }
                }
            }

            "cancelDownload" -> {
                val taskId = call.argument<String>("taskId")
                if (taskId.isNullOrBlank()) {
                    result.error("bad_args", "taskId is required", null)
                    return
                }
                val killed = YoutubeDL.getInstance().destroyProcessById(taskId)
                Log.i(TAG, "CANCEL task=$taskId killed=$killed")
                ok(result, killed)
            }

            else -> result.notImplemented()
        }
    }


    /**
     * Copy a finished download into the phone's shared Downloads/JoeTube
     * folder, so the file is visible in Files/Gallery and in any player, not
     * only inside the app.
     */
    private fun publish(localPath: String): String {
        return try {
            val file = File(localPath)
            if (!file.isFile || file.length() <= 0L) {
                return ""
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                return ""
            }
            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, file.name)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeFor(file.name))
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/JoeTube")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return ""
            resolver.openOutputStream(uri)?.use { out ->
                file.inputStream().use { input -> input.copyTo(out, 256 * 1024) }
            }
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
            uri.toString()
        } catch (t: Throwable) {
            Log.e(TAG, "PUBLISH failed: ${t.javaClass.simpleName}: ${t.message}")
            ""
        }
    }

    private fun mimeFor(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
        "mp4", "m4v" -> "video/mp4"
        "mkv" -> "video/x-matroska"
        "webm" -> "video/webm"
        "m4a" -> "audio/mp4"
        "mp3" -> "audio/mpeg"
        "opus" -> "audio/opus"
        else -> "application/octet-stream"
    }

    /**
     * The number of downloads that may run at once follows the setting. A pool
     * smaller than the queue would leave the extra tasks at 0% with no reason,
     * and one fixed at three would silently cap a user who asked for more.
     */
    private fun setConcurrency(value: Int): String {
        val size = value.coerceIn(1, MAX_DOWNLOAD_THREADS)
        if (size == currentThreads) {
            return "pool=$size"
        }
        val previous = downloadPool
        downloadPool = Executors.newFixedThreadPool(size)
        currentThreads = size
        previous.shutdown()
        Log.i(TAG, "POOL size=$size")
        return "pool=$size"
    }

    @Volatile
    private var currentThreads = DEFAULT_DOWNLOAD_THREADS

    private fun baseRequest(url: String, audioOnly: Boolean, playlist: Boolean = false): YoutubeDLRequest {
        val request = YoutubeDLRequest(url)
        // IPv4 only: on a phone without an IPv6 route, Python resolves an AAAA
        // address first and every request dies with "Network is unreachable".
        request.addOption("--force-ipv4")
        // Fail a stalled attempt instead of holding the worker forever.
        request.addOption("--socket-timeout", "15")
        // One video by default; a playlist link downloads the list only when the
        // user turned that on.
        if (!playlist) {
            request.addOption("--no-playlist")
        }
        request.addOption("--no-mtime")
        request.addOption("--no-cache-dir")
        request.addOption("--no-warnings")
        quickjs()?.let { request.addOption("--js-runtimes", "quickjs:$it") }
        if (audioOnly) {
            request.addOption("-f", AUDIO_SELECTOR)
        }
        return request
    }

    /**
     * yt-dlp 2026 needs a JavaScript runtime to solve YouTube's player JS.
     * youtubedl-android ships QuickJS as libqjs.so inside its python package.
     */
    private fun quickjs(): String? {
        if (quickjsScanned) {
            return quickjsPath
        }
        quickjsScanned = true
        val roots = listOfNotNull(context.noBackupFilesDir, context.filesDir)
        for (root in roots) {
            val hit = findFile(root, "libqjs.so", 6)
            if (hit != null) {
                quickjsPath = hit.absolutePath
                Log.i(TAG, "JS quickjs=${hit.absolutePath}")
                return quickjsPath
            }
        }
        Log.i(TAG, "JS quickjs=not found")
        return null
    }

    private fun findFile(dir: File, name: String, depth: Int): File? {
        if (depth < 0 || !dir.isDirectory) {
            return null
        }
        val direct = File(dir, name)
        if (direct.isFile) {
            return direct
        }
        for (child in dir.listFiles() ?: emptyArray<File>()) {
            if (child.isDirectory) {
                val hit = findFile(child, name, depth - 1)
                if (hit != null) {
                    return hit
                }
            }
        }
        return null
    }

    private data class Attempt(val label: String, val format: String?, val clients: String?)

    private fun attemptsFor(audioOnly: Boolean): List<Attempt> {
        val clients = listOf<String?>(
            null,
            "tv_samsung,visionos,mweb,android,ios",
            "tv",
        )
        // H.264 first. `b[ext=mp4]` can hand back VP9 or AV1 in an mp4
        // container, the URL serves it fine, and ExoPlayer on some Android
        // builds then fails the whole item with "Source error". A codec the
        // phone cannot decode looks exactly like a refused link, so the first
        // attempts ask for the pair every Android decodes.
        val formats = if (audioOnly) {
            listOf("ba[acodec^=mp4a]/$AUDIO_SELECTOR")
        } else {
            listOf(
                "bv*[vcodec^=avc1]+ba[acodec^=mp4a]",
                "b[ext=mp4][vcodec^=avc1]",
                VIDEO_SELECTOR,
            )
        }
        val rows = mutableListOf<Attempt>()
        for (client in clients) {
            for (format in formats) {
                rows.add(Attempt("format=$format clients=${client ?: "default"}", format, client))
            }
        }
        rows.add(Attempt("all formats", null, null))
        rows.add(Attempt("all formats clients=tv_samsung,visionos,mweb,android,ios", null,
            "tv_samsung,visionos,mweb,android,ios"))
        return rows
    }

    private fun requestFor(url: String, attempt: Attempt, audioOnly: Boolean): YoutubeDLRequest {
        val request = baseRequest(url, audioOnly)
        attempt.format?.let { request.addOption("-f", it) }
        attempt.clients?.let {
            request.addOption("--extractor-args", "youtube:player_client=$it")
        }
        request.addOption("-J")
        return request
    }

    private fun extract(url: String, audioOnly: Boolean): Map<String, Any?> {
        initOnce()
        enterCall()
        try {
            return extractInner(url, audioOnly)
        } finally {
            exitCall()
        }
    }

    private fun extractInner(url: String, audioOnly: Boolean): Map<String, Any?> {
        // Never let the UI spin forever: attempts share one deadline, and a
        // YouTube bot-check stops the loop because no other client will help.
        val deadline = System.currentTimeMillis() + 150_000L
        val report = StringBuilder()
        report.append("yt-dlp ").append(safeVersion()).append('\n')
        report.append("update=").append(lastUpdate).append('\n')
        report.append("js=").append(quickjs() ?: "none").append("\n\n")
        var lastError = "no attempt ran"
        var botCheck = false
        var refused = false
        for (attempt in attemptsFor(audioOnly)) {
            if (System.currentTimeMillis() > deadline) {
                report.append("--- deadline reached, remaining attempts skipped\n")
                break
            }
            val request = requestFor(url, attempt, audioOnly)
            val startedAt = System.currentTimeMillis()
            var raw = ""
            var exit = -1
            try {
                val response = YoutubeDL.getInstance().execute(request)
                exit = response.exitCode
                raw = response.out?.trim().orEmpty()
                Log.i(TAG, "PERF extract_attempt fail=${attempt.label} exit=$exit ms=${System.currentTimeMillis() - startedAt}")
                if (exit != 0 || raw.isEmpty()) {
                    val err = (response.err ?: "").trim()
                    report.append("--- ").append(attempt.label).append(" exit=").append(exit)
                        .append("\n").append(err.take(1500)).append("\n\n")
                    lastError = err.take(600).ifEmpty { "exit=$exit with no output" }
                    if (isBotCheck(err)) {
                        botCheck = true
                        report.append("--- youtube refused this network (bot check), stopping\n")
                        break
                    }
                    continue
                }
            } catch (t: Throwable) {
                report.append("--- ").append(attempt.label).append(" threw: ")
                    .append(t.message?.take(1500)).append("\n\n")
                lastError = t.message ?: t.javaClass.simpleName
                if (isBotCheck(lastError)) {
                    botCheck = true
                    report.append("--- youtube refused this network (bot check), stopping\n")
                    break
                }
                continue
            }
            val info = try {
                JSONObject(raw)
            } catch (t: Throwable) {
                report.append("--- ").append(attempt.label).append(" unparseable json\n\n")
                lastError = "unparseable yt-dlp output"
                continue
            }
            val picked = pickStreams(info, audioOnly)
            if (picked != null) {
                val headers = headersFor(info)
                val (serves, status) = streamServes(picked.first, headers)
                if (!serves) {
                    report.append("--- ").append(attempt.label)
                        .append(" url refused status=").append(status).append("\n\n")
                    val host = runCatching { java.net.URL(picked.first).host }.getOrDefault("?")
                    val codec = codecOf(info, picked.first)
                    report.append("--- probe host=").append(host).append(" codec=")
                        .append(codec).append("\n")
                    lastError = "YouTube refused the media URL (HTTP $status) from $host, codec $codec"
                    refused = true
                    continue
                }
            }
            if (picked == null) {
                val formatCount = info.optJSONArray("formats")?.length() ?: 0
                report.append("--- ").append(attempt.label)
                    .append(" exit=0 but no stream url (formats=").append(formatCount).append(")\n\n")
                lastError = "no playable format in yt-dlp output (formats=$formatCount)"
                continue
            }
            Log.i(TAG, "PERF extract_attempt ok=${attempt.label} ms=${System.currentTimeMillis() - startedAt}")
            report.append("--- ").append(attempt.label).append(" OK\n")
            return videoMap(info, picked.first, picked.second, url) + ("diagnostics" to report.toString())
        }
        Log.e(TAG, "EXTRACT failed for $url botCheck=$botCheck refused=$refused")
        val prefix = when {
            botCheck -> "BOT_CHECK: "
            refused -> "REFUSED: "
            else -> ""
        }
        throw IllegalStateException("$prefix$lastError\n\n$report")
    }

    private fun isBotCheck(message: String): Boolean {
        val lower = message.lowercase()
        return lower.contains("sign in to confirm") ||
            lower.contains("not a bot") ||
            lower.contains("confirm you") && lower.contains("bot")
    }

    /** Returns the playable video URL and, when the format is video-only, an audio URL. */
    private fun pickStreams(info: JSONObject, audioOnly: Boolean): Pair<String, String>? {
        val direct = info.optString("url")
        if (direct.isNotEmpty()) {
            return Pair(direct, "")
        }
        val requested = info.optJSONArray("requested_formats")
        if (requested != null && requested.length() > 0) {
            var video = ""
            var audio = ""
            for (i in 0 until requested.length()) {
                val f = requested.optJSONObject(i) ?: continue
                val u = f.optString("url")
                if (u.isEmpty()) {
                    continue
                }
                val hasVideo = f.optString("vcodec", "none") != "none"
                if (hasVideo && video.isEmpty()) {
                    video = u
                } else if (!hasVideo && audio.isEmpty()) {
                    audio = u
                }
            }
            if (video.isNotEmpty()) {
                return Pair(video, audio)
            }
            if (audio.isNotEmpty() && audioOnly) {
                return Pair(audio, "")
            }
        }
        val formats = info.optJSONArray("formats") ?: return null
        var bestMuxed = ""
        var bestMuxedScore = -1
        var bestVideo = ""
        var bestVideoScore = -1
        var bestAudio = ""
        var bestAudioScore = -1
        for (i in 0 until formats.length()) {
            val f = formats.optJSONObject(i) ?: continue
            val u = f.optString("url")
            if (u.isEmpty()) {
                continue
            }
            val hasVideo = f.optString("vcodec", "none") != "none"
            val hasAudio = f.optString("acodec", "none") != "none"
            val height = f.optInt("height", 0)
            val tbr = f.optDouble("tbr", 0.0).toInt()
            if (hasVideo && hasAudio) {
                if (height > bestMuxedScore) {
                    bestMuxedScore = height
                    bestMuxed = u
                }
            } else if (hasVideo) {
                if (height > bestVideoScore) {
                    bestVideoScore = height
                    bestVideo = u
                }
            } else if (hasAudio) {
                if (tbr > bestAudioScore) {
                    bestAudioScore = tbr
                    bestAudio = u
                }
            }
        }
        if (audioOnly) {
            return if (bestAudio.isNotEmpty()) Pair(bestAudio, "") else null
        }
        if (bestMuxed.isNotEmpty()) {
            return Pair(bestMuxed, "")
        }
        if (bestVideo.isNotEmpty()) {
            return Pair(bestVideo, bestAudio)
        }
        return null
    }

    /** The codecs behind a chosen stream URL, for a message a person can act on. */
    private fun codecOf(info: JSONObject, streamUrl: String): String {
        fun scan(list: org.json.JSONArray?): String {
            if (list == null) {
                return ""
            }
            for (i in 0 until list.length()) {
                val f = list.optJSONObject(i) ?: continue
                if (f.optString("url") != streamUrl) {
                    continue
                }
                val v = f.optString("vcodec", "none")
                val a = f.optString("acodec", "none")
                return "$v/$a"
            }
            return ""
        }
        val found = scan(info.optJSONArray("requested_formats")).ifEmpty {
            scan(info.optJSONArray("formats"))
        }
        return found.ifEmpty {
            "${info.optString("vcodec", "none")}/${info.optString("acodec", "none")}"
        }
    }

    /** The headers yt-dlp wants sent with the media URL, kept in one place so
     *  the probe below asks for the byte the same way playback will. */
    private fun headersFor(info: JSONObject): Map<String, String> {
        val headers = mutableMapOf<String, String>()
        info.optJSONObject("http_headers")?.let { obj ->
            for (key in obj.keys()) {
                headers[key] = obj.optString(key)
            }
        }
        return headers
    }

    /**
     * A stream URL is only worth handing to the player if it serves bytes.
     *
     * yt-dlp calls an extraction successful as soon as it has JSON, and YouTube
     * hands out media URLs that answer 403 to a client without the token that
     * goes with them. ExoPlayer then reports a bare "Source error" and the
     * screen cannot say why. Asking for one byte, with the same headers, tells
     * a refused URL from a good one while there are still attempts left to try.
     * Returns the HTTP status, or -1 when the request itself failed.
     */
    private fun probeStream(streamUrl: String, headers: Map<String, String>): Int {
        if (streamUrl.isEmpty()) {
            return -1
        }
        val host = runCatching { java.net.URL(streamUrl).host }.getOrDefault("?")
        var connection: java.net.HttpURLConnection? = null
        return try {
            val conn = java.net.URL(streamUrl).openConnection() as java.net.HttpURLConnection
            connection = conn
            conn.instanceFollowRedirects = true
            conn.connectTimeout = 8000
            conn.readTimeout = 8000
            conn.requestMethod = "GET"
            conn.setRequestProperty("Range", "bytes=0-1")
            for ((key, value) in headers) {
                if (key.equals("Range", ignoreCase = true) || key.equals("Host", ignoreCase = true)) {
                    continue
                }
                conn.setRequestProperty(key, value)
            }
            val code = conn.responseCode
            Log.i(TAG, "PROBE host=$host status=$code")
            code
        } catch (t: Throwable) {
            Log.i(TAG, "PROBE host=$host error=${t.javaClass.simpleName}")
            -1
        } finally {
            connection?.disconnect()
        }
    }

    /** 200 and 206 serve bytes; anything else is YouTube refusing this client. */
    private fun streamServes(streamUrl: String, headers: Map<String, String>): Pair<Boolean, Int> {
        val status = probeStream(streamUrl, headers)
        // -1 is the probe's own network failure, not a refusal: the player may
        // still work, so it must not throw away an otherwise good attempt.
        return Pair(status == 200 || status == 206 || status == -1, status)
    }

    private fun videoMap(info: JSONObject, streamUrl: String, audioUrl: String, url: String): Map<String, Any?> {
        val thumbnails = info.optJSONArray("thumbnails")
        val thumbnail = info.optString("thumbnail").ifEmpty {
            if (thumbnails != null && thumbnails.length() > 0) {
                thumbnails.optJSONObject(thumbnails.length() - 1)?.optString("url") ?: ""
            } else {
                ""
            }
        }
        val headers = headersFor(info)
        return mapOf(
            "url" to streamUrl,
            "audioUrl" to audioUrl,
            "httpHeaders" to headers,
            "id" to info.optString("id"),
            "title" to info.optString("title"),
            "uploader" to info.optString("uploader", info.optString("channel")),
            "durationSeconds" to info.optDouble("duration", 0.0),
            "thumbnail" to thumbnail,
            "ext" to info.optString("ext", "mp4"),
            "vcodec" to codecOf(info, streamUrl),
            "filesize" to info.optLong("filesize", info.optLong("filesize_approx", 0L)),
            "ageLimit" to info.optInt("age_limit", 0),
            "isLive" to info.optBoolean("is_live", false),
            "webpageUrl" to info.optString("webpage_url", url),
            "description" to info.optString("description").take(600),
        )
    }

    /** Full report for the on-device diagnostics screen. */
    private fun probe(url: String): String {
        initOnce()
        val report = StringBuilder()
        report.append("version=").append(safeVersion()).append('\n')
        report.append("update=").append(lastUpdate).append('\n')
        report.append("js=").append(quickjs() ?: "none").append('\n')
        report.append("url=").append(url).append("\n\n")
        for (attempt in attemptsFor(false)) {
            val request = requestFor(url, attempt, false)
            val startedAt = System.currentTimeMillis()
            try {
                val response = YoutubeDL.getInstance().execute(request)
                val out = response.out?.trim().orEmpty()
                val picked = if (out.startsWith("{")) pickStreams(JSONObject(out), false) else null
                report.append("=== ").append(attempt.label)
                    .append(" exit=").append(response.exitCode)
                    .append(" ms=").append(System.currentTimeMillis() - startedAt)
                    .append(" stream=").append(if (picked == null) "no" else "yes").append('\n')
                val err = (response.err ?: "").trim()
                if (err.isNotEmpty()) {
                    report.append(err.take(1200)).append('\n')
                }
                if (picked == null && out.isNotEmpty()) {
                    report.append("stdout=").append(out.take(400)).append('\n')
                }
            } catch (t: Throwable) {
                report.append("=== ").append(attempt.label).append(" threw: ")
                    .append(t.message?.take(800)).append('\n')
            }
            report.append('\n')
        }
        return report.toString()
    }

    private fun search(query: String, limit: Int): List<Map<String, Any?>> {
        val engineWaitStart = System.currentTimeMillis()
        initOnce()
        val engineWait = System.currentTimeMillis() - engineWaitStart
        Log.i(TAG, "SEARCH waited_on_engine_ms=$engineWait query=$query limit=$limit")
        enterCall()
        try {
            return searchInner(query, limit)
        } finally {
            exitCall()
        }
    }

    private fun searchInner(query: String, limit: Int): List<Map<String, Any?>> {
        val request = YoutubeDLRequest("ytsearch$limit:$query")
        request.addOption("--force-ipv4")
        request.addOption("--socket-timeout", "15")
        request.addOption("--flat-playlist")
        request.addOption("--no-warnings")
        request.addOption("-J")
        val startedAt = System.currentTimeMillis()
        val response = YoutubeDL.getInstance().execute(request)
        logResponse("search:$query", response, startedAt)
        val raw = response.out?.trim()
        if (raw.isNullOrEmpty()) {
            throw IllegalStateException("yt-dlp search returned nothing (exit ${response.exitCode}): ${response.err?.take(400)}")
        }
        val root = JSONObject(raw)
        val entries = root.optJSONArray("entries") ?: return emptyList()
        val out = ArrayList<Map<String, Any?>>(entries.length())
        for (i in 0 until entries.length()) {
            val e = entries.optJSONObject(i) ?: continue
            val thumbnails = e.optJSONArray("thumbnails")
            val thumbnail = if (thumbnails != null && thumbnails.length() > 0) {
                thumbnails.optJSONObject(thumbnails.length() - 1)?.optString("url") ?: ""
            } else {
                e.optString("thumbnail")
            }
            out.add(
                mapOf(
                    "id" to e.optString("id"),
                    "title" to e.optString("title"),
                    "uploader" to e.optString("uploader", e.optString("channel")),
                    "durationSeconds" to e.optDouble("duration", 0.0),
                    "thumbnail" to thumbnail,
                    "webpageUrl" to e.optString(
                        "webpage_url",
                        "https://www.youtube.com/watch?v=" + e.optString("id"),
                    ),
                    "ageLimit" to e.optInt("age_limit", 0),
                )
            )
        }
        return out
    }

    private fun download(
        url: String,
        dir: String,
        audioOnly: Boolean,
        playlist: Boolean,
        taskId: String,
    ): Map<String, Any?> {
        initOnce()
        enterCall()
        try {
            return downloadInner(url, dir, audioOnly, playlist, taskId)
        } finally {
            exitCall()
        }
    }

    private fun downloadInner(
        url: String,
        dir: String,
        audioOnly: Boolean,
        playlist: Boolean,
        taskId: String,
    ): Map<String, Any?> {
        // Same fallback the player uses: YouTube refuses a media URL for one
        // client and serves it for another, and yt-dlp reports that as a plain
        // non-zero exit. One attempt per client, stopping at the first success.
        var response: com.yausername.youtubedl_android.YoutubeDLResponse? = null
        var out = ""
        for (client in listOf<String?>(null, "tv_samsung,visionos,mweb,android,ios", "tv")) {
            val request = baseRequest(url, audioOnly, playlist)
            // The name the user sees: the title, not the video id or the format id.
            request.addOption("-o", "$dir/%(title).80s.%(ext)s")
            request.addOption("--newline")
            client?.let { request.addOption("--extractor-args", "youtube:player_client=$it") }
            val startedAt = System.currentTimeMillis()
            // The id is how cancelDownload reaches this exact process: without
            // it a cancel only stops the row that shows progress while yt-dlp
            // keeps writing bytes to the phone.
            val attempt = YoutubeDL.getInstance().execute(request, taskId) { progress, etaSeconds, line ->
                val event = mapOf(
                    "url" to url,
                    "percent" to progress.toDouble(),
                    "etaSeconds" to etaSeconds.toLong(),
                    "line" to (line ?: ""),
                )
                main.post { sink?.success(event) }
            }
            logResponse("download:$url client=${client ?: "default"}", attempt, startedAt)
            response = attempt
            out = attempt.out ?: ""
            if (attempt.exitCode == 0) {
                break
            }
            val err = (attempt.err ?: "").lowercase()
            val refused = err.contains("403") || err.contains("forbidden") || err.contains("requested format is not available")
            Log.i(TAG, "DOWNLOAD retry client=${client ?: "default"} exit=${attempt.exitCode} refused=$refused")
            if (!refused) {
                break
            }
        }
        val finished = response ?: throw IllegalStateException("no download attempt ran")
        val destination = out.lineSequence()
            .map { it.trim() }
            .lastOrNull { it.contains("Destination:") }
            ?.substringAfter("Destination:")
            ?.trim()
            ?: ""
        val merged = out.lineSequence()
            .map { it.trim() }
            .lastOrNull { it.startsWith("Merging formats into") || it.contains("has already been downloaded") }
            ?.substringAfter("\"")
            ?.substringBefore("\"")
            ?: ""
        val localPath = if (merged.isNotEmpty()) merged else destination
        val publicPath = if (finished.exitCode == 0 && localPath.isNotEmpty()) publish(localPath) else ""
        Log.i(TAG, "PUBLISH local=$localPath public=$publicPath")
        return mapOf(
            "exitCode" to finished.exitCode,
            "path" to localPath,
            "publicPath" to publicPath,
            "output" to out.takeLast(800),
            "error" to (finished.err ?: "").takeLast(800),
        )
    }

    private fun ok(result: MethodChannel.Result, value: Any?) {
        main.post { result.success(value) }
    }

    private fun fail(result: MethodChannel.Result, t: Throwable) {
        Log.e(TAG, "yt-dlp call failed: ${t.javaClass.simpleName}: ${t.message}", t)
        val message = t.message ?: t.javaClass.simpleName
        main.post { result.error("ytdlp_failed", message, null) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }
}
