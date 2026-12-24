package `in`.phoneblackbox.phone_black_box

import android.app.*
import android.content.Intent
import android.os.Looper
import com.google.android.gms.location.*
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import android.location.Location
import android.os.Handler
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
    private val main = Handler(Looper.getMainLooper())
    private var uploading = false
    private var pending: Location? = null
    private var newest = Long.MIN_VALUE
    private val retry = Runnable { sendNext() }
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
            result.lastLocation?.let { accept(it) }
        }
    }

    // Request a fresh fix if the continuous subscription goes quiet.
    private val watchdog = object : Runnable {
        override fun run() {
            if (!running) return
            status = "Waiting for fresh GPS…"
            main.postDelayed(this, 10000L)
            try {
                val request = CurrentLocationRequest.Builder()
                    .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
                    .setMaxUpdateAgeMillis(0L).setDurationMillis(8000L).build()
                client.getCurrentLocation(request, null)
                    .addOnSuccessListener { loc -> loc?.let { accept(it) } }
            } catch (_: SecurityException) {
                stopSelf()
            }
        }
    }

    private fun accept(loc: Location) {
        if (!running || loc.elapsedRealtimeNanos <= newest ||
            System.currentTimeMillis() - loc.time > 15000) return
        newest = loc.elapsedRealtimeNanos
        main.removeCallbacks(watchdog)
        main.postDelayed(watchdog, 10000L)
        lastFix = mapOf("lat" to loc.latitude, "lon" to loc.longitude,
            "time" to loc.time, "accuracy" to loc.accuracy.toDouble())
        // Main-thread callbacks replace the waiting fix while one POST is in flight.
        pending = loc
        sendNext()
    }

    private fun sendNext() {
        if (!running || uploading) return
        val target = recipient ?: return
        val loc = pending ?: return
        pending = null
        main.removeCallbacks(retry)
        if (System.currentTimeMillis() - loc.time > 15000) return
        uploading = true
        uploads.execute {
            if (!running) return@execute
            val code = runCatching {
                val data = JSONObject().put("device", target)
                    .put("lat", loc.latitude).put("lon", loc.longitude)
                    .put("time", loc.time).put("accuracy", loc.accuracy.toDouble())
                savedZones(getSharedPreferences("zone", 0))
                    .filter { it.optBoolean("share") }
                    .minByOrNull {
                        val distance = FloatArray(1)
                        Location.distanceBetween(loc.latitude, loc.longitude,
                            it.getDouble("lat"), it.getDouble("lon"), distance)
                        distance[0]
                    }?.let { data.put("zone", it) }
                post(data)
            }.getOrDefault(0)
            main.post {
                uploading = false
                if (!running) return@post
                when (code) {
                    200 -> status = "Sharing · ±${loc.accuracy.toInt()} m"
                    401, 403 -> {
                        status = "Connection unavailable"
                        stopSelf()
                        return@post
                    }
                    else -> {
                        status = "Upload failed · retrying"
                        if (pending == null) {
                            pending = loc
                            main.postDelayed(retry, 2500L)
                            return@post
                        }
                    }
                }
                sendNext()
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
            val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 2000L)
                .setMinUpdateIntervalMillis(2000L)
                .setWaitForAccurateLocation(false)
                .setMaxUpdateAgeMillis(2000L)
                .setMaxUpdateDelayMillis(0L).build()
            main.postDelayed(watchdog, 10000L)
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
            main.removeCallbacksAndMessages(null)
            pending = null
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
