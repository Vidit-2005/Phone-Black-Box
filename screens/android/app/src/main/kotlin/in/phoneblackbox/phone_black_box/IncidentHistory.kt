package `in`.phoneblackbox.phone_black_box

fun needsHistorySync(event: Map<String, Any?>): Boolean {
    if (event["historySynced"] == true) return false
    return when (event["state"]) {
        "cancelled" -> event["kind"] == "crash" || event["kind"] == "fall"
        "local" -> event["kind"] == "zone_entry" || event["kind"] == "zone_exit"
        else -> false
    }
}

fun historyPayload(event: Map<String, Any?>): Map<String, Any?> {
    require(needsHistorySync(event))
    return event.filter { (key, value) ->
        value != null && key in setOf("id", "time", "kind", "state", "vote")
    }
}

fun shareZoneEvent(kind: String, snapshots: Boolean, notifyExit: Boolean, recipients: Int) =
    recipients > 0 && (snapshots || (kind == "zone_exit" && notifyExit))

fun alertPayload(event: Map<String, Any?>, shareZone: Boolean): Map<String, Any?> {
    val keys = if (event["kind"] in listOf("zone_entry", "zone_exit") && !shareZone)
        setOf("id", "time", "kind")
    else setOf("id", "time", "kind", "lat", "lon", "zone")
    return event.filterKeys { it in keys }
}
