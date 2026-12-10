package id.touring.touring_tracker.core

import com.google.firebase.firestore.DocumentReference
import com.google.firebase.firestore.Query
import id.touring.touring_tracker.bridge.Emitter
import id.touring.touring_tracker.bridge.Subscription

/** Snapshot listener Firestore -> Emitter. */
object Listeners {
    fun query(query: Query, emitter: Emitter, sortBy: String? = "createdAt", descending: Boolean = true): Subscription {
        val registration = query.addSnapshotListener(Background.parse) { snap, error ->
            if (error != null) {
                emitter.error("FIRESTORE_${error.code.name}", error.message ?: "")
                return@addSnapshotListener
            }
            var items = snap?.documents.orEmpty().mapNotNull { Codec.doc(it) }
            if (sortBy != null) {
                items = items.sortedBy { (it[sortBy] as? Long) ?: 0L }
                if (descending) items = items.reversed()
            }
            emitter.data(items)
        }
        return Subscription { registration.remove() }
    }

    fun document(ref: DocumentReference, emitter: Emitter): Subscription {
        val registration = ref.addSnapshotListener(Background.parse) { snap, error ->
            if (error != null) {
                emitter.error("FIRESTORE_${error.code.name}", error.message ?: "")
                return@addSnapshotListener
            }
            emitter.data(snap?.let { Codec.doc(it) })
        }
        return Subscription { registration.remove() }
    }
}
