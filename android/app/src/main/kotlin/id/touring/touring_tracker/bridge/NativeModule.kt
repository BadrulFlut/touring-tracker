package id.touring.touring_tracker.bridge

/** Handle subscription stream; [close] menghentikan listener Firebase terkait. */
fun interface Subscription {
    fun close()
}

/** Sink untuk satu subscription. Aman dipanggil dari thread mana pun. */
interface Emitter {
    fun data(value: Any?)
    fun error(code: String, message: String)
}

/**
 * Satu fitur native (auth, group, touring, tracking, push).
 * Method dipanggil dengan nama "<prefix>.<action>", stream dengan kind "<prefix>.<name>".
 */
interface NativeModule {
    val prefix: String
    suspend fun call(action: String, args: Map<*, *>?): Any?
    fun watch(name: String, args: Map<*, *>?, emitter: Emitter): Subscription
}
