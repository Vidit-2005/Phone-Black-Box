package `in`.phoneblackbox.phone_black_box

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.*
import android.content.pm.PackageManager
import android.database.sqlite.SQLiteDatabase
import android.telephony.SmsManager
import org.json.JSONArray
import org.json.JSONObject

class Circle(private val context: Context) {
    private val prefs = context.getSharedPreferences("relay", 0)
    val seconds get() = prefs.getInt("seconds", 20)
    val mode get() = prefs.getString("mode", "Car")!!
    val linked get() = JSONArray(prefs.getString("linked", "[]"))
    val phones get() = JSONArray(prefs.getString("phones", "[]"))
    val ready get() = phones.length() > 0 || linked.length() > 0

    fun snapshot() = mapOf("seconds" to seconds, "mode" to mode,
        "linked" to linked.toString(), "phones" to phones.toString())

    fun update(data: Map<*, *>) {
        val edit = prefs.edit()
        (data["seconds"] as? Int)?.let { require(it in 5..120); edit.putInt("seconds", it) }
        (data["mode"] as? String)?.let { edit.putString("mode", it) }
        (data["linked"] as? String)?.let { edit.putString("linked", JSONArray(it).toString()) }
        (data["phones"] as? String)?.let {
            val list = JSONArray(it)
            val numbers = mutableSetOf<String>()
            for (i in 0 until list.length()) {
                val item = list.getJSONObject(i)
                val number = item.getString("number")
                require(item.getString("name").isNotBlank() && number.matches(Regex("[+][1-9][0-9]{7,14}")))
                require(numbers.add(number)) { "This number is already in your circle." }
            }
            edit.putString("phones", list.toString())
        }
        edit.apply()
    }

    // Claim each real event once, even when the service and dashboard poll together.
    fun sendPending(db: SQLiteDatabase) {
        db.rawQuery("SELECT id,lat,lon,recipients,kind FROM incidents WHERE state IN ('queued','synced') AND kind IN ('crash','fall') AND recipients IS NOT NULL AND sms IS NULL",null).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0)
                val recipients = JSONArray(cursor.getString(3))
                val states = JSONObject()
                for (i in 0 until recipients.length()) states.put(recipients.getJSONObject(i).getString("number"),"sending")
                val changed = db.update("incidents", ContentValues().apply { put("sms",states.toString()) }, "id=? AND sms IS NULL", arrayOf(id))
                if (changed == 0) continue
                val location = if(cursor.isNull(1)) "" else " https://maps.google.com/?q=${cursor.getDouble(1)},${cursor.getDouble(2)}"
                val message = if (cursor.getString(4) == "fall")
                    "Relay: I may have fallen. Please check on me.$location"
                else "Relay: I may have been in a crash. Please check on me.$location"
                for (i in 0 until recipients.length()) {
                    val number = recipients.getJSONObject(i).getString("number")
                    try {
                        require(context.checkSelfPermission(Manifest.permission.SEND_SMS)==PackageManager.PERMISSION_GRANTED)
                        val sent = Intent(context, SmsResult::class.java).apply {
                            data = android.net.Uri.parse("relay://sms/$id/$i")
                            putExtra("id",id)
                            putExtra("number",number)
                        }
                        val callback = PendingIntent.getBroadcast(context,0,sent,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT)
                        @Suppress("DEPRECATION")
                        SmsManager.getDefault().sendTextMessage(number,null,message,callback,null)
                    } catch (_: Exception) {
                        updateSms(db,id,number,"failed")
                    }
                }
            }
        }
    }
}

private fun updateSms(db:SQLiteDatabase,id:String,number:String,status:String) {
    db.beginTransaction()
    try {
        db.rawQuery("SELECT sms FROM incidents WHERE id=?",arrayOf(id)).use {
            if (it.moveToFirst()) {
                val states = JSONObject(it.getString(0)).put(number,status)
                db.execSQL("UPDATE incidents SET sms=? WHERE id=?",arrayOf(states.toString(),id))
            }
        }
        db.setTransactionSuccessful()
    } finally { db.endTransaction() }
}

class SmsResult : BroadcastReceiver() {
    override fun onReceive(context:Context,intent:Intent) {
        val id = intent.getStringExtra("id") ?: return
        val number = intent.getStringExtra("number") ?: return
        val records = Records(context)
        try { updateSms(records.db,id,number,if(resultCode==Activity.RESULT_OK)"sent" else "failed") }
        finally { records.db.close() }
    }
}
