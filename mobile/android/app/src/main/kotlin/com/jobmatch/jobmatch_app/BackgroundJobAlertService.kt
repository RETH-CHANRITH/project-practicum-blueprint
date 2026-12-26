package com.jobmatch.jobmatch_app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import kotlin.math.roundToInt

/**
 * Native Android periodic [JobService] that checks `GET /api/v1/recommendations`
 * every 15 minutes even when the app is minimized or closed, posting native
 * Heads-Up notifications on channel `jobmatch_realtime_alerts` for unseen
 * high-match jobs (100% free, zero external SDKs required).
 */
class BackgroundJobAlertService : JobService() {

    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var cancelled = false

    override fun onStartJob(params: JobParameters?): Boolean {
        cancelled = false
        executor.execute {
            try {
                checkRecommendationsAndNotify(applicationContext)
            } catch (_: Throwable) {
                // Silent fail — JobScheduler will retry on the next 15-min cycle.
            } finally {
                if (params != null) {
                    jobFinished(params, false)
                }
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean {
        cancelled = true
        return false
    }

    override fun onDestroy() {
        cancelled = true
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun checkRecommendationsAndNotify(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val requestUserId = prefs.getInt(KEY_USER_ID, 0)
        val enabled = prefs.getBoolean(KEY_ENABLED, false)
        val token = prefs.getString(KEY_TOKEN, "")?.trim().orEmpty()
        if (requestUserId <= 0 || !enabled || token.isEmpty() || cancelled) return

        val baseUrl = (prefs.getString(KEY_API_BASE_URL, DEFAULT_API_BASE_URL) ?: DEFAULT_API_BASE_URL)
            .trimEnd('/')
        val isKhmer = prefs.getBoolean(KEY_IS_KHMER, false)
        val threshold = prefs.getInt(KEY_THRESHOLD, 68)

        val connection = (URL("$baseUrl/recommendations?limit=25").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 15_000
            readTimeout = 18_000
            setRequestProperty("Authorization", "Bearer $token")
            setRequestProperty("Accept", "application/json")
        }

        val responseText = try {
            val code = connection.responseCode
            if (code == HttpURLConnection.HTTP_UNAUTHORIZED || code == HttpURLConnection.HTTP_FORBIDDEN) {
                // Token expired/revoked on server — stop background polling immediately.
                clearConfig(context)
                return
            }
            if (code != HttpURLConnection.HTTP_OK) return
            BufferedReader(InputStreamReader(connection.inputStream)).use { it.readText() }
        } finally {
            connection.disconnect()
        }

        if (cancelled) return
        // Verify the user didn't sign out or switch accounts while the HTTP call was in flight.
        if (!prefs.getBoolean(KEY_ENABLED, false) || prefs.getInt(KEY_USER_ID, 0) != requestUserId) {
            return
        }

        val arr = JSONArray(responseText)
        val seenIds = loadIntSet(prefs, KEY_SEEN_IDS)
        val nativeNotified = loadIntSet(prefs, KEY_NATIVE_NOTIFIED_IDS)

        data class MatchItem(val jobId: Int, val title: String, val company: String, val score: Int)

        val unseenHigh = mutableListOf<MatchItem>()
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val job = item.optJSONObject("job") ?: continue
            val jobId = job.optInt("id", -1)
            if (jobId <= 0 || seenIds.contains(jobId)) continue

            val score = computeMatchScore(
                ranking = item.optDouble("ranking_score", 0.0),
                rawMatch = item.optDouble("match_score", 0.0),
                skillCov = item.optDouble("required_skill_coverage", 0.0),
                semantic = item.optDouble("semantic_similarity", 0.0),
            )
            if (score < threshold) continue

            val title = job.optString("title", "").trim()
            if (title.isEmpty()) continue
            val rawCompany = job.optString("company", "").trim()
            val company = if (rawCompany.isNotEmpty()) {
                rawCompany
            } else if (isKhmer) {
                "ក្រុមហ៊ុននៅកម្ពុជា"
            } else {
                "Cambodia Employer"
            }
            unseenHigh.add(MatchItem(jobId, title, company, score))
        }

        if (unseenHigh.isEmpty()) return

        unseenHigh.sortByDescending { it.score }
        val toAlert = unseenHigh.take(2)
        for (m in unseenHigh) seenIds.add(m.jobId)
        for (m in toAlert) nativeNotified.add(m.jobId)

        saveIntSet(prefs, KEY_SEEN_IDS, seenIds, maxCount = 300)
        saveIntSet(prefs, KEY_NATIVE_NOTIFIED_IDS, nativeNotified, maxCount = 100)

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(nm)

        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = launchIntent?.let {
            PendingIntent.getActivity(context, 4201, it, piFlags)
        }

        for (m in toAlert) {
            val title = if (isKhmer) {
                "ការងារសមស្របខ្ពស់ • ${m.score}%"
            } else {
                "${m.score}% Match • Strong Fit"
            }
            val body = if (isKhmer) {
                "${m.title} នៅ ${m.company} សមស្របខ្លាំងនឹងជំនាញរបស់អ្នក!"
            } else {
                "${m.title} at ${m.company} strongly fits your skills & profile."
            }

            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .apply {
                    if (pendingIntent != null) setContentIntent(pendingIntent)
                }
                .build()

            nm.notify(("jobmatch_bg_${m.jobId}".hashCode()) and 0x7FFFFFFF, notification)
        }
    }

    private fun ensureChannel(nm: NotificationManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = nm.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "JobMatch Alerts",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Real-time notifications for job applications and high-score AI matches."
                    enableVibration(true)
                }
                nm.createNotificationChannel(channel)
            }
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.jobmatch.app/background_alerts"
        private const val JOB_ID = 7401
        private const val CHANNEL_ID = "jobmatch_realtime_alerts"
        private const val PREFS_NAME = "jobmatch_bg_alerts"
        private const val DEFAULT_API_BASE_URL = "https://jobmatchcambodia.app/api/v1"

        private const val KEY_USER_ID = "user_id"
        private const val KEY_API_BASE_URL = "api_base_url"
        private const val KEY_TOKEN = "token"
        private const val KEY_ENABLED = "enabled"
        private const val KEY_IS_KHMER = "is_khmer"
        private const val KEY_THRESHOLD = "threshold"
        private const val KEY_SEEN_IDS = "seen_ids"
        private const val KEY_NATIVE_NOTIFIED_IDS = "native_notified_ids"

        fun syncConfig(context: Context, args: Map<String, Any?>) {
            val userId = (args["userId"] as? Number)?.toInt() ?: 0
            val token = (args["token"] as? String)?.trim().orEmpty()
            if (userId <= 0 || token.isEmpty()) {
                clearConfig(context)
                return
            }
            val apiBaseUrl = (args["apiBaseUrl"] as? String)?.trim().orEmpty()
                .ifEmpty { DEFAULT_API_BASE_URL }
            val enabled = args["enabled"] as? Boolean ?: true
            val isKhmer = args["isKhmer"] as? Boolean ?: false
            val threshold = (args["threshold"] as? Number)?.toInt() ?: 68
            val incomingSeen = (args["seenJobIds"] as? List<*>)
                ?.mapNotNull { (it as? Number)?.toInt() }
                ?: emptyList()

            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val prevUserId = prefs.getInt(KEY_USER_ID, 0)
            val mergedSeen = if (prevUserId != 0 && prevUserId != userId) {
                prefs.edit().remove(KEY_NATIVE_NOTIFIED_IDS).apply()
                mutableSetOf()
            } else {
                loadIntSet(prefs, KEY_SEEN_IDS)
            }
            mergedSeen.addAll(incomingSeen)

            prefs.edit()
                .putInt(KEY_USER_ID, userId)
                .putString(KEY_API_BASE_URL, apiBaseUrl)
                .putString(KEY_TOKEN, token)
                .putBoolean(KEY_ENABLED, enabled)
                .putBoolean(KEY_IS_KHMER, isKhmer)
                .putInt(KEY_THRESHOLD, threshold)
                .putString(KEY_SEEN_IDS, mergedSeen.sorted().takeLast(300).joinToString(","))
                .apply()

            if (enabled) {
                schedule(context)
            } else {
                cancel(context)
            }
        }

        fun clearConfig(context: Context) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().clear().apply()
            cancel(context)
        }

        fun consumeNotifiedJobIds(context: Context, userId: Int): List<Int> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val storedUserId = prefs.getInt(KEY_USER_ID, 0)
            if (userId <= 0 || storedUserId != userId) return emptyList()
            val ids = loadIntSet(prefs, KEY_NATIVE_NOTIFIED_IDS).sorted()
            if (ids.isNotEmpty()) {
                prefs.edit().remove(KEY_NATIVE_NOTIFIED_IDS).apply()
            }
            return ids
        }

