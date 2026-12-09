package id.touring.touring_tracker.push

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build

object Notifications {
    const val CHANNEL_GENERAL = "touring_general"
    const val CHANNEL_TRACKING = "touring_tracking"
    const val CHANNEL_SOS = "touring_sos"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_GENERAL, "Info touring", NotificationManager.IMPORTANCE_HIGH),
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_SOS, "SOS rombongan", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Anggota rombongan meminta bantuan"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 600, 300, 600, 300, 900)
                enableLights(true)
                lightColor = 0xFFD32F2F.toInt()
                setBypassDnd(true) // hanya berlaku bila pengguna mengizinkan di pengaturan
                setSound(
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
            },
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_TRACKING, "Live tracking", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Ditampilkan selama lokasi Anda dibagikan ke rombongan"
            },
        )
    }
}
