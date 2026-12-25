package co.brevinb.fridgecig.ui.share

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import co.brevinb.fridgecig.FridgeCigApp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** Share cards are drawn at this size (9:16, story-shaped), then scaled to fit on screen. */
val CardWidth: Dp = 360.dp
val CardHeight: Dp = 640.dp

/**
 * Shows [content] at card size, scaled to the available width, while recording it into
 * [layer] at full size so it can be saved as an image.
 */
@Composable
fun CapturableCard(layer: GraphicsLayer, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    BoxWithConstraints(modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        val scale = (maxWidth / CardWidth).coerceAtMost(1f)
        Box(Modifier.fillMaxWidth().height(CardHeight * scale).clipToBounds(), contentAlignment = Alignment.TopCenter) {
            Box(
                Modifier
                    .requiredSize(CardWidth, CardHeight)
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                        transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 0f)
                    }
                    .drawWithContent {
                        layer.record { this@drawWithContent.drawContent() }
                        drawLayer(layer)
                    },
            ) { content() }
        }
    }
}

object Sharing {
    private const val INVITE_PAGE = "https://brevinb.github.io/FridgeCig-Legal/add/"

    /** The same invite page iPhone shares, so friends can add you from a card. */
    fun inviteLine(): String? {
        val me = FridgeCigApp.instance.container.social.profile.value ?: return null
        val url = Uri.parse(INVITE_PAGE).buildUpon()
            .appendQueryParameter("c", me.friendCode)
            .appendQueryParameter("n", me.displayName.take(40))
            .build()
        return "Add me on FridgeCig: $url"
    }

    /** Caption plus the invite link when the person has a social profile. */
    fun caption(text: String): String = listOfNotNull(text, inviteLine()).joinToString("\n")

    /** Saves the card and opens the share sheet with the image and caption. */
    suspend fun shareImage(context: Context, layer: GraphicsLayer, name: String, caption: String) {
        val bitmap = layer.toImageBitmap().asAndroidBitmap()
        val uri = withContext(Dispatchers.IO) { save(context, bitmap, name) }
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, caption)
            clipData = ClipData.newRawUri(null, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(send, "Share"))
    }

    private fun save(context: Context, bitmap: Bitmap, name: String): Uri {
        val dir = File(context.cacheDir, "shared").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.copy(Bitmap.Config.ARGB_8888, false).compress(Bitmap.CompressFormat.PNG, 100, it) }
        return FileProvider.getUriForFile(context, "${context.packageName}.files", file)
    }
}
