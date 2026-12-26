package co.brevinb.fridgecig

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import co.brevinb.fridgecig.ui.DeepLinks
import co.brevinb.fridgecig.ui.FridgeCigRoot
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            DeepLinks.handle(intent?.data)
            val container = FridgeCigApp.instance.container
            container.scope.launch {
                Telemetry.appOpened(container.settings.incrementLaunchCount(), container.settings.current().hasCompletedOnboarding)
            }
        }
        setContent { FridgeCigRoot() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        DeepLinks.handle(intent.data)
    }
}
