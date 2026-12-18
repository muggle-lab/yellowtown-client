package com.mugglelab.yellowtown

import android.Manifest
import android.content.pm.PackageManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mapLocationRequest = 7341
    private var pendingLocation: MethodChannel.Result? = null

    private fun hasMapLocation() =
        checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun requestMapLocation(result: MethodChannel.Result) {
        if (hasMapLocation()) {
            result.success("granted")
            return
        }
        if (pendingLocation != null) {
            result.error("busy", "Location permission request in progress", null)
            return
        }
        pendingLocation = result
        // Android 12+ requires requesting both levels in the same dialog.
        requestPermissions(
            arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
            mapLocationRequest
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        if (requestCode != mapLocationRequest) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
            return
        }
        val result = pendingLocation ?: return
        pendingLocation = null
        result.success(when {
            hasMapLocation() -> "granted"
            grantResults.isEmpty() ||
                shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION) -> "denied"
            else -> "blocked"
        })
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A notification can launch the activity without a cached FlutterFire message.
        val launch = intent
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yellowtown/push")
            .setMethodCallHandler { call, result ->
                if (call.method != "initialData") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (launch == null || launch.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0 ||
                    (!launch.hasExtra("google.message_id") && !launch.hasExtra("message_id"))) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                val keys = listOf("event_id", "environment", "kind", "post_id", "comment_id", "generation")
                val data = keys.mapNotNull { key ->
                    launch.getStringExtra(key)?.let { key to it }
                }.toMap()
                result.success(data.takeIf { it.size == keys.size })
                keys.forEach { launch.removeExtra(it) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yellowtown/settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "canRequestNotifications") {
                    result.success(Build.VERSION.SDK_INT >= 33 &&
                        !shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))
                    return@setMethodCallHandler
                }
                if (call.method == "hasLocationPermission") {
                    result.success(hasMapLocation())
                    return@setMethodCallHandler
                }
                if (call.method == "requestMapLocation") {
                    requestMapLocation(result)
                    return@setMethodCallHandler
                }
                if (call.method != "openAppSettings") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
    }
}
