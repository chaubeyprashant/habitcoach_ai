package io.habitcoach.ai

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private companion object {
        const val CHANNEL = "io.habitcoach.ai/usage_stats"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val bridge = UsageStatsBridge(applicationContext)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(true)

                    "hasPermission" -> result.success(bridge.hasPermission())

                    "openPermissionSettings" -> {
                        try {
                            startActivity(bridge.permissionSettingsIntent())
                            result.success(true)
                        } catch (e: Exception) {
                            // Some OEM builds ship without the usage-access screen.
                            result.success(false)
                        }
                    }

                    "usageForRange" -> {
                        val start = call.argument<Number>("startMillis")?.toLong()
                        val end = call.argument<Number>("endMillis")?.toLong()
                        if (start == null || end == null) {
                            result.error(
                                "bad_args",
                                "startMillis and endMillis are required",
                                null,
                            )
                        } else {
                            try {
                                result.success(bridge.usageForRange(start, end))
                            } catch (e: Exception) {
                                result.error("query_failed", e.message, null)
                            }
                        }
                    }

                    "appIcon" -> {
                        val packageName = call.argument<String>("packageName")
                        val size = call.argument<Number>("size")?.toInt() ?: 96
                        if (packageName == null) {
                            result.error("bad_args", "packageName is required", null)
                        } else {
                            result.success(bridge.appIcon(packageName, size))
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
