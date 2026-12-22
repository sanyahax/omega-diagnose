package de.omegadiag.android

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import android.content.res.Resources
import de.omegadiag.kw71.L10n

/** The language follows the system or the per-app setting: de, ru, everything else English. */
fun applyLanguage(resources: Resources) {
    val locales = resources.configuration.locales
    L10n.language = L10n.pick((0 until locales.size()).map { locales[it].language })
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // A change of language recreates the activity, so this runs again.
        applyLanguage(resources)
        // adb shell am start -n de.omegadiag.android/.MainActivity --ez relayDemo true
        if (intent?.getBooleanExtra("relayDemo", false) == true) RelayReceiver.useDemo()

        // Black with white type, like the icon and the iPad app.
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        super.onCreate(savedInstanceState)
        setContent { OmegaApp() }
    }
}
