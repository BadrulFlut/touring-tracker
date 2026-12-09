package id.touring.touring_tracker.auth

import android.app.Activity
import android.content.Context
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.GoogleAuthProvider
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.SetOptions
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.NativeException
import id.touring.touring_tracker.push.PushTokens
import kotlinx.coroutines.tasks.await

/** Login hanya dengan akun Google. */
class AuthModule(
    private val context: Context,
    private val activity: () -> Activity?,
) : NativeModule {
    override val prefix = "auth"

    override suspend fun call(action: String, args: Map<*, *>?): Any? = when (action) {
        "currentUser" -> {
            if (!FirebaseGuard.isConfigured(context)) null
            else FirebaseAuth.getInstance().currentUser?.toMap()
        }
        "signInWithGoogle" -> signInWithGoogle()
        "signOut" -> signOut()
        "isConfigured" -> FirebaseGuard.isConfigured(context)
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "auth.$action tidak dikenal")
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription = when (name) {
        "state" -> {
            if (!FirebaseGuard.isConfigured(context)) {
                emitter.data(null)
                Subscription { }
            } else {
                val auth = FirebaseAuth.getInstance()
                val listener = FirebaseAuth.AuthStateListener { emitter.data(it.currentUser?.toMap()) }
                auth.addAuthStateListener(listener)
                Subscription { auth.removeAuthStateListener(listener) }
            }
        }
        else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream auth.$name tidak dikenal")
    }

    private suspend fun signInWithGoogle(): Map<String, Any?> {
        FirebaseGuard.require(context)
        val host = activity() ?: throw NativeException(ErrorCodes.UNKNOWN, "Activity tidak tersedia.")

        val option = GetGoogleIdOption.Builder()
            .setServerClientId(webClientId())
            .setFilterByAuthorizedAccounts(false)
            .setAutoSelectEnabled(true)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()

        val credential = try {
            CredentialManager.create(host).getCredential(host, request).credential
        } catch (e: GetCredentialCancellationException) {
            throw NativeException(ErrorCodes.CANCELLED, "Login dibatalkan.")
        } catch (e: NoCredentialException) {
            throw NativeException("NO_GOOGLE_ACCOUNT", "Tidak ada akun Google di perangkat ini.")
        } catch (e: GetCredentialException) {
            throw NativeException("GOOGLE_SIGN_IN_FAILED", e.message ?: e.type)
        }

        if (credential !is CustomCredential ||
            credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
        ) {
            throw NativeException("GOOGLE_SIGN_IN_FAILED", "Kredensial bukan Google ID token.")
        }
        val idToken = GoogleIdTokenCredential.createFrom(credential.data).idToken
        val result = FirebaseAuth.getInstance()
            .signInWithCredential(GoogleAuthProvider.getCredential(idToken, null))
            .await()
        val user = result.user ?: throw NativeException(ErrorCodes.UNKNOWN, "User kosong setelah login.")

        upsertProfile(user)
        PushTokens.registerCurrent(context)
        return user.toMap()
    }

    private suspend fun signOut() {
        if (!FirebaseGuard.isConfigured(context)) return
        PushTokens.unregisterCurrent(context)
        FirebaseAuth.getInstance().signOut()
        runCatching { CredentialManager.create(context).clearCredentialState(ClearCredentialStateRequest()) }
    }

    private suspend fun upsertProfile(user: FirebaseUser) {
        val doc = FirebaseFirestore.getInstance().collection("users").document(user.uid)
        val exists = doc.get().await().exists()
        val data = mutableMapOf<String, Any?>(
            "displayName" to user.displayName,
            "email" to user.email,
            "photoUrl" to user.photoUrl?.toString(),
            "updatedAt" to FieldValue.serverTimestamp(),
        )
        if (!exists) data["createdAt"] = FieldValue.serverTimestamp()
        doc.set(data, SetOptions.merge()).await()
    }

    /** `default_web_client_id` dibuat otomatis oleh plugin google-services dari google-services.json. */
    private fun webClientId(): String {
        val id = context.resources.getIdentifier("default_web_client_id", "string", context.packageName)
        if (id == 0) {
            throw NativeException(
                ErrorCodes.FIREBASE_NOT_CONFIGURED,
                "default_web_client_id tidak ditemukan. Aktifkan Google Sign-In di Firebase Console lalu unduh ulang google-services.json.",
            )
        }
        return context.getString(id)
    }
}

fun FirebaseUser.toMap(): Map<String, Any?> = mapOf(
    "uid" to uid,
    "displayName" to displayName,
    "email" to email,
    "photoUrl" to photoUrl?.toString(),
)
