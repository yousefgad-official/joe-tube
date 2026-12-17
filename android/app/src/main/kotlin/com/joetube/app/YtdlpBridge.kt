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
 * Every call runs on one background thread: yt-dlp is a Python process and the
 * library is not safe to drive concurrently. Results are posted back to the
 * main thread because MethodChannel.Result must be answered there.
 */
class YtdlpBridge(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val TAG = "JOETUBE_YTDLP"
        const val METHOD_CHANNEL = "joetube/ytdlp"
        const val EVENT_CHANNEL = "joetube/ytdlp/progress"

        const val VIDEO_SELECTOR = "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b"
        const val AUDIO_SELECTOR = "ba[ext=m4a]/ba/b"
    }

    private val pool = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var initialized = false
    private var ready = false

    /**
     * Initialise and self-update exactly once, and hold every other call until
     * that finishes. Without the gate a search that starts while the update is
     * swapping the yt-dlp zip dies with "zipimport.ZipImportError: bad local
     * file header".
     */
    @Synchronized
    private fun initOnce() {
        if (ready) {
            return
        }
        if (!initialized) {
            YoutubeDL.getInstance().init(context)
            initialized = true
            Log.i(TAG, "yt-dlp initialised")
            Log.i(TAG, "UPDATE bundled=${safeVersion()}")
            Log.i(TAG, "UPDATE result=${updateYtdlp()}")
            Log.i(TAG, "UPDATE now=${safeVersion()}")
            Log.i(TAG, "FFMPEG init=${initFfmpeg()}")
        }
        ready = true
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
     * UpdateChannel is a Kotlin class whose members are objects, so the exact
     * JVM shape is not obvious from Kotlin. Try the known shapes and log each
     * attempt; the app works with the bundled version if none of them match.
     */
    private fun updateYtdlp(): String {
        val candidates = listOf(
            "com.yausername.youtubedl_android.YoutubeDL\$UpdateChannel" to "_STABLE",
            "com.yausername.youtubedl_android.YoutubeDL\$UpdateChannel" to "STABLE",
            "com.yausername.youtubedl_android.YoutubeDL\$UpdateChannel\$STABLE" to "INSTANCE",
            "com.yausername.youtubedl_android.UpdateChannel" to "_STABLE",
            "com.yausername.youtubedl_android.UpdateChannel" to "STABLE",
        )
        for ((className, fieldName) in candidates) {
            try {
                val clazz = Class.forName("com.yausername.youtubedl_android.YoutubeDL")
                val instance = clazz.getMethod("getInstance").invoke(null)
                val channelClass = Class.forName(className)
                val channel = channelClass.getField(fieldName).get(null)
                val method = clazz.getMethod("updateYoutubeDL", Context::class.java, channelClass)
                val status = method.invoke(instance, context, channel)
                Log.i(TAG, "UPDATE used $className.$fieldName")
                return status?.toString() ?: "null"
            } catch (t: Throwable) {
                val cause = (t as? java.lang.reflect.InvocationTargetException)?.targetException ?: t
                Log.i(TAG, "UPDATE attempt $className.$fieldName failed: ${cause.javaClass.simpleName}: ${cause.message}")
            }
        }
        return "failed: no usable UpdateChannel member"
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
                    ok(result, versionRaw())
                } catch (t: Throwable) {
                    fail(result, t)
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

            "download" -> {
                val url = call.argument<String>("url")
                val dir = call.argument<String>("dir")
                val audioOnly = call.argument<Boolean>("audioOnly") ?: false
                if (url.isNullOrBlank() || dir.isNullOrBlank()) {
                    result.error("bad_args", "url and dir are required", null)
                    return
                }
                pool.execute {
                    try {
                        ok(result, download(url, dir, audioOnly))
                    } catch (t: Throwable) {
                        fail(result, t)
                    }
                }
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

    private fun baseRequest(url: String, audioOnly: Boolean): YoutubeDLRequest {
        val request = YoutubeDLRequest(url)
        request.addOption("--no-playlist")
        request.addOption("--no-mtime")
        request.addOption("--no-cache-dir")
        request.addOption("--no-warnings")
        request.addOption("-f", if (audioOnly) AUDIO_SELECTOR else VIDEO_SELECTOR)
        return request
    }

    private fun extract(url: String, audioOnly: Boolean): Map<String, Any?> {
        initOnce()
        val request = baseRequest(url, audioOnly)
        request.addOption("-J")
        val startedAt = System.currentTimeMillis()
        val response = YoutubeDL.getInstance().execute(request)
        logResponse("extract:$url", response, startedAt)
        val raw = response.out?.trim()
        if (raw.isNullOrEmpty()) {
            throw IllegalStateException("yt-dlp returned no data (exit ${response.exitCode}): ${response.err?.take(400)}")
        }
        val info = JSONObject(raw)
        val thumbnails = info.optJSONArray("thumbnails")
        val thumbnail = info.optString("thumbnail").ifEmpty {
            if (thumbnails != null && thumbnails.length() > 0) {
                thumbnails.optJSONObject(thumbnails.length() - 1)?.optString("url") ?: ""
            } else {
                ""
            }
        }
        return mapOf(
            "url" to info.optString("url"),
            "id" to info.optString("id"),
            "title" to info.optString("title"),
            "uploader" to info.optString("uploader", info.optString("channel")),
            "durationSeconds" to info.optDouble("duration", 0.0),
            "thumbnail" to thumbnail,
            "ext" to info.optString("ext", "mp4"),
            "filesize" to info.optLong("filesize", info.optLong("filesize_approx", 0L)),
            "ageLimit" to info.optInt("age_limit", 0),
            "isLive" to info.optBoolean("is_live", false),
            "webpageUrl" to info.optString("webpage_url", url),
            "description" to info.optString("description").take(600),
        )
    }

    private fun search(query: String, limit: Int): List<Map<String, Any?>> {
        initOnce()
        val request = YoutubeDLRequest("ytsearch$limit:$query")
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

    private fun download(url: String, dir: String, audioOnly: Boolean): Map<String, Any?> {
        initOnce()
        val request = baseRequest(url, audioOnly)
        request.addOption("-o", "$dir/%(title).80s [%(id)s].%(ext)s")
        request.addOption("--newline")
        val startedAt = System.currentTimeMillis()
        val response = YoutubeDL.getInstance().execute(request) { progress, etaSeconds, line ->
            val event = mapOf(
                "url" to url,
                "percent" to progress.toDouble(),
                "etaSeconds" to etaSeconds.toLong(),
                "line" to (line ?: ""),
            )
            main.post { sink?.success(event) }
        }
        logResponse("download:$url", response, startedAt)
        val out = response.out ?: ""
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
        val publicPath = if (response.exitCode == 0 && localPath.isNotEmpty()) publish(localPath) else ""
        Log.i(TAG, "PUBLISH local=$localPath public=$publicPath")
        return mapOf(
            "exitCode" to response.exitCode,
            "path" to localPath,
            "publicPath" to publicPath,
            "output" to out.takeLast(800),
            "error" to (response.err ?: "").takeLast(800),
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
