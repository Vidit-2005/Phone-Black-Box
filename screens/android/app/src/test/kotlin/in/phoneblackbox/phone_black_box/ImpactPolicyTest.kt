package `in`.phoneblackbox.phone_black_box

import org.junit.Assert.*
import org.junit.Test

class ImpactPolicyTest {
    private val crash = Prediction("crash", 0.99)
    private val other = Prediction("bump", 0.04)

    private fun sample(accel: Double, spin: Double = 0.0) =
        doubleArrayOf(0.0, 0.0, accel, 0.0, spin, 0.0)

    @Test fun pocketRotationAndSingleSpikeDoNotTriggerOnModelAlone() {
        val handling = List(100) { sample(if (it in 45..60) 21.0 else 9.81, 450.0) }
        val spike = List(100) { sample(if (it == 50) 50.0 else 9.81) }
        for (rows in listOf(handling, spike)) {
            assertFalse(ImpactPolicy.shouldCheck(features(rows, 0.0, 0.0), crash, true))
            assertFalse(ImpactPolicy.shouldCheck(features(rows, 50.0, -20.0), crash, false))
            assertFalse(ImpactPolicy.shouldCheck(features(rows, 50.0, 0.0), crash, true))
        }
    }

    @Test fun moderateMotionNeedsReliableDecelerationAndClassifierSupport() {
        val rows = List(100) { sample(if (it in 40..60) 22.0 else 9.81) }
        val f = features(rows, 30.0, -12.0)
        assertTrue(ImpactPolicy.shouldCheck(f, crash, true))
        assertFalse(ImpactPolicy.shouldCheck(f, other, true))
        assertFalse(ImpactPolicy.shouldCheck(f, crash, false))
        assertFalse(ImpactPolicy.shouldCheck(f, Prediction("crash", 0.32), true))
    }

    @Test fun boundaryImpactSurvivesModelMissWithoutGpsAndArchiveDoesNotOverlap() {
        val windows = MotionWindows()
        val decisions = mutableListOf<Boolean>()
        val archiveSizes = mutableListOf<Int>()
        repeat(200) { i ->
            val magnitude = if (i in 98..101 && i % 2 == 0) 50.0 else 9.81
            windows.add(sample(magnitude)) { rows, archive ->
                if (archive) archiveSizes.add(rows.size)
                decisions.add(ImpactPolicy.shouldCheck(features(rows, 0.0, 0.0), other, false))
            }
        }
        assertEquals(listOf(false, true, false), decisions)
        assertEquals(listOf(100, 100), archiveSizes)
    }

    @Test fun firmLowRotationImpactCanUseModelWithoutGps() {
        val rows = List(100) { sample(if (it in 45..52 && it % 2 == 0) 24.0 else 9.81) }
        assertTrue(ImpactPolicy.shouldCheck(features(rows, 0.0, 0.0), crash, false))
        assertFalse(ImpactPolicy.shouldCheck(features(rows, 0.0, 0.0), other, false))
    }

    @Test fun logitsUseStableSoftmax() {
        assertEquals(0.5, crashScore(floatArrayOf(1000f, 1000f)), 1e-8)
    }
}
