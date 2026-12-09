package id.touring.touring_tracker.bridge

import android.os.Handler
import android.os.Looper
import android.util.Log
import com.google.firebase.FirebaseException
import com.google.firebase.firestore.FirebaseFirestoreException
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.NativeException
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Jembatan tunggal Flutter <-> native.
 *
 * - MethodChannel  `touring_tracker/native`  : perintah ("group.create", ...)
 *   plus "stream.subscribe" / "stream.cancel".
 * - EventChannel   `touring_tracker/events`  : semua stream di-multiplex,
 *   payload {id, type: "data"|"error", data | code+message}.
 */
class BridgeHub(messenger: BinaryMessenger, modules: List<NativeModule>) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val modules = modules.associateBy { it.prefix }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val main = Handler(Looper.getMainLooper())
    private val subscriptions = mutableMapOf<String, Subscription>()
    private var sink: EventChannel.EventSink? = null

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(this) }
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "stream.subscribe" -> return handleSubscribe(call, result)
            "stream.cancel" -> {
                (call.argument<String>("id"))?.let { subscriptions.remove(it)?.close() }
                return result.success(null)
            }
        }
        val (prefix, action) = split(call.method) ?: return result.notImplemented()
        val module = modules[prefix] ?: return result.notImplemented()
        scope.launch {
            try {
                val value = module.call(action, call.arguments as? Map<*, *>)
                // Fungsi tanpa nilai balik menghasilkan Unit, yang tidak bisa di-encode codec Flutter.
                result.success(if (value is Unit) null else value)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                val (code, message) = mapError(e)
                Log.w(TAG, "${call.method} gagal: $code $message", e)
                result.error(code, message, null)
            }
        }
    }

    private fun handleSubscribe(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        val kind = call.argument<String>("kind")
        if (id == null || kind == null) return result.error(ErrorCodes.INVALID_ARGUMENT, "id/kind wajib.", null)
        val (prefix, name) = split(kind) ?: return result.notImplemented()
        val module = modules[prefix] ?: return result.notImplemented()

        subscriptions.remove(id)?.close()
        val emitter = object : Emitter {
            override fun data(value: Any?) = post(mapOf("id" to id, "type" to "data", "data" to value))
            override fun error(code: String, message: String) =
                post(mapOf("id" to id, "type" to "error", "code" to code, "message" to message))
        }
        try {
            subscriptions[id] = module.watch(name, call.argument<Map<*, *>>("args"), emitter)
            result.success(null)
        } catch (e: Throwable) {
            val (code, message) = mapError(e)
            result.error(code, message, null)
        }
    }

    private fun post(event: Map<String, Any?>) {
        if (Looper.myLooper() == Looper.getMainLooper()) sink?.success(event)
        else main.post { sink?.success(event) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    fun dispose() {
        subscriptions.values.forEach { it.close() }
        subscriptions.clear()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        scope.cancel()
    }

    private fun split(name: String): Pair<String, String>? {
        val i = name.indexOf('.')
        return if (i <= 0 || i == name.lastIndex) null else name.substring(0, i) to name.substring(i + 1)
    }

    companion object {
        private const val TAG = "BridgeHub"
        const val METHOD_CHANNEL = "touring_tracker/native"
        const val EVENT_CHANNEL = "touring_tracker/events"

        fun mapError(e: Throwable): Pair<String, String> = when {
            e !is NativeException && e.cause is NativeException -> mapError(e.cause!!)
            else -> mapKnown(e)
        }

        private fun mapKnown(e: Throwable): Pair<String, String> = when (e) {
            is NativeException -> e.code to (e.message ?: e.code)
            is FirebaseFirestoreException -> "FIRESTORE_${e.code.name}" to (e.message ?: "")
            is FirebaseException -> "FIREBASE_ERROR" to (e.message ?: "")
            else -> ErrorCodes.UNKNOWN to (e.message ?: e.javaClass.simpleName)
        }
    }
}
