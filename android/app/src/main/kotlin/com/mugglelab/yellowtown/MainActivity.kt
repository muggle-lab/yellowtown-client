package com.mugglelab.yellowtown

import android.Manifest
import android.content.pm.PackageManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                if (call.method == "hasLocationPermission") {
                    result.success(checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                        == PackageManager.PERMISSION_GRANTED)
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
