package co.nexsights.nexchat

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        var captureChannel: MethodChannel? = null
        var captureStartResult: MethodChannel.Result? = null
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "co.nexsights.nexchat/capture")
        captureChannel!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "startForeground" -> {
                    try {
                        captureStartResult = result
                        val intent = Intent(this, CaptureService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent) else startService(intent)
                    } catch (error: Exception) {
                        captureStartResult = null
                        result.error("CAPTURE_SERVICE", "Could not start the screen-sharing foreground service. Check capture permission and device policy.", null)
                    }
                }
                "stopForeground" -> {
                    stopService(Intent(this, CaptureService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onDestroy() {
        captureChannel?.setMethodCallHandler(null)
        captureStartResult?.error("CAPTURE_CANCELLED", "Capture activity closed.", null)
        captureStartResult = null
        captureChannel = null
        super.onDestroy()
    }
}