        fun schedule(context: Context) {
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            // Do not reset an already-pending 15-min periodic countdown timer.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && scheduler.getPendingJob(JOB_ID) != null) {
                return
            }
            val component = ComponentName(context, BackgroundJobAlertService::class.java)
            val job = JobInfo.Builder(JOB_ID, component)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPeriodic(15 * 60 * 1000L)
                .setPersisted(true)
                .build()
            scheduler.schedule(job)
        }

        fun cancel(context: Context) {
            val scheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
            scheduler.cancel(JOB_ID)
        }

        private fun computeMatchScore(
            ranking: Double,
            rawMatch: Double,
            skillCov: Double,
            semantic: Double,
        ): Int {
            val value = when {
                !ranking.isNaN() && ranking > 0.0 ->
                    if (ranking <= 1.0) ranking * 100.0 else ranking
                !rawMatch.isNaN() && rawMatch > 0.0 ->
                    if (rawMatch <= 1.0) rawMatch * 100.0 else rawMatch
                else ->
                    ((skillCov.coerceIn(0.0, 1.0) * 0.7) + (semantic.coerceIn(0.0, 1.0) * 0.3)) * 100.0
            }
            return value.roundToInt().coerceIn(0, 100)
        }

        private fun loadIntSet(prefs: android.content.SharedPreferences, key: String): MutableSet<Int> {
            val raw = prefs.getString(key, "").orEmpty()
            if (raw.isBlank()) return mutableSetOf()
            return raw.split(",")
                .mapNotNull { it.trim().toIntOrNull() }
                .toMutableSet()
        }

        private fun saveIntSet(
            prefs: android.content.SharedPreferences,
            key: String,
            values: Set<Int>,
            maxCount: Int,
        ) {
            prefs.edit()
                .putString(key, values.sorted().takeLast(maxCount).joinToString(","))
                .apply()
        }
    }
}
