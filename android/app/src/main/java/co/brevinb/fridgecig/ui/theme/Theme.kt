package co.brevinb.fridgecig.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import co.brevinb.fridgecig.model.AppTheme
import co.brevinb.fridgecig.model.BeverageBrand

object FcColors {
    val DietCokeRed = Color(0xFFE3172B)
    val DeepRed = Color(0xFFB80F1F)
    val Silver = Color(0xFFC7C7CC)
    val DarkSilver = Color(0xFF8E8E93)
    val Charcoal = Color(0xFF2C2C2E)
    val StreakOrange = Color(0xFFFF9500)
    val FreezeCyan = Color(0xFF32ADE6)
    val Gold = Color(0xFFFFCC00)
}

/** The selected app theme, for places that use its gradient rather than Material roles. */
val LocalAppTheme = staticCompositionLocalOf { AppTheme.CLASSIC }

fun BeverageBrand.composeColor() = Color(color)
fun BeverageBrand.gradient() = Brush.linearGradient(listOf(Color(color), Color(secondaryColor)))
fun AppTheme.gradient() = Brush.linearGradient(listOf(Color(primary), Color(secondary)))

private val Rounded = FontFamily.SansSerif

private val FcTypography = Typography().let { base ->
    base.copy(
        displayLarge = TextStyle(fontFamily = Rounded, fontWeight = FontWeight.Black, fontSize = 96.sp, lineHeight = 100.sp),
        headlineLarge = base.headlineLarge.copy(fontWeight = FontWeight.Bold),
        titleLarge = base.titleLarge.copy(fontWeight = FontWeight.Bold),
    )
}

@Composable
fun FridgeCigTheme(appTheme: AppTheme = AppTheme.CLASSIC, content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val primary = Color(appTheme.primary)
    val scheme = if (dark) {
        darkColorScheme(
            primary = primary,
            onPrimary = Color.White,
            secondary = Color(appTheme.secondary),
            tertiary = Color(appTheme.accent),
            secondaryContainer = primary.copy(alpha = 0.28f),
            onSecondaryContainer = Color.White,
            background = Color(appTheme.backgroundDark),
            surface = Color(appTheme.backgroundDark),
            surfaceContainer = Color(0xFF1F1F1F),
            surfaceContainerLow = Color(0xFF1C1C1E),
            surfaceContainerHigh = Color(0xFF2C2C2E),
        )
    } else {
        lightColorScheme(
            primary = primary,
            onPrimary = Color.White,
            secondary = Color(appTheme.secondary),
            tertiary = Color(appTheme.accent),
            secondaryContainer = primary.copy(alpha = 0.14f),
            onSecondaryContainer = Color(0xFF1C1C1E),
            background = Color(appTheme.backgroundLight),
            surface = Color(appTheme.backgroundLight),
            surfaceContainer = Color.White,
            surfaceContainerLow = Color.White,
            surfaceContainerHigh = Color(0xFFF2F2F7),
        )
    }
    CompositionLocalProvider(LocalAppTheme provides appTheme) {
        MaterialTheme(colorScheme = scheme, typography = FcTypography, content = content)
    }
}
