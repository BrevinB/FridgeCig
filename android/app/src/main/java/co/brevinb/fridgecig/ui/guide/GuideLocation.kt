package co.brevinb.fridgecig.ui.guide

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat

/** When-in-use location for "near me". The guide works without it (search only). */
class GuideLocationState(private val context: Context, private val ask: () -> Unit) {
    var coordinate by mutableStateOf<Pair<Double, Double>?>(null)
        private set
    var asked by mutableStateOf(false)
        internal set

    val isAuthorized: Boolean
        get() = listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
            .any { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }

    val isDenied: Boolean get() = asked && !isAuthorized

    /** Asks the first time; afterwards just refreshes. */
    fun request() {
        if (isAuthorized) refresh() else { asked = true; ask() }
    }

    /** Refreshes only if already allowed: never shows the permission prompt. */
    @SuppressLint("MissingPermission")
    fun refresh() {
        if (!isAuthorized) return
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val providers = lm.getProviders(true)
        providers.mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
            .maxByOrNull { it.time }?.let { set(it) }
        // Ask every live provider at once and keep the most accurate answer: fused can be
        // missing (no Play Services) and GPS alone can be slow indoors.
        listOf(LocationManager.FUSED_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
            .filter { it in providers }
            .forEach { provider ->
                runCatching {
                    if (Build.VERSION.SDK_INT >= 30) {
                        lm.getCurrentLocation(provider, CancellationSignal(), ContextCompat.getMainExecutor(context)) { it?.let(::set) }
                    } else {
                        @Suppress("DEPRECATION")
                        lm.requestSingleUpdate(provider, { set(it) }, context.mainLooper)
                    }
                }
            }
    }

    private var accuracy = Float.MAX_VALUE

    private fun set(location: Location) {
        // A fix more than ~50 m worse than what we have doesn't replace it.
        if (coordinate != null && location.hasAccuracy() && location.accuracy > accuracy + 50) return
        accuracy = if (location.hasAccuracy()) location.accuracy else accuracy
        coordinate = location.latitude to location.longitude
    }
}

@Composable
fun rememberGuideLocation(): GuideLocationState {
    val context = LocalContext.current
    var state: GuideLocationState? = null
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { state?.refresh() }
    state = remember {
        GuideLocationState(context) {
            launcher.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
        }
    }
    LaunchedEffect(Unit) { state.refresh() }
    return state
}
