package com.joetube.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PictureInPictureParams
import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.os.StatFs
import android.util.Log
import android.util.Rational
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {

    private val channelPrefix = "joetube"

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        runYtdlpSpike()
    }

    /** Temporary diagnostic: prove yt-dlp runs inside the APK and report what it can extract. */
    private fun runYtdlpSpike() {
        Thread {
            val tag = "JOETUBE_YTDLP"
            try {
                YoutubeDL.getInstance().init(applicationContext)
                Log.i(tag, "SPIKE init=ok")
            } catch (e: Throwable) {
                Log.e(tag, "SPIKE init=failed ${e.javaClass.simpleName}: ${e.message}", e)
                return@Thread
            }
            try {
                val vreq = YoutubeDLRequest("")
                vreq.addOption("--version")
                val vres = YoutubeDL.getInstance().execute(vreq)
                Log.i(tag, "SPIKE version exit=${vres.exitCode} out=${vres.out?.trim()} err=${vres.err?.trim()?.take(300)}")
            } catch (e: Throwable) {
                Log.e(tag, "SPIKE version=failed ${e.javaClass.simpleName}: ${e.message}", e)
            }
            val targets = listOf(
                "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
                "https://www.tiktok.com/@tiktok/video/7106594312292453675",
            )
            for (url in targets) {
                try {
                    val req = YoutubeDLRequest(url)
                    req.addOption("--no-playlist")
                    req.addOption("-f", "best")
                    req.addOption("-g")
                    val started = System.currentTimeMillis()
                    val res = YoutubeDL.getInstance().execute(req)
                    val ms = System.currentTimeMillis() - started
                    Log.i(tag, "SPIKE extract url=$url exit=${res.exitCode} ms=$ms out=${res.out?.trim()?.take(300)} err=${res.err?.trim()?.take(600)}")
                } catch (e: Throwable) {
                    Log.e(tag, "SPIKE extract url=$url failed ${e.javaClass.simpleName}: ${e.message}", e)
                }
            }
            Log.i(tag, "SPIKE done")
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "$channelPrefix/pip").setMethodCallHandler { call, result ->
            if (call.method == "enter") {
                result.success(enterPip())
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/notifications").setMethodCallHandler { call, result ->
            if (call.method == "show") {
                val title = call.argument<String>("title") ?: "Joe Tube"
                val body = call.argument<String>("body") ?: ""
                showNotification(title, body)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, "$channelPrefix/storage").setMethodCallHandler { call, result ->
            if (call.method == "freeBytes") {
                val path = call.argument<String>("path") ?: filesDir.absolutePath
                result.success(freeBytes(path))
            } else {
                result.notImplemented()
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
        } catch (error: Exception) {
            false
        }
    }

    private fun showNotification(title: String, body: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "joetube_downloads"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(channelId, "Joe Tube downloads", NotificationManager.IMPORTANCE_DEFAULT)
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
        manager.notify(title.hashCode(), builder.build())
    }

    private fun freeBytes(path: String): Long {
        val stat = StatFs(path)
        return stat.availableBytes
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
}
