package `in`.phoneblackbox.phone_black_box

import android.app.*
import android.content.Intent
import android.os.Looper
import com.google.android.gms.location.*
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import org.json.JSONObject

class LiveShare : Service() {
    companion object {
        @Volatile var recipient: String? = null
        @Volatile var status = ""
        @Volatile var lastFix: Map<String, Any>? = null
        fun currentStatus(): String {
            val time = lastFix?.get("time") as? Long ?: return status
            return if (System.currentTimeMillis() - time >= 30000) "Waiting for fresh GPS…" else status
        }

        // Serialize the final deletion behind any upload already in flight.
        private val uploads = Executors.newSingleThreadExecutor()
    }

    private val client by lazy { LocationServices.getFusedLocationProviderClient(this) }
    private val busy = AtomicBoolean()
    @Volatile private var running = false
    private lateinit var connection: Connection

    private fun post(data: JSONObject): Int {
        val req = URL(connection.base.trimEnd('/') + "/v1/location/share").openConnection() as HttpURLConnection
        try {
            req.instanceFollowRedirects = false
            req.connectTimeout = 5000
            req.readTimeout = 7000
            req.requestMethod = "POST"
            req.doOutput = true
            req.setRequestProperty("Authorization", "Bearer " + connection.token())
            req.setRequestProperty("Content-Type", "application/json")
            req.outputStream.use { it.write(data.toString().toByteArray()) }
            return req.responseCode
        } finally {
            req.disconnect()
        }
    }

    private val callback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val loc = result.lastLocation ?: return
            val target = recipient ?: return
            if (!running || System.currentTimeMillis() - loc.time > 15000) return
            val fix = mapOf("lat" to loc.latitude, "lon" to loc.longitude,
                "time" to loc.time, "accuracy" to loc.accuracy.toDouble())
            lastFix = fix
            if (!busy.compareAndSet(false, true)) return
            val data = JSONObject(fix).put("device", target)
            val zone = JSONObject(getSharedPreferences("zone", 0).getString("definition", "{}")!!)
            if (zone.optBoolean("share")) data.put("zone", zone)
            uploads.execute {
                try {
                    if (!running) return@execute
                    val code = runCatching { post(data) }.getOrDefault(0)
                    if (!running) return@execute
                    status = when (code) {
                        200 -> "Sharing · ±${loc.accuracy.toInt()} m"
                        401, 403 -> {
                            stopSelf()
                            "Connection unavailable"
                        }
                        else -> "Upload failed · retrying"
                    }
                } finally {
                    busy.set(false)
                }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "stop") {
            stopSelf()
            return START_NOT_STICKY
        }
        if (running) return START_NOT_STICKY
        val device = intent?.getStringExtra("device") ?: return START_NOT_STICKY
        connection = Connection(this)
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel("live", "Live location", NotificationManager.IMPORTANCE_LOW))
        val stop = PendingIntent.getService(this, 19, Intent(this, LiveShare::class.java).setAction("stop"), PendingIntent.FLAG_IMMUTABLE)
        val open = PendingIntent.getActivity(this, 19, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val notification = Notification.Builder(this, "live")
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("Sharing live location")
            .setContentText("Sharing with " + intent.getStringExtra("name"))
            .setContentIntent(open).setOngoing(true)
            .addAction(Notification.Action.Builder(null, "Stop sharing", stop).build()).build()
        try {
            startForeground(19, notification)
            running = true
            recipient = device
            status = "Waiting for GPS…"
            val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 5000L)
                .setMinUpdateIntervalMillis(5000L).build()
            client.requestLocationUpdates(request, callback, Looper.getMainLooper())
                .addOnFailureListener { stopSelf() }
        } catch (_: SecurityException) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (running) {
            running = false
            recipient = null
            lastFix = null
            status = ""
            client.removeLocationUpdates(callback)
            uploads.execute { runCatching { post(JSONObject().put("stop", true)) } }
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?) = null
}
