package com.sweatbuddy.app.data

import android.content.Context
import com.sweatbuddy.app.domain.EntitlementSnapshot
import org.json.JSONObject

/** Last known Play Billing entitlement so offline launches keep paid access. */
class EntitlementStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun load(): EntitlementSnapshot? {
        val raw = prefs.getString(KEY, null) ?: return null
        return try {
            val json = JSONObject(raw)
            EntitlementSnapshot(
                hasLifetime = json.optBoolean("hasLifetime"),
                monthlyExpirationMillis = json.optLongOrNull("monthlyExpirationMillis"),
                inGracePeriod = json.optBoolean("inGracePeriod"),
                graceExpirationMillis = json.optLongOrNull("graceExpirationMillis"),
                updatedAtMillis = json.optLong("updatedAtMillis"),
                fromStore = json.optBoolean("fromStore"),
            )
        } catch (_: Exception) {
            null
        }
    }

    fun save(snapshot: EntitlementSnapshot) {
        val json = JSONObject()
            .put("hasLifetime", snapshot.hasLifetime)
            .put("inGracePeriod", snapshot.inGracePeriod)
            .put("updatedAtMillis", snapshot.updatedAtMillis)
            .put("fromStore", snapshot.fromStore)
        snapshot.monthlyExpirationMillis?.let { json.put("monthlyExpirationMillis", it) }
        snapshot.graceExpirationMillis?.let { json.put("graceExpirationMillis", it) }
        prefs.edit().putString(KEY, json.toString()).apply()
    }

    companion object {
        private const val PREFS = "sweatbuddy.entitlement"
        private const val KEY = "snapshot"
    }
}

private fun JSONObject.optLongOrNull(key: String): Long? =
    if (has(key) && !isNull(key)) optLong(key) else null
