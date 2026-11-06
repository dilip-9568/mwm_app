package com.collin_it.cit_mwm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges the built-in scan engine of Honeywell and Zebra handhelds to Flutter.
 *
 * Uses the vendors' broadcast-intent APIs (no SDK jars needed):
 * - Honeywell: claim the scanner with a data-intent profile, fire it with
 *   ACTION_CONTROL_SCANNER (soft trigger), release it while the app is paused.
 * - Zebra: create/update a DataWedge profile for this app with intent output
 *   (keystroke output off), fire it with SOFT_SCAN_TRIGGER.
 *
 * Decoded barcodes arrive as broadcasts and are forwarded on the event channel.
 * Intent delivery keeps GS1 group separators (0x1D), which keystroke wedge drops.
 */
class HardwareScanner(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private enum class Vendor { HONEYWELL, ZEBRA }

    private val methods = MethodChannel(messenger, "cit_mwm/scanner")
    private val events = EventChannel(messenger, "cit_mwm/scanner/scans")
    private var sink: EventChannel.EventSink? = null
    private var vendor: Vendor? = null
    private var receiverRegistered = false
    private var paused = false

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context, intent: Intent) {
            if (intent.action != ACTION_SCAN) return
            val data = when (vendor) {
                Vendor.HONEYWELL -> intent.getStringExtra("data")
                Vendor.ZEBRA -> intent.getStringExtra("com.symbol.datawedge.data_string")
                null -> null
            }
            if (!data.isNullOrEmpty()) sink?.success(data)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "detect" -> result.success(
                when {
                    isInstalled(HONEYWELL_PKG) -> "honeywell"
                    isInstalled(ZEBRA_PKG) -> "zebra"
                    else -> null
                }
            )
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

    /** Returns true when the requested vendor's scan service exists on this device. */
    private fun open(type: String?): Boolean {
        close()
        val v = when (type) {
            "honeywell" -> Vendor.HONEYWELL
            "zebra" -> Vendor.ZEBRA
            else -> return false
        }
        val pkg = if (v == Vendor.HONEYWELL) HONEYWELL_PKG else ZEBRA_PKG
        if (!isInstalled(pkg)) return false
        vendor = v
        registerReceiver()
        when (v) {
            Vendor.HONEYWELL -> if (!paused) claimHoneywell()
            Vendor.ZEBRA -> configureDataWedge()
        }
        return true
    }

    private fun close() {
        if (vendor == Vendor.HONEYWELL) releaseHoneywell()
        vendor = null
        if (receiverRegistered) {
            runCatching { context.unregisterReceiver(receiver) }
            receiverRegistered = false
        }
    }

    /** Soft trigger: start (or stop) a scan, like pressing the side key. */
    private fun trigger(start: Boolean): Boolean {
        when (vendor) {
            Vendor.HONEYWELL -> context.sendBroadcast(
                Intent("com.honeywell.aidc.action.ACTION_CONTROL_SCANNER")
                    .setPackage(HONEYWELL_PKG)
                    .putExtra("com.honeywell.aidc.extra.EXTRA_SCAN", start)
            )
            Vendor.ZEBRA -> context.sendBroadcast(
                Intent(DW_ACTION)
                    .setPackage(ZEBRA_PKG)
                    .putExtra("com.symbol.datawedge.api.SOFT_SCAN_TRIGGER", if (start) "START_SCANNING" else "STOP_SCANNING")
            )
            null -> return false
        }
        return true
    }

    fun onResume() {
        paused = false
        if (vendor == Vendor.HONEYWELL) claimHoneywell()
    }

    fun onPause() {
        paused = true
        if (vendor == Vendor.HONEYWELL) releaseHoneywell()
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

    private fun claimHoneywell() {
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

    private fun releaseHoneywell() {
        context.sendBroadcast(
            Intent("com.honeywell.aidc.action.ACTION_RELEASE_SCANNER").setPackage(HONEYWELL_PKG)
        )
    }

    /** Creates (or updates) a DataWedge profile bound to this app: barcode in, intent out, no keystrokes. */
    private fun configureDataWedge() {
        val barcode = Bundle().apply {
            putString("PLUGIN_NAME", "BARCODE")
            putString("RESET_CONFIG", "true")
            putBundle("PARAM_LIST", Bundle().apply {
                putString("scanner_selection", "auto")
                putString("scanner_input_enabled", "true")
            })
        }
        val intentOut = Bundle().apply {
            putString("PLUGIN_NAME", "INTENT")
            putString("RESET_CONFIG", "true")
            putBundle("PARAM_LIST", Bundle().apply {
                putString("intent_output_enabled", "true")
                putString("intent_action", ACTION_SCAN)
                putString("intent_category", Intent.CATEGORY_DEFAULT)
                putString("intent_delivery", "2") // broadcast
            })
        }
        val keystroke = Bundle().apply {
            putString("PLUGIN_NAME", "KEYSTROKE")
            putString("RESET_CONFIG", "true")
            putBundle("PARAM_LIST", Bundle().apply { putString("keystroke_output_enabled", "false") })
        }
        val app = Bundle().apply {
            putString("PACKAGE_NAME", context.packageName)
            putStringArray("ACTIVITY_LIST", arrayOf("*"))
        }
        val profile = Bundle().apply {
            putString("PROFILE_NAME", "CIT_MWM")
            putString("PROFILE_ENABLED", "true")
            putString("CONFIG_MODE", "CREATE_IF_NOT_EXIST")
            putParcelableArray("APP_LIST", arrayOf(app))
            putParcelableArrayList("PLUGIN_CONFIG", arrayListOf(barcode, intentOut, keystroke))
        }
        context.sendBroadcast(
            Intent(DW_ACTION).setPackage(ZEBRA_PKG).putExtra("com.symbol.datawedge.api.SET_CONFIG", profile)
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
        const val ACTION_SCAN = "com.collin_it.cit_mwm.SCAN"
        const val HONEYWELL_PKG = "com.intermec.datacollectionservice"
        const val ZEBRA_PKG = "com.symbol.datawedge"
        const val DW_ACTION = "com.symbol.datawedge.api.ACTION"
    }
}
