package com.sweatbuddy.app.domain

/** Paid gate for limitation flags. EntitlementManager updates [paid] after store reads. */
object LimitationAccess {
    @Volatile
    var paid: Boolean = false

    val isEnabled: Boolean get() = paid
}
