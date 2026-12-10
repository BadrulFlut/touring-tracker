package id.touring.touring_tracker.tracking

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.os.BatteryManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.database.FirebaseDatabase
import com.google.firebase.database.ServerValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.ListenerRegistration
import id.touring.touring_tracker.push.PushMessagingService
import id.touring.touring_tracker.touring.TouringStatus
import kotlin.math.roundToInt
import id.touring.touring_tracker.MainActivity
import id.touring.touring_tracker.R
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.push.Notifications
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Foreground service tipe `location`: tetap berjalan saat layar terkunci.
 * Menulis posisi terakhir (ditimpa, tanpa riwayat) ke RTDB /live/{touringId}/{uid}.
 *
 * Interval adaptif (nilai awal, perlu divalidasi di uji baterai):
 *   bergerak -> 5 detik, berhenti > 60 detik -> 30 detik.
 * Saat offline, Firebase RTDB mengantre write dan mengirimnya ketika koneksi kembali.
 */
class LocationTrackingService : Service() {

    private val fused by lazy { LocationServices.getFusedLocationProviderClient(this) }
    private var touringId: String? = null
    private var mode: Mode? = null
    private var lastMovingAt = 0L
    private var lastLocation: Location? = null
    private var lastPublished: Location? = null
    private var lastPublishedAt = 0L

