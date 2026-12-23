package `in`.phoneblackbox.phone_black_box

// Published atomically by the sensor thread. Keep brief events even when
// Flutter polls between two overlapping windows.
data class DriveEvents(
    val current: String? = null,
    val updatedAt: Long = 0,
    val recent: List<Map<String, Any>> = emptyList(),
) {
    fun next(predicted: String, impactCheck: Boolean, elapsed: Long, time: Long): DriveEvents {
        val label = when {
            impactCheck -> "crash"
            predicted == "crash" -> "unclassified" // Rejected by the impact policy.
            else -> predicted
        }
        val add = label != "normal_driving" && label != "unclassified" &&
            (label != current || elapsed - updatedAt > 3000)
        val events = if (add) {
            listOf(mapOf("kind" to label, "time" to time)) + recent.take(2)
        } else recent
        return DriveEvents(label, elapsed, events)
    }

    fun liveLabel(elapsed: Long) = current?.takeIf { elapsed - updatedAt in 0L..3000L }
}
