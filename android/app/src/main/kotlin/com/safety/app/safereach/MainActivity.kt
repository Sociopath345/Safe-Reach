package com.safety.app.safereach

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.media.MediaRecorder
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.safety.app/sos"
        private const val PERMISSION_REQUEST_CODE = 9110
        private const val DEFAULT_GPS_TIMEOUT_MS = 3500L
        private const val SMS_RECEIPT_TIMEOUT_MS = 6000L
        private const val DEMO_LAT = 1.3521
        private const val DEMO_LNG = 103.8198

        private val REQUIRED_PERMISSIONS = arrayOf(
            Manifest.permission.SEND_SMS,
            Manifest.permission.CALL_PHONE,
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.RECORD_AUDIO,
            Manifest.permission.CAMERA
        )
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private val smsRequestCounter = AtomicInteger(1000)
    private var mediaRecorder: MediaRecorder? = null
    private var activeRecordingPath: String? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocationWithFallback" -> handleGetLocationWithFallback(call, result)
                    "sendSms" -> handleSendSms(call, result)
                    "callEmergency" -> handleCallEmergency(call, result)
                    "getBatteryLevel" -> handleGetBatteryLevel(result)
                    "requestPermissions" -> handleRequestPermissions(result)
                    "startEvidenceAudio" -> handleStartEvidenceAudio(result)
                    "stopEvidenceAudio" -> handleStopEvidenceAudio(result)
                    "speakOffline" -> handleSpeakOffline(call, result)
                    "stopSpeaking" -> handleStopSpeaking(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        releaseRecorderSafely()
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
        super.onDestroy()
    }

    private fun handleStartEvidenceAudio(result: MethodChannel.Result) {
        if (!hasPermission(Manifest.permission.RECORD_AUDIO)) {
            result.success(mapOf("status" to "DENIED"))
            return
        }
        releaseRecorderSafely()
        try {
            val outFile = File(cacheDir, "safereach_ev_${System.currentTimeMillis()}.m4a")
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(this)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            recorder.setAudioEncodingBitRate(32000)
            recorder.setAudioSamplingRate(16000)
            recorder.setOutputFile(outFile.absolutePath)
            recorder.prepare()
            recorder.start()

            mediaRecorder = recorder
            activeRecordingPath = outFile.absolutePath
            result.success(
                mapOf(
                    "status" to "RECORDING",
                    "path" to outFile.absolutePath
                )
            )
        } catch (_: SecurityException) {
            releaseRecorderSafely()
            result.success(mapOf("status" to "DENIED"))
        } catch (_: Exception) {
            releaseRecorderSafely()
            result.success(mapOf("status" to "UNAVAILABLE"))
        }
    }

    private fun handleStopEvidenceAudio(result: MethodChannel.Result) {
        val path = activeRecordingPath
        releaseRecorderSafely()
        result.success(path)
    }

    private fun releaseRecorderSafely() {
        try {
            mediaRecorder?.stop()
        } catch (_: Exception) {
        }
        try {
            mediaRecorder?.release()
        } catch (_: Exception) {
        }
        mediaRecorder = null
        activeRecordingPath = null
    }

    private fun handleSpeakOffline(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")?.trim().orEmpty()
        if (text.isEmpty()) {
            result.success(false)
            return
        }
        try {
            if (tts == null) {
                tts = TextToSpeech(this) { status ->
                    ttsReady = status == TextToSpeech.SUCCESS
                    if (ttsReady) {
                        tts?.language = Locale.US
                        tts?.setSpeechRate(0.96f)
                        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "safereach_fake_call")
                    }
                }
            } else if (ttsReady) {
                tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "safereach_fake_call")
            }
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun handleStopSpeaking(result: MethodChannel.Result) {
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
        result.success(true)
    }

    private fun handleGetBatteryLevel(result: MethodChannel.Result) {
        try {
            val batteryManager = getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
            val level = batteryManager?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            if (level != null && level in 0..100) {
                result.success(level)
            } else {
                result.success(null)
            }
        } catch (_: Exception) {
            result.success(null)
        }
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        val missing = REQUIRED_PERMISSIONS.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(currentPermissionStatus())
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), PERMISSION_REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE) {
            pendingPermissionResult?.success(currentPermissionStatus())
            pendingPermissionResult = null
        }
    }

    private fun currentPermissionStatus(): Map<String, Boolean> {
        return mapOf(
            "sms" to hasPermission(Manifest.permission.SEND_SMS),
            "call" to hasPermission(Manifest.permission.CALL_PHONE),
            "location" to (
                hasPermission(Manifest.permission.ACCESS_FINE_LOCATION) ||
                    hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION)
                )
        )
    }

    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    @SuppressLint("MissingPermission")
    private fun handleGetLocationWithFallback(call: MethodCall, result: MethodChannel.Result) {
        val useDemoCoords = call.argument<Boolean>("useDemoCoords") ?: false
        if (useDemoCoords) {
            result.success(
                mapOf(
                    "lat" to DEMO_LAT,
                    "lng" to DEMO_LNG,
                    "source" to "demo"
                )
            )
            return
        }

        val hasFine = hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)
        val hasCoarse = hasPermission(Manifest.permission.ACCESS_COARSE_LOCATION)
        if (!hasFine && !hasCoarse) {
            result.success(null)
            return
        }

        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (locationManager == null) {
            result.success(null)
            return
        }

        val timeoutMs = (call.argument<Number>("timeoutMs")?.toLong() ?: DEFAULT_GPS_TIMEOUT_MS)
            .coerceIn(1500L, 5000L)

        val provider = selectBestActiveProvider(locationManager, hasFine)
        if (provider == null) {
            result.success(locationToMap(getBestLastKnownLocation(locationManager), "last_known"))
            return
        }

        val completed = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())

        fun finishWith(location: Location?, source: String) {
            if (completed.compareAndSet(false, true)) {
                handler.removeCallbacksAndMessages(null)
                if (location != null) {
                    result.success(locationToMap(location, source))
                } else {
                    val lastKnown = getBestLastKnownLocation(locationManager)
                    result.success(locationToMap(lastKnown, "last_known"))
                }
            }
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val cancellationSignal = CancellationSignal()
                handler.postDelayed({
                    cancellationSignal.cancel()
                    finishWith(null, "last_known")
                }, timeoutMs)

                locationManager.getCurrentLocation(
                    provider,
                    cancellationSignal,
                    mainExecutor
                ) { location ->
                    finishWith(location, "live_gps")
                }
            } else {
                val listener = object : LocationListener {
                    override fun onLocationChanged(location: Location) {
                        try {
                            locationManager.removeUpdates(this)
                        } catch (_: Exception) {
                        }
                        finishWith(location, "live_gps")
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                    override fun onProviderEnabled(provider: String) {}
                    override fun onProviderDisabled(provider: String) {}
                }

                handler.postDelayed({
                    try {
                        locationManager.removeUpdates(listener)
                    } catch (_: Exception) {
                    }
                    finishWith(null, "last_known")
                }, timeoutMs)

                @Suppress("DEPRECATION")
                locationManager.requestSingleUpdate(provider, listener, Looper.getMainLooper())
            }
        } catch (_: SecurityException) {
            finishWith(null, "last_known")
        } catch (_: Exception) {
            finishWith(null, "last_known")
        }
    }

    private fun selectBestActiveProvider(
        locationManager: LocationManager,
        hasFine: Boolean
    ): String? {
        val candidates = buildList {
            if (hasFine) add(LocationManager.GPS_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(LocationManager.FUSED_PROVIDER)
            }
        }
        return candidates.firstOrNull { provider ->
            try {
                locationManager.isProviderEnabled(provider)
            } catch (_: Exception) {
                false
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun getBestLastKnownLocation(locationManager: LocationManager): Location? {
        val providers = buildList {
            add(LocationManager.GPS_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
            add(LocationManager.PASSIVE_PROVIDER)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(LocationManager.FUSED_PROVIDER)
            }
        }

        var bestLocation: Location? = null
        for (provider in providers) {
            val candidate = try {
                locationManager.getLastKnownLocation(provider)
            } catch (_: SecurityException) {
                null
            } catch (_: Exception) {
                null
            }
            if (candidate != null) {
                if (bestLocation == null || candidate.time > bestLocation.time) {
                    bestLocation = candidate
                }
            }
        }
        return bestLocation
    }

    private fun locationToMap(location: Location?, source: String): Map<String, Any>? {
        if (location == null) return null
        return mapOf(
            "lat" to location.latitude,
            "lng" to location.longitude,
            "source" to source
        )
    }

    private fun handleSendSms(call: MethodCall, result: MethodChannel.Result) {
        val phone = call.argument<String>("phone")?.trim().orEmpty()
        val message = call.argument<String>("message")?.trim().orEmpty()

        if (phone.isEmpty() || message.isEmpty()) {
            result.success("ERROR")
            return
        }

        if (!hasPermission(Manifest.permission.SEND_SMS)) {
            result.success("FAILED_PERMISSION")
            return
        }

        val telephonyManager = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        if (telephonyManager == null ||
            telephonyManager.simState != TelephonyManager.SIM_STATE_READY
        ) {
            result.success("FAILED_NO_SIM")
            return
        }

        val smsManager: SmsManager? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }

        if (smsManager == null) {
            result.success("FAILED_NO_SIM")
            return
        }

        val reqId = smsRequestCounter.incrementAndGet()
        val action = "$packageName.SMS_SENT_$reqId"
        val completed = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())

        var receiver: BroadcastReceiver? = null

        fun finish(status: String) {
            if (completed.compareAndSet(false, true)) {
                handler.removeCallbacksAndMessages(null)
                receiver?.let {
                    try {
                        unregisterReceiver(it)
                    } catch (_: Exception) {
                    }
                }
                result.success(status)
            }
        }

        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                val status = when (resultCode) {
                    Activity.RESULT_OK -> "SENT"
                    SmsManager.RESULT_ERROR_NO_SERVICE,
                    SmsManager.RESULT_ERROR_RADIO_OFF -> "FAILED_NO_SIM"
                    else -> "ERROR"
                }
                finish(status)
            }
        }

        try {
            val filter = IntentFilter(action)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(receiver, filter)
            }

            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            val sentIntent = PendingIntent.getBroadcast(
                this,
                reqId,
                Intent(action).setPackage(packageName),
                flags
            )

            handler.postDelayed({
                // If carrier broadcast is delayed beyond timeout, treat as queued/sent
                // rather than hanging the emergency UI.
                finish("SENT")
            }, SMS_RECEIPT_TIMEOUT_MS)

            smsManager.sendTextMessage(phone, null, message, sentIntent, null)
        } catch (_: SecurityException) {
            finish("FAILED_PERMISSION")
        } catch (_: IllegalArgumentException) {
            finish("ERROR")
        } catch (_: Exception) {
            finish("ERROR")
        }
    }

    private fun handleCallEmergency(call: MethodCall, result: MethodChannel.Result) {
        val phone = call.argument<String>("phone")?.trim().orEmpty()
        if (phone.isEmpty()) {
            result.success("ERROR")
            return
        }

        val telUri = Uri.parse("tel:${Uri.encode(phone)}")

        if (hasPermission(Manifest.permission.CALL_PHONE)) {
            try {
                val callIntent = Intent(Intent.ACTION_CALL, telUri).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(callIntent)
                result.success("ACTION_CALL")
                return
            } catch (_: SecurityException) {
                // Fall through to ACTION_DIAL below.
            } catch (_: Exception) {
                // Fall through to ACTION_DIAL below.
            }
        }

        try {
            val dialIntent = Intent(Intent.ACTION_DIAL, telUri).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(dialIntent)
            result.success("ACTION_DIAL")
        } catch (_: Exception) {
            result.success("ERROR")
        }
    }
}
