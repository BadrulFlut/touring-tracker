package id.touring.touring_tracker.sos

import android.annotation.SuppressLint
import android.content.Context
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.Listeners
import id.touring.touring_tracker.core.NativeException
import id.touring.touring_tracker.tracking.TrackingPermissions
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeoutOrNull

/**
 * SOS anggota.
 *
 * Firestore tourings/{touringId}/sos/{sosId}:
 *   uid, name, photoUrl, type, note, lat, lng, accuracy, status(active|resolved), createdAt,
 *   resolvedBy, resolvedByName, resolvedAt,
 *   recipientIds, targetMode, notifiedCount   <- ditulis Cloud Function onSosCreated
 *
 * tourings/{touringId}.sosTargets = { mode, uids[] }, mode:
 *   group_admins (default) | touring_admins | participants | group_members | custom
 */
class SosModule(private val context: Context) : NativeModule {
    override val prefix = "sos"
    private val db get() = FirebaseFirestore.getInstance()

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "send" -> send(a.string("touringId"), a.string("type"), a.stringOrNull("note"))
            "resolve" -> resolve(a.string("touringId"), a.string("sosId"))
            "setTargets" -> setTargets(a.string("touringId"), a.string("mode"), a.listOrNull("uids"))
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "sos.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription {
        FirebaseGuard.requireUser(context)
        val a = Args(args)
        return when (name) {
            // SOS yang masih aktif di satu touring.
            "active" -> Listeners.query(
                db.collection("tourings").document(a.string("touringId")).collection("sos")
                    .whereEqualTo("status", "active"),
                emitter,
                "createdAt",
            )
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream sos.$name tidak dikenal")
        }
    }

    private suspend fun send(touringId: String, type: String, note: String?): String {
        val user = FirebaseGuard.requireUser(context)
        if (type !in TYPES) throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Jenis SOS tidak dikenal: $type")
        // Lokasi sebisanya; SOS tetap dikirim walau lokasi tidak didapat.
        val location = currentLocation()
        val ref = db.collection("tourings").document(touringId).collection("sos").document()
        ref.set(
            mapOf(
                "uid" to user.uid,
                "name" to (user.displayName ?: user.email ?: "Anggota"),
                "photoUrl" to user.photoUrl?.toString(),
                "type" to type,
                "note" to note?.trim()?.takeIf { it.isNotEmpty() }?.take(140),
                "lat" to location?.latitude,
                "lng" to location?.longitude,
                "accuracy" to location?.accuracy?.toDouble(),
                "status" to "active",
                "createdAt" to FieldValue.serverTimestamp(),
            ),
        ).await()
        return ref.id
    }

    private suspend fun resolve(touringId: String, sosId: String) {
        val user = FirebaseGuard.requireUser(context)
        db.collection("tourings").document(touringId).collection("sos").document(sosId)
            .update(
                mapOf(
                    "status" to "resolved",
                    "resolvedBy" to user.uid,
                    "resolvedByName" to (user.displayName ?: user.email ?: "Anggota"),
                    "resolvedAt" to FieldValue.serverTimestamp(),
                ),
            ).await()
    }

    private suspend fun setTargets(touringId: String, mode: String, uids: List<*>?) {
        FirebaseGuard.requireUser(context)
        if (mode !in MODES) throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Mode penerima tidak dikenal: $mode")
        val clean = uids.orEmpty().filterIsInstance<String>().distinct()
        if (mode == "custom" && clean.isEmpty()) {
            throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Pilih minimal satu penerima.")
        }
        db.collection("tourings").document(touringId)
            .update("sosTargets", mapOf("mode" to mode, "uids" to if (mode == "custom") clean else emptyList()))
            .await()
    }

    @SuppressLint("MissingPermission") // dicek lewat TrackingPermissions
    private suspend fun currentLocation(): android.location.Location? {
        if (!TrackingPermissions.hasLocation(context)) return null
        val client = LocationServices.getFusedLocationProviderClient(context)
        val fresh = withTimeoutOrNull(6_000) {
            runCatching {
                client.getCurrentLocation(
                    CurrentLocationRequest.Builder().setPriority(Priority.PRIORITY_HIGH_ACCURACY).setMaxUpdateAgeMillis(30_000).build(),
                    null,
                ).await()
            }.getOrNull()
        }
        return fresh ?: runCatching { client.lastLocation.await() }.getOrNull()
    }

    companion object {
        val TYPES = setOf("breakdown", "accident", "medical", "lost", "other")
        val MODES = setOf("group_admins", "touring_admins", "participants", "group_members", "custom")
    }
}
