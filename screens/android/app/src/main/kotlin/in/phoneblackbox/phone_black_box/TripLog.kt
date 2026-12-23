package `in`.phoneblackbox.phone_black_box

import android.database.sqlite.SQLiteDatabase
import android.os.SystemClock

class TripLog(private val db: SQLiteDatabase) {
    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS trips(
            id INTEGER PRIMARY KEY, started INTEGER, vehicle TEXT, seconds INTEGER DEFAULT 0,
            distance REAL, peak REAL, finished INTEGER DEFAULT 0)""")
        db.execSQL("CREATE TABLE IF NOT EXISTS trip_events(trip INTEGER, time INTEGER, kind TEXT)")
        db.execSQL("CREATE INDEX IF NOT EXISTS trip_time ON trip_events(trip,time)")
    }

    private var id = 0L
    private var start = 0L
    private var saved = 0L
    private var peak: Double? = null
    private var hasDistance = false

    fun begin(vehicle: String, elapsed: Long) {
        start = elapsed
        id = db.insertOrThrow("trips", null, android.content.ContentValues().apply {
            put("started", System.currentTimeMillis())
            put("vehicle", vehicle)
        })
    }

    fun update(distance: Double, speed: Double?, event: Map<String, Any>? = null,
               finish: Boolean = false) {
        if (id == 0L) return
        if (speed != null) peak = maxOf(peak ?: 0.0, speed)
        if (speed != null || distance > 0) hasDistance = true
        val now = SystemClock.elapsedRealtime()
        if (!finish && event == null && now - saved < 5000) return
        db.beginTransaction()
        try {
            if (event != null) db.execSQL("INSERT INTO trip_events VALUES(?,?,?)",
                arrayOf(id, event["time"], event["kind"]))
            db.execSQL("UPDATE trips SET seconds=?,distance=?,peak=?,finished=? WHERE id=?",
                arrayOf<Any?>((now-start)/1000, distance.takeIf { hasDistance }, peak, if (finish) 1 else 0, id))
            db.setTransactionSuccessful()
            saved = now
        } finally { db.endTransaction() }
    }

    fun trips() = db.rawQuery("""SELECT id,started,vehicle,seconds,distance,peak,finished,
        (SELECT count(*) FROM trip_events WHERE trip=trips.id)
        FROM trips ORDER BY id DESC""", null).use { c ->
        buildList {
            while (c.moveToNext()) add(mapOf(
                "id" to c.getLong(0), "started" to c.getLong(1), "vehicle" to c.getString(2),
                "seconds" to c.getLong(3), "distance" to if(c.isNull(4)) null else c.getDouble(4),
                "peak" to if(c.isNull(5)) null else c.getDouble(5), "finished" to (c.getInt(6)==1),
                "count" to c.getInt(7)))
        }
    }

    fun events(id: Long) = db.rawQuery("SELECT time,kind FROM trip_events WHERE trip=? ORDER BY time,rowid",
        arrayOf(id.toString())).use { c ->
        buildList {
            while (c.moveToNext()) add(mapOf("time" to c.getLong(0), "kind" to c.getString(1)))
        }
    }
}
