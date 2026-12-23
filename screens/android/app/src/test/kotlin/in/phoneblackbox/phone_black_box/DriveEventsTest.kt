package `in`.phoneblackbox.phone_black_box

import org.junit.Assert.*
import org.junit.Test

class DriveEventsTest {
    @Test fun quickEventsSurviveNormalDrivingAndDuplicatesCollapse() {
        var events = DriveEvents()
        listOf("turn", "turn", "braking", "bump", "bump", "pothole", "normal_driving")
            .forEachIndexed { i, label -> events = events.next(label, false, i * 500L, i * 500L) }
        assertEquals("normal_driving", events.liveLabel(3000))
        assertEquals(listOf("pothole", "bump", "braking"), events.recent.map { it["kind"] })
        assertNull(events.liveLabel(6100))
    }

    @Test fun rejectedCrashDoesNotAppearAsAnEmergency() {
        val rejected = DriveEvents().next("crash", false, 1000, 1000)
        assertEquals("unclassified", rejected.current)
        assertTrue(rejected.recent.isEmpty())
        assertEquals("crash", rejected.next("bump", true, 1500, 1500).current)
    }
}
