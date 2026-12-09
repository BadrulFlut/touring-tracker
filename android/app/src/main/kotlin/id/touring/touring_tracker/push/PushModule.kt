package id.touring.touring_tracker.push

import android.content.Context
import com.google.firebase.messaging.FirebaseMessaging
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.NativeException
import kotlinx.coroutines.tasks.await
import java.util.concurrent.CopyOnWriteArraySet

class PushModule(private val context: Context) : NativeModule {
    override val prefix = "push"

    override suspend fun call(action: String, args: Map<*, *>?): Any? = when (action) {
        "token" -> {
            FirebaseGuard.require(context)
            FirebaseMessaging.getInstance().token.await()
        }
        "subscribeTopic" -> {
            FirebaseGuard.require(context)
            FirebaseMessaging.getInstance().subscribeToTopic(args?.get("topic") as String).await()
            null
        }
        // Payload notifikasi yang membuka app saat cold start (diambil sekali).
        "takeLaunchPayload" -> launchPayload.also { launchPayload = null }
        "unsubscribeTopic" -> {
            FirebaseGuard.require(context)
            FirebaseMessaging.getInstance().unsubscribeFromTopic(args?.get("topic") as String).await()
            null
        }
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "push.$action tidak dikenal")
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription = when (name) {
        "messages" -> {
            listeners += emitter
            Subscription { listeners -= emitter }
        }
        // Notifikasi yang ditekan saat app sudah berjalan.
        "opened" -> {
            openedListeners += emitter
            Subscription { openedListeners -= emitter }
        }
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream push.$name tidak dikenal")
    }

    companion object {
        private val listeners = CopyOnWriteArraySet<Emitter>()
        private val openedListeners = CopyOnWriteArraySet<Emitter>()
        @Volatile private var launchPayload: Map<String, String>? = null

        fun dispatch(payload: Map<String, Any?>) = listeners.forEach { it.data(payload) }

        /** Dipanggil MainActivity saat dibuka dari notifikasi. */
        fun opened(payload: Map<String, String>) {
            if (openedListeners.isEmpty()) launchPayload = payload else openedListeners.forEach { it.data(payload) }
        }
    }
}
