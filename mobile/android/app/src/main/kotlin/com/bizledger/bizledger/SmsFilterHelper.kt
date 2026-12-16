package com.bizledger.bizledger

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

object SmsFilterHelper {
    private const val PREFS_NAME = "bizledger_sms_prefs"
    private const val KEY_AUTO_ENABLED = "auto_enabled"
    private const val KEY_SELECTED_PROVIDERS = "selected_providers"
    private const val KEY_PENDING_MESSAGES = "pending_messages_json"
    private const val MAX_PENDING = 60

    private val OTP_REGEX = Regex(
        """\b(otp|one[\s\-]?time\s+password|verification\s+code|security\s+code|login\s+code|pin\s+is|do\s+not\s+share\s+(this|your)\s+code)\b""",
        RegexOption.IGNORE_CASE,
    )

    private val PROVIDER_PATTERNS: Map<String, Regex> = mapOf(
        "telebirr" to Regex("""\b(telebirr|ethio\s*telecom|127)\b""", RegexOption.IGNORE_CASE),
        "cbe" to Regex("""\b(cbe\s*birr|cbebirr|commercial\s+bank\s+of\s+ethiopia|\bcbe\b)\b""", RegexOption.IGNORE_CASE),
        "abyssinia" to Regex("""\b(abyssinia|\bboa\b)\b""", RegexOption.IGNORE_CASE),
        "dashen" to Regex("""\b(dashen|amole)\b""", RegexOption.IGNORE_CASE),
        "awash" to Regex("""\b(awash\s*birr|awashbirr|awash\s+bank|\bawash\b)\b""", RegexOption.IGNORE_CASE),
        "chapa" to Regex("""\bchapa\b""", RegexOption.IGNORE_CASE),
        "mpesa" to Regex("""\bm[\-\s]?pesa\b""", RegexOption.IGNORE_CASE),
        "coop" to Regex("""\b(coopay|cooperative\s+bank|\bcoop\b)\b""", RegexOption.IGNORE_CASE),
    )

    fun configure(context: Context, enabled: Boolean, providers: List<String>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val cleanProviders = providers.map { it.trim().lowercase() }.filter { it.isNotEmpty() }.toSet()
        prefs.edit()
            .putBoolean(KEY_AUTO_ENABLED, enabled)
            .putStringSet(KEY_SELECTED_PROVIDERS, cleanProviders)
            .apply()
    }

    fun isAutoEnabled(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_AUTO_ENABLED, false)
    }

    fun getSelectedProviders(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getStringSet(KEY_SELECTED_PROVIDERS, setOf("telebirr", "cbe"))
            ?: setOf("telebirr", "cbe")
    }

    fun matchSelectedProvider(
        sender: String,
        body: String,
        selectedProviders: Set<String>,
    ): String? {
        if (body.isBlank() || selectedProviders.isEmpty()) return null
        if (OTP_REGEX.containsMatchIn(body)) return null

        val combined = "$sender $body"
        val normalizedSender = sender.trim().lowercase()

        for (code in selectedProviders) {
            if (code == "telebirr" && (normalizedSender == "127" || normalizedSender.contains("telebirr"))) {
                return "telebirr"
            }
            if (code == "cbe" && (normalizedSender == "cbe" || normalizedSender.contains("cbebirr"))) {
                return "cbe"
            }
            val regex = PROVIDER_PATTERNS[code] ?: continue
            if (regex.containsMatchIn(combined)) {
                return code
            }
        }
        return null
    }

    @Synchronized
    fun enqueuePendingMessage(
        context: Context,
        sender: String,
        body: String,
        receivedAtMs: Long,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PENDING_MESSAGES, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }

        val sig = "${sender.trim()}|${body.trim().hashCode()}|$receivedAtMs"
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            if (item.optString("sig") == sig) {
                return
            }
        }

        val entry = JSONObject().apply {
            put("sender", sender)
            put("body", body)
            put("received_at_ms", receivedAtMs)
            put("sig", sig)
        }
        arr.put(entry)

        // Keep newest MAX_PENDING items
        val trimmed = JSONArray()
        val start = maxOf(0, arr.length() - MAX_PENDING)
        for (i in start until arr.length()) {
            trimmed.put(arr.get(i))
        }
        prefs.edit().putString(KEY_PENDING_MESSAGES, trimmed.toString()).apply()
    }

    @Synchronized
    fun drainPendingMessages(context: Context): List<Map<String, Any>> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PENDING_MESSAGES, "[]") ?: "[]"
        prefs.edit().remove(KEY_PENDING_MESSAGES).apply()

        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            return emptyList()
        }
        val list = mutableListOf<Map<String, Any>>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            list.add(
                mapOf(
                    "sender" to obj.optString("sender"),
                    "body" to obj.optString("body"),
                    "received_at_ms" to obj.optLong("received_at_ms"),
                ),
            )
        }
        return list
    }
}
