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

// Keep the original keys and registered request ID for existing installations.
private fun definitionKey(id: String) = if (id == "home-zone") "definition" else "definition:$id"
private fun lastKey(id: String) = if (id == "home-zone") "last" else "last:$id"

internal fun savedZones(prefs: SharedPreferences): List<JSONObject> =
    prefs.all.entries.filter { it.key == "definition" || it.key.startsWith("definition:") }
        .map { JSONObject(it.value as String) }
        .sortedBy { it.getString("name").lowercase() }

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
        for (id in event.triggeringGeofences.orEmpty().map { it.requestId }.distinct()) {
            val definition = prefs.getString(definitionKey(id), null) ?: continue
            if (prefs.getString(lastKey(id), "") == kind) continue
            record(c, event, kind, JSONObject(definition), prefs, id)
        }
    }

    private fun record(c: Context, event: GeofencingEvent, kind: String,
                       zone: JSONObject, prefs: SharedPreferences, id: String) {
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
            prefs.edit().putString(lastKey(id), kind).apply()
            IncidentSync.schedule(c)
            if (kind == "zone_exit") {
                val nm = c.getSystemService(NotificationManager::class.java)
                nm.createNotificationChannel(NotificationChannel("zones","Zone reminders",NotificationManager.IMPORTANCE_DEFAULT))
                val open = PendingIntent.getActivity(c,8,Intent(c,MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
                nm.notify(id, 8, Notification.Builder(c,"zones").setSmallIcon(android.R.drawable.ic_dialog_map)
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

    fun definitions() = org.json.JSONArray(savedZones(prefs)).toString()

    fun remove(id: String, result: MethodChannel.Result) {
        require(prefs.contains(definitionKey(id))) { "Safe zone no longer exists." }
        client.removeGeofences(listOf(id))
            .addOnSuccessListener {
                prefs.edit().remove(definitionKey(id)).remove(lastKey(id)).apply()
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
        val existing = data["id"] as? String
        require(existing == null || prefs.contains(definitionKey(existing))) { "Safe zone no longer exists." }
        val id = existing ?: UUID.randomUUID().toString()
        val fence =
            Geofence.Builder()
                .setRequestId(id)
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
                        definitionKey(id),
                        JSONObject().put("name", name).put("id", id)
                            .put("lat",lat).put("lon",lon).put("radius",radius.toDouble())
                            .put("share",data["share"] == true)
                            .put("notifyExit",data["notifyExit"] == true).toString(),
                    )
                    .remove(lastKey(id))
                    .apply()
                result.success(id)
            }
            .addOnFailureListener { result.error("zone", it.localizedMessage, null) }
    }
}
