package de.omegadiag.android

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import de.omegadiag.kw71.L10n

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The language follows the system or the per-app setting: de, ru, everything else English.
        // A change recreates the activity, so this runs again.
        val locales = resources.configuration.locales
        L10n.language = L10n.pick((0 until locales.size()).map { locales[it].language })

        // Black with white type, like the icon and the iPad app.
        enableEdgeToEdge(SystemBarStyle.dark(Color.TRANSPARENT), SystemBarStyle.dark(Color.TRANSPARENT))
        super.onCreate(savedInstanceState)
        setContent { OmegaApp() }
    }
}
