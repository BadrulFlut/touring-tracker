package id.touring.touring_tracker.routing

import id.touring.touring_tracker.core.NativeException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

data class RoutePoint(val name: String, val lat: Double, val lng: Double)

data class RouteResult(
    val provider: String,
    val legs: List<String>,      // encoded polyline per leg, presisi 6
    val distanceM: Double,
    val durationS: Double,
    val hasToll: Boolean,
    val hasHighway: Boolean,
    val hasFerry: Boolean,
)

/** Abstraksi supaya penyedia routing bisa diganti (Valhalla publik, Stadia, self-host, dll.). */
interface RoutingProvider {
    val id: String
    suspend fun route(points: List<RoutePoint>): RouteResult
}

/**
 * Valhalla dengan costing `motorcycle`.
 * Tol dihindari karena motor dilarang masuk jalan tol di Indonesia.
 *
 * Default: server publik FOSSGIS (gratis, tanpa key, fair use, tanpa SLA).
 * Untuk produksi ganti [baseUrl] ke Valhalla self-host atau penyedia berbayar.
 */
class ValhallaProvider(
    private val baseUrl: String = "https://valhalla1.openstreetmap.de",
    override val id: String = "valhalla-fossgis",
) : RoutingProvider {

    override suspend fun route(points: List<RoutePoint>): RouteResult = withContext(Dispatchers.IO) {
        if (points.size < 2) throw NativeException("ROUTE_INVALID", "Minimal titik awal dan tujuan.")
        val body = JSONObject().apply {
            put("locations", JSONArray().apply {
                points.forEachIndexed { i, p ->
                    put(JSONObject().apply {
                        put("lat", p.lat)
                        put("lon", p.lng)
                        // Titik singgah = break (rombongan berhenti), bukan sekadar lewat.
                        put("type", if (i == 0 || i == points.lastIndex) "break" else "break_through")
                        put("radius", 30)
                    })
                }
            })
            put("costing", "motorcycle")
            put("costing_options", JSONObject().put("motorcycle", JSONObject().apply {
                put("use_tolls", 0.0)
                put("exclude_tolls", true)
                put("use_highways", 0.0)
                put("use_trails", 0.0)
                put("use_ferry", 0.2)
            }))
            put("directions_type", "none")
            put("units", "kilometers")
        }
        val json = Http.postJson("$baseUrl/route", body)
        if (json.has("error_code")) {
            val code = json.optInt("error_code")
            val message = when (code) {
                442 -> "Rute tidak ditemukan. Pastikan titik berada di dekat jalan yang bisa dilalui motor."
                171, 170 -> "Salah satu titik terlalu jauh dari jalan. Geser titiknya ke jalan terdekat."
                else -> json.optString("error", "Gagal menghitung rute.")
            }
            throw NativeException("ROUTE_NOT_FOUND", message)
        }
        val trip = json.getJSONObject("trip")
        val summary = trip.getJSONObject("summary")
        val legs = trip.getJSONArray("legs")
        RouteResult(
            provider = id,
            legs = (0 until legs.length()).map { legs.getJSONObject(it).getString("shape") },
            distanceM = summary.getDouble("length") * 1000,
            durationS = summary.getDouble("time"),
            hasToll = summary.optBoolean("has_toll"),
            hasHighway = summary.optBoolean("has_highway"),
            hasFerry = summary.optBoolean("has_ferry"),
        )
    }
}

/** Pencarian tempat via Photon (OSM, gratis, tanpa key), dibatasi wilayah Indonesia. */
object PlaceSearch {
    private const val BASE = "https://photon.komoot.io/api/"
    private const val INDONESIA_BBOX = "95,-11,141,6"

    suspend fun search(query: String, nearLat: Double?, nearLng: Double?): List<Map<String, Any?>> =
        withContext(Dispatchers.IO) {
            val q = URLEncoder.encode(query, "UTF-8")
            var url = "$BASE?q=$q&limit=8&bbox=$INDONESIA_BBOX"
            if (nearLat != null && nearLng != null) url += "&lat=$nearLat&lon=$nearLng"
            val features = Http.getJson(url).optJSONArray("features") ?: JSONArray()
            (0 until features.length()).mapNotNull { i ->
                val f = features.getJSONObject(i)
                val props = f.getJSONObject("properties")
                // bbox juga mencakup negara tetangga; hanya tampilkan tempat di Indonesia.
                if (props.optString("countrycode", "ID") != "ID") return@mapNotNull null
                val coords = f.getJSONObject("geometry").getJSONArray("coordinates")
                val name = props.optString("name").ifBlank { props.optString("street") }.ifBlank { return@mapNotNull null }
                val area = listOf("district", "city", "county", "state")
                    .mapNotNull { props.optString(it).ifBlank { null } }
                    .distinct()
                    .joinToString(", ")
                mapOf(
                    "name" to name,
                    "address" to area,
                    "lat" to coords.getDouble(1),
                    "lng" to coords.getDouble(0),
                    "province" to props.optString("state").ifBlank { null },
                    "city" to (props.optString("city").ifBlank { null } ?: props.optString("county").ifBlank { null }),
                )
            }
        }
}

internal object Http {
    private const val USER_AGENT = "TouringTracker/0.1 (Android)"

    fun postJson(url: String, body: JSONObject): JSONObject = request(url) {
        requestMethod = "POST"
        doOutput = true
        setRequestProperty("Content-Type", "application/json")
        outputStream.use { it.write(body.toString().toByteArray()) }
    }

    fun getJson(url: String): JSONObject = request(url) { requestMethod = "GET" }

    private fun request(url: String, configure: HttpURLConnection.() -> Unit): JSONObject {
        val conn = (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 30_000
            setRequestProperty("User-Agent", USER_AGENT)
            setRequestProperty("Accept", "application/json")
        }
        try {
            conn.configure()
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (text.isBlank()) throw NativeException("NETWORK_ERROR", "Server routing tidak merespons (HTTP $code).")
            return JSONObject(text)
        } catch (e: java.io.IOException) {
            throw NativeException("NETWORK_ERROR", "Tidak bisa menghubungi server: ${e.message}")
        } finally {
            conn.disconnect()
        }
    }
}
