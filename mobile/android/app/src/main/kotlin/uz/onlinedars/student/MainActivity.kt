package uz.onlinedars.student

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private var cameraResult: MethodChannel.Result? = null
    private val cameraPermissionRequest = 615
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Screenshots and screen recordings of the app come out black (lessons cannot be recorded
        // with the phone's own screen recorder). Free alternative to paid DRM for this threat.
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uz.onlinedars.student/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "getDeviceInfo") {
                    result.success(mapOf("deviceId" to deviceId(), "deviceName" to deviceName()))
                } else {
                    result.notImplemented()
                }
            }
        // https://developer.android.com/training/permissions/requesting
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uz.onlinedars.student/exam-camera")
            .setMethodCallHandler { call, result ->
                if (call.method != "requestPermission") {
                    result.notImplemented()
                } else if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                    result.success(true)
                } else if (cameraResult != null) {
                    result.success(false)
                } else {
                    cameraResult = result
                    requestPermissions(arrayOf(Manifest.permission.CAMERA), cameraPermissionRequest)
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == cameraPermissionRequest) {
            cameraResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            cameraResult = null
        }
    }

    /** ANDROID_ID is stable for (device, user, app signing key) and survives reinstall.
     *  Only its SHA-256 leaves the phone. Empty string = unavailable (Dart falls back). */
    @SuppressLint("HardwareIds")
    private fun deviceId(): String {
        val raw = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
        if (raw.isNullOrBlank()) return ""
        val digest = MessageDigest.getInstance("SHA-256").digest("onlinedars:$raw".toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun deviceName(): String = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
}
