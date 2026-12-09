package id.touring.touring_tracker.touring

/** Draft -> Open -> Ready -> Ongoing -> Completed, plus Full dan Cancelled. */
object TouringStatus {
    const val DRAFT = "draft"
    const val OPEN = "open"
    const val FULL = "full"
    const val READY = "ready"
    const val ONGOING = "ongoing"
    const val COMPLETED = "completed"
    const val CANCELLED = "cancelled"

    private val transitions = mapOf(
        DRAFT to setOf(OPEN, CANCELLED),
        OPEN to setOf(FULL, READY, DRAFT, CANCELLED),
        FULL to setOf(OPEN, READY, CANCELLED),
        READY to setOf(ONGOING, OPEN, CANCELLED),
        ONGOING to setOf(COMPLETED),
    )

    fun canMove(from: String, to: String): Boolean = transitions[from]?.contains(to) == true
    fun isTerminal(status: String) = status == COMPLETED || status == CANCELLED

    /** Status yang masih "hidup": hanya ini yang didengarkan realtime (hemat baca Firestore). */
    val ACTIVE = listOf(DRAFT, OPEN, FULL, READY, ONGOING)
    val FINISHED = listOf(COMPLETED, CANCELLED)
}
