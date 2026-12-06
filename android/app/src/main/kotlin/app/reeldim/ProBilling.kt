package app.reeldim

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams

/** What the paywall shows about Google Play. */
data class BillingUi(
    /** Google Play (or the product) cannot be reached: the paywall says so and offers a retry. */
    val unavailable: Boolean = false,
    /** The price exactly as Play returns it for this user; never typed in here. */
    val price: String? = null,
    /** A purchase waits for approval (a family member, a cash payment): Pro switches on once Play completes it. */
    val pending: Boolean = false,
)

/**
 * The one lifetime purchase, [PRODUCT]. Owning it is saved in [Prefs.pro] so the service and the widget never have to
 * ask Play. [refresh] re-reads what the user owns, so a refund or a purchase made on another device is picked up on
 * every resume.
 */
class ProBilling(
    context: Context,
    private val prefs: Prefs,
    private val onChange: (BillingUi) -> Unit,
    private val onMessage: (Int) -> Unit,
) : PurchasesUpdatedListener {
    private var details: ProductDetails? = null
    private var connecting = false
    private var ui = BillingUi()
    /** The user pressed "Restore purchase": say so if Play knows of no purchase. */
    private var restoreAsked = false
    private val main = Handler(Looper.getMainLooper())

    private val client = BillingClient.newBuilder(context.applicationContext)
        .setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .build()

    /** Connects if needed, then reads what the user owns and the price. Also the "Restore purchase" and "Try again" button. */
    fun refresh() {
        if (client.isReady) return load()
        if (connecting) return
        connecting = true
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                main.post {
                    connecting = false
                    if (result.responseCode == BillingResponseCode.OK) {
                        load()
                    } else {
                        restoreAsked = false
                        publish(ui.copy(unavailable = true))
                    }
                }
            }

            override fun onBillingServiceDisconnected() {
                main.post { connecting = false }
            }
        })
    }

    fun restore() {
        restoreAsked = true
        refresh()
    }

    private fun load() {
        client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()) { result, list ->
            main.post {
                // Only a successful answer may take Pro away (a refund); no network must never lock anyone out.
                if (result.responseCode == BillingResponseCode.OK) {
                    handle(list, authoritative = true)
                } else {
                    restoreAsked = false
                }
            }
        }
        val product = QueryProductDetailsParams.Product.newBuilder().setProductId(PRODUCT).setProductType(BillingClient.ProductType.INAPP).build()
        client.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(listOf(product)).build()) { result, found ->
            main.post {
                details = found.productDetailsList.firstOrNull()
                val offer = details?.let { it.oneTimePurchaseOfferDetailsList?.firstOrNull() ?: it.oneTimePurchaseOfferDetails }
                publish(ui.copy(unavailable = result.responseCode != BillingResponseCode.OK || offer == null, price = offer?.formattedPrice))
            }
        }
    }

    /** Starts Play's purchase screen; the answer comes to [onPurchasesUpdated]. */
    fun buy(activity: Activity) {
        val d = details ?: return refresh()
        val offerToken = (d.oneTimePurchaseOfferDetailsList?.firstOrNull() ?: d.oneTimePurchaseOfferDetails)?.offerToken
        val params = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(d).apply { offerToken?.let(::setOfferToken) }.build()
        val result = client.launchBillingFlow(activity, BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(params)).build())
        if (result.responseCode != BillingResponseCode.OK) onMessage(R.string.paywall_error)
    }

    override fun onPurchasesUpdated(result: BillingResult, purchases: List<Purchase>?) {
        main.post {
            when (result.responseCode) {
                BillingResponseCode.OK -> handle(purchases.orEmpty(), authoritative = false)
                BillingResponseCode.USER_CANCELED -> onMessage(R.string.paywall_cancelled)
                BillingResponseCode.ITEM_ALREADY_OWNED -> load()
                else -> onMessage(R.string.paywall_error)
            }
        }
    }

    /** [authoritative]: [purchases] is everything the user owns, so no purchase means no Pro. */
    private fun handle(purchases: List<Purchase>, authoritative: Boolean) {
        val mine = purchases.filter { PRODUCT in it.products }
        val bought = mine.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
        // Unacknowledged purchases are refunded after 3 days. A failed acknowledge is retried by the next refresh.
        bought.filterNot { it.isAcknowledged }.forEach {
            client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(it.purchaseToken).build()) { }
        }
        val owned = bought.isNotEmpty()
        if ((owned || authoritative) && prefs.pro.owned != owned) prefs.pro = prefs.pro.copy(owned = owned)
        val pending = !owned && mine.any { it.purchaseState == Purchase.PurchaseState.PENDING }
        if (authoritative && restoreAsked) {
            restoreAsked = false
            if (!owned && !pending) onMessage(R.string.paywall_restore_none)
        }
        publish(ui.copy(pending = pending))
    }

    private fun publish(next: BillingUi) {
        ui = next
        onChange(next)
    }

    fun close() = client.endConnection()

    companion object {
        /** The one-time product in Play Console. */
        const val PRODUCT = "pro_lifetime"
    }
}
