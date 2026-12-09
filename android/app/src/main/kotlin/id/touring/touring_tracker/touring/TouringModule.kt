package id.touring.touring_tracker.touring

import android.content.Context
import com.google.firebase.Timestamp
import com.google.firebase.database.FirebaseDatabase
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.Codec
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.Listeners
import id.touring.touring_tracker.core.NativeException
import id.touring.touring_tracker.tracking.LocationTrackingService
import kotlinx.coroutines.tasks.await
import java.util.Date

/**
 * Firestore tourings/{touringId}:
 *   groupId, groupName, name, description, startAt, meetingPoint{name,lat,lng}, destination{name,lat,lng},
 *   province, city, capacity, status, visibility, createdBy, adminIds[], participantIds[], roles{uid: role},
 *   createdAt, updatedAt
 *
 * RTDB /access/{touringId}/{admins|members}/{uid} = true
 *   salinan keanggotaan, dibaca security rules /live. Idealnya nanti disinkronkan oleh Cloud Function.
 */
class TouringModule(private val context: Context) : NativeModule {
    override val prefix = "touring"
    private val db get() = FirebaseFirestore.getInstance()
    private val rtdb get() = FirebaseDatabase.getInstance()

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "create" -> create(a)
            "update" -> update(a)
            "setStatus" -> setStatus(a.string("touringId"), a.string("status"))
            "join" -> join(a.string("touringId"))
            "leave" -> leave(a.string("touringId"))
            "setRole" -> setRole(a.string("touringId"), a.string("uid"), a.string("role"))
            "history" -> history(a.stringOrNull("groupId"), a.longOrNull("before"))
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "touring.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription {
        val user = FirebaseGuard.requireUser(context)
        val a = Args(args)
        val tourings = db.collection("tourings")
        return when (name) {
            // Realtime hanya untuk touring aktif. Touring selesai/batal tidak ikut dibaca ulang
            // setiap layar dibuka; riwayat diambil per halaman lewat call "history".
            "byGroup" -> Listeners.query(
                tourings.whereEqualTo("groupId", a.string("groupId")).whereIn("status", TouringStatus.ACTIVE),
                emitter,
                "startAt",
            )
            "mine" -> Listeners.query(
                tourings.whereArrayContains("participantIds", user.uid).whereIn("status", TouringStatus.ACTIVE),
                emitter,
                "startAt",
            )
            "detail" -> Listeners.document(tourings.document(a.string("touringId")), emitter)
            "discover" -> {
                var q = tourings.whereEqualTo("visibility", "public")
                    .whereIn("status", listOf(TouringStatus.OPEN, TouringStatus.READY))
                a.stringOrNull("province")?.let { q = q.whereEqualTo("province", it) }
                a.stringOrNull("city")?.let { q = q.whereEqualTo("city", it) }
                Listeners.query(q.limit(100), emitter, "startAt", descending = false)
            }
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream touring.$name tidak dikenal")
        }
    }

    private suspend fun create(a: Args): String {
        val user = FirebaseGuard.requireUser(context)
        val groupId = a.string("groupId")
        val group = db.collection("groups").document(groupId).get().await()
        @Suppress("UNCHECKED_CAST")
        val groupAdmins = (group.get("adminIds") as? List<String>).orEmpty()
        if (user.uid !in groupAdmins) throw NativeException(ErrorCodes.FORBIDDEN, "Hanya admin grup yang bisa membuat touring.")

        val ref = db.collection("tourings").document()
        val data = mutableMapOf<String, Any?>(
            "groupId" to groupId,
            "groupName" to group.getString("name"),
            "name" to a.string("name"),
            "description" to (a.stringOrNull("description") ?: ""),
            "startAt" to a.longOrNull("startAt")?.let { Timestamp(Date(it)) },
            "meetingPoint" to a.mapOrNull("meetingPoint"),
            "destination" to a.mapOrNull("destination"),
            "province" to a.stringOrNull("province"),
            "city" to a.stringOrNull("city"),
            "capacity" to a.intOrNull("capacity"),
            "status" to TouringStatus.DRAFT,
            "visibility" to (a.stringOrNull("visibility") ?: "group"),
            "createdBy" to user.uid,
            "adminIds" to listOf(user.uid),
            "participantIds" to listOf(user.uid),
            "roles" to mapOf(user.uid to "road_captain"),
            "createdAt" to FieldValue.serverTimestamp(),
            "updatedAt" to FieldValue.serverTimestamp(),
        )
        ref.set(data).await()
        rtdb.getReference("access/${ref.id}").setValue(
            mapOf("admins" to mapOf(user.uid to true), "members" to mapOf(user.uid to true)),
        ).await()
        return ref.id
    }

    private suspend fun update(a: Args) {
        FirebaseGuard.requireUser(context)
        val changes = mutableMapOf<String, Any?>("updatedAt" to FieldValue.serverTimestamp())
        listOf("name", "description", "province", "city", "visibility").forEach { key ->
            a.stringOrNull(key)?.let { changes[key] = it }
        }
        a.longOrNull("startAt")?.let { changes["startAt"] = Timestamp(Date(it)) }
        a.intOrNull("capacity")?.let { changes["capacity"] = it }
        a.mapOrNull("meetingPoint")?.let { changes["meetingPoint"] = it; changes["routeStale"] = true }
        a.mapOrNull("destination")?.let { changes["destination"] = it; changes["routeStale"] = true }
        db.collection("tourings").document(a.string("touringId")).update(changes).await()
    }

    /** Riwayat touring selesai/batal, 20 per halaman, terbaru dulu. [before] = startAt (ms) item terakhir. */
    private suspend fun history(groupId: String?, before: Long?): List<Map<String, Any?>> {
        val user = FirebaseGuard.requireUser(context)
        var q = db.collection("tourings").let {
            if (groupId != null) it.whereEqualTo("groupId", groupId) else it.whereArrayContains("participantIds", user.uid)
        }
            .whereIn("status", TouringStatus.FINISHED)
            .orderBy("startAt", Query.Direction.DESCENDING)
            .limit(HISTORY_PAGE.toLong())
        if (before != null) q = q.startAfter(Timestamp(Date(before)))
        return q.get().await().documents.mapNotNull { Codec.doc(it) }
    }

    private suspend fun setStatus(touringId: String, next: String) {
        FirebaseGuard.requireUser(context)
        val ref = db.collection("tourings").document(touringId)
        val current = ref.get().await().getString("status")
            ?: throw NativeException(ErrorCodes.NOT_FOUND, "Touring tidak ditemukan.")
        if (!TouringStatus.canMove(current, next)) {
            throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Status $current tidak bisa diubah ke $next.")
        }
        val changes = mutableMapOf<String, Any?>("status" to next, "updatedAt" to FieldValue.serverTimestamp())
        if (TouringStatus.isTerminal(next)) changes["endedAt"] = FieldValue.serverTimestamp()
        ref.update(changes).await()

        if (TouringStatus.isTerminal(next)) finalize(touringId)
    }

    /**
     * Bersih-bersih saat touring selesai/batal (tanpa Cloud Functions, jadi dikerjakan admin di sini):
     *  - SOS yang masih aktif ditutup otomatis supaya tidak terus didengarkan.
     *  - RTDB /live (posisi) dan /access (salinan keanggotaan) dihapus: tidak dibutuhkan lagi.
     *  - Yang DISIMPAN: dokumen touring (+endedAt), rute, dan catatan SOS (kecil, berguna sebagai riwayat).
     * Peserta lain berhenti berbagi sendiri karena service-nya memantau status touring.
     */
    private suspend fun finalize(touringId: String) {
        val user = FirebaseGuard.requireUser(context)
        runCatching {
            val active = db.collection("tourings").document(touringId).collection("sos")
                .whereEqualTo("status", "active").get().await()
            if (!active.isEmpty) {
                val batch = db.batch()
                active.documents.forEach {
                    batch.update(
                        it.reference,
                        mapOf(
                            "status" to "resolved",
                            "resolvedBy" to user.uid,
                            "resolvedByName" to "Touring selesai",
                            "resolvedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                }
                batch.commit().await()
            }
        }
        if (LocationTrackingService.activeTouringId.value == touringId) LocationTrackingService.stop(context)
        runCatching { rtdb.getReference("live/$touringId").removeValue().await() }
        runCatching { rtdb.getReference("access/$touringId").removeValue().await() }
    }

    private suspend fun join(touringId: String) {
        val user = FirebaseGuard.requireUser(context)
        val ref = db.collection("tourings").document(touringId)
        db.runTransaction { tx ->
            val snap = tx.get(ref)
            if (!snap.exists()) throw NativeException(ErrorCodes.NOT_FOUND, "Touring tidak ditemukan.")
            val status = snap.getString("status")
            if (status != TouringStatus.OPEN && status != TouringStatus.READY) {
                throw NativeException(ErrorCodes.FORBIDDEN, "Pendaftaran touring sedang ditutup.")
            }
            @Suppress("UNCHECKED_CAST")
            val participants = (snap.get("participantIds") as? List<String>).orEmpty()
            val capacity = snap.getLong("capacity")
            if (user.uid in participants) return@runTransaction
            if (capacity != null && participants.size >= capacity) {
                throw NativeException("TOURING_FULL", "Kuota touring sudah penuh.")
            }
            tx.update(ref, mapOf("participantIds" to FieldValue.arrayUnion(user.uid), "roles.${user.uid}" to "member"))
        }.await()
        rtdb.getReference("access/$touringId/members/${user.uid}").setValue(true).await()
    }

    private suspend fun leave(touringId: String) {
        val user = FirebaseGuard.requireUser(context)
        db.collection("tourings").document(touringId).update(
            mapOf("participantIds" to FieldValue.arrayRemove(user.uid), "roles.${user.uid}" to FieldValue.delete()),
        ).await()
        rtdb.getReference("access/$touringId/members/${user.uid}").removeValue().await()
        rtdb.getReference("live/$touringId/${user.uid}").removeValue().await()
        if (LocationTrackingService.activeTouringId.value == touringId) LocationTrackingService.stop(context)
    }

    private suspend fun setRole(touringId: String, uid: String, role: String) {
        FirebaseGuard.requireUser(context)
        val allowed = setOf("road_captain", "sweeper", "marshal", "member")
        if (role !in allowed) throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Role tidak valid: $role")
        db.collection("tourings").document(touringId).update("roles.$uid", role).await()
    }

    private companion object {
        const val HISTORY_PAGE = 20
    }
}
