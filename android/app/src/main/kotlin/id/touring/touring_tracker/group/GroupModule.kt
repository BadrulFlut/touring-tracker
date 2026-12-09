package id.touring.touring_tracker.group

import android.content.Context
import com.google.firebase.firestore.FieldPath
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.NativeModule
import id.touring.touring_tracker.bridge.Subscription
import id.touring.touring_tracker.core.Args
import id.touring.touring_tracker.core.Codec
import id.touring.touring_tracker.core.ErrorCodes
import id.touring.touring_tracker.core.FirebaseGuard
import id.touring.touring_tracker.core.Listeners
import id.touring.touring_tracker.core.NativeException
import kotlinx.coroutines.tasks.await

/**
 * Firestore:
 *   groups/{groupId}   : name, description, visibility, ownerId, adminIds[], memberIds[], inviteCode, createdAt
 *   invites/{code}     : groupId, createdBy, createdAt
 */
class GroupModule(private val context: Context) : NativeModule {
    override val prefix = "group"
    private val db get() = FirebaseFirestore.getInstance()

    override suspend fun call(action: String, args: Map<*, *>?): Any? {
        val a = Args(args)
        return when (action) {
            "create" -> create(a)
            "update" -> update(a)
            "joinByCode" -> joinByCode(a.string("code"))
            "leave" -> leave(a.string("groupId"))
            "members" -> members(a.string("groupId"))
            "setAdmin" -> setAdmin(a.string("groupId"), a.string("uid"), args?.get("isAdmin") == true)
            "removeMember" -> removeMember(a.string("groupId"), a.string("uid"))
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "group.$action tidak dikenal")
        }
    }

    override fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription {
        val user = FirebaseGuard.requireUser(context)
        val a = Args(args)
        return when (name) {
            "mine" -> Listeners.query(
                db.collection("groups").whereArrayContains("memberIds", user.uid),
                emitter,
            )
            "detail" -> Listeners.document(db.collection("groups").document(a.string("groupId")), emitter)
            else -> throw NativeException(ErrorCodes.INVALID_ARGUMENT, "stream group.$name tidak dikenal")
        }
    }

    private suspend fun create(a: Args): String {
        val user = FirebaseGuard.requireUser(context)
        val groupRef = db.collection("groups").document()
        repeat(5) {
            val code = InviteCode.generate()
            val inviteRef = db.collection("invites").document(code)
            val created = db.runTransaction { tx ->
                if (tx.get(inviteRef).exists()) return@runTransaction false
                tx.set(
                    groupRef,
                    mapOf(
                        "name" to a.string("name"),
                        "description" to (a.stringOrNull("description") ?: ""),
                        "visibility" to (a.stringOrNull("visibility") ?: "private"),
                        "ownerId" to user.uid,
                        "adminIds" to listOf(user.uid),
                        "memberIds" to listOf(user.uid),
                        "inviteCode" to code,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp(),
                    ),
                )
                tx.set(
                    inviteRef,
                    mapOf("groupId" to groupRef.id, "createdBy" to user.uid, "createdAt" to FieldValue.serverTimestamp()),
                )
                true
            }.await()
            if (created) return groupRef.id
        }
        throw NativeException(ErrorCodes.UNKNOWN, "Gagal membuat kode undangan unik, coba lagi.")
    }

    private suspend fun update(a: Args) {
        FirebaseGuard.requireUser(context)
        val changes = mutableMapOf<String, Any>("updatedAt" to FieldValue.serverTimestamp())
        a.stringOrNull("name")?.let { changes["name"] = it }
        a.stringOrNull("description")?.let { changes["description"] = it }
        a.stringOrNull("visibility")?.let { changes["visibility"] = it }
        db.collection("groups").document(a.string("groupId")).update(changes).await()
    }

    private suspend fun joinByCode(rawCode: String): String {
        val user = FirebaseGuard.requireUser(context)
        val code = rawCode.trim().uppercase()
        val invite = db.collection("invites").document(code).get().await()
        val groupId = invite.getString("groupId")
            ?: throw NativeException(ErrorCodes.NOT_FOUND, "Kode undangan tidak ditemukan.")
        db.collection("groups").document(groupId)
            .update("memberIds", FieldValue.arrayUnion(user.uid))
            .await()
        return groupId
    }

    private suspend fun leave(groupId: String) {
        val user = FirebaseGuard.requireUser(context)
        val group = db.collection("groups").document(groupId).get().await()
        if (group.getString("ownerId") == user.uid) {
            throw NativeException(ErrorCodes.FORBIDDEN, "Pemilik grup tidak bisa keluar. Pindahkan kepemilikan dulu.")
        }
        group.reference.update(
            mapOf(
                "memberIds" to FieldValue.arrayRemove(user.uid),
                "adminIds" to FieldValue.arrayRemove(user.uid),
            ),
        ).await()
    }

    private suspend fun setAdmin(groupId: String, uid: String, isAdmin: Boolean) {
        FirebaseGuard.requireUser(context)
        val op = if (isAdmin) FieldValue.arrayUnion(uid) else FieldValue.arrayRemove(uid)
        db.collection("groups").document(groupId).update("adminIds", op).await()
    }

    private suspend fun removeMember(groupId: String, uid: String) {
        FirebaseGuard.requireUser(context)
        db.collection("groups").document(groupId).update(
            mapOf("memberIds" to FieldValue.arrayRemove(uid), "adminIds" to FieldValue.arrayRemove(uid)),
        ).await()
    }

    /** Profil anggota (users/{uid}), diambil per 30 id karena batas whereIn Firestore. */
    private suspend fun members(groupId: String): List<Map<String, Any?>> {
        FirebaseGuard.requireUser(context)
        val group = db.collection("groups").document(groupId).get().await()
        @Suppress("UNCHECKED_CAST")
        val ids = (group.get("memberIds") as? List<String>).orEmpty()
        return ids.chunked(30).flatMap { chunk ->
            db.collection("users").whereIn(FieldPath.documentId(), chunk).get().await()
                .documents.mapNotNull { Codec.doc(it) }
        }
    }
}

object InviteCode {
    private const val ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" // tanpa 0/O/1/I
    fun generate(length: Int = 6): String =
        (1..length).map { ALPHABET[java.security.SecureRandom().nextInt(ALPHABET.length)] }.joinToString("")
}
