package id.touring.touring_tracker.push

import android.content.Context
import android.util.Log
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import com.google.firebase.messaging.FirebaseMessaging
import id.touring.touring_tracker.core.FirebaseGuard
import kotlinx.coroutines.tasks.await

/** Simpan token FCM ke users/{uid}.fcmTokens supaya Cloud Functions bisa mengirim notifikasi. */
object PushTokens {
    private const val TAG = "PushTokens"

    suspend fun registerCurrent(context: Context) {
        if (!FirebaseGuard.isConfigured(context)) return
        runCatching { save(FirebaseMessaging.getInstance().token.await()) }
            .onFailure { Log.w(TAG, "Gagal ambil token FCM", it) }
    }

    suspend fun unregisterCurrent(context: Context) {
        if (!FirebaseGuard.isConfigured(context)) return
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: return
        runCatching {
            val token = FirebaseMessaging.getInstance().token.await()
            FirebaseFirestore.getInstance().collection("users").document(uid)
                .update("fcmTokens", FieldValue.arrayRemove(token)).await()
        }
    }

    fun save(token: String) {
        val uid = FirebaseAuth.getInstance().currentUser?.uid ?: return
        FirebaseFirestore.getInstance().collection("users").document(uid)
            .set(mapOf("fcmTokens" to FieldValue.arrayUnion(token)), SetOptions.merge())
            .addOnFailureListener { Log.w(TAG, "Gagal simpan token FCM", it) }
    }
}
