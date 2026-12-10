package id.touring.touring_tracker.intercom

import android.app.Activity
import android.content.Context
import com.google.firebase.auth.FirebaseAuth
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.NativeException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/** Bridge interkom offline (POC): "intercom.<action>", stream "intercom.state". */
class IntercomModule(
    private val context: Context,
    private val activity: () -> Activity?,
) : NativeModule {
    override val prefix = "intercom"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val mesh by lazy { IntercomMesh(context) }

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "permissionGranted" -> IntercomPermissions.granted(context)
            "requestPermissions" -> activity()?.let { IntercomPermissions.request(it) } ?: false
            "start" -> {
                if (!IntercomPermissions.granted(context)) {
                    throw NativeException(ErrorCodes.PERMISSION_REQUIRED, "Izin mikrofon / perangkat terdekat belum diberikan.")
                }
                val user = FirebaseAuth.getInstance().currentUser
                    ?: throw NativeException(ErrorCodes.NOT_SIGNED_IN, "Belum masuk.")
                mesh.start(a.string("touringId"), user.uid, user.displayName ?: "Rider")
                null
            }
            "stop" -> mesh.stop()
            "startTalk" -> mesh.startTalk()
            "stopTalk" -> mesh.stopTalk()
            "cancelTalk" -> mesh.cancelTalk()
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "intercom.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription = when (name) {
        "state" -> {
            val job = scope.launch { mesh.state.collect { emitter.data(it.toMap()) } }
            Subscription { job.cancel() }
        }
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream intercom.$name tidak dikenal")
    }
}
