package id.touring.touring_tracker.core

/** Error yang diteruskan ke Flutter sebagai PlatformException(code, message). */
class NativeException(val code: String, message: String) : Exception(message)

object ErrorCodes {
    const val FIREBASE_NOT_CONFIGURED = "FIREBASE_NOT_CONFIGURED"
    const val NOT_SIGNED_IN = "NOT_SIGNED_IN"
    const val CANCELLED = "CANCELLED"
    const val INVALID_ARGUMENT = "INVALID_ARGUMENT"
    const val NOT_FOUND = "NOT_FOUND"
    const val PERMISSION_REQUIRED = "PERMISSION_REQUIRED"
    const val FORBIDDEN = "FORBIDDEN"
    const val UNKNOWN = "UNKNOWN"
}
