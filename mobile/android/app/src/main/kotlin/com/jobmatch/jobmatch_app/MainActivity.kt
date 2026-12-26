package com.jobmatch.jobmatch_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BackgroundJobAlertService.CHANNEL_NAME
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "syncConfig" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                    BackgroundJobAlertService.syncConfig(applicationContext, args)
                    result.success(null)
                }
                "clearConfig" -> {
                    BackgroundJobAlertService.clearConfig(applicationContext)
                    result.success(null)
                }
                "consumeNotifiedJobIds" -> {
                    @Suppress("UNCHECKED_CAST")
                    val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                    val userId = (args["userId"] as? Number)?.toInt() ?: 0
                    result.success(
                        BackgroundJobAlertService.consumeNotifiedJobIds(applicationContext, userId)
                    )
                }
                else -> result.notImplemented()
            }
        }
    }
}
