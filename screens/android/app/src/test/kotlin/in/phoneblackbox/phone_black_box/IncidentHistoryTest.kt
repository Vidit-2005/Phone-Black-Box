package `in`.phoneblackbox.phone_black_box

import org.junit.Assert.*
import org.junit.Test

class IncidentHistoryTest {
    private val event = mapOf("id" to "id", "time" to 42L, "state" to "cancelled",
        "kind" to "crash", "lat" to 20.0, "lon" to 18.0, "zone" to "home",
        "linked" to "private", "recipients" to "private", "vote" to null)

    @Test fun privateUploadsOnlyIncludeMetadataAndOptionalVote() {
        assertEquals(setOf("id","time","kind","state"), historyPayload(event).keys)
        assertEquals("bump", historyPayload(event + ("vote" to "bump"))["vote"])
        assertTrue(needsHistorySync(event + ("kind" to "fall")))
        val zone = event + mapOf("state" to "local", "kind" to "zone_exit")
        assertEquals(setOf("id","time","kind","state"), historyPayload(zone).keys)
    }

    @Test fun excludesPracticePendingAndAlreadySyncedEvents() {
        for (kind in listOf("demo","demo_fall")) assertFalse(needsHistorySync(event + ("kind" to kind)))
        for (state in listOf("confirming","queued","synced")) assertFalse(needsHistorySync(event + ("state" to state)))
        assertFalse(needsHistorySync(event + ("historySynced" to true)))
    }

    @Test fun exitOnlySharingKeepsTheBoundaryAndPositionPrivate() {
        assertTrue(shareZoneEvent("zone_exit", false, true, 2))
        assertFalse(shareZoneEvent("zone_entry", false, true, 2))
        assertFalse(shareZoneEvent("zone_exit", false, false, 2))
        assertFalse(shareZoneEvent("zone_exit", true, true, 0))
        assertTrue(shareZoneEvent("zone_entry", true, false, 1))
        val exit = event + ("kind" to "zone_exit")
        assertEquals(setOf("id", "time", "kind"), alertPayload(exit, false).keys)
        assertEquals("home", alertPayload(exit, true)["zone"])
        assertEquals(20.0, alertPayload(event, false)["lat"])
    }
}
