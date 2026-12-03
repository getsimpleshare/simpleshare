package com.simpleshare.simpleshare

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val NETWORK_CHANNEL = "com.simpleshare/network_platform"
        private const val TRANSFER_SERVICE_CHANNEL = "com.simpleshare/transfer_service"
        private const val MULTICAST_LOCK_TAG = "SimpleShareMulticastLock"
    }

    private var multicastLock: WifiManager.MulticastLock? = null
    private var safBridge: SafFileBridge? = null
    private var transferChannel: MethodChannel? = null
    private var networkChannel: MethodChannel? = null
    private var pendingIncomingShare: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureIncomingIntent(intent)
        val pending = pendingIncomingShare
        if (pending != null) {
            networkChannel?.invokeMethod("onIncomingShare", pending)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val nChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NETWORK_CHANNEL)
        networkChannel = nChannel
        nChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquireMulticastLock" -> result.success(acquireMulticastLock())
                    "releaseMulticastLock" -> {
                        releaseMulticastLock()
                        result.success(true)
                    }
                    "isMulticastLockHeld" -> result.success(multicastLock?.isHeld == true)
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val subject = call.argument<String>("subject") ?: "SimpleShare"
                        result.success(shareText(text, subject))
                    }
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setKeepScreenOn(enabled)
                        result.success(true)
                    }
                    "getPendingIncomingShare" -> {
                        val payload = pendingIncomingShare
                        pendingIncomingShare = null
                        result.success(payload)
                    }
                    else -> result.notImplemented()
                }
            }

        val bridge = SafFileBridge(this)
        safBridge = bridge
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SafFileBridge.CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                bridge.handleMethodCall(call, result)
            }

        val tChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TRANSFER_SERVICE_CHANNEL,
        )
        transferChannel = tChannel
        TransferForegroundService.onCancelRequested = { transferId ->
            runOnUiThread {
                tChannel.invokeMethod("onCancelTransfer", mapOf("transferId" to transferId))
            }
        }

        tChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startOrUpdate" -> {
                    val intent = Intent(this, TransferForegroundService::class.java).apply {
                        action = TransferForegroundService.ACTION_START_OR_UPDATE
                        putExtra(TransferForegroundService.EXTRA_TITLE, call.argument<String>("title"))
                        putExtra(TransferForegroundService.EXTRA_TEXT, call.argument<String>("text"))
                        putExtra(TransferForegroundService.EXTRA_PROGRESS, call.argument<Int>("progress") ?: 0)
                        putExtra(TransferForegroundService.EXTRA_TRANSFER_ID, call.argument<String>("transferId"))
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }
                "stop" -> {
                    val intent = Intent(this, TransferForegroundService::class.java).apply {
                        action = TransferForegroundService.ACTION_STOP
                    }
                    startService(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (safBridge?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun acquireMulticastLock(): Boolean {
        return try {
            val wifiManager =
                applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                    ?: return false
            val lock = multicastLock ?: wifiManager.createMulticastLock(MULTICAST_LOCK_TAG).apply {
                setReferenceCounted(false)
                multicastLock = this
            }
            if (!lock.isHeld) {
                lock.acquire()
            }
            lock.isHeld
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun releaseMulticastLock() {
        try {
            val lock = multicastLock
            if (lock != null && lock.isHeld) {
                lock.release()
            }
        } catch (_: Exception) {
            // Ignore errors if the lock was already released by the system.
        }
    }

    private fun shareText(text: String, subject: String): Boolean {
        return try {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(sendIntent, subject).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(chooser)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun setKeepScreenOn(enabled: Boolean) {
        runOnUiThread {
            try {
                if (enabled) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
            } catch (_: Exception) {
            }
        }
    }

    private fun captureIncomingIntent(incoming: Intent?) {
        if (incoming == null) return
        val action = incoming.action ?: return
        if (action == Intent.ACTION_SEND) {
            val sharedText = incoming.getStringExtra(Intent.EXTRA_TEXT)
            val streamUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                incoming.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                incoming.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            }
            val files = if (streamUri != null) {
                safBridge?.resolveSharedUris(listOf(streamUri)) ?: listOf(mapOf("uri" to streamUri.toString(), "name" to (streamUri.lastPathSegment ?: "shared_file"), "size" to 0))
            } else {
                emptyList()
            }
            if (files.isNotEmpty() || !sharedText.isNullOrBlank()) {
                pendingIncomingShare = mapOf("files" to files, "text" to sharedText)
            }
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            val uris = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                incoming.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                incoming.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            }
            if (!uris.isNullOrEmpty()) {
                val files = safBridge?.resolveSharedUris(uris) ?: uris.map { u ->
                    mapOf("uri" to u.toString(), "name" to (u.lastPathSegment ?: "shared_file"), "size" to 0)
                }
                if (files.isNotEmpty()) {
                    pendingIncomingShare = mapOf("files" to files, "text" to null)
                }
            }
        } else if (action == Intent.ACTION_VIEW && incoming.data?.scheme == "simpleshare") {
            pendingIncomingShare = mapOf("deepLink" to incoming.data.toString())
        }
    }

    override fun onDestroy() {
        setKeepScreenOn(false)
        networkChannel = null
        TransferForegroundService.onCancelRequested = null
        safBridge?.dispose()
        safBridge = null
        releaseMulticastLock()
        multicastLock = null
        super.onDestroy()
    }
}
