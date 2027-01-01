package com.sweatbuddy.app.billing

import android.app.Activity
import android.content.Context
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.sweatbuddy.app.domain.EntitlementSnapshot
import com.sweatbuddy.app.domain.SweatBuddyProducts
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

data class StoreRead(
    val succeeded: Boolean,
    val snapshot: EntitlementSnapshot?,
    val monthlyPrice: String?,
    val lifetimePrice: String?,
    val message: String? = null,
)

class PlayBillingRepository(context: Context) : PurchasesUpdatedListener {
    private val appContext = context.applicationContext
    private var purchaseWaiter: CompletableDeferred<BillingResult>? = null

    private val client: BillingClient = BillingClient.newBuilder(appContext)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder().enableOneTimeProducts().build(),
        )
        .enableAutoServiceReconnection()
        .build()

    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        purchaseWaiter?.complete(result)
        purchaseWaiter = null
    }

    suspend fun refresh(): StoreRead {
        if (!connect()) {
            return StoreRead(false, null, null, null, "Play Billing is unavailable.")
        }
        val monthly = queryPurchases(BillingClient.ProductType.SUBS)
        val lifetime = queryPurchases(BillingClient.ProductType.INAPP)
        if (monthly == null || lifetime == null) {
            return StoreRead(false, null, null, null, "Could not read purchases.")
        }
        monthly.forEach { acknowledgeIfNeeded(it) }
        lifetime.forEach { acknowledgeIfNeeded(it) }

        val lifetimeOwned = lifetime.any { purchase ->
            purchase.products.contains(SweatBuddyProducts.LIFETIME) &&
                purchase.purchaseState == Purchase.PurchaseState.PURCHASED
        }
        val monthlyPurchase = monthly.firstOrNull { purchase ->
            purchase.products.contains(SweatBuddyProducts.MONTHLY) &&
                purchase.purchaseState == Purchase.PurchaseState.PURCHASED &&
                !purchase.isSuspended
        }
        val snapshot = EntitlementSnapshot(
            hasLifetime = lifetimeOwned,
            monthlyExpirationMillis = if (monthlyPurchase != null) Long.MAX_VALUE / 4 else null,
            inGracePeriod = false,
            graceExpirationMillis = null,
            updatedAtMillis = System.currentTimeMillis(),
            fromStore = true,
        )
        val details = queryProductDetails()
        return StoreRead(
            succeeded = true,
            snapshot = snapshot,
            monthlyPrice = details[SweatBuddyProducts.MONTHLY]?.let { monthlyPrice(it) },
            lifetimePrice = details[SweatBuddyProducts.LIFETIME]?.oneTimePurchaseOfferDetails?.formattedPrice,
        )
    }

    suspend fun purchase(activity: Activity, productId: String): BillingResult {
        if (!connect()) {
            return BillingResult.newBuilder()
                .setResponseCode(BillingClient.BillingResponseCode.SERVICE_UNAVAILABLE)
                .build()
        }
        val details = queryProductDetails()[productId]
            ?: return BillingResult.newBuilder()
                .setResponseCode(BillingClient.BillingResponseCode.ITEM_UNAVAILABLE)
                .setDebugMessage("Create $productId in Play Console.")
                .build()
        val productParams = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(details)
        if (productId == SweatBuddyProducts.MONTHLY) {
            val offer = details.subscriptionOfferDetails?.firstOrNull()?.offerToken
                ?: return BillingResult.newBuilder()
                    .setResponseCode(BillingClient.BillingResponseCode.ITEM_UNAVAILABLE)
                    .setDebugMessage("Monthly needs a Play base plan.")
                    .build()
            productParams.setOfferToken(offer)
        }
        val waiter = CompletableDeferred<BillingResult>()
        purchaseWaiter = waiter
        val launch = client.launchBillingFlow(
            activity,
            BillingFlowParams.newBuilder()
                .setProductDetailsParamsList(listOf(productParams.build()))
                .build(),
        )
        if (launch.responseCode != BillingClient.BillingResponseCode.OK) {
            purchaseWaiter = null
            return launch
        }
        return waiter.await()
    }

    private suspend fun connect(): Boolean {
        if (client.isReady) return true
        return suspendCancellableCoroutine { cont ->
            client.startConnection(object : BillingClientStateListener {
                override fun onBillingSetupFinished(result: BillingResult) {
                    if (cont.isActive) {
                        cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                    }
                }

                override fun onBillingServiceDisconnected() = Unit
            })
        }
    }

    private suspend fun queryPurchases(type: String): List<Purchase>? =
        suspendCancellableCoroutine { cont ->
            client.queryPurchasesAsync(
                QueryPurchasesParams.newBuilder().setProductType(type).build(),
            ) { result, purchases ->
                if (!cont.isActive) return@queryPurchasesAsync
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    cont.resume(purchases)
                } else {
                    cont.resume(null)
                }
            }
        }

    private suspend fun queryProductDetails(): Map<String, ProductDetails> {
        val products = listOf(
            QueryProductDetailsParams.Product.newBuilder()
                .setProductId(SweatBuddyProducts.MONTHLY)
                .setProductType(BillingClient.ProductType.SUBS)
                .build(),
            QueryProductDetailsParams.Product.newBuilder()
                .setProductId(SweatBuddyProducts.LIFETIME)
                .setProductType(BillingClient.ProductType.INAPP)
                .build(),
        )
        return suspendCancellableCoroutine { cont ->
            client.queryProductDetailsAsync(
                QueryProductDetailsParams.newBuilder().setProductList(products).build(),
            ) { result, details ->
                if (!cont.isActive) return@queryProductDetailsAsync
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    cont.resume(details.productDetailsList.associateBy { it.productId })
                } else {
                    cont.resume(emptyMap())
                }
            }
        }
    }

    private suspend fun acknowledgeIfNeeded(purchase: Purchase) {
        if (purchase.purchaseState != Purchase.PurchaseState.PURCHASED || purchase.isAcknowledged) return
        suspendCancellableCoroutine { cont ->
            client.acknowledgePurchase(
                AcknowledgePurchaseParams.newBuilder().setPurchaseToken(purchase.purchaseToken).build(),
            ) {
                if (cont.isActive) cont.resume(Unit)
            }
        }
    }

    private fun monthlyPrice(details: ProductDetails): String? {
        val phase = details.subscriptionOfferDetails
            ?.firstOrNull()
            ?.pricingPhases
            ?.pricingPhaseList
            ?.firstOrNull()
        return phase?.formattedPrice?.let { "$it/mo" }
    }
}
