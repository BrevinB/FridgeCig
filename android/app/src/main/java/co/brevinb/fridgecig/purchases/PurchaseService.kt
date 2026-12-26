package co.brevinb.fridgecig.purchases

import android.app.Activity
import android.content.Context
import co.brevinb.fridgecig.BuildConfig
import com.revenuecat.purchases.CustomerInfo
import com.revenuecat.purchases.LogLevel
import com.revenuecat.purchases.Package
import com.revenuecat.purchases.PackageType
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesException
import com.revenuecat.purchases.PurchasesTransactionException
import com.revenuecat.purchases.awaitCustomerInfo
import com.revenuecat.purchases.awaitOfferings
import com.revenuecat.purchases.awaitPurchase
import com.revenuecat.purchases.awaitRestore
import com.revenuecat.purchases.interfaces.UpdatedCustomerInfoListener
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** A plan the paywall can show. */
data class Plan(
    val id: String,
    val kind: Kind,
    val price: String,
    val priceMicros: Long,
    val freeTrial: String?,
    internal val pkg: Package,
) {
    val productID: String get() = pkg.product.id
    enum class Kind(val title: String) { MONTHLY("Monthly"), ANNUAL("Yearly"), LIFETIME("Lifetime") }
}

/**
 * RevenueCat on Google Play, sharing the iOS "pro" entitlement. Users are
 * anonymous, so Android and iOS purchases stay separate until accounts link.
 */
class PurchaseService(private val context: Context) {
    private val _isPremium = MutableStateFlow(false)
    val isPremium: StateFlow<Boolean> = _isPremium.asStateFlow()

    var isAvailable = false
        private set

    fun configure(apiKey: String) {
        if (apiKey.isBlank()) return
        if (BuildConfig.DEBUG) Purchases.logLevel = LogLevel.DEBUG
        Purchases.configure(PurchasesConfiguration.Builder(context, apiKey).build())
        Purchases.sharedInstance.updatedCustomerInfoListener = UpdatedCustomerInfoListener(::update)
        isAvailable = true
    }

    suspend fun refresh() {
        if (!isAvailable) return
        runCatching { Purchases.sharedInstance.awaitCustomerInfo() }.onSuccess(::update)
    }

    suspend fun plans(): List<Plan> {
        if (!isAvailable) return emptyList()
        val offering = runCatching { Purchases.sharedInstance.awaitOfferings().current }.getOrNull() ?: return emptyList()
        return offering.availablePackages.mapNotNull { pkg ->
            val kind = when (pkg.packageType) {
                PackageType.MONTHLY -> Plan.Kind.MONTHLY
                PackageType.ANNUAL -> Plan.Kind.ANNUAL
                PackageType.LIFETIME -> Plan.Kind.LIFETIME
                else -> return@mapNotNull null
            }
            val product = pkg.product
            val trial = product.defaultOption?.freePhase?.billingPeriod?.let { p ->
                "${p.value}-${p.unit.name.lowercase()} free trial"
            }
            Plan(pkg.identifier, kind, product.price.formatted, product.price.amountMicros, trial, pkg)
        }.sortedBy { it.kind.ordinal }
    }

    sealed interface Outcome {
        data object Purchased : Outcome
        data object Cancelled : Outcome
        data class Failed(val message: String, val code: String) : Outcome
    }

    suspend fun purchase(activity: Activity, plan: Plan): Outcome = try {
        val result = Purchases.sharedInstance.awaitPurchase(PurchaseParams.Builder(activity, plan.pkg).build())
        update(result.customerInfo)
        Outcome.Purchased
    } catch (e: PurchasesTransactionException) {
        if (e.userCancelled) Outcome.Cancelled else Outcome.Failed(e.error.message, e.error.code.name)
    }

    /** True if restoring found an active Pro entitlement. */
    suspend fun restore(): Result<Boolean> = try {
        update(Purchases.sharedInstance.awaitRestore())
        Result.success(_isPremium.value)
    } catch (e: PurchasesException) {
        Result.failure(IllegalStateException(e.error.message, e))
    }

    private fun update(info: CustomerInfo) {
        _isPremium.value = info.entitlements[ENTITLEMENT_ID]?.isActive == true
    }

    companion object {
        /** Same entitlement identifier as iOS `PurchaseService`. */
        const val ENTITLEMENT_ID = "pro"
    }
}
