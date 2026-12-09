package id.touring.touring_tracker.tracking

import android.annotation.SuppressLint
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.os.Looper
import android.os.SystemClock
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.Subscription

/**
 * Posisi + arah perangkat untuk kamera navigasi (hanya selama layar navigasi terbuka).
 *
 * Arah (bearing) dipilih di sini:
 *  - pelan/berhenti  -> kompas HP (rotation vector), supaya peta berputar sesuai arah HP;
 *  - melaju          -> arah laju GPS (course), karena kompas terganggu getaran & magnet mesin motor.
 * Ada jeda (hysteresis) supaya tidak bolak-balik di sekitar ambang kecepatan.
 */
class DeviceHeadingStream(private val context: Context, private val emitter: Emitter) : SensorEventListener {

    private val fused = LocationServices.getFusedLocationProviderClient(context)
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var location: Location? = null
    private var compass: Float? = null
    private var useCourse = false
    private var lastEmit = 0L

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val loc = result.lastLocation ?: return
            location = loc
            val speed = if (loc.hasSpeed()) loc.speed else 0f
            useCourse = when {
                !useCourse && speed > TO_COURSE_MS && loc.hasBearing() -> true
                useCourse && speed < TO_COMPASS_MS -> false
                else -> useCourse
            }
            emit(force = true)
        }
    }

    @SuppressLint("MissingPermission") // dicek pemanggil
    fun start(): Subscription {
        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 1_000)
            .setMinUpdateIntervalMillis(500)
            .build()
        fused.requestLocationUpdates(request, callback, Looper.getMainLooper())
        fused.lastLocation.addOnSuccessListener { it?.let { loc -> location = loc; emit(force = true) } }
        sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)?.let {
            sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI)
        }
        return Subscription {
            fused.removeLocationUpdates(callback)
            sensors.unregisterListener(this)
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        val matrix = FloatArray(9)
        SensorManager.getRotationMatrixFromVector(matrix, event.values)
        val orientation = FloatArray(3)
        SensorManager.getOrientation(matrix, orientation)
        val azimuth = ((Math.toDegrees(orientation[0].toDouble()) + 360) % 360).toFloat()
        // Haluskan (low-pass) dengan memperhitungkan lompatan 359° -> 0°.
        compass = compass?.let { prev ->
            val delta = ((azimuth - prev + 540) % 360) - 180
            (prev + delta * 0.2f + 360) % 360
        } ?: azimuth
        if (!useCourse) emit(force = false)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    private fun emit(force: Boolean) {
        val loc = location ?: return
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastEmit < 150) return // ~6x/detik cukup untuk animasi kamera
        lastEmit = now
        val bearing = if (useCourse) loc.bearing else compass ?: (if (loc.hasBearing()) loc.bearing else 0f)
        emitter.data(
            mapOf(
                "lat" to loc.latitude,
                "lng" to loc.longitude,
                "accuracy" to loc.accuracy.toDouble(),
                "speed" to if (loc.hasSpeed()) loc.speed.toDouble() else null,
                "bearing" to bearing.toDouble(),
                "source" to if (useCourse) "gps" else "compass",
            ),
        )
    }

    companion object {
        private const val TO_COURSE_MS = 2.0f   // ~7 km/jam
        private const val TO_COMPASS_MS = 1.0f
    }
}
