package `in`.phoneblackbox.phone_black_box

import ai.onnxruntime.*
import android.content.Context
import java.nio.FloatBuffer
import kotlin.math.*
import org.json.JSONObject

class Classifier(context: Context) : AutoCloseable {
    private fun json(c: Context, file: String) =
        JSONObject(c.assets.open(file).bufferedReader().use { it.readText() })

    private val scaler = json(context, "scaler_params.json")
    private val classes = json(context, "classes.json")
    val replay = json(context, "replay.json")
    private val env = OrtEnvironment.getEnvironment()
    private val session =
        OrtSession.SessionOptions().use { options ->
            env.createSession(
                context.assets.open("driving_event_classifier.onnx").use { it.readBytes() },
                options,
            )
        }

    fun trainingMean(key: String): Double {
        val names = scaler.getJSONArray("features")
        return scaler
            .getJSONArray("mean")
            .getDouble((0 until names.length()).first { names.getString(it) == key })
    }

    fun classify(values: List<Double>): String = predict(values).label

    fun predict(values: List<Double>): Prediction {
        require(values.size == 62 && values.all { it.isFinite() })
        val mean = scaler.getJSONArray("mean")
        val scale = scaler.getJSONArray("scale")
        val input =
            FloatArray(62) { ((values[it] - mean.getDouble(it)) / scale.getDouble(it)).toFloat() }
        OnnxTensor.createTensor(env, FloatBuffer.wrap(input), longArrayOf(1, 62)).use { tensor ->
            session.run(mapOf("sensor_features_scaled" to tensor)).use { outputs ->
                val scores = (outputs[0].value as Array<*>)[0] as FloatArray
                return Prediction(classes.getString(scores.indices.maxBy { scores[it] }.toString()), crashScore(scores))
            }
        }
    }

    override fun close() = session.close()
}

// Axes are acceleration (m/s²), then angular speed (degrees/s).
fun features(rows: List<DoubleArray>, speed: Double, delta: Double): List<Double> {
    val out = mutableListOf<Double>()
    val axes = (0..5).map { i -> rows.map { it[i] } }
    fun std(x: List<Double>): Double {
        val m = x.average()
        return sqrt(x.map { (it - m).pow(2) }.average())
    }
    fun stats(x: List<Double>) = listOf(x.average(), std(x), x.min(), x.max(), x.max() - x.min())
    for (i in 0..2) {
        out += stats(axes[i])
        out += stats(axes[i + 3])
    }
    fun magnitude(range: IntRange) = rows.map { r -> sqrt(range.sumOf { r[it] * r[it] }) }
    val a = magnitude(0..2)
    val g = magnitude(3..5)
    val h = magnitude(0..1)
    out += stats(a)
    out += sqrt(a.map { it * it }.average())
    out += listOf(h.average(), std(h), h.max())
    val jerk = a.zipWithNext { x, y -> (y - x) * 100 }
    out +=
        listOf(
            jerk.map { abs(it) }.average(),
            std(jerk),
            jerk.maxOf { abs(it) },
            g.average(),
            std(g),
            g.max(),
            g.max() - g.min(),
            speed,
            delta,
        )
    val centered = a.map { it - a.average() }
    val energy =
        (0..50).map { k ->
            var re = 0.0
            var im = 0.0
            centered.forEachIndexed { j, v ->
                val angle = 2 * PI * j * k / 100
                re += v * cos(angle)
                im += v * sin(angle)
            }
            re * re + im * im
        }
    val total = energy.sum()
    out +=
        listOf(
            total,
            energy.take(12).sum(),
            energy.drop(12).sum(),
            -energy.sumOf {
                val p = it / (total + 51e-9)
                p * log2(p + 1e-9)
            },
        )
    for (x in listOf(a, g)) {
        val sd = std(x)
        val n = x.size.toDouble()
        val m = x.average()
        val z = x.map { if (sd > 1e-4) (it - m) / sd else 0.0 }
        out += sqrt(n * (n - 1)) / (n - 2) * z.map { it.pow(3) }.average()
        out +=
            if (sd > 1e-4)
                (n - 1) / ((n - 2) * (n - 3)) * ((n + 1) * (z.map { it.pow(4) }.average() - 3) + 6)
            else 0.0
    }
    for (base in listOf(0, 3)) for ((i, j) in listOf(0 to 1, 0 to 2, 1 to 2)) {
        val x = axes[base + i]
        val y = axes[base + j]
        val sx = std(x)
        val sy = std(y)
        val mx = x.average()
        val my = y.average()
        out +=
            if (min(sx, sy) > 1e-4)
                x.indices.sumOf { (x[it] - mx) * (y[it] - my) } / x.size / sx / sy
            else 0.0
    }
    return out
}
