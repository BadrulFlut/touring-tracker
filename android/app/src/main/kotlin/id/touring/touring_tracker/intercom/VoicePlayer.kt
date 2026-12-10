package id.touring.touring_tracker.intercom

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import java.io.File

/** Antrean pemutaran voice note: satu per satu, musik diperkecil sementara (ducking). */
class VoicePlayer(context: Context, private val onChange: (Clip?) -> Unit) {
    data class Clip(val id: String, val name: String, val file: File)

    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val queue = ArrayDeque<Clip>()
    private var player: MediaPlayer? = null
    private var current: Clip? = null
    private val attrs = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val focus = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(attrs).build()
    } else null

    fun enqueue(clip: Clip) {
        queue.addLast(clip)
        if (current == null) next()
    }

    private fun next() {
        release()
        val clip = queue.removeFirstOrNull()
        current = clip
        onChange(clip)
        if (clip == null) {
            abandonFocus()
            return
        }
        requestFocus()
        val p = MediaPlayer()
        player = p
        runCatching {
            p.setAudioAttributes(attrs)
            p.setDataSource(clip.file.absolutePath)
            p.setOnCompletionListener { next() }
            p.setOnErrorListener { _, _, _ -> next(); true }
            p.prepare()
            p.start()
        }.onFailure { next() }
    }

    private fun release() {
        player?.let { runCatching { it.stop() }; it.release() }
        player = null
    }

    @Suppress("DEPRECATION")
    private fun requestFocus() {
        if (focus != null) audio.requestAudioFocus(focus)
        else audio.requestAudioFocus(null, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
    }

    @Suppress("DEPRECATION")
    private fun abandonFocus() {
        if (focus != null) audio.abandonAudioFocusRequest(focus) else audio.abandonAudioFocus(null)
    }

    fun stopAll() {
        queue.clear()
        release()
        current = null
        abandonFocus()
        onChange(null)
    }
}
