package dev.blasto.pulse_mobile

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.plugin.common.MethodChannel

object BlastoQr {
    const val channelName = "dev.blasto.pulse_mobile/qr"
    const val cameraRequest = 7142
    private var pending: MethodChannel.Result? = null

    fun scan(activity: Activity, result: MethodChannel.Result) {
        if (pending != null) {
            result.success(null)
            return
        }
        pending = result
        if (ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA)
            != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.CAMERA),
                cameraRequest,
            )
            return
        }
        start(activity)
    }

    fun onPermission(activity: Activity, granted: Boolean) {
        if (granted) start(activity) else finish(null)
    }

    private fun start(activity: Activity) {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .build()
        GmsBarcodeScanning.getClient(activity, options)
            .startScan()
            .addOnSuccessListener { barcode -> finish(barcode.rawValue) }
            .addOnCanceledListener { finish(null) }
            .addOnFailureListener { finish(null) }
    }

    private fun finish(value: String?) {
        pending?.success(value)
        pending = null
    }
}
