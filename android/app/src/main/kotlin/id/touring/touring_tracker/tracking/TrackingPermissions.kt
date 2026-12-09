package id.touring.touring_tracker.tracking

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CompletableDeferred

/**
 * Izin lokasi foreground + notifikasi (Android 13+).
 * ACCESS_BACKGROUND_LOCATION sengaja tidak diminta: foreground service yang dimulai saat app terbuka
 * tetap mendapat lokasi ketika layar terkunci.
 */
object TrackingPermissions {
    private const val REQUEST_CODE = 7301
    private var pending: CompletableDeferred<Unit>? = null

    fun hasLocation(context: Context) =
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    fun hasNotification(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    fun ignoresBatteryOptimization(context: Context): Boolean =
        (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .isIgnoringBatteryOptimizations(context.packageName)

    fun status(context: Context) = mapOf(
        "location" to hasLocation(context),
        "notification" to hasNotification(context),
        "batteryOptimizationIgnored" to ignoresBatteryOptimization(context),
        "manufacturer" to Build.MANUFACTURER,
    )

    suspend fun request(activity: Activity) {
        val missing = buildList {
            if (!hasLocation(activity)) {
                add(Manifest.permission.ACCESS_FINE_LOCATION)
                add(Manifest.permission.ACCESS_COARSE_LOCATION)
            }
            if (!hasNotification(activity) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        if (missing.isEmpty()) return
        pending?.cancel()
        val deferred = CompletableDeferred<Unit>().also { pending = it }
        ActivityCompat.requestPermissions(activity, missing.toTypedArray(), REQUEST_CODE)
        deferred.await()
    }

    /** Dipanggil dari MainActivity.onRequestPermissionsResult. */
    fun onResult(requestCode: Int) {
        if (requestCode == REQUEST_CODE) {
            pending?.complete(Unit)
            pending = null
        }
    }
}
