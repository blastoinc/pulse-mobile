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
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BlastoQr.channelName,
        ).setMethodCallHandler { call, result ->
            if (call.method == "scan") {
                BlastoQr.scan(this, result)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BlastoAuth.channelName,
        ).setMethodCallHandler { call, result ->
            if (call.method == "open") {
                result.success(BlastoAuth.open(this, call.arguments as? String ?: ""))
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == BlastoQr.cameraRequest) {
            BlastoQr.onPermission(
                this,
                grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED,
            )
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
