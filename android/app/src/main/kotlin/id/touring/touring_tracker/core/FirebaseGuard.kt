package id.touring.touring_tracker.core

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser

/**
 * Firebase hanya aktif kalau android/app/google-services.json sudah dipasang.
 * Semua modul memanggil [require] dulu supaya app tidak crash saat belum dikonfigurasi.
 */
object FirebaseGuard {
    fun isConfigured(context: Context): Boolean =
        FirebaseApp.getApps(context).isNotEmpty() || FirebaseApp.initializeApp(context) != null

    fun require(context: Context) {
        if (!isConfigured(context)) {
            throw NativeException(
                ErrorCodes.FIREBASE_NOT_CONFIGURED,
                "Firebase belum dikonfigurasi. Tambahkan android/app/google-services.json.",
            )
        }
    }

    fun requireUser(context: Context): FirebaseUser {
        require(context)
        return FirebaseAuth.getInstance().currentUser
            ?: throw NativeException(ErrorCodes.NOT_SIGNED_IN, "Belum login.")
    }
}
