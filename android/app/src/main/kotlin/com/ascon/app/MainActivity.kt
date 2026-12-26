package com.ascon.app

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val callWindowChannel = "com.ascon.app/call_window"

    private fun applyCallWindowFlags(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(enabled)
            setTurnScreenOn(enabled)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (enabled) {
                window.addFlags(flags)
            } else {
                window.clearFlags(flags)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, callWindowChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "setCallWindowFlags") {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (isFinishing || isDestroyed) {
                            result.success(null)
                            return@runOnUiThread
                        }
                        try {
                            applyCallWindowFlags(enabled)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("CALL_WINDOW_ERROR", e.message, null)
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        try {
            applyCallWindowFlags(false)
        } catch (_: Exception) {}
        super.onDestroy()
    }
}