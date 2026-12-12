package com.appdev.billang

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: Pair<String, MethodChannel.Result>? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 171) return
        val (user, result) = permissionResult ?: return
        permissionResult = null
        val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        result.success(BillieReminders.setEnabled(this, user, granted))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BillieReminders.CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "enabled" -> result.success(BillieReminders.enabled(this, call.arguments as String))
                        "sync" -> {
                            BillieReminders.sync(this, requireNotNull(call.argument<String>("user")),
                                call.argument<List<Map<String, Any>>>("items").orEmpty())
                            result.success(null)
                        }
                        "clear" -> {
                            permissionResult?.second?.success(false)
                            permissionResult = null
                            BillieReminders.clear(this)
                            result.success(null)
                        }
                        "consumeTap" -> {
                            val opened = intent.action == BillieReminders.OPEN
                            if (opened) intent.action = Intent.ACTION_MAIN
                            result.success(if (opened) intent.data?.lastPathSegment else null)
                        }
                        "setEnabled" -> {
                            val user = requireNotNull(call.argument<String>("user"))
                            val enabled = call.argument<Boolean>("enabled") == true
                            if (enabled && Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            ) {
                                if (permissionResult != null) {
                                    result.error("permission_pending", "A permission request is already open.", null)
                                } else {
                                    permissionResult = user to result
                                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 171)
                                }
                            } else {
                                result.success(BillieReminders.setEnabled(this, user, enabled))
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("reminder_error", error.message, null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "billang/share")
            .setMethodCallHandler { call, result ->
                val message = call.arguments as? String
                if (call.method != "share") {
                    result.notImplemented()
                } else if (message.isNullOrBlank()) {
                    result.error("missing_message", "No invite to share.", null)
                } else {
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, message)
                    }
                    startActivity(Intent.createChooser(intent, "Share room invite"))
                    result.success(null)
                }
            }
    }
}
