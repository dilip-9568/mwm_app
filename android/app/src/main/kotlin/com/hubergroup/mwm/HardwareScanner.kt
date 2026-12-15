package com.hubergroup.mwm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges the built-in scan engine of Honeywell handhelds to Flutter.
 *
 * Uses Honeywell's broadcast-intent API (no SDK jar needed): claim the scanner
 * with a data-intent profile, fire it with ACTION_CONTROL_SCANNER (soft
 * trigger, F2), release it while the app is paused. The yellow side keys are
 * handled by the scan service itself and need nothing from the app.
 *
 * Decoded barcodes arrive as broadcasts and are forwarded on the event channel.
 * Intent delivery keeps GS1 group separators (0x1D), which keystroke wedge drops.
 *
 * A soft-trigger start acts like holding the side key down: the engine keeps
 * its light on until a stop is sent. So every start is paired with a stop, sent
 * on the first decode, after [SOFT_SCAN_TIMEOUT_MS], or on pause/close.
 */
class HardwareScanner(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "cit_mwm/scanner")
    private val events = EventChannel(messenger, "cit_mwm/scanner/scans")
    private var sink: EventChannel.EventSink? = null
    private var opened = false
    private var receiverRegistered = false
    private var paused = false

    /** True while a soft-trigger scan started by [trigger] still has to be stopped. */
    private var softScanActive = false
    private val handler = Handler(Looper.getMainLooper())
    private val softScanTimeout = Runnable { stopSoftScan() }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            if (intent.action != ACTION_SCAN || !opened) return
            // A decode ends the soft-trigger scan; otherwise the light stays on.
            stopSoftScan()
            val data = intent.getStringExtra("data")
            if (!data.isNullOrEmpty()) sink?.success(data)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "detect" -> result.success(if (isInstalled(HONEYWELL_PKG)) "honeywell" else null)
            "open" -> result.success(open(call.argument<String>("type")))
            "close" -> {
                close()
                result.success(null)
            }
            "trigger" -> result.success(trigger(call.argument<Boolean>("start") ?: true))
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** Returns true when the Honeywell scan service exists on this device. */
    private fun open(type: String?): Boolean {
        close()
        if (type != "honeywell" || !isInstalled(HONEYWELL_PKG)) return false
        opened = true
        registerReceiver()
        if (!paused) claimScanner()
        return true
    }

    private fun close() {
        stopSoftScan()
        if (opened) releaseScanner()
        opened = false
        if (receiverRegistered) {
            runCatching { context.unregisterReceiver(receiver) }
            receiverRegistered = false
        }
    }

    /**
     * Soft trigger: start (or stop) a scan, like pressing (or releasing) the side key.
     * A started scan is stopped again on decode or after [SOFT_SCAN_TIMEOUT_MS].
     */
    private fun trigger(start: Boolean): Boolean {
        if (!opened) return false
        handler.removeCallbacks(softScanTimeout)
        if (!start) {
            stopSoftScan(force = true)
            return true
        }
        sendTrigger(true)
        softScanActive = true
        handler.postDelayed(softScanTimeout, SOFT_SCAN_TIMEOUT_MS)
        return true
    }

    /** Releases a soft-trigger scan if one is running (or always, with [force]). */
    private fun stopSoftScan(force: Boolean = false) {
        handler.removeCallbacks(softScanTimeout)
        if (!softScanActive && !force) return
        softScanActive = false
        if (opened) sendTrigger(false)
    }

    private fun sendTrigger(start: Boolean) {
        context.sendBroadcast(
            Intent("com.honeywell.aidc.action.ACTION_CONTROL_SCANNER")
                .setPackage(HONEYWELL_PKG)
                .putExtra("com.honeywell.aidc.extra.EXTRA_SCAN", start)
        )
    }

    fun onResume() {
        paused = false
        if (opened) claimScanner()
    }

    fun onPause() {
        paused = true
        stopSoftScan()
        if (opened) releaseScanner()
    }

    fun dispose() {
        close()
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    private fun registerReceiver() {
        if (receiverRegistered) return
        val filter = IntentFilter(ACTION_SCAN).apply { addCategory(Intent.CATEGORY_DEFAULT) }
        // The scan service is another app, so the receiver must be exported.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            context.registerReceiver(receiver, filter)
        }
        receiverRegistered = true
    }

    private fun claimScanner() {
        val properties = Bundle().apply {
            putBoolean("DPR_DATA_INTENT", true)
            putString("DPR_DATA_INTENT_ACTION", ACTION_SCAN)
        }
        context.sendBroadcast(
            Intent("com.honeywell.aidc.action.ACTION_CLAIM_SCANNER")
                .setPackage(HONEYWELL_PKG)
                .putExtra("com.honeywell.aidc.extra.EXTRA_SCANNER", "dcs.scanner.imager")
                .putExtra("com.honeywell.aidc.extra.EXTRA_PROFILE", "DEFAULT")
                .putExtra("com.honeywell.aidc.extra.EXTRA_PROPERTIES", properties)
        )
    }

    private fun releaseScanner() {
        context.sendBroadcast(
            Intent("com.honeywell.aidc.action.ACTION_RELEASE_SCANNER").setPackage(HONEYWELL_PKG)
        )
    }

    private fun isInstalled(pkg: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(pkg, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    companion object {
        const val ACTION_SCAN = "com.hubergroup.mwm.SCAN"
        const val HONEYWELL_PKG = "com.intermec.datacollectionservice"

        /** How long a soft-trigger scan may stay lit without a decode. */
        const val SOFT_SCAN_TIMEOUT_MS = 5000L
    }
}
