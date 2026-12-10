package id.touring.touring_tracker.intercom

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.util.Log
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Pakai mikrofon earbuds / headset Bluetooth (bukan mik HP) selama merekam.
 *
 * Earbuds biasa memutar audio lewat A2DP yang tidak punya jalur mik. Untuk merekam dari mik
 * earbuds, Android harus membuka jalur "panggilan" (SCO / LE Audio). Jalur itu dibuka hanya saat
 * tombol ditahan, lalu ditutup lagi supaya musik dan voice note kembali diputar dengan kualitas penuh.
 */
class BluetoothMic(private val context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var active = false
    private var previousMode = AudioManager.MODE_NORMAL

    /** Nama perangkat Bluetooth yang mik-nya dipakai, atau null kalau tidak ada (pakai mik HP). */
    var deviceName: String? = null
        private set

    suspend fun acquire(): String? {
        release()
        deviceName = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) acquireModern() else acquireLegacy()
        if (deviceName != null) beep(ToneGenerator.TONE_PROP_BEEP)
        return deviceName
    }

    private suspend fun acquireModern(): String? {
        val device = audio.availableCommunicationDevices.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || it.type == AudioDeviceInfo.TYPE_BLE_HEADSET
        } ?: return null
        previousMode = audio.mode
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        if (!audio.setCommunicationDevice(device)) {
            audio.mode = previousMode
            return null
        }
        active = true
        // Jalur SCO butuh sebentar untuk terbuka; tunggu sampai benar-benar aktif.
        val ok = withTimeoutOrNull(2_500) {
            while (audio.communicationDevice?.id != device.id) delay(100)
            delay(250)
            true
        } ?: false
        if (!ok) {
            Log.w(TAG, "Mik Bluetooth tidak siap, pakai mik HP")
            release()
            return null
        }
        return device.productName?.toString()?.takeIf { it.isNotBlank() } ?: "Earbuds"
    }

    @Suppress("DEPRECATION")
    private suspend fun acquireLegacy(): String? {
        if (!audio.isBluetoothScoAvailableOffCall) return null
        val bt = (context.getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)?.adapter
        if (bt?.isEnabled != true) return null
        val connected = CompletableDeferred<Boolean>()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) {
                when (i.getIntExtra(AudioManager.EXTRA_SCO_AUDIO_STATE, -1)) {
                    AudioManager.SCO_AUDIO_STATE_CONNECTED -> connected.complete(true)
                    AudioManager.SCO_AUDIO_STATE_ERROR -> connected.complete(false)
                }
            }
        }
        context.registerReceiver(receiver, IntentFilter(AudioManager.ACTION_SCO_AUDIO_STATE_UPDATED))
        previousMode = audio.mode
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        audio.startBluetoothSco()
        audio.isBluetoothScoOn = true
        active = true
        val ok = withTimeoutOrNull(3_000) { connected.await() } ?: false
        runCatching { context.unregisterReceiver(receiver) }
        if (!ok) {
            release()
            return null
        }
        return "Headset Bluetooth"
    }

    /** Tutup jalur mik Bluetooth; audio kembali normal (A2DP). */
    @Suppress("DEPRECATION")
    fun release() {
        if (!active) return
        if (deviceName != null) beep(ToneGenerator.TONE_PROP_ACK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            runCatching { audio.clearCommunicationDevice() }
        } else {
            runCatching {
                audio.isBluetoothScoOn = false
                audio.stopBluetoothSco()
            }
        }
        audio.mode = previousMode
        active = false
        deviceName = null
    }

    /** Bunyi pendek di earbuds sebagai tanda mulai/selesai merekam (berguna saat memakai helm). */
    private fun beep(tone: Int) {
        runCatching {
            val tg = ToneGenerator(AudioManager.STREAM_VOICE_CALL, 70)
            tg.startTone(tone, 150)
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({ tg.release() }, 300)
        }
    }

    companion object {
        private const val TAG = "Intercom"
    }
}
