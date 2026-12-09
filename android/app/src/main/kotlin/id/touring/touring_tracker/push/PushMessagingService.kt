package id.touring.touring_tracker.push

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import id.touring.touring_tracker.MainActivity
import id.touring.touring_tracker.R

/**
 * Pesan dikirim sebagai data-message prioritas tinggi (lihat functions/index.js), jadi
 * onMessageReceived selalu dipanggil (foreground maupun background) dan notifikasi digambar di sini.
 */
class PushMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) = PushTokens.save(token)

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        PushModule.dispatch(
            mapOf(
                "title" to (message.notification?.title ?: data["title"]),
                "body" to (message.notification?.body ?: data["body"]),
                "data" to data,
            ),
        )
        val title = message.notification?.title ?: data["title"] ?: return
        val body = message.notification?.body ?: data["body"]
        Notifications.ensureChannels(this)
        when (data["type"]) {
            "sos" -> showSos(this, title, body, data)
            "sos_resolved" -> showSosResolved(this, title, body, data)
            else -> show(this, Notifications.CHANNEL_GENERAL, message.messageId.hashCode(), title, body, data)
        }
    }

    companion object {
        const val EXTRA_PAYLOAD = "push_payload"

        /** Intent yang membuka app dan meneruskan payload (touringId dst.) ke Flutter. */
        fun openIntent(context: Context, data: Map<String, String>, requestCode: Int): PendingIntent =
            PendingIntent.getActivity(
                context,
                requestCode,
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    .putExtra(EXTRA_PAYLOAD, HashMap(data)),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        private fun sosNotificationId(sosId: String?) = ("sos:" + sosId).hashCode()

        fun showSos(context: Context, title: String, body: String?, data: Map<String, String>) {
            val id = sosNotificationId(data["sosId"])
            val open = openIntent(context, data, id)
            val notification = NotificationCompat.Builder(context, Notifications.CHANNEL_SOS)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setColor(0xFFD32F2F.toInt())
                .setContentTitle("🆘 $title")
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setContentIntent(open)
                .addAction(0, "Lihat lokasi", open)
                .setAutoCancel(true)
                .build()
            runCatching { NotificationManagerCompat.from(context).notify(id, notification) }
        }

        /** Ganti notifikasi SOS yang sama (id sama) dengan kabar sudah ditangani. */
        fun showSosResolved(context: Context, title: String, body: String?, data: Map<String, String>) {
            val id = sosNotificationId(data["sosId"])
            show(context, Notifications.CHANNEL_GENERAL, id, "✅ $title", body, data)
        }

        private fun show(context: Context, channel: String, id: Int, title: String, body: String?, data: Map<String, String>) {
            val notification = NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setContentIntent(openIntent(context, data, id))
                .setAutoCancel(true)
                .build()
            runCatching { NotificationManagerCompat.from(context).notify(id, notification) }
        }
    }
}
