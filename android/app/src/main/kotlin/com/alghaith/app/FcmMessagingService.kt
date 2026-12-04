package com.alghaith.app

import android.content.Context
import android.content.SharedPreferences
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

/**
 * خدمة FCM الأصلية — تلتقط تبديل التوكن حتى لو التطبيق مقفول/مقتول من النظام.
 *
 * المشكلة التي تحلّها: Flutter لا يعمل معالج onTokenRefresh عندما يكون التطبيق ميتاً،
 * فتبقى التوكنات القديمة عند الخادم وترفض FCM إرسالها. هنا نعيد تسجيل التوكن الجديد
 * مباشرة من كود أندرويد باستخدام توكن الجلسة المخزّن (SharedPreferences).
 */
class FcmMessagingService : FlutterFirebaseMessagingService() {

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val eventKey = data["eventKey"] ?: ""
        val audience = data["audience"] ?: ""
        // الإشعار العادي ورسالة البيانات المرافقة قد يصلان معاً — شاشة واحدة للطلب.
        if (eventKey == "taxi:pool_new" && audience == "driver" &&
            claimTaxiAlert(data["requestId"] ?: data["orderId"] ?: "")
        ) {
            try {
                val intent = android.content.Intent(
                    this,
                    TaxiIncomingRequestActivity::class.java
                ).apply {
                    addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                    for ((key, value) in data) {
                        putExtra(key, value)
                    }
                }
                startActivity(intent)
            } catch (error: Exception) {
                android.util.Log.w(TAG, "taxi alert activity failed: ${error.message}")
            }
        }
        super.onMessageReceived(message)
    }

    override fun onNewToken(token: String) {
        // يمرّر التوكن لمعالج Flutter (onTokenRefresh) كما كان.
        super.onNewToken(token)

        val prefs = getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_PENDING_TOKEN, token).apply()

        val sessionToken = prefs.getString(KEY_SESSION_TOKEN, null) ?: ""
        if (sessionToken.isEmpty()) return
        registerTokenToBackend(token, sessionToken, prefs)
    }

    private fun registerTokenToBackend(
        token: String,
        sessionToken: String,
        prefs: SharedPreferences,
    ) {
        Thread {
            var lastError = ""
            for (attempt in 1..3) {
                var connection: HttpURLConnection? = null
                try {
                    connection = URL("$BACKEND_BASE_URL/db/device-token")
                        .openConnection() as HttpURLConnection
                    connection.requestMethod = "PUT"
                    connection.doOutput = true
                    connection.connectTimeout = 10_000
                    connection.readTimeout = 10_000
                    connection.setRequestProperty("Content-Type", "application/json")
                    connection.setRequestProperty("Accept", "application/json")
                    connection.setRequestProperty("Authorization", "Bearer $sessionToken")
                    val body = JSONObject()
                        .put("token", token)
                        .put("platform", "android")
                        .toString()
                    connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                    val code = connection.responseCode
                    if (code in 200..299) {
                        prefs.edit().remove(KEY_PENDING_TOKEN).apply()
                        return@Thread
                    }
                    // اقرأ رسالة الخطأ لتسجيلها (للتحقق لاحقاً).
                    val reader = BufferedReader(InputStreamReader(connection.errorStream))
                    lastError = reader.use { it.readText() }
                    android.util.Log.w(TAG, "register token failed: code=$code body=$lastError")
                } catch (error: Exception) {
                    lastError = error.message ?: "unknown"
                    android.util.Log.w(TAG, "register token error: ${error.message}")
                } finally {
                    connection?.disconnect()
                }
                if (attempt < 3) {
                    try {
                        Thread.sleep(1_000L * attempt)
                    } catch (_: InterruptedException) {
                        return@Thread
                    }
                }
            }
            // بعد الفشل المتكرر يبقى التوكن في pending — سيُعاد تسجيله
            // عند فتح التطبيق عبر Flutter (ensureUserBinding).
            android.util.Log.w(TAG, "register token gave up after 3 attempts: $lastError")
        }.start()
    }

    companion object {
        private const val TAG = "AlGhaithFcm"
        private const val TAXI_ALERT_DEDUP_MS = 20_000L
        private val recentTaxiAlerts = HashMap<String, Long>()

        @Synchronized
        private fun claimTaxiAlert(requestId: String): Boolean {
            if (requestId.isEmpty()) return true
            val now = System.currentTimeMillis()
            recentTaxiAlerts.entries.removeAll { now - it.value > TAXI_ALERT_DEDUP_MS }
            if (recentTaxiAlerts.containsKey(requestId)) return false
            recentTaxiAlerts[requestId] = now
            return true
        }

        // نفس ملف SharedPreferences الذي يستخدمه plugin shared_preferences في Flutter.
        private const val PREFS_FILE = "FlutterSharedPreferences"
        private const val KEY_SESSION_TOKEN = "flutter.auth_session_token"
        private const val KEY_PENDING_TOKEN = "flutter.pending_fcm_token"

        // نفس رابط الـ Backend المستخدم في AppConfig (Cloudflare Worker → Railway).
        private const val BACKEND_BASE_URL =
            "https://lively-wind-9d98.alghaithapp.workers.dev/railway"
    }
}
