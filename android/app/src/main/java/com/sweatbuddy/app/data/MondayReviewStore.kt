package com.sweatbuddy.app.data

import android.content.Context
import com.sweatbuddy.app.domain.MondayReviewDecision
import java.time.LocalDate

/** On-device Monday review decisions and reminder preference. */
class MondayReviewStore(context: Context) {
    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun decision(weekStart: LocalDate): MondayReviewDecision? =
        prefs.getString(decisionKey(weekStart), null)?.let { raw ->
            MondayReviewDecision.entries.firstOrNull { it.name == raw }
        }

    fun save(decision: MondayReviewDecision, weekStart: LocalDate) {
        prefs.edit().putString(decisionKey(weekStart), decision.name).apply()
    }

    var hasOpenedReview: Boolean
        get() = prefs.getBoolean(OPENED, false)
        set(value) { prefs.edit().putBoolean(OPENED, value).apply() }

    var reminderEnabled: Boolean
        get() = prefs.getBoolean(REMINDER, false)
        set(value) { prefs.edit().putBoolean(REMINDER, value).apply() }

    companion object {
        private const val PREFS = "sweatbuddy.mondayReview"
        private const val OPENED = "opened"
        private const val REMINDER = "reminder"
        private fun decisionKey(weekStart: LocalDate) = "decision.$weekStart"
    }
}
