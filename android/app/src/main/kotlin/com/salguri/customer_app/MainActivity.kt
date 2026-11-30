package com.salguri.customer_app

import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // An id of this phone that stays the same when the app is reinstalled,
        // so Active Sessions shows one entry per phone (salguri_core device.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salguri/device").setMethodCallHandler { call, result ->
            if (call.method == "stableId") {
                result.success(Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID))
            } else {
                result.notImplemented()
            }
        }
    }
}
