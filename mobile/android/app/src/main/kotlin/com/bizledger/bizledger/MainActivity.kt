package com.bizledger.bizledger

import android.Manifest
import android.content.pm.PackageManager
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.bizledger.bizledger/sms_native"
        private const val EVENT_CHANNEL = "com.bizledger.bizledger/sms_events"
        private const val SMS_PERM_REQUEST_CODE = 4401
    }

    private var pendingPermResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        SmsEventBridge.attach(events)
                    }

                    override fun onCancel(arguments: Any?) {
                        SmsEventBridge.attach(null)
                    }
                },
            )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasSmsPermissions" -> result.success(hasSmsPermissions())
                    "requestSmsPermissions" -> {
                        if (hasSmsPermissions()) {
                            result.success(true)
                        } else {
                            pendingPermResult?.success(false)
                            pendingPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS,
                                ),
                                SMS_PERM_REQUEST_CODE,
                            )
                        }
                    }
                    "configureWatcher" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val providers = call.argument<List<String>>("providers")
                            ?: listOf("telebirr", "cbe")
                        SmsFilterHelper.configure(applicationContext, enabled, providers)
                        result.success(true)
                    }
                    "drainPendingMessages" -> {
                        result.success(SmsFilterHelper.drainPendingMessages(applicationContext))
                    }
                    "scanInbox" -> {
                        if (!hasSmsPermissions()) {
                            result.error("PERMISSION_DENIED", "SMS permission not granted", null)
                            return@setMethodCallHandler
                        }
                        val providers = (call.argument<List<String>>("providers")
                            ?: SmsFilterHelper.getSelectedProviders(applicationContext).toList())
                            .map { it.trim().lowercase() }
                            .toSet()
                        val sinceMs = (call.argument<Number>("sinceMs")?.toLong()) ?: 0L
                        val limit = (call.argument<Int>("limit") ?: 40).coerceIn(1, 100)
                        result.success(scanInboxMessages(providers, sinceMs, limit))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasSmsPermissions(): Boolean {
        val readOk = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        val recvOk = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECEIVE_SMS,
        ) == PackageManager.PERMISSION_GRANTED
        return readOk && recvOk
    }

    private fun scanInboxMessages(
        selectedProviders: Set<String>,
        sinceMs: Long,
        limit: Int,
    ): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = if (sinceMs > 0L) "${Telephony.Sms.DATE} >= ?" else null
        val selectionArgs = if (sinceMs > 0L) arrayOf(sinceMs.toString()) else null
        val sortOrder = "${Telephony.Sms.DATE} DESC"

        var scanned = 0
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            sortOrder,
        )?.use { cursor ->
            val addrIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
            val bodyIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
            val dateIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)

            while (cursor.moveToNext() && results.size < limit && scanned < 400) {
                scanned++
                val sender = cursor.getString(addrIdx) ?: "SMS"
                val body = cursor.getString(bodyIdx) ?: ""
                val dateMs = cursor.getLong(dateIdx)

                val matched = SmsFilterHelper.matchSelectedProvider(
                    sender,
                    body,
                    selectedProviders,
                )
                if (matched != null) {
                    results.add(
                        mapOf(
                            "sender" to sender,
                            "body" to body,
                            "received_at_ms" to dateMs,
                            "provider_code" to matched,
                        ),
                    )
                }
            }
        }
        return results
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERM_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }
    }
}
