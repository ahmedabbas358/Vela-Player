package com.velaplayer.app.playback

import android.Manifest
import android.app.Activity
import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * VelaSystemControlsPlugin — Native Android system controls matching MX Player:
 * hardware window brightness, keep-screen-on wakelock, safe clamped PiP aspect ratio,
 * and Android 13+ / legacy runtime storage permission requests.
 */
class VelaSystemControlsPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        const val CHANNEL_NAME = "com.velaplayer.app/system_controls"
        private const val REQUEST_STORAGE_CODE = 4207
    }

    private var channel: MethodChannel? = null
    private var activity: Activity? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME).apply {
            setMethodCallHandler(this@VelaSystemControlsPlugin)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val act = activity
        when (call.method) {
            "setBrightness" -> {
                if (act == null) {
                    result.success(false)
                    return
                }
                val rawValue = call.argument<Double>("value") ?: -1.0
                act.runOnUiThread {
                    val attrs = act.window.attributes
                    attrs.screenBrightness = if (rawValue < 0.0) {
                        WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    } else {
                        rawValue.toFloat().coerceIn(0.01f, 1.0f)
                    }
                    act.window.attributes = attrs
                    result.success(true)
                }
            }

            "getBrightness" -> {
                if (act == null) {
                    result.success(0.5)
                    return
                }
                val winBrightness = act.window.attributes.screenBrightness
                if (winBrightness >= 0f) {
                    result.success(winBrightness.toDouble().coerceIn(0.0, 1.0))
                } else {
                    val sysBrightness = try {
                        Settings.System.getInt(
                            act.contentResolver,
                            Settings.System.SCREEN_BRIGHTNESS
                        ) / 255.0
                    } catch (_: Exception) {
                        0.5
                    }
                    result.success(sysBrightness.coerceIn(0.0, 1.0))
                }
            }

            "setKeepScreenOn" -> {
                if (act == null) {
                    result.success(false)
                    return
                }
                val enabled = call.argument<Boolean>("enabled") ?: false
                act.runOnUiThread {
                    if (enabled) {
                        act.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        act.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
            }

            "enterPiP" -> {
                if (act == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    result.success(false)
                    return
                }
                val w = (call.argument<Int>("width") ?: 16).coerceAtLeast(1)
                val h = (call.argument<Int>("height") ?: 9).coerceAtLeast(1)
                // Android requires PiP aspect ratio strictly within [1/2.39, 2.39/1]
                val ratio = (w.toDouble() / h.toDouble()).coerceIn(0.42, 2.38)
                val rational = Rational((ratio * 1000).toInt(), 1000)
                val params = PictureInPictureParams.Builder()
                    .setAspectRatio(rational)
                    .build()
                try {
                    val entered = act.enterPictureInPictureMode(params)
                    result.success(entered)
                } catch (_: Exception) {
                    result.success(false)
                }
            }

            "requestStoragePermissions" -> {
                if (act == null) {
                    result.success(false)
                    return
                }
                val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    arrayOf(
                        Manifest.permission.READ_MEDIA_VIDEO,
                        Manifest.permission.READ_MEDIA_AUDIO
                    )
                } else {
                    arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
                }
                val alreadyGranted = permissions.all {
                    ContextCompat.checkSelfPermission(act, it) == PackageManager.PERMISSION_GRANTED
                }
                if (alreadyGranted) {
                    result.success(true)
                    return
                }
                if (pendingPermissionResult != null) {
                    result.success(false)
                    return
                }
                pendingPermissionResult = result
                ActivityCompat.requestPermissions(act, permissions, REQUEST_STORAGE_CODE)
            }

            "hasStoragePermissions" -> {
                if (act == null) {
                    result.success(false)
                    return
                }
                val permissions = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    arrayOf(Manifest.permission.READ_MEDIA_VIDEO)
                } else {
                    arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
                }
                val granted = permissions.all {
                    ContextCompat.checkSelfPermission(act, it) == PackageManager.PERMISSION_GRANTED
                }
                result.success(granted)
            }

            else -> result.notImplemented()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != REQUEST_STORAGE_CODE) return false
        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            grantResults.any { it == PackageManager.PERMISSION_GRANTED }
        } else {
            grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        }
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
        activity = null
    }
}
