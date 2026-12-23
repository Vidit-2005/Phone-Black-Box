package `in`.phoneblackbox.phone_black_box

import android.app.job.*
import android.content.*
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject
import org.json.JSONArray

class IncidentSync : JobService() {
    companion object {
        // A phone-only alert can expire without a data connection.
        fun scheduleCheck(c: Context, seconds: Int) {
            val delay = seconds * 1000L + 100
            val job = JobInfo.Builder(74, ComponentName(c, IncidentSync::class.java))
                .setMinimumLatency(delay)
                .setOverrideDeadline(delay + 1000)
                .build()
            c.getSystemService(JobScheduler::class.java).schedule(job)
        }

        fun schedule(c: Context) {
            val store = Connection(c)
            if (store.base.isEmpty()) return
            val job =
                JobInfo.Builder(73, ComponentName(c, IncidentSync::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setBackoffCriteria(10000L, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                    .build()
            c.getSystemService(JobScheduler::class.java).schedule(job)
        }
    }

    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
                val records = Records(this)
                var retry = false
                try {
                    if (params.jobId == 74) {
                        records.expire()
                        schedule(this)
                        return@Thread
                    }
                    val prefs = Connection(this)
                    val endpoint = prefs.base
                    val events = records.history()
                    retry = events.any { it["state"] == "confirming" }
                    // Emergency deliveries take priority over private history uploads.
                    val alerts = events.filter { it["state"] == "queued" }
                    val history = events.filter { needsHistorySync(it) }
                    for (event in alerts + history) {
                        val privateEntry = event["state"] != "queued"
                        val path = if (privateEntry) "/v1/incidents/history" else "/v1/incidents"
                        val req =
                            URL(endpoint.trimEnd('/') + path).openConnection()
                                as HttpURLConnection
                        try {
                            req.instanceFollowRedirects = false
                            req.connectTimeout = 5000
                            req.readTimeout = 5000
                            req.requestMethod = "POST"
                            req.doOutput = true
                            req.setRequestProperty("Authorization", "Bearer " + prefs.token())
                            req.setRequestProperty("Content-Type", "application/json")
                            req.outputStream.use {
                                if (privateEntry) {
                                    val payload = JSONObject(historyPayload(event))
                                    it.write(payload.toString().toByteArray())
                                    return@use
                                }
                                // Apply the sharing choice saved with this event, even on offline retries.
                                val shareZone = (event["zone"] as? String)?.let {
                                    JSONObject(it).optBoolean("share")
                                } == true
                                val payload = JSONObject(alertPayload(event, shareZone))
                                (event["linked"] as? String)?.let { saved ->
                                    val linked = JSONArray(saved)
                                    val targets = JSONArray()
                                    for (i in 0 until linked.length()) {
                                        targets.put(linked.getJSONObject(i).getString("device"))
                                    }
                                    payload.put("targets", targets)
                                }
                                it.write(payload.toString().toByteArray())
                            }
                            if (req.responseCode in 200..201) {
                                val response = JSONObject(req.inputStream.bufferedReader().use { it.readText() })
                                if (privateEntry) {
                                    // A vote can arrive while the cancellation upload is in flight.
                                    val changed = records.db.update("incidents", ContentValues().apply {
                                        put("historySynced", 1)
                                    }, "id=? AND state=? AND COALESCE(vote,'')=?",
                                        arrayOf(event["id"] as String, event["state"] as String, event["vote"] as? String ?: ""))
                                    if (changed == 0) retry = true
                                    continue
                                }
                                val targets = response.optJSONArray("targets")
                                val linked = (event["linked"] as? String)?.let { JSONArray(it) }
                                if (targets != null && linked != null) {
                                    val accepted = (0 until targets.length()).map { targets.getString(it) }.toSet()
                                    for (i in 0 until linked.length()) {
                                        val person = linked.getJSONObject(i)
                                        person.put("shared", person.getString("device") in accepted)
                                    }
                                }
                                records.db.execSQL(
                                    "UPDATE incidents SET state='synced',linked=? WHERE id=? AND state='queued'",
                                    arrayOf<Any?>(linked?.toString(), event["id"]),
                                )
                            } else retry = true
                        } catch (_: Exception) {
                            retry = true
                        } finally {
                            req.disconnect()
                        }
                    }
                } catch (e: Exception) {
                    retry = true
                } finally {
                    records.db.close()
                    jobFinished(params, retry)
                }
            }
            .start()
        return true
    }

    override fun onStopJob(params: JobParameters) = true
}
