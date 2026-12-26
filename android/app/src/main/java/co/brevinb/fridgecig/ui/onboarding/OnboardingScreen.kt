package co.brevinb.fridgecig.ui.onboarding

import co.brevinb.fridgecig.Telemetry
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import co.brevinb.fridgecig.R
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.ui.components.FcIconView
import co.brevinb.fridgecig.ui.icon
import co.brevinb.fridgecig.ui.iconRes
import co.brevinb.fridgecig.ui.theme.composeColor

private val usualDrinks = listOf(
    DrinkType.REGULAR_CAN, DrinkType.MINI_CAN, DrinkType.BOTTLE_20OZ,
    DrinkType.FOUNTAIN_MEDIUM, DrinkType.MCDONALDS_LARGE, DrinkType.GLASS_WITH_ICE,
)

/** Two steps: pick your drink, then your usual container (which pre-fills the first log). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun OnboardingScreen(onFinish: (BeverageBrand, DrinkType?) -> Unit) {
    var step by remember { mutableStateOf(0) }
    var brand by remember { mutableStateOf(BeverageBrand.DIET_COKE) }
    var usual by remember { mutableStateOf<DrinkType?>(null) }
    LaunchedEffect(Unit) { Telemetry.onboardingStarted() }
    fun finish(type: DrinkType?) {
        Telemetry.onboardingCompleted(brand, type, loggedFirstDrink = type != null)
        onFinish(brand, type)
    }

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Spacer(Modifier.height(24.dp))
            Image(painterResource(R.drawable.app_icon_large), null, Modifier.size(120.dp))
            if (step == 0) {
                Text("Welcome to FridgeCig", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Black, textAlign = TextAlign.Center)
                Text("Track every can. Build streaks, earn badges, and see your habit in numbers.",
                    textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("What's your drink?", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                BeverageBrand.loyal.forEach { b ->
                    Choice(selected = brand == b, color = b.composeColor(), onClick = { brand = b }) {
                        Icon(painterResource(b.iconRes), null, Modifier.size(32.dp), tint = b.composeColor())
                        Spacer(Modifier.width(12.dp))
                        Text(b.raw, fontWeight = FontWeight.SemiBold)
                    }
                }
                Spacer(Modifier.weight(1f))
                Button(onClick = { step = 1; Telemetry.onboardingPageViewed(1) }, modifier = Modifier.fillMaxWidth().height(52.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = brand.composeColor(), contentColor = Color.White)) { Text("Next") }
            } else {
                Text("What's your usual?", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Black)
                Text("We'll start your first log with it. You can pick anything later.",
                    textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterHorizontally),
                    verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    usualDrinks.forEach { t ->
                        Surface(
                            onClick = { usual = t },
                            shape = RoundedCornerShape(16.dp),
                            color = MaterialTheme.colorScheme.surfaceContainerLow,
                            border = if (usual == t) BorderStroke(2.dp, brand.composeColor()) else null,
                            modifier = Modifier.width(104.dp),
                        ) {
                            Column(Modifier.padding(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                                FcIconView(t.icon, null, brand.composeColor(), 34.dp)
                                Text(t.displayName, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center)
                            }
                        }
                    }
                }
                Spacer(Modifier.weight(1f))
                Button(onClick = { finish(usual) }, enabled = usual != null, modifier = Modifier.fillMaxWidth().height(52.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = brand.composeColor(), contentColor = Color.White)) { Text("Log my first one") }
                TextButton(onClick = { finish(null) }) { Text("Skip for now") }
            }
        }
    }
}

@Composable
private fun Choice(selected: Boolean, color: Color, onClick: () -> Unit, content: @Composable () -> Unit) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = if (selected) BorderStroke(2.dp, color) else null,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) { content() }
    }
}
