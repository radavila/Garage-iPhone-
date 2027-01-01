package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AccessLevel
import com.sweatbuddy.app.domain.EntitlementLogic
import com.sweatbuddy.app.domain.EntitlementSnapshot
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.SweatBuddyProducts
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same tables as iPhone `EntitlementLogicTests`. */
class EntitlementParityTest {
    private val now = 1_800_000_000_000L

    @Test
    fun freeWhenNothingIsOwned() {
        assertEquals(AccessLevel.FREE, EntitlementLogic.access(EntitlementSnapshot.FREE, now))
        assertFalse(EntitlementLogic.canUse(PaidFeature.PROGRESS, EntitlementSnapshot.FREE, now))
        assertTrue(EntitlementLogic.canAddGym(0, EntitlementSnapshot.FREE, now))
        assertFalse(EntitlementLogic.canAddGym(1, EntitlementSnapshot.FREE, now))
    }

    @Test
    fun lifetimeIsPaidForeverEvenAfterMonthlyExpires() {
        val snapshot = EntitlementSnapshot(
            hasLifetime = true,
            monthlyExpirationMillis = now - 86_400_000L,
            fromStore = true,
        )
        assertEquals(AccessLevel.PAID, EntitlementLogic.access(snapshot, now))
        assertTrue(EntitlementLogic.canUse(PaidFeature.MULTI_GYM, snapshot, now))
        assertTrue(EntitlementLogic.canAddGym(3, snapshot, now))
    }

    @Test
    fun monthlyIsPaidUntilExpiration() {
        assertEquals(AccessLevel.PAID, EntitlementLogic.access(monthly(now + 60_000L), now))
        assertEquals(AccessLevel.FREE, EntitlementLogic.access(monthly(now - 1L), now))
    }

    @Test
    fun gracePeriodKeepsPaidUntilGraceEnds() {
        val inGrace = EntitlementSnapshot(
            monthlyExpirationMillis = now - 60_000L,
            inGracePeriod = true,
            graceExpirationMillis = now + 3_600_000L,
            fromStore = true,
        )
        val graceOver = inGrace.copy(graceExpirationMillis = now - 1L)
        assertEquals(AccessLevel.PAID, EntitlementLogic.access(inGrace, now))
        assertEquals(AccessLevel.FREE, EntitlementLogic.access(graceOver, now))
    }

    @Test
    fun paidFeaturesShareOneCheck() {
        val paid = monthly(now + 60_000L)
        PaidFeature.entries.forEach { feature ->
            assertFalse(feature.name, EntitlementLogic.canUse(feature, EntitlementSnapshot.FREE, now))
            assertTrue(feature.name, EntitlementLogic.canUse(feature, paid, now))
        }
    }

    @Test
    fun failedStoreReadKeepsLastKnownEntitlement() {
        val cached = monthly(now + 86_400_000L)
        val kept = EntitlementLogic.snapshotAfterRefresh(null, cached, storeSucceeded = false)
        assertEquals(cached, kept)
        assertEquals(AccessLevel.PAID, EntitlementLogic.access(kept, now))
    }

    @Test
    fun successfulEmptyStoreReadClearsPaidCache() {
        val cached = monthly(now + 86_400_000L)
        val cleared = EntitlementLogic.snapshotAfterRefresh(EntitlementSnapshot.FREE, cached, storeSucceeded = true)
        assertEquals(AccessLevel.FREE, EntitlementLogic.access(cleared, now))
    }

    @Test
    fun productIdsAndPlaceholders() {
        assertEquals("sweatbuddy_monthly", SweatBuddyProducts.MONTHLY)
        assertEquals("sweatbuddy_lifetime", SweatBuddyProducts.LIFETIME)
        assertEquals("https://example.com/sweat-buddy/terms", SweatBuddyProducts.TERMS_URL)
        assertEquals("https://example.com/sweat-buddy/privacy", SweatBuddyProducts.PRIVACY_URL)
    }

    private fun monthly(expires: Long) = EntitlementSnapshot(
        monthlyExpirationMillis = expires,
        fromStore = true,
    )
}
