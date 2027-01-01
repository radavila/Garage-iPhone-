package com.sweatbuddy.app.billing

import android.app.Activity
import com.android.billingclient.api.BillingClient
import com.sweatbuddy.app.data.EntitlementStore
import com.sweatbuddy.app.domain.EntitlementLogic
import com.sweatbuddy.app.domain.EntitlementSnapshot
import com.sweatbuddy.app.domain.LimitationAccess
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.SweatBuddyProducts
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

data class EntitlementUiState(
    val snapshot: EntitlementSnapshot = EntitlementSnapshot.FREE,
    val monthlyPrice: String = SweatBuddyProducts.MONTHLY_FALLBACK_PRICE,
    val lifetimePrice: String = SweatBuddyProducts.LIFETIME_FALLBACK_PRICE,
    val paywallVisible: Boolean = false,
    val paywallFeature: PaidFeature? = null,
    val busy: Boolean = false,
    val message: String? = null,
) {
    val isPaid: Boolean get() = EntitlementLogic.isPaid(snapshot)
}

class EntitlementManager(
    private val store: EntitlementStore,
    private val billing: PlayBillingRepository,
) {
    private val _state = MutableStateFlow(
        EntitlementUiState(snapshot = store.load() ?: EntitlementSnapshot.FREE),
    )
    val state: StateFlow<EntitlementUiState> = _state

    init {
        LimitationAccess.paid = _state.value.isPaid
    }

    fun canUse(feature: PaidFeature): Boolean =
        EntitlementLogic.canUse(feature, _state.value.snapshot)

    fun canAddGym(existingCount: Int): Boolean =
        EntitlementLogic.canAddGym(existingCount, _state.value.snapshot)

    fun request(feature: PaidFeature): Boolean {
        if (canUse(feature)) return true
        _state.update { it.copy(paywallVisible = true, paywallFeature = feature, message = null) }
        return false
    }

    fun requestAddGym(existingCount: Int): Boolean {
        if (canAddGym(existingCount)) return true
        _state.update { it.copy(paywallVisible = true, paywallFeature = PaidFeature.MULTI_GYM, message = null) }
        return false
    }

    fun dismissPaywall() {
        _state.update { it.copy(paywallVisible = false, paywallFeature = null, message = null) }
    }

    suspend fun refresh() {
        val cached = store.load() ?: _state.value.snapshot
        val read = billing.refresh()
        val next = EntitlementLogic.snapshotAfterRefresh(read.snapshot, cached, read.succeeded)
        if (read.succeeded) store.save(next)
        _state.update {
            it.copy(
                snapshot = next,
                monthlyPrice = read.monthlyPrice ?: it.monthlyPrice,
                lifetimePrice = read.lifetimePrice ?: it.lifetimePrice,
            )
        }
        LimitationAccess.paid = _state.value.isPaid
    }

    suspend fun purchase(activity: Activity, productId: String) {
        _state.update { it.copy(busy = true, message = null) }
        val result = billing.purchase(activity, productId)
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                refresh()
                if (_state.value.isPaid) dismissPaywall()
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> Unit
            else -> _state.update {
                it.copy(message = result.debugMessage.ifBlank { "The purchase could not finish." })
            }
        }
        _state.update { it.copy(busy = false) }
    }

    suspend fun restore() {
        _state.update { it.copy(busy = true, message = null) }
        refresh()
        if (_state.value.isPaid) {
            dismissPaywall()
        } else {
            _state.update { it.copy(message = "No Sweat Buddy purchase was found for this Play account.") }
        }
        _state.update { it.copy(busy = false) }
    }
}

