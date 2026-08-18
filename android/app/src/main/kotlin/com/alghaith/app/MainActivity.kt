package com.alghaith.app

import android.content.Intent
import android.media.MediaRecorder
import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {
    private var recorder: MediaRecorder? = null
    private var outputPath: String? = null
    private var pendingTaxiAlert: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
        captureTaxiIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureTaxiIntent(intent)
        deliverPendingTaxiAlert()
    }

    private fun captureTaxiIntent(intent: Intent?) {
        if (intent?.action != TaxiIncomingRequestActivity.ACTION_TAXI_INCOMING) return
        val extras = intent.extras ?: return
        val map = linkedMapOf<String, String>()
        for (key in extras.keySet()) {
            val value = extras.get(key)?.toString() ?: continue
            map[key] = value
        }
        if (map.isNotEmpty()) {
            pendingTaxiAlert = map
        }
    }

    private fun deliverPendingTaxiAlert() {
        val payload = pendingTaxiAlert ?: return
        val engine = flutterEngine ?: return
        MethodChannel(
            engine.dartExecutor.binaryMessenger,
            TAXI_ALERT_CHANNEL
        ).invokeMethod("onTaxiIncomingAlert", JSONObject(payload as Map<*, *>).toString())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TAXI_ALERT_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "consumePendingTaxiAlert" -> {
                    val payload = pendingTaxiAlert
                    pendingTaxiAlert = null
                    if (payload == null) {
                        result.success(null)
                    } else {
                        result.success(JSONObject(payload as Map<*, *>).toString())
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Flutter جاهز — سلّم أي تنبيه معلّق.
        deliverPendingTaxiAlert()

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.alghaith.audio_recorder"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> startRecording(result)
                "stop" -> stopRecording(result)
                "cancel" -> cancelRecording(result)
                else -> result.notImplemented()
            }
        }

        // إعفاء تحسين البطارية: يبقي الخدمة الأمامية (تتبع الموقع) حية بعد الخروج.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.alghaith.battery_optimization"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestExemption" -> {
                    requestBatteryExemption()
                    result.success(true)
                }
                "isExempt" -> {
                    result.success(isIgnoringBatteryOptimizations())
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = applicationContext.getSystemService(android.content.Context.POWER_SERVICE)
                as android.os.PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun requestBatteryExemption() {
        try {
            val pm = applicationContext.getSystemService(android.content.Context.POWER_SERVICE)
                    as android.os.PowerManager
            if (pm.isIgnoringBatteryOptimizations(packageName)) return
            val intent = android.content.Intent(
                android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                android.net.Uri.parse("package:$packageName")
            )
            startActivity(intent)
        } catch (_: Exception) {}
    }

    private fun startRecording(result: MethodChannel.Result) {
        try {
            val dir = File(cacheDir, "audio")
            if (!dir.exists()) dir.mkdirs()
            val path = File(dir, "voice_${System.currentTimeMillis()}.m4a").absolutePath
            val r = MediaRecorder()
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioEncodingBitRate(128000)
            r.setAudioSamplingRate(44100)
            r.setOutputFile(path)
            r.prepare()
            r.start()
            recorder = r
            outputPath = path
            result.success(path)
        } catch (e: Exception) {
            result.error("RECORD_START_FAILED", e.message, null)
        }
    }

    private fun stopRecording(result: MethodChannel.Result) {
        try {
            val r = recorder
            if (r != null) {
                try { r.stop() } catch (_: Exception) {}
                r.release()
            }
            recorder = null
            result.success(outputPath)
        } catch (e: Exception) {
            result.error("RECORD_STOP_FAILED", e.message, null)
        }
    }

    private fun cancelRecording(result: MethodChannel.Result) {
        try {
            val r = recorder
            if (r != null) {
                try { r.stop() } catch (_: Exception) {}
                r.release()
            }
            recorder = null
            outputPath?.let { runCatching { File(it).delete() } }
            outputPath = null
            result.success(true)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    companion object {
        private const val TAXI_ALERT_CHANNEL = "com.alghaith.taxi_alert"
    }
}
