package id.touring.touring_tracker.routing

import id.touring.touring_tracker.core.Background
import android.content.Context
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.Codec
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.NativeException
import kotlinx.coroutines.tasks.await
import java.security.MessageDigest

/**
 * Rute per touring.
 *
 *   tourings/{id}.waypoints[]          : titik singgah {name, lat, lng}
 *   tourings/{id}.routeSummary         : {distanceM, durationS, inputHash, computedAt, hasToll, ...} (ringan, untuk daftar)
 *   tourings/{id}/route/current        : geometri lengkap (legs = encoded polyline presisi 6)
 *
 * Rute dihitung sekali oleh admin lalu disimpan, sehingga semua anggota melihat jalur yang sama.
 * Setiap perubahan titik menandai `routeStale = true` sampai rute dihitung ulang.
 */
class RouteModule(
    private val context: Context,
    private val provider: RoutingProvider = ValhallaProvider(),
) : NativeModule {
    override val prefix = "route"
    private val db get() = FirebaseFirestore.getInstance()

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "compute" -> compute(a.string("touringId"))
            "setWaypoints" -> setWaypoints(a.string("touringId"), args?.get("waypoints") as? List<*>)
            "searchPlace" -> PlaceSearch.search(a.string("query"), a.doubleOrNull("lat"), a.doubleOrNull("lng"))
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "route.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription {
        FirebaseGuard.requireUser(context)
        return when (name) {
            "current" -> {
                val ref = db.collection("tourings").document(Args(args).string("touringId"))
                    .collection("route").document("current")
                val registration = ref.addSnapshotListener(Background.parse) { snap, error ->
                    if (error != null) return@addSnapshotListener emitter.error("FIRESTORE_${error.code.name}", error.message ?: "")
                    if (snap == null || !snap.exists()) return@addSnapshotListener emitter.data(null)
                    @Suppress("UNCHECKED_CAST")
                    val legs = (snap.get("legs") as? List<String>).orEmpty()
                    val doc = Codec.doc(snap).orEmpty().toMutableMap()
                    doc.remove("legs")
                    // Flutter menerima Float64List [lat, lng, lat, lng, ...].
                    val parts = legs.map { Polyline.decode(it) }
                    val coords = DoubleArray(parts.sumOf { it.size })
                    var at = 0
                    for (part in parts) {
                        part.copyInto(coords, at)
                        at += part.size
                    }
                    doc["coords"] = coords
                    emitter.data(doc)
                }
                Subscription { registration.remove() }
            }
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream route.$name tidak dikenal")
        }
    }

    private suspend fun compute(touringId: String): Map<String, Any?> {
        val user = FirebaseGuard.requireUser(context)
        val touringRef = db.collection("tourings").document(touringId)
        val touring = touringRef.get().await()
        @Suppress("UNCHECKED_CAST")
        if (user.uid !in (touring.get("adminIds") as? List<String>).orEmpty()) {
            throw NativeException(ErrorCodes.FORBIDDEN, "Hanya admin touring yang bisa menentukan rute.")
        }
        val points = routePoints(touring.data.orEmpty())
        val result = provider.route(points)
        val hash = inputHash(points)

        val warnings = buildList {
            if (result.hasToll) add("Rute melewati jalan tol — motor tidak boleh masuk tol.")
            if (result.hasHighway) add("Rute melewati jalan bebas hambatan.")
            if (result.hasFerry) add("Rute memakai penyeberangan feri.")
        }
        val summary = mapOf(
            "distanceM" to result.distanceM,
            "durationS" to result.durationS,
            "hasToll" to result.hasToll,
            "hasHighway" to result.hasHighway,
            "hasFerry" to result.hasFerry,
            "warnings" to warnings,
            "provider" to result.provider,
            "inputHash" to hash,
            "computedBy" to user.uid,
            "computedAt" to FieldValue.serverTimestamp(),
        )
        val batch = db.batch()
        batch.set(
            touringRef.collection("route").document("current"),
            summary + mapOf(
                "legs" to result.legs,
                "profile" to "motorcycle",
                "points" to points.map { mapOf("name" to it.name, "lat" to it.lat, "lng" to it.lng) },
            ),
        )
        batch.update(
            touringRef,
            mapOf("routeSummary" to summary, "routeStale" to false, "updatedAt" to FieldValue.serverTimestamp()),
        )
        batch.commit().await()
        return summary - "computedAt"
    }

    private suspend fun setWaypoints(touringId: String, raw: List<*>?) {
        FirebaseGuard.requireUser(context)
        val waypoints = raw.orEmpty().mapNotNull { item ->
            val m = item as? Map<*, *> ?: return@mapNotNull null
            val lat = (m["lat"] as? Number)?.toDouble() ?: return@mapNotNull null
            val lng = (m["lng"] as? Number)?.toDouble() ?: return@mapNotNull null
            mapOf("name" to (m["name"] as? String ?: "Titik singgah"), "lat" to lat, "lng" to lng)
        }
        if (waypoints.size > 20) throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Maksimal 20 titik singgah.")
        db.collection("tourings").document(touringId)
            .update(mapOf("waypoints" to waypoints, "routeStale" to true, "updatedAt" to FieldValue.serverTimestamp()))
            .await()
    }

    companion object {
        fun routePoints(touring: Map<String, Any?>): List<RoutePoint> {
            fun point(raw: Any?, label: String): RoutePoint {
                val m = raw as? Map<*, *>
                val lat = (m?.get("lat") as? Number)?.toDouble()
                val lng = (m?.get("lng") as? Number)?.toDouble()
                if (lat == null || lng == null) {
                    throw NativeException("ROUTE_MISSING_POINT", "$label belum dipilih di peta.")
                }
                return RoutePoint((m["name"] as? String) ?: label, lat, lng)
            }
            val start = point(touring["meetingPoint"], "Titik kumpul")
            val end = point(touring["destination"], "Tujuan")
            val via = (touring["waypoints"] as? List<*>).orEmpty().map { point(it, "Titik singgah") }
            return listOf(start) + via + listOf(end)
        }

        /** Hash titik (dibulatkan ~1 m), disimpan sebagai jejak input rute. */
        fun inputHash(points: List<RoutePoint>): String {
            val canonical = points.joinToString("|") { "%.5f,%.5f".format(java.util.Locale.US, it.lat, it.lng) }
            return MessageDigest.getInstance("SHA-256").digest(canonical.toByteArray())
                .joinToString("") { "%02x".format(it) }.take(16)
        }
    }
}
