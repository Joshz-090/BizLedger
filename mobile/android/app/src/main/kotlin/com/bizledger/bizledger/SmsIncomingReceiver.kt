package com.bizledger.bizledger

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import io.flutter.plugin.common.EventChannel

object SmsEventBridge {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attach(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun emit(payload: Map<String, Any>): Boolean {
        val sink = eventSink ?: return false
        mainHandler.post {
            try {
                sink.success(payload)
            } catch (_: Exception) {
            }
        }
        return true
    }
}

class SmsIncomingReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent == null) return
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        if (!SmsFilterHelper.isAutoEnabled(context)) return

        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (messages.isNullOrEmpty()) return

        // Reassemble multi-part SMS from the same sender
        val groupedBodies = linkedMapOf<String, StringBuilder>()
        var latestTimestamp = System.currentTimeMillis()
        for (msg in messages) {
            val sender = msg.originatingAddress ?: msg.displayOriginatingAddress ?: "SMS"
            val part = msg.messageBody ?: ""
            groupedBodies.getOrPut(sender) { StringBuilder() }.append(part)
            if (msg.timestampMillis > 0) {
                latestTimestamp = msg.timestampMillis
            }
        }

        val selected = SmsFilterHelper.getSelectedProviders(context)
        for ((sender, bodyBuilder) in groupedBodies) {
            val body = bodyBuilder.toString().trim()
            val matchedProvider = SmsFilterHelper.matchSelectedProvider(sender, body, selected)
            if (matchedProvider != null) {
                val payload = mapOf(
                    "sender" to sender,
                    "body" to body,
                    "received_at_ms" to latestTimestamp,
                    "provider_code" to matchedProvider,
                )
                // Queue locally so even if app isn't attached yet, next resume syncs it
                SmsFilterHelper.enqueuePendingMessage(context, sender, body, latestTimestamp)
                SmsEventBridge.emit(payload)
            }
        }
    }
}
