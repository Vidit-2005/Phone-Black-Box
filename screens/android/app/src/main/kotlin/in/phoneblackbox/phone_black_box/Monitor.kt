package `in`.phoneblackbox.phone_black_box

import android.app.*
import android.content.*
import android.database.sqlite.SQLiteDatabase
import android.hardware.*
import android.location.*
import android.os.*
import java.nio.ByteBuffer
import java.util.UUID
import kotlin.math.*

class Records(c: Context) {
    private val circle = Circle(c)
    val db: SQLiteDatabase = c.openOrCreateDatabase("blackbox.db", 0, null)

    init {
        db.execSQL(
            "CREATE TABLE IF NOT EXISTS incidents(id TEXT PRIMARY KEY, time INTEGER, state TEXT, lat REAL, lon REAL)"
        )
        if (db.version < 1) {
            db.execSQL("ALTER TABLE incidents ADD COLUMN kind TEXT NOT NULL DEFAULT 'crash'")
            db.version = 1
        }
        if (db.version < 2) {
            db.beginTransaction()
            try {
                if (db.version < 2) {
                    db.execSQL("ALTER TABLE incidents ADD COLUMN seconds INTEGER NOT NULL DEFAULT 20")
                    db.execSQL("ALTER TABLE incidents ADD COLUMN recipients TEXT")
                    db.execSQL("ALTER TABLE incidents ADD COLUMN sms TEXT")
                    db.execSQL("ALTER TABLE incidents ADD COLUMN zone TEXT")
                    db.version = 2
                }
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        if (db.version < 3) {
            db.beginTransaction()
            try {
                if (db.version < 3) {
                    db.execSQL("ALTER TABLE incidents ADD COLUMN linked TEXT")
                    db.version = 3
                }
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        if (db.version < 4) {
            db.beginTransaction()
            try {
                if (db.version < 4) {
                    db.execSQL("ALTER TABLE incidents ADD COLUMN vote TEXT")
                    db.execSQL("ALTER TABLE incidents ADD COLUMN historySynced INTEGER NOT NULL DEFAULT 0")
                    db.version = 4
                }
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        db.execSQL("CREATE TABLE IF NOT EXISTS raw_ring(time INTEGER PRIMARY KEY, samples BLOB)")
        db.execSQL(
            "CREATE TABLE IF NOT EXISTS incident_windows(id TEXT, time INTEGER, samples BLOB, PRIMARY KEY(id,time))"
        )
        val cutoff = System.currentTimeMillis() - 30L * 86400000
        db.execSQL("DELETE FROM incident_windows WHERE time<?", arrayOf(cutoff))
        db.execSQL("DELETE FROM incidents WHERE time<? AND state='cancelled' AND (historySynced=1 OR kind IN ('demo','demo_fall'))", arrayOf(cutoff))
    }

    fun beginCheck(kind: String, id: String, time: Long, location: Location?, seconds: Int) {
        require(kind == "crash" || kind == "fall")
        db.execSQL(
            """INSERT INTO incidents(id,time,state,kind,lat,lon,seconds,recipients,linked)
               VALUES(?,?,'confirming',?,?,?,?,?,?)""",
            arrayOf<Any?>(id, time, kind, location?.latitude, location?.longitude,
                seconds, circle.phones.toString(), circle.linked.toString()),
        )
    }

    fun expire() {
        db.execSQL(
            "UPDATE incidents SET state=CASE WHEN kind IN ('demo','demo_fall') THEN 'demo_complete' ELSE 'queued' END WHERE state='confirming' AND time+seconds*1000<=?",
            arrayOf(System.currentTimeMillis()),
        )
        circle.sendPending(db)
    }

    fun history(): List<Map<String, Any?>> {
        expire()
        return db.rawQuery(
                "SELECT * FROM incidents ORDER BY (state='confirming' AND kind='crash') DESC,time DESC",
                null,
            )
            .use { c ->
                buildList {
                    while (c.moveToNext()) add(
                        mapOf(
                            "kind" to c.getString(5),
                            "seconds" to c.getInt(6),
                            "recipients" to c.getString(7),
                            "sms" to c.getString(8),
                            "zone" to c.getString(9),
                            "linked" to c.getString(10),
                            "vote" to c.getString(11),
                            "historySynced" to (c.getInt(12) == 1),
                            "id" to c.getString(0),
                            "time" to c.getLong(1),
                            "state" to c.getString(2),
                            "lat" to if (c.isNull(3)) null else c.getDouble(3),
                            "lon" to if (c.isNull(4)) null else c.getDouble(4),
                        )
                    )
                }
            }
    }
}

class Monitor : Service(), SensorEventListener, LocationListener {
    companion object {
        @Volatile var active = false
        @Volatile var startedAt = 0L
        @Volatile var status = "Standby"
        @Volatile var events = DriveEvents()
        @Volatile var speedKmh: Double? = null
        @Volatile var distanceM = 0.0
        @Volatile var accelG: Double? = null
        @Volatile var gyroDps: Double? = null
        @Volatile var vehicle = "Car"
    }

    private lateinit var sensors: SensorManager
    private lateinit var location: LocationManager
    private lateinit var model: Classifier
    private lateinit var records: Records
    private lateinit var trip: TripLog
    private lateinit var worker: HandlerThread
    private lateinit var handler: Handler
    private var gyro: DoubleArray? = null
    private var gyroTime = 0L
    private var last = 0L
    private var nextSample = 0L
    private var previous: DoubleArray? = null
    private var fix: Location? = null
    private var previousFix: Location? = null
    private val config by lazy {
        org.json.JSONObject(
            assets.open("detection_config.json").bufferedReader().use { it.readText() }
        )
    }
    private var wakeLock: PowerManager.WakeLock? = null
    private var cooldown = 0L
    private val windows = MotionWindows()

    private fun notification(message: String, channel: String): Notification {
        val pi =
            PendingIntent.getActivity(
                this,
                0,
                Intent(this, MainActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE,
            )
        return Notification.Builder(this, channel)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("Phone Black Box")
            .setContentText(message)
            .setContentIntent(pi)
            .build()
    }

    override fun onCreate() {
        super.onCreate()
        events = DriveEvents()
        vehicle = Circle(this).mode
        speedKmh = null
        accelG = null
        gyroDps = null
        distanceM = 0.0
        val notifications = getSystemService(NotificationManager::class.java)
        notifications.createNotificationChannel(
            NotificationChannel("monitor", "Trip monitoring", NotificationManager.IMPORTANCE_LOW)
        )
        notifications.createNotificationChannel(
            NotificationChannel(
                "incident",
                "Incident confirmation",
                NotificationManager.IMPORTANCE_HIGH,
            )
        )
        startForeground(1, notification("Monitoring this trip", "monitor"))
        records = Records(this)
        trip = TripLog(records.db)
        model = Classifier(this)
        worker = HandlerThread("trip-sensors").apply { start() }
        handler = Handler(worker.looper)
        sensors = getSystemService(SensorManager::class.java)
        location = getSystemService(LocationManager::class.java)
        val registered =
            listOf(Sensor.TYPE_ACCELEROMETER, Sensor.TYPE_GYROSCOPE).map {
                sensors.getDefaultSensor(it)?.let { s ->
                    sensors.registerListener(this, s, 10000, handler)
                } ?: false
            }
        if (false in registered) {
            status = "Required motion sensor unavailable"
            stopSelf()
            return
        }
        try {
            check(location.isProviderEnabled(LocationManager.GPS_PROVIDER))
            location.requestLocationUpdates(
                LocationManager.GPS_PROVIDER,
                1000L,
                0f,
                this,
                worker.looper,
            )
        } catch (e: Exception) {
            status = "GPS unavailable"
            stopSelf()
            return
        }
        wakeLock =
            getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PhoneBlackBox:trip")
                .apply { acquire() }
        startedAt = SystemClock.elapsedRealtime()
        trip.begin(vehicle, startedAt)
        active = true
        status = "Waiting for motion sensors and GPS speed"
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_NOT_STICKY

    override fun onLocationChanged(l: Location) {
        fix?.let { prev ->
            val elapsed = (l.elapsedRealtimeNanos - prev.elapsedRealtimeNanos) / 1e9
            val segment = prev.distanceTo(l).toDouble()
            // Ignore GPS jumps and gaps instead of drawing a line across a lost fix.
            val plausible = elapsed > 0 && elapsed <= 10 &&
                segment <= elapsed * 100 + prev.accuracy + l.accuracy
            if (plausible && l.accuracy < 50 && prev.accuracy < 50 &&
                (!l.hasSpeed() || l.speed > 0.5f)) {
                distanceM += segment
            }
        }
        previousFix = fix
        fix = l
    }

    override fun onAccuracyChanged(s: Sensor?, a: Int) {}

    override fun onSensorChanged(e: SensorEvent) {
        if (e.sensor.type == Sensor.TYPE_GYROSCOPE) {
            gyro = DoubleArray(3) { Math.toDegrees(e.values[it].toDouble()) }
            gyroTime = e.timestamp
            return
        }
        val g = gyro?.takeIf { abs(e.timestamp - gyroTime) <= 50000000L } ?: DoubleArray(3)
        val value = DoubleArray(6) { if (it < 3) e.values[it].toDouble() else g[it - 3] }
        if (previous == null || e.timestamp - last !in 1L..40000000L) {
            windows.clear()
            nextSample = e.timestamp
            previous = null
        }
        val prior = previous
        if (prior != null) {
            while (nextSample <= e.timestamp) {
                val fraction =
                    ((nextSample - last).toDouble() / (e.timestamp - last)).coerceIn(0.0, 1.0)
                windows.add(DoubleArray(6) { prior[it] + fraction * (value[it] - prior[it]) }, ::processWindow)
                nextSample += 10000000
            }
        }
        previous = value
        last = e.timestamp
    }

    private fun archiveWindow(rows: List<DoubleArray>, now: Long) {
        val bytes = ByteBuffer.allocate(100 * 6 * 4)
        rows.forEach { row -> row.forEach { bytes.putFloat(it.toFloat()) } }
        records.db.execSQL(
            "INSERT OR REPLACE INTO raw_ring VALUES(?,?)",
            arrayOf<Any>(now, bytes.array()),
        )
        records.db.execSQL("DELETE FROM raw_ring WHERE time<?", arrayOf(now - 30000))
        records.db.execSQL(
            "INSERT OR IGNORE INTO incident_windows SELECT id,?,? FROM incidents WHERE kind='crash' AND state!='cancelled' AND time>=?",
            arrayOf<Any>(now, bytes.array(), now - 60000),
        )
    }

    private fun processWindow(rows: List<DoubleArray>, archive: Boolean) {
        val now = System.currentTimeMillis()
        if (archive) archiveWindow(rows, now)
        val l =
            fix?.takeIf {
                abs(SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos) < 5000000000L
            }
        val old = previousFix
        val valid =
            l != null &&
                old != null &&
                l.hasSpeed() &&
                old.hasSpeed() &&
                (l.elapsedRealtimeNanos - old.elapsedRealtimeNanos) in 250000000L..5000000000L
        val speed = if (valid) (l.speed + old.speed) * 1.8 else model.trainingMean("speed_mean")
        speedKmh = if(valid) speed else null
        accelG = rows.map { row -> abs(sqrt((0..2).sumOf { row[it]*row[it] })/9.80665 - 1) }.average()
        gyroDps = rows.map { row -> sqrt((3..5).sumOf { row[it]*row[it] }) }.average()
        val delta =
            if (valid)
                (l.speed - old.speed) * 3.6e9 /
                    (l.elapsedRealtimeNanos - old.elapsedRealtimeNanos)
            else model.trainingMean("speed_delta")
        var prevMagnitude = Double.NaN
        val candidate =
            abs(delta) >= config.getDouble("speed_delta_kmh_per_s") ||
                rows.any { row ->
                    val magnitude = sqrt((0..2).sumOf { row[it] * row[it] })
                    val jerk = abs(magnitude - prevMagnitude) * 100
                    prevMagnitude = magnitude
                    magnitude >= config.getDouble("acceleration_mps2") ||
                        jerk >= config.getDouble("jerk_mps3") ||
                        sqrt((3..5).sumOf { row[it] * row[it] }) >=
                            config.getDouble("angular_speed_dps")
                }
        val reliableSpeed = valid && listOfNotNull(l, old).all {
            it.hasAccuracy() && it.accuracy <= 30f &&
                (!it.hasSpeedAccuracy() || it.speedAccuracyMetersPerSecond <= 2f)
        }
        // Gentle turns and braking can fall below the emergency pre-screen.
        val input = features(rows, speed, delta)
        val prediction = model.predict(input)
        val check = candidate && ImpactPolicy.shouldCheck(input, prediction, reliableSpeed)
        val priorEvents = events.recent
        events = events.next(prediction.label, check, SystemClock.elapsedRealtime(), now)
        val detected = events.recent.takeIf { it !== priorEvents }?.firstOrNull()
        trip.update(distanceM, speedKmh, detected)
        status = if (valid) "Monitoring" else "Monitoring · speed unavailable"
        records.expire()
        val elapsed = SystemClock.elapsedRealtime()
        if (check && elapsed >= cooldown) {
            val pending = records.db.rawQuery(
                "SELECT 1 FROM incidents WHERE state='confirming' LIMIT 1", null
            ).use { it.moveToFirst() }
            if (pending) return
            val seconds = Circle(this).seconds
            // Suppress overlapping detections, but allow a new check after cancellation.
            cooldown = elapsed + 5000L
            val id = UUID.randomUUID().toString()
            records.db.beginTransaction()
            try {
                records.beginCheck("crash", id, now, l, seconds)
                records.db.execSQL(
                    "INSERT OR IGNORE INTO incident_windows SELECT ?,time,samples FROM raw_ring",
                    arrayOf(id),
                )
                records.db.setTransactionSuccessful()
            } finally {
                records.db.endTransaction()
            }
            IncidentSync.scheduleCheck(this, seconds)
            getSystemService(NotificationManager::class.java)
                .notify(
                    2,
                    notification("Possible incident. Tap within $seconds seconds to cancel.", "incident"),
                )
        }
    }

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        val finalDistance = distanceM
        val finalSpeed = speedKmh
        active = false
        sensors.unregisterListener(this)
        location.removeUpdates(this)
        handler.post {
            trip.update(finalDistance, finalSpeed, finish = true)
            windows.clear()
            records.db.execSQL("DELETE FROM raw_ring")
            records.db.close()
            model.close()
            worker.quitSafely()
        }
        super.onDestroy()
    }

    override fun onBind(i: Intent?) = null
}
