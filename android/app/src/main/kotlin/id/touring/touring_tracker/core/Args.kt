package id.touring.touring_tracker.core

import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.GeoPoint

/** Helper baca argumen dari Flutter. */
class Args(private val raw: Map<*, *>?) {
    fun string(key: String): String =
        (raw?.get(key) as? String)?.takeIf { it.isNotBlank() }
            ?: throw NativeException(ErrorCodes.INVALID_ARGUMENT, "Argumen '$key' wajib diisi.")

    fun stringOrNull(key: String): String? = (raw?.get(key) as? String)?.takeIf { it.isNotBlank() }
    fun longOrNull(key: String): Long? = (raw?.get(key) as? Number)?.toLong()
    fun doubleOrNull(key: String): Double? = (raw?.get(key) as? Number)?.toDouble()
    fun intOrNull(key: String): Int? = (raw?.get(key) as? Number)?.toInt()

    @Suppress("UNCHECKED_CAST")
    fun listOrNull(key: String): List<*>? = raw?.get(key) as? List<*>
    fun mapOrNull(key: String): Map<String, Any?>? = raw?.get(key) as? Map<String, Any?>
}

/** Konversi nilai Firestore menjadi tipe yang bisa dikirim lewat StandardMessageCodec. */
object Codec {
    fun normalize(value: Any?): Any? = when (value) {
        null -> null
        is Timestamp -> value.toDate().time
        is GeoPoint -> mapOf("lat" to value.latitude, "lng" to value.longitude)
        is Map<*, *> -> value.entries.associate { (k, v) -> k.toString() to normalize(v) }
        is List<*> -> value.map { normalize(it) }
        is Number, is String, is Boolean -> value
        else -> value.toString()
    }

    fun doc(snapshot: DocumentSnapshot): Map<String, Any?>? {
        val data = snapshot.data ?: return null
        @Suppress("UNCHECKED_CAST")
        return (normalize(data) as Map<String, Any?>) + ("id" to snapshot.id)
    }
}
