package id.touring.touring_tracker

import id.touring.touring_tracker.auth.AuthModule
import id.touring.touring_tracker.bridge.BridgeHub
import id.touring.touring_tracker.group.GroupModule
import id.touring.touring_tracker.intercom.IntercomModule
import id.touring.touring_tracker.intercom.IntercomPermissions
import id.touring.touring_tracker.push.Notifications
import id.touring.touring_tracker.push.PushModule
import id.touring.touring_tracker.push.PushMessagingService
import id.touring.touring_tracker.routing.RouteModule
import id.touring.touring_tracker.sos.SosModule
import id.touring.touring_tracker.touring.TouringModule
import id.touring.touring_tracker.tracking.TrackingModule
import id.touring.touring_tracker.tracking.TrackingPermissions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import android.content.Intent
import android.os.Bundle

/**
 * Semua logika (Firebase, lokasi, notifikasi) ada di native.
 * Flutter hanya UI + consumer lewat [BridgeHub].
 */
class MainActivity : FlutterActivity() {
    private var hub: BridgeHub? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Notifications.ensureChannels(applicationContext)
        val app = applicationContext
        val currentActivity = { this }
        hub = BridgeHub(
            flutterEngine.dartExecutor.binaryMessenger,
            listOf(
                AuthModule(app, currentActivity),
                GroupModule(app),
                TouringModule(app),
                TrackingModule(app, currentActivity),
                PushModule(app),
                RouteModule(app),
                SosModule(app),
                IntercomModule(app, currentActivity),
            ),
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) forwardNotificationTap(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        forwardNotificationTap(intent)
    }

    /** Payload notifikasi (mis. SOS) diteruskan ke Flutter untuk membuka layar yang tepat. */
    private fun forwardNotificationTap(intent: Intent?) {
        @Suppress("UNCHECKED_CAST", "DEPRECATION")
        val payload = intent?.getSerializableExtra(PushMessagingService.EXTRA_PAYLOAD) as? Map<String, String> ?: return
        intent.removeExtra(PushMessagingService.EXTRA_PAYLOAD)
        PushModule.opened(payload)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        hub?.dispose()
        hub = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        TrackingPermissions.onResult(requestCode)
        IntercomPermissions.onResult(requestCode)
    }
}
