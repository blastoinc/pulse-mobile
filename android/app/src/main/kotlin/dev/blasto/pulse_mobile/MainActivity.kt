package dev.blasto.pulse_mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voice: CarVoiceBridgeHelper? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice = CarVoiceBridgeHelper(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.blasto.pulse_mobile/accounts",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> result.success(BlastoAccountsStore.sync(this))
                "save" -> {
                    BlastoAccountsStore.publish(this, call.arguments as? String ?: "")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
