package id.touring.touring_tracker.tracking

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.provider.Settings
import com.google.firebase.database.DataSnapshot
import com.google.firebase.database.DatabaseError
import com.google.firebase.database.FirebaseDatabase
import com.google.firebase.database.ValueEventListener
import com.google.firebase.firestore.FirebaseFirestore
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.NativeException
import id.touring.touring_tracker.touring.TouringStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await

class TrackingModule(
    private val context: Context,
    private val activity: () -> Activity?,
) : NativeModule {
    override val prefix = "tracking"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "permissionStatus" -> TrackingPermissions.status(context)
            "requestPermissions" -> {
                activity()?.let { TrackingPermissions.request(it) }
                TrackingPermissions.status(context)
            }
            "openBatterySettings" -> {
                val host = activity() ?: context
                host.startActivity(
                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                null
            }
            "start" -> start(a.string("touringId"))
            "stop" -> LocationTrackingService.stop(context)
            "activeTouringId" -> LocationTrackingService.activeTouringId.value
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "tracking.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription = when (name) {
        "state" -> {
            val job = scope.launch { LocationTrackingService.activeTouringId.collect { emitter.data(it) } }
            Subscription { job.cancel() }
        }
        "live" -> watchLive(Args(args).string("touringId"), emitter)
        "device" -> {
            if (!TrackingPermissions.hasLocation(context)) {
                throw NativeException(ErrorCodes.PERMISSION_REQUIRED, "Izin lokasi belum diberikan.")
            }
            DeviceHeadingStream(context, emitter).start()
        }
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream tracking.$name tidak dikenal")
    }

    private suspend fun start(touringId: String) {
        val user = FirebaseGuard.requireUser(context)
        if (!TrackingPermissions.hasLocation(context)) {
            throw NativeException(ErrorCodes.PERMISSION_REQUIRED, "Izin lokasi belum diberikan.")
        }
        val touring = FirebaseFirestore.getInstance().collection("tourings").document(touringId).get().await()
        if (touring.getString("status") != TouringStatus.ONGOING) {
            throw NativeException(ErrorCodes.FORBIDDEN, "Tracking hanya bisa dimulai saat touring berlangsung.")
        }
        @Suppress("UNCHECKED_CAST")
        val participants = (touring.get("participantIds") as? List<String>).orEmpty()
        if (user.uid !in participants) throw NativeException(ErrorCodes.FORBIDDEN, "Anda bukan peserta touring ini.")
        LocationTrackingService.start(context, touringId)
    }

    /** Posisi terakhir semua anggota dari RTDB /live/{touringId}. */
    private fun watchLive(touringId: String, emitter: Emitter): Subscription {
        FirebaseGuard.requireUser(context)
        val ref = FirebaseDatabase.getInstance().getReference("live/$touringId")
        val listener = object : ValueEventListener {
            override fun onDataChange(snapshot: DataSnapshot) {
                val items = snapshot.children.mapNotNull { child ->
                    @Suppress("UNCHECKED_CAST")
                    (child.value as? Map<String, Any?>)?.plus("uid" to child.key)
                }
                emitter.data(items)
            }

            override fun onCancelled(error: DatabaseError) {
                emitter.error("RTDB_${error.code}", error.message)
            }
        }
        ref.addValueEventListener(listener)
        return Subscription { ref.removeEventListener(listener) }
    }
}
