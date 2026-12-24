package `in`.phoneblackbox.phone_black_box

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var records: Records

    private val alertAction = "in.phoneblackbox.phone_black_box.OPEN_ALERTS"
    private var openAlerts = false

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == alertAction) openAlerts = true
    }

    private fun showContactNotification(zoneExit: Boolean) {
        val manager = getSystemService(android.app.NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        val open = android.app.PendingIntent.getActivity(
            this, 19, Intent(this, MainActivity::class.java).setAction(alertAction),
            android.app.PendingIntent.FLAG_IMMUTABLE
        )
        // Group a burst of previously queued events into a single inbox reminder.
        manager.notify("linked-inbox", 19, android.app.Notification.Builder(this, "shared_events")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("Phone Black Box")
            .setContentText(if (zoneExit) "A linked contact left their safe zone." else "A linked contact shared an event. Open Inbox for details.")
            .setAutoCancel(true)
            .setContentIntent(open)
            .build())
    }

    private var permissionResult: MethodChannel.Result? = null

    private fun missingSensors(): List<String> {
        val manager = getSystemService(android.hardware.SensorManager::class.java)
        val location = getSystemService(android.location.LocationManager::class.java)
        return buildList {
            if (manager.getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER) == null) add("Accelerometer")
            if (manager.getDefaultSensor(android.hardware.Sensor.TYPE_GYROSCOPE) == null) add("Gyroscope")
            if (!location.isProviderEnabled(android.location.LocationManager.GPS_PROVIDER)) add("GPS")
        }
    }

    private fun startMonitor(result: MethodChannel.Result) {
        val missing = missingSensors()
        if (missing.isNotEmpty()) {
            result.error("sensors", "Unavailable: ${missing.joinToString()}", null)
            return
        }
        if (!getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()) {
            result.error("permission", "Allow notifications for ride monitoring.", null)
            return
        }
        require(records.history().none { it["state"] == "confirming" }) { "Finish your safety check first." }
        require(Circle(this).ready) { "Add an emergency contact before starting a drive." }
        startForegroundService(Intent(this, Monitor::class.java))
        result.success(null)
    }

    private fun beginFallCheck(result: MethodChannel.Result) {
        val circle = Circle(this)
        if (!circle.ready || Monitor.active || records.history().any { it["state"] == "confirming" }) {
            result.error("check", "End your drive or current check and make sure your circle has a contact.", null)
            return
        }
        val now = android.os.SystemClock.elapsedRealtimeNanos()
        val permitted = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        val location = if (permitted) {
            val manager = getSystemService(android.location.LocationManager::class.java)
            manager.getProviders(true).mapNotNull { provider ->
                runCatching { manager.getLastKnownLocation(provider) }.getOrNull()
            }.filter { now - it.elapsedRealtimeNanos in 0L..60_000_000_000L }
                .maxByOrNull { it.elapsedRealtimeNanos }
        } else null
        val id = java.util.UUID.randomUUID().toString()
        records.beginCheck("fall", id, System.currentTimeMillis(), location, circle.seconds)
        IncidentSync.scheduleCheck(this, circle.seconds)
        result.success(id)
        // Starting the timer takes priority over waiting for a fresh GPS fix.
        if (permitted) {
            try {
                com.google.android.gms.location.LocationServices.getFusedLocationProviderClient(this)
                    .getCurrentLocation(com.google.android.gms.location.Priority.PRIORITY_HIGH_ACCURACY, null)
                    .addOnSuccessListener { fix ->
                        if (fix != null && records.db.isOpen &&
                            android.os.SystemClock.elapsedRealtimeNanos() - fix.elapsedRealtimeNanos in 0L..60_000_000_000L) {
                            records.db.execSQL(
                                "UPDATE incidents SET lat=?,lon=? WHERE id=? AND state='confirming' AND time+seconds*1000>?",
                                arrayOf<Any>(fix.latitude, fix.longitude, id, System.currentTimeMillis()),
                            )
                        }
                    }
            } catch (_: SecurityException) {
                // Location permission may be revoked during the check.
            }
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        openAlerts = intent.action == alertAction
        getSystemService(android.app.NotificationManager::class.java).createNotificationChannel(
            android.app.NotificationChannel(
                "shared_events", "Linked account alerts",
                android.app.NotificationManager.IMPORTANCE_HIGH
            )
        )
        records = Records(this)
        IncidentSync.schedule(this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "blackbox").setMethodCallHandler {
            call,
            result ->
            try {
                when (call.method) {
                    "foregroundAlert" -> {
                        showContactNotification(call.arguments == true)
                        result.success(null)
                    }
                    "shareInvite" -> {
                        val share=Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,
                            "Please be my emergency contact on Phone Black Box. Sign in, choose “I received an invitation”, and enter this code within 10 minutes: "+(call.arguments as String))
                        startActivity(Intent.createChooser(share,"Share emergency contact invitation"))
                        result.success(null)
                    }
                    "liveShare" -> {
                        val service = Intent(this, LiveShare::class.java)
                        val device = call.argument<String>("device")
                        if (device == null) {
                            stopService(service)
                        } else {
                            require(checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                                "Enable precise location in Android settings first."
                            }
                            require(getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled()) {
                                "Enable notifications in Android settings to see the Stop sharing control."
                            }
                            startForegroundService(service.putExtra("device", device).putExtra("name", call.argument<String>("name")))
                        }
                        result.success(null)
                    }
                    "locationSettings" -> {
                        startActivity(Intent(android.provider.Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                        result.success(null)
                    }
                    "settings" -> {
                        startActivity(
                            Intent(
                                android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                android.net.Uri.parse("package:" + packageName),
                            )
                        )
                        result.success(null)
                    }
                    "preferences" -> result.success(Circle(this).snapshot())
                    "savePreferences" -> {
                        Circle(this).update(call.arguments as Map<*, *>)
                        result.success(null)
                    }
                    "dial" -> {
                        startActivity(Intent(Intent.ACTION_DIAL, android.net.Uri.fromParts("tel",call.arguments as String,null)))
                        result.success(null)
                    }
                    "map" -> {
                        val lat=call.argument<Double>("lat")!!
                        val lon=call.argument<Double>("lon")!!
                        startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://maps.google.com/?q=$lat,$lon")))
                        result.success(null)
                    }
                    "zone" -> result.success(Zone(this).definition())
                    "searchPlaces" -> {
                        val query = (call.arguments as String).trim()
                        val context = applicationContext
                        Thread {
                            try {
                                check(android.location.Geocoder.isPresent())
                                @Suppress("DEPRECATION")
                                val matches = android.location.Geocoder(context)
                                    .getFromLocationName(query, 5).orEmpty()
                                    .filter { it.hasLatitude() && it.hasLongitude() }
                                    .map { address ->
                                        mapOf("label" to (address.getAddressLine(0) ?: address.featureName ?: query),
                                            "lat" to address.latitude, "lon" to address.longitude)
                                    }
                                runOnUiThread { result.success(matches) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("search", "Place search unavailable", null) }
                            }
                        }.start()
                    }
                    "currentLocation" -> {
                        require(checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED) { "Enable precise location in Android settings first." }
                        com.google.android.gms.location.LocationServices.getFusedLocationProviderClient(this)
                            .getCurrentLocation(
                                com.google.android.gms.location.CurrentLocationRequest.Builder()
                                    .setPriority(com.google.android.gms.location.Priority.PRIORITY_HIGH_ACCURACY)
                                    .setMaxUpdateAgeMillis(3000L)
                                    .setDurationMillis(12000L)
                                    .build(),
                                null,
                            )
                            .addOnSuccessListener { loc ->
                                if (loc==null) result.error("gps","Unable to get a location. Check that GPS is enabled.",null)
                                else result.success(mapOf("lat" to loc.latitude, "lon" to loc.longitude,
                                    "time" to loc.time, "accuracy" to loc.accuracy.toDouble()))
                            }.addOnFailureListener { result.error("gps",it.localizedMessage,null) }
                    }
                    "zoneName" -> result.success(Zone(this).name())
                    "zoneAdd" -> Zone(this).add(call.arguments as Map<*, *>, result)
                    "zoneRemove" -> Zone(this).remove(result)
                    "connection" -> result.success(Connection(this).token())
                    "setupStage" -> result.success(getSharedPreferences("onboarding",0).getInt("stage",0))
                    "saveSetupStage" -> {getSharedPreferences("onboarding",0).edit().putInt("stage",call.arguments as Int).apply();result.success(null)}
                    "pair" -> {
                        Connection(this)
                            .save(call.argument<String>("token")!!, call.argument<String>("base")!!)
                        IncidentSync.schedule(this)
                        result.success(null)
                    }
                    "startFall" -> {
                        if (permissionResult != null) {
                            result.error("busy", "Permission request is open", null)
                        } else if (Circle(this).phones.length() > 0 &&
                            checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
                            permissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.SEND_SMS), 43)
                        } else beginFallCheck(result)
                    }
                    "start" -> {
                        val circle = Circle(this)
                        require(circle.ready) { "Add an emergency contact before starting a drive." }
                        val permissions =
                            mutableListOf(
                                Manifest.permission.ACCESS_FINE_LOCATION,
                                Manifest.permission.ACCESS_COARSE_LOCATION,
                            )
                        if (circle.phones.length()>0) permissions.add(Manifest.permission.SEND_SMS)
                        if (Build.VERSION.SDK_INT >= 33)
                            permissions.add(Manifest.permission.POST_NOTIFICATIONS)
                        if (
                            permissions.any {
                                checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
                            }
                        ) {
                            if (permissionResult != null)
                                result.error("busy", "Permission request is open", null)
                            else {
                                permissionResult = result
                                requestPermissions(permissions.toTypedArray(), 41)
                            }
                        } else {
                            startMonitor(result)
                        }
                    }
                    "stop" -> {
                        stopService(Intent(this, Monitor::class.java))
                        result.success(null)
                    }
                    "tripHistory" -> result.success(TripLog(records.db).trips())
                    "tripEvents" -> result.success(TripLog(records.db).events((call.arguments as Number).toLong()))
                    "status" -> {
                        val missing = missingSensors()
                        val drive = Monitor.events.takeIf { Monitor.active }
                        result.success(
                            mapOf(
                                "openAlerts" to openAlerts.also { openAlerts = false },
                                "liveRecipient" to LiveShare.recipient,
                                "liveStatus" to LiveShare.currentStatus(),
                                "liveFix" to LiveShare.lastFix,
                                "active" to Monitor.active,
                                "driveClass" to drive?.liveLabel(android.os.SystemClock.elapsedRealtime()),
                                "recentEvents" to drive?.recent,
                                "vehicle" to Monitor.vehicle,
                                "preciseLocation" to (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
                                    PackageManager.PERMISSION_GRANTED),
                                "speed" to Monitor.speedKmh,
                                "distance" to Monitor.distanceM,
                                "acceleration" to Monitor.accelG,
                                "gyro" to Monitor.gyroDps,
                                "sensors" to 3 - missing.size,
                                "missingSensors" to missing.joinToString(),
                                "tripSeconds" to if(Monitor.active) (android.os.SystemClock.elapsedRealtime()-Monitor.startedAt)/1000 else 0L,
                                "status" to Monitor.status,
                                "history" to records.history(),
                            )
                        )
                    }
                    "cancel" -> {
                        records.expire()
                        val id = call.arguments as String
                        val changed = records.db.update("incidents", android.content.ContentValues().apply {
                            put("state", "cancelled")
                        }, "id=? AND state='confirming'", arrayOf(id))
                        if (changed == 0) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        IncidentSync.schedule(this)
                        records.db.execSQL(
                            "DELETE FROM incident_windows WHERE id IN (SELECT id FROM incidents WHERE id=? AND state='cancelled')",
                            arrayOf(id),
                        )
                        getSystemService(android.app.NotificationManager::class.java).cancel(2)
                        result.success(true)
                    }
                    "incidentVote" -> {
                        val id = requireNotNull(call.argument<String>("id"))
                        val vote = requireNotNull(call.argument<String>("vote"))
                        val labels = org.json.JSONObject(assets.open("classes.json").bufferedReader().use { it.readText() })
                        require(labels.keys().asSequence().any { labels.getString(it) == vote }) { "Invalid class" }
                        val changed = records.db.update("incidents", android.content.ContentValues().apply {
                            put("vote", vote)
                            put("historySynced", 0)
                        }, "id=? AND state='cancelled' AND kind IN ('crash','fall') AND vote IS NULL", arrayOf(id))
                        require(changed == 1) { "This check is unavailable or already has feedback." }
                        IncidentSync.schedule(this)
                        result.success(null)
                    }
                    "sendNow" -> {
                        records.db.execSQL("UPDATE incidents SET state=CASE WHEN kind IN ('demo','demo_fall') THEN 'demo_complete' ELSE 'queued' END WHERE id=? AND state='confirming'",arrayOf(call.arguments as String))
                        records.expire()
                        IncidentSync.schedule(this)
                        getSystemService(android.app.NotificationManager::class.java).cancel(2)
                        result.success(null)
                    }
                    "preview" -> {
                        records.db.execSQL(
                            "INSERT INTO incidents(id,time,state,kind,seconds) VALUES(?,?,'confirming',?,?)",
                            arrayOf<Any>(
                                java.util.UUID.randomUUID().toString(),
                                System.currentTimeMillis(),
                                if (call.arguments == "fall") "demo_fall" else "demo",
                                Circle(this).seconds,
                            ),
                        )
                        result.success(null)
                    }
                    "export" -> {
                        if (exportId != null) result.error("busy", "Export already open", null)
                        else {
                            exportId = call.arguments as String
                            val save =
                                Intent(Intent.ACTION_CREATE_DOCUMENT)
                                    .setType("text/csv")
                                    .putExtra(Intent.EXTRA_TITLE, "incident-" + exportId + ".csv")
                                    .addCategory(Intent.CATEGORY_OPENABLE)
                            startActivityForResult(save, 57)
                            result.success(null)
                        }
                    }
                    "replay" ->
                        Classifier(this).use { model ->
                            val row = model.replay.getJSONObject(call.arguments as String)
                            val features = row.getJSONArray("features")
                            result.success(
                                mapOf(
                                    "id" to row.getString("id"),
                                    "prediction" to
                                        model.classify(
                                            (0 until features.length()).map {
                                                features.getDouble(it)
                                            }
                                        ),
                                )
                            )
                        }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("blackbox", e.localizedMessage, null)
            }
        }
    }

    private var exportId: String? = null

    override fun onActivityResult(code: Int, status: Int, data: Intent?) {
        super.onActivityResult(code, status, data)
        if (code != 57) return
        val id = exportId ?: return
        exportId = null
        val uri = data?.data ?: return
        if (status != RESULT_OK) return
        Thread {
                val local = Records(applicationContext)
                try {
                    contentResolver.openOutputStream(uri)?.bufferedWriter()?.use { out ->
                        out.appendLine(
                            "window_end_epoch_ms,sample_index,ax_mps2,ay_mps2,az_mps2,gx_deg_s,gy_deg_s,gz_deg_s"
                        )
                        local.db
                            .rawQuery(
                                "SELECT time,samples FROM incident_windows WHERE id=? ORDER BY time",
                                arrayOf(id),
                            )
                            .use { cursor ->
                                while (cursor.moveToNext()) {
                                    val time = cursor.getLong(0)
                                    val buffer = java.nio.ByteBuffer.wrap(cursor.getBlob(1))
                                    repeat(100) { index ->
                                        out.appendLine(
                                            "$time,$index," +
                                                (0 until 6).joinToString(",") {
                                                    buffer.float.toString()
                                                }
                                        )
                                    }
                                }
                            }
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        android.widget.Toast.makeText(
                                this,
                                "CSV export failed",
                                android.widget.Toast.LENGTH_LONG,
                            )
                            .show()
                    }
                } finally {
                    local.db.close()
                }
            }
            .start()
    }

    override fun onDestroy() {
        if (::records.isInitialized) records.db.close()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(code: Int, p: Array<String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, p, grants)
        if (code == 43) {
            val result = permissionResult ?: return
            permissionResult = null
            if (grants.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
                result.error("permission", "Allow SMS to start a fall check for phone contacts.", null)
            } else {
                try { beginFallCheck(result) }
                catch (e: Exception) { result.error("check", e.localizedMessage, null) }
            }
        }
        if (code == 41) {
            val result = permissionResult
            permissionResult = null
            if (result != null && grants.isNotEmpty() && grants.all { it == PackageManager.PERMISSION_GRANTED }) {
                try {
                    startMonitor(result)
                } catch (e: Exception) {
                    result.error("start", e.localizedMessage, null)
                }
            } else
                result?.error(
                    "permission",
                    "Allow precise location, notifications and any requested SMS permission to start driving.",
                    null,
                )
        }
    }
}
