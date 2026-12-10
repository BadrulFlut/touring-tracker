package id.touring.touring_tracker.intercom

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CompletableDeferred

/** Izin interkom: mikrofon + radio terdekat (Bluetooth/Wi-Fi) untuk Nearby Connections. */
object IntercomPermissions {
    private const val REQUEST_CODE = 7302
    private var pending: CompletableDeferred<Unit>? = null

    fun required(): List<String> = buildList {
        add(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            add(Manifest.permission.BLUETOOTH_SCAN)
            add(Manifest.permission.BLUETOOTH_ADVERTISE)
            add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            add(Manifest.permission.NEARBY_WIFI_DEVICES)
        } else {
            // Android 12 ke bawah: pencarian perangkat terdekat butuh izin lokasi.
            add(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    fun missing(context: Context) = required().filter {
        ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
    }

    fun granted(context: Context) = missing(context).isEmpty()

    suspend fun request(activity: Activity): Boolean {
        val missing = missing(activity)
        if (missing.isEmpty()) return true
        pending?.cancel()
        val deferred = CompletableDeferred<Unit>().also { pending = it }
        ActivityCompat.requestPermissions(activity, missing.toTypedArray(), REQUEST_CODE)
        deferred.await()
        return granted(activity)
    }

    fun onResult(requestCode: Int) {
        if (requestCode == REQUEST_CODE) {
            pending?.complete(Unit)
            pending = null
        }
    }
}
