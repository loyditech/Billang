package com.appdev.billang

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