    // Dipantau selama berbagi lokasi (hanya baca saat ada perubahan -> murah).
    private var touringWatch: ListenerRegistration? = null
    private var sosWatch: ListenerRegistration? = null
    private val alertedSos = mutableSetOf<String>()  // sudah diproses
    private val shownSos = mutableSetOf<String>()    // benar-benar dibunyikan di HP ini
    private var sosPrimed = false

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            result.lastLocation?.let(::onLocation)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            shutdown()
            return START_NOT_STICKY
        }
        val id = intent?.getStringExtra(EXTRA_TOURING_ID)
        if (id == null || !FirebaseGuard.isConfigured(this) || FirebaseAuth.getInstance().currentUser == null ||
            !TrackingPermissions.hasLocation(this)
        ) {
            shutdown()
            return START_NOT_STICKY
        }

        Notifications.ensureChannels(this)
        // Saat sistem menjalankan ulang service ini di latar belakang (START_REDELIVER_INTENT setelah
        // proses dimatikan), Android 12+ bisa menolak foreground service lokasi dan melempar
        // ForegroundServiceStartNotAllowedException/SecurityException. Tanpa try/catch, itu
        // menutup paksa seluruh aplikasi.
        try {
            ServiceCompat.startForeground(
                this,
                NOTIFICATION_ID,
                buildNotification(),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else 0,
            )
        } catch (e: Exception) {
            Log.w(TAG, "startForeground ditolak sistem, berhenti berbagi", e)
            shutdown()
            return START_NOT_STICKY
        }

        if (touringId != id) {
            touringId = id
            _activeTouringId.value = id
            lastMovingAt = System.currentTimeMillis()
            applyMode(Mode.MOVING)
            watchTouring(id)
        }
        return START_REDELIVER_INTENT
    }

    @SuppressLint("MissingPermission") // dicek di onStartCommand
    private fun applyMode(next: Mode) {
        if (mode == next) return
        mode = next
        fused.removeLocationUpdates(callback)
        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, next.intervalMs)
            .setMinUpdateIntervalMillis(next.intervalMs / 2)
            .setWaitForAccurateLocation(false)
            .build()
        fused.requestLocationUpdates(request, callback, Looper.getMainLooper())
        Log.d(TAG, "mode=$next interval=${next.intervalMs}ms")
    }

    private fun onLocation(location: Location) {
        val now = System.currentTimeMillis()
        val moved = lastLocation?.distanceTo(location)?.let { it > MOVE_DISTANCE_M } ?: true
        val moving = (location.hasSpeed() && location.speed >= MOVE_SPEED_MS) || moved
        if (moving) lastMovingAt = now
        lastLocation = location

        when {
            moving && mode == Mode.STOPPED -> applyMode(Mode.MOVING)
            !moving && mode == Mode.MOVING && now - lastMovingAt > STOP_AFTER_MS -> applyMode(Mode.STOPPED)
        }
        publish(location, moving)
    }

    private fun publish(location: Location, moving: Boolean) {
        val id = touringId ?: return
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: return shutdown()
        // Hemat kuota RTDB: lewati kalau hampir tidak berpindah dan kiriman terakhir masih baru.
        // Setiap kiriman diunduh ulang oleh SEMUA anggota yang membuka peta (biaya ~N x N).
        val now = System.currentTimeMillis()
        val nearlySame = lastPublished?.let { it.distanceTo(location) < MIN_PUBLISH_DISTANCE_M } ?: false
        if (nearlySame && now - lastPublishedAt < HEARTBEAT_MS) return
        lastPublished = location
        lastPublishedAt = now

        // Payload ringkas (~120 byte): presisi 6 desimal (~10 cm) sudah lebih dari cukup.
        val payload = mutableMapOf<String, Any?>(
            "lat" to round6(location.latitude),
            "lng" to round6(location.longitude),
            "accuracy" to location.accuracy.roundToInt(),
            "speed" to if (location.hasSpeed()) (location.speed * 10).roundToInt() / 10.0 else null,
            "heading" to if (location.hasBearing()) location.bearing.roundToInt() else null,
            "moving" to moving,
            "battery" to batteryPercent(),
            "ts" to ServerValue.TIMESTAMP,
        )
        FirebaseDatabase.getInstance().getReference("live/$id/$uid").setValue(payload)
            .addOnFailureListener { Log.w(TAG, "Gagal kirim lokasi", it) }
    }

    private fun round6(v: Double) = Math.round(v * 1_000_000) / 1_000_000.0

    /**
     * Pantau dokumen touring (berhenti sendiri saat selesai/batal atau dikeluarkan dari peserta)
     * dan SOS aktif (alarm lokal tanpa Cloud Functions/FCM).
     */
    private fun watchTouring(id: String) {
        stopWatching()
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: return
        val touringRef = FirebaseFirestore.getInstance().collection("tourings").document(id)
        touringWatch = touringRef.addSnapshotListener { snap, error ->
            if (error != null || snap == null) return@addSnapshotListener
            val status = snap.getString("status")
            @Suppress("UNCHECKED_CAST")
            val participants = snap.get("participantIds") as? List<String> ?: emptyList()
            if (!snap.exists() || (status != null && TouringStatus.isTerminal(status)) || uid !in participants) {
                Log.i(TAG, "Touring $id tidak aktif lagi untuk user ini, berhenti berbagi")
                shutdown()
            }
        }
        sosPrimed = false
        alertedSos.clear()
        shownSos.clear()
        sosWatch = touringRef.collection("sos").whereEqualTo("status", "active")
            .addSnapshotListener { snap, error ->
                if (error != null || snap == null) return@addSnapshotListener
                val now = System.currentTimeMillis()
                for (doc in snap.documents) {
                    val sosId = doc.id
                    if (sosId in alertedSos) continue
                    alertedSos += sosId
                    if (doc.getString("uid") == uid) continue // SOS sendiri
                    // Saat service baru mulai, jangan bunyikan SOS lama (> 30 menit).
                    val createdAt = doc.getTimestamp("createdAt")?.toDate()?.time ?: now
                    if (!sosPrimed && now - createdAt > STALE_SOS_MS) continue
                    val name = doc.getString("name") ?: "Anggota"
                    val note = doc.getString("note")
                    val label = SOS_LABELS[doc.getString("type")] ?: SOS_LABELS.getValue("other")
                    shownSos += sosId
                    PushMessagingService.showSos(
                        this,
                        "SOS dari $name",
                        listOfNotNull(label, note).joinToString(" — "),
                        mapOf("type" to "sos", "touringId" to id, "sosId" to sosId),
                    )
                }
                // SOS yang hilang dari daftar aktif = sudah ditangani.
                val activeIds = snap.documents.map { it.id }.toSet()
                for (gone in alertedSos.filter { it !in activeIds }) {
                    alertedSos -= gone
                    if (shownSos.remove(gone)) {
                        PushMessagingService.showSosResolved(
                            this, "SOS sudah ditangani", null,
                            mapOf("type" to "sos_resolved", "touringId" to id, "sosId" to gone),
                        )
                    }
                }
                sosPrimed = true
            }
    }

    private fun stopWatching() {
        touringWatch?.remove()
        sosWatch?.remove()
        touringWatch = null
        sosWatch = null
    }

    private fun batteryPercent(): Int? =
        (getSystemService(Context.BATTERY_SERVICE) as? BatteryManager)
            ?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            ?.takeIf { it in 0..100 }

    private fun buildNotification() = NotificationCompat.Builder(this, Notifications.CHANNEL_TRACKING)
        .setSmallIcon(R.mipmap.ic_launcher)
        .setContentTitle("Lokasi dibagikan ke rombongan")
        .setContentText("Touring sedang berlangsung")
        .setOngoing(true)
        .setCategory(NotificationCompat.CATEGORY_NAVIGATION)
        .setContentIntent(
            PendingIntent.getActivity(
                this, 0,
                Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        .addAction(
            0, "Berhenti berbagi",
            PendingIntent.getService(
                this, 1,
                Intent(this, LocationTrackingService::class.java).setAction(ACTION_STOP),
                PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        .build()

    private fun shutdown() {
        fused.removeLocationUpdates(callback)
        stopWatching()
        touringId = null
        mode = null
        _activeTouringId.value = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        fused.removeLocationUpdates(callback)
        stopWatching()
        _activeTouringId.value = null
        super.onDestroy()
    }

    private enum class Mode(val intervalMs: Long) { MOVING(5_000), STOPPED(30_000) }

    companion object {
        private const val TAG = "LocationTracking"
        private const val NOTIFICATION_ID = 4101
        private const val EXTRA_TOURING_ID = "touringId"
        private const val ACTION_STOP = "id.touring.touring_tracker.STOP_TRACKING"
        private const val MOVE_SPEED_MS = 1.5f      // ~5 km/jam
        private const val MOVE_DISTANCE_M = 15f
        private const val STOP_AFTER_MS = 60_000L
        private const val MIN_PUBLISH_DISTANCE_M = 10f
        private const val HEARTBEAT_MS = 25_000L  // tetap kirim sesekali agar tidak dianggap "hilang sinyal"
        private const val STALE_SOS_MS = 30 * 60_000L
        private val SOS_LABELS = mapOf(
            "breakdown" to "Mogok / ban bocor",
            "accident" to "Kecelakaan",
            "medical" to "Butuh bantuan medis",
            "lost" to "Tertinggal / terpisah",
            "other" to "Butuh bantuan",
        )

        private val _activeTouringId = MutableStateFlow<String?>(null)
        val activeTouringId: StateFlow<String?> = _activeTouringId

        fun start(context: Context, touringId: String) {
            ContextCompat.startForegroundService(
                context,
                Intent(context, LocationTrackingService::class.java).putExtra(EXTRA_TOURING_ID, touringId),
            )
        }

        fun stop(context: Context) {
            // startService dari latar belakang dilempar IllegalStateException di Android 8+.
            runCatching {
                context.startService(Intent(context, LocationTrackingService::class.java).setAction(ACTION_STOP))
            }.onFailure { context.stopService(Intent(context, LocationTrackingService::class.java)) }
        }
    }
}
