package id.touring.touring_tracker.intercom

import android.content.Context
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import java.io.File

/**
 * Rekam voice note pendek: AAC mono 16 kHz, 24 kbps (~3 KB/detik). 15 detik ≈ 45 KB,
 * cukup kecil untuk dikirim lewat Bluetooth dan diteruskan antar-HP.
 */
class VoiceRecorder(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var file: File? = null
    private var startedAt = 0L

    val isRecording get() = recorder != null

    fun start() {
        cancel()
        val out = File(context.cacheDir, "intercom").apply { mkdirs() }
            .let { File(it, "out_${System.currentTimeMillis()}.m4a") }
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(context) else @Suppress("DEPRECATION") MediaRecorder()
        r.setAudioSource(MediaRecorder.AudioSource.VOICE_COMMUNICATION) // peredam gema & bising dari sistem
        r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
        r.setAudioChannels(1)
        r.setAudioSamplingRate(16_000)
        r.setAudioEncodingBitRate(24_000)
        r.setMaxDuration(MAX_MS)
        r.setOutputFile(out.absolutePath)
        r.prepare()
        r.start()
        recorder = r
        file = out
        startedAt = SystemClock.elapsedRealtime()
    }

    /** Selesai merekam. Null kalau terlalu pendek (tidak sengaja tersentuh). */
    fun stop(): Pair<File, Long>? {
        val r = recorder ?: return null
        val out = file
        val ms = SystemClock.elapsedRealtime() - startedAt
        recorder = null
        file = null
        val ok = runCatching { r.stop() }.isSuccess
        r.release()
        if (!ok || out == null || ms < MIN_MS) {
            out?.delete()
            return null
        }
        return out to ms.coerceAtMost(MAX_MS.toLong())
    }

    fun cancel() {
        recorder?.let { runCatching { it.stop() }; it.release() }
        recorder = null
        file?.delete()
        file = null
    }

    companion object {
        const val MAX_MS = 15_000
        const val MIN_MS = 400L
    }
}
