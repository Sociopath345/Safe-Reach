package com.safety.app.safereach

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.safety.app/sos"
        private const val PERMISSION_REQUEST_CODE = 9110
        private const val DEFAULT_GPS_TIMEOUT_MS = 3500L
        private const val DEMO_LAT = 1.3521
        private const val DEMO_LNG = 103.8198

        private val REQUIRED_PERMISSIONS = arrayOf(
            Manifest.permission.SEND_SMS,
            Manifest.permission.CALL_PHONE,
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION
        )
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocationWithFallback" -> handleGetLocationWithFallback(call, result)
                    "sendSms" -> handleSendSms(call, result)
                    "callEmergency" -> handleCallEmergency(call, result)
                    "requestPermissions" -> handleRequestPermissions(result)
                    else -> result.notImplemented()
                }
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

        try {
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

            smsManager.sendTextMessage(phone, null, message, null, null)
            result.success("SENT")
        } catch (_: SecurityException) {
            result.success("FAILED_PERMISSION")
        } catch (_: IllegalArgumentException) {
            result.success("ERROR")
        } catch (_: Exception) {
            result.success("ERROR")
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
