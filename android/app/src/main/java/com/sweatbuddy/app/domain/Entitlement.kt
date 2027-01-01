package com.sweatbuddy.app.domain

/** Paid features named in issue #28. Later issues call [EntitlementLogic.canUse]. */
enum class PaidFeature(val lockTitle: String, val lockMessage: String) {
    MULTI_GYM(
        "More gyms",
        "Free keeps one gym profile. Monthly or Sweat Buddy Lifetime adds more gyms.",
    ),
    PROGRESS(
        "Progress",
        "Progress, the PR board, and history are part of Monthly and Sweat Buddy Lifetime.",
    ),
    MONDAY_REVIEW(
        "Monday review",
        "Monday review is part of Monthly and Sweat Buddy Lifetime.",
    ),
    LIMITATION_FLAGS(
        "Limitation flags",
        "Limitation flags are part of Monthly and Sweat Buddy Lifetime.",
    ),
    CONDITIONING_TIMERS(
        "Conditioning timers",
        "Conditioning timers are part of Monthly and Sweat Buddy Lifetime.",
    ),
}

object SweatBuddyProducts {
    const val MONTHLY = "sweatbuddy_monthly"
    const val LIFETIME = "sweatbuddy_lifetime"
    const val TERMS_URL = "https://example.com/sweat-buddy/terms"
    const val PRIVACY_URL = "https://example.com/sweat-buddy/privacy"
    const val MONTHLY_FALLBACK_PRICE = "$28/mo"
    const val LIFETIME_FALLBACK_PRICE = "$300"
}

data class EntitlementSnapshot(
    val hasLifetime: Boolean = false,
    val monthlyExpirationMillis: Long? = null,
    val inGracePeriod: Boolean = false,
    val graceExpirationMillis: Long? = null,
    val updatedAtMillis: Long = 0L,
    val fromStore: Boolean = false,
) {
    companion object {
        val FREE = EntitlementSnapshot()
    }
}

enum class AccessLevel { FREE, PAID }

object EntitlementLogic {
    fun access(snapshot: EntitlementSnapshot, nowMillis: Long = System.currentTimeMillis()): AccessLevel {
        if (snapshot.hasLifetime) return AccessLevel.PAID
        if (snapshot.inGracePeriod) {
            val grace = snapshot.graceExpirationMillis
            return if (grace == null || grace > nowMillis) AccessLevel.PAID else AccessLevel.FREE
        }
        val expiration = snapshot.monthlyExpirationMillis
        if (expiration != null && expiration > nowMillis) return AccessLevel.PAID
        return AccessLevel.FREE
    }

    fun isPaid(snapshot: EntitlementSnapshot, nowMillis: Long = System.currentTimeMillis()): Boolean =
        access(snapshot, nowMillis) == AccessLevel.PAID

    fun canUse(
        feature: PaidFeature,
        snapshot: EntitlementSnapshot,
        nowMillis: Long = System.currentTimeMillis(),
    ): Boolean = isPaid(snapshot, nowMillis)

    /** First gym is free. Gyms already saved stay usable; adding another is paid. */
    fun canAddGym(
        existingCount: Int,
        snapshot: EntitlementSnapshot,
        nowMillis: Long = System.currentTimeMillis(),
    ): Boolean = existingCount < 1 || canUse(PaidFeature.MULTI_GYM, snapshot, nowMillis)

    fun snapshotAfterRefresh(
        store: EntitlementSnapshot?,
        cached: EntitlementSnapshot,
        storeSucceeded: Boolean,
    ): EntitlementSnapshot = if (storeSucceeded && store != null) store else cached
}
