package `in`.phoneblackbox.phone_black_box

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.os.Build
import com.google.android.gms.location.*
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import org.json.JSONObject

class ZoneReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        val kind =
            when (event.geofenceTransition) {
                Geofence.GEOFENCE_TRANSITION_ENTER -> "zone_entry"
                Geofence.GEOFENCE_TRANSITION_EXIT -> "zone_exit"
                else -> return
            }
        val prefs = c.getSharedPreferences("zone", 0)
        val zone = JSONObject(prefs.getString("definition", "{}")!!)
        if (
            event.triggeringGeofences?.none { it.requestId == zone.optString("id") } != false ||
                prefs.getString("last", "") == kind
        )
            return
        val loc = event.triggeringLocation
        val linked = Circle(c).linked
        val shared = shareZoneEvent(kind, zone.optBoolean("share"), zone.optBoolean("notifyExit"), linked.length())
        val state = if (shared) "queued" else "local"
        val records = Records(c)
        try {
            records.db.execSQL(
                "INSERT INTO incidents(id,time,state,lat,lon,kind,zone,linked) VALUES(?,?,?,?,?,?,?,?)",
                arrayOf<Any?>(
                    UUID.randomUUID().toString(),
                    System.currentTimeMillis(),
                    state,
                    loc?.latitude,
                    loc?.longitude,
                    kind,
                    zone.toString(),
                    if (shared) linked.toString() else null,
                ),
            )
            prefs.edit().putString("last", kind).apply()
            IncidentSync.schedule(c)
            if (kind == "zone_exit") {
                val nm = c.getSystemService(NotificationManager::class.java)
                nm.createNotificationChannel(NotificationChannel("zones","Zone reminders",NotificationManager.IMPORTANCE_DEFAULT))
                val open = PendingIntent.getActivity(c,8,Intent(c,MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                nm.notify(8, Notification.Builder(c,"zones").setSmallIcon(android.R.drawable.ic_dialog_map)
                    .setContentTitle("Outside your zone").setContentText(zone.optString("name"))
                    .setContentIntent(open).setAutoCancel(true).build())
            }
        } finally {
            records.db.close()
        }
    }
}

class Zone(private val a: MainActivity) {
    private val prefs = a.getSharedPreferences("zone", 0)
    private val client = LocationServices.getGeofencingClient(a)
    private val intent =
        PendingIntent.getBroadcast(
            a,
            7,
            Intent(a, ZoneReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0,
        )

    fun definition() = prefs.getString("definition",null)
    fun name() = JSONObject(prefs.getString("definition", "{}")!!).optString("name")

    fun remove(result: MethodChannel.Result) {
        client
            .removeGeofences(intent)
            .addOnSuccessListener {
                prefs.edit().clear().apply()
                result.success(null)
            }
            .addOnFailureListener { result.error("zone", it.localizedMessage, null) }
    }

    fun add(data: Map<*, *>, result: MethodChannel.Result) {
        if (
            a.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) !=
                PackageManager.PERMISSION_GRANTED ||
                (Build.VERSION.SDK_INT >= 29 &&
                    a.checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) !=
                        PackageManager.PERMISSION_GRANTED)
        ) {
            result.error(
                "permission",
                "Enable precise location and Allow all the time in Android app settings to use a zone.",
                null,
            )
            return
        }
        val name = data["name"] as String
        val lat = (data["lat"] as Number).toDouble()
        val lon = (data["lon"] as Number).toDouble()
        val radius = (data["radius"] as Number).toFloat()
        require(
            name.isNotBlank() &&
                lat in -90.0..90.0 &&
                lon in -180.0..180.0 &&
                radius in 100f..100000f
        )
        val fence =
            Geofence.Builder()
                .setRequestId("home-zone")
                .setCircularRegion(lat, lon, radius)
                .setExpirationDuration(Geofence.NEVER_EXPIRE)
                .setTransitionTypes(
                    Geofence.GEOFENCE_TRANSITION_ENTER or Geofence.GEOFENCE_TRANSITION_EXIT
                )
                .build()
        client
            .addGeofences(
                GeofencingRequest.Builder().setInitialTrigger(0).addGeofence(fence).build(),
                intent,
            )
            .addOnSuccessListener {
                prefs
                    .edit()
                    .putString(
                        "definition",
                        JSONObject().put("name", name).put("id", "home-zone")
                            .put("lat",lat).put("lon",lon).put("radius",radius.toDouble())
                            .put("share",data["share"] == true)
                            .put("notifyExit",data["notifyExit"] == true).toString(),
                    )
                    .remove("last")
                    .apply()
                result.success(null)
            }
            .addOnFailureListener { result.error("zone", it.localizedMessage, null) }
    }
}
