package `in`.phoneblackbox.phone_black_box

import kotlin.math.exp

data class Prediction(val label: String, val crashScore: Double)

fun crashScore(logits: FloatArray): Double {
    // classes.json assigns index 0 to crash. The ONNX output is raw logits.
    val max = logits.max().toDouble()
    return exp(logits[0] - max) / logits.sumOf { exp(it - max) }
}

object ImpactPolicy {
    // Inputs are from the model's one-second feature contract, in m/s² and m/s³.
    // Speed imputed for inference must never be treated as evidence of movement.
    fun shouldCheck(f: List<Double>, prediction: Prediction, reliableSpeed: Boolean): Boolean {
        val peak = f[33]
        val spread = f[31]
        val meanJerk = f[39]
        val peakJerk = f[41]
        val slowing = reliableSpeed && f[46] >= 4 && f[47] <= -6
        // A lone excursion and return contribute at most two peak-sized
        // changes across the 99 differences in a window.
        if (!slowing && f[30] < 25 && meanJerk * 99 <= peakJerk * 2.5) return false
        val shock = peak >= 30 && spread >= 3 && peakJerk >= 600
        // An isolated spike has little accumulated motion. A sustained violent
        // shock can still trigger a check when GPS or the model misses it.
        if (shock && ((peak >= 32 && meanJerk >= 120) ||
                (slowing && f[47] <= -10 && meanJerk >= 90))) return true
        val minimumScore = if (slowing && f[47] <= -18) 0.38 else 0.50
        if (prediction.label != "crash" || prediction.crashScore < minimumScore) return false
        // A firm, low-rotation impact may have no useful GPS fix.
        if (prediction.crashScore >= 0.8 && f[44] <= 60 &&
            peak >= 20 && spread >= 2 && peakJerk >= 600) return true
        return (peak >= 30 && (meanJerk >= 60 || f[30] >= 25)) ||
            (peak >= 15 && slowing)
    }
}

// Keep the second half for inference across boundaries. Archive only complete,
// non-overlapping seconds so exported samples aren't duplicated.
class MotionWindows {
    private val rows = mutableListOf<DoubleArray>()
    private var archive = true

    fun clear() {
        rows.clear()
        archive = true
    }

    fun add(row: DoubleArray, process: (List<DoubleArray>, Boolean) -> Unit) {
        rows.add(row)
        if (rows.size == 100) {
            process(rows.toList(), archive)
            archive = !archive
            rows.subList(0, 50).clear()
        }
    }
}
