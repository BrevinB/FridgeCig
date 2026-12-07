package co.brevinb.fridgecig.ui.components

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

// Port of iOS FizzAnimation.swift: AmbientBubblesBackground + FizzBurstView.

private val IceBlue = Color(0xFFD9F0FA)   // dietCokeIceBlue (0.85, 0.94, 0.98)
private val FizzBlue = Color(0xFFB3E0F5)  // dietCokeFizzBlue (0.70, 0.88, 0.96)

@Composable
private fun motionEnabled(): Boolean {
    val resolver = LocalContext.current.contentResolver
    return remember { Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f }
}

private class AmbientBubble(
    val x: Float,          // fraction of width
    val yStart: Float,     // fraction of height, 0.5..1.2 like iOS
    val sizeDp: Float,
    val alpha: Float,
    val durationMs: Long,
    val delayMs: Long,
)

/**
 * Soft bubbles that drift up and loop, drawn behind hero cards. Positions are a pure
 * function of time and only the draw phase reads the clock, so nothing recomposes per frame.
 * Hidden from accessibility and skipped when the user has turned animations off.
 */
@Composable
fun AmbientBubbles(modifier: Modifier = Modifier, count: Int = 8) {
    if (!motionEnabled()) return
    val bubbles = remember(count) {
        List(count) {
            AmbientBubble(
                x = Random.nextFloat(),
                yStart = 0.5f + Random.nextFloat() * 0.7f,
                sizeDp = 8f + Random.nextFloat() * 16f,
                alpha = 0.15f + Random.nextFloat() * 0.2f,
                durationMs = (4000 + Random.nextFloat() * 4000).toLong(),
                delayMs = (Random.nextFloat() * 2000).toLong(),
            )
        }
    }
    val time = remember { mutableLongStateOf(0L) }
    LaunchedEffect(Unit) {
        val start = withFrameMillis { it }
        while (true) withFrameMillis { time.longValue = it - start }
    }
    val density = LocalDensity.current.density
    Canvas(modifier.clearAndSetSemantics { }) {
        val t = time.longValue
        for (b in bubbles) {
            val d = b.sizeDp * density
            val startY = b.yStart * size.height
            val local = t - b.delayMs
            val frac = if (local <= 0) 0f else (local % b.durationMs) / b.durationMs.toFloat()
            val eased = FastOutSlowInEasing.transform(frac)
            val y = startY + (-d - startY) * eased
            val center = Offset(b.x * size.width, y)
            // iOS: radial gradient anchored at the bubble's top-leading corner, radius = diameter.
            val topLeft = Offset(center.x - d / 2, center.y - d / 2)
            drawCircle(
                brush = Brush.radialGradient(
                    listOf(Color.White.copy(alpha = 0.4f), IceBlue.copy(alpha = 0.2f), Color.Transparent),
                    center = topLeft, radius = d,
                ),
                radius = d / 2, center = center, alpha = b.alpha,
            )
        }
    }
}

private class Particle(val angle: Float, val speedDp: Float, val sizeDp: Float, val color: Color)

/** One-shot celebratory burst from the centre. Fires each time [trigger] changes to a value > 0. */
@Composable
fun FizzBurst(trigger: Int, accent: Color, modifier: Modifier = Modifier) {
    if (!motionEnabled()) return
    val progress = remember { Animatable(1f) }
    val particles = remember(trigger) {
        List(30) {
            Particle(
                angle = Random.nextFloat() * 2f * Math.PI.toFloat(),
                speedDp = 100f + Random.nextFloat() * 200f,
                sizeDp = 4f + Random.nextFloat() * 8f,
                color = listOf(accent, Color.White, FizzBlue).random(),
            )
        }
    }
    LaunchedEffect(trigger) {
        if (trigger <= 0) return@LaunchedEffect
        progress.snapTo(0f)
        progress.animateTo(1f, tween(600, easing = LinearOutSlowInEasing))
    }
    val density = LocalDensity.current.density
    Canvas(modifier.clearAndSetSemantics { }) {
        val p = progress.value
        if (p >= 1f) return@Canvas
        val c = center
        for (q in particles) {
            val dist = q.speedDp * density * 0.6f * p
            drawCircle(
                color = q.color,
                radius = q.sizeDp * density / 2,
                center = Offset(c.x + cos(q.angle) * dist, c.y + sin(q.angle) * dist),
                alpha = 1f - p,
            )
        }
    }
}

/** Gradient card with ambient bubbles behind its content, as iOS uses for screen headers. */
@Composable
fun BubbleHeroCard(
    brush: Brush,
    modifier: Modifier = Modifier,
    bubbleCount: Int = 6,
    bubbleAlpha: Float = 1f,
    content: @Composable BoxScope.() -> Unit,
) {
    val shape = RoundedCornerShape(24.dp)
    Box(modifier.fillMaxWidth().clip(shape).background(brush)) {
        AmbientBubbles(Modifier.matchParentSize().alpha(bubbleAlpha), bubbleCount)
        content()
    }
}
