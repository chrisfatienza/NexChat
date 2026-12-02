package co.nexsights.nexchat

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/** Maintains screen capture after the user approves the OS projection picker.
 * Capture itself remains owned by flutter_webrtc/LiveKit, never this service.
 */
class CaptureService : Service() {
    private val channelId = "nexchat_screen_capture"
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "STOP_CAPTURE") {
            Handler(Looper.getMainLooper()).post { MainActivity.captureChannel?.invokeMethod("stopScreenShare", null) }
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(NotificationChannel(channelId, "NexChat screen sharing", NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, CaptureService::class.java).setAction("STOP_CAPTURE"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, channelId) else Notification.Builder(this)
        val notification = builder.setContentTitle("NexChat is sharing your screen")
            .setContentText("Tap to return to the meeting. Use Stop sharing to end capture.")
            .setSmallIcon(android.R.drawable.ic_menu_view).setContentIntent(open).setOngoing(true)
            .addAction(Notification.Action.Builder(android.R.drawable.ic_menu_close_clear_cancel, "Stop sharing", stop).build())
            .build()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                var types = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
                // Microphone capture is never granted by this service. Only use an already-approved permission.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                    types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                }
                startForeground(10701, notification, types)
            } else { startForeground(10701, notification) }
            MainActivity.captureStartResult?.success(null)
            MainActivity.captureStartResult = null
        } catch (error: Exception) {
            MainActivity.captureStartResult?.error("CAPTURE_SERVICE", "Foreground capture was denied by the operating system.", null)
            MainActivity.captureStartResult = null
            Handler(Looper.getMainLooper()).post { MainActivity.captureChannel?.invokeMethod("stopScreenShare", null) }
            stopSelf()
        }
        return START_NOT_STICKY // Never restart capture without a fresh user-approved session.
    }
    override fun onTaskRemoved(rootIntent: Intent?) { stopSelf(); super.onTaskRemoved(rootIntent) }
    override fun onDestroy() {
        Handler(Looper.getMainLooper()).post { MainActivity.captureChannel?.invokeMethod("stopScreenShare", null) }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) stopForeground(STOP_FOREGROUND_REMOVE) else stopForeground(true)
        super.onDestroy()
    }
}
