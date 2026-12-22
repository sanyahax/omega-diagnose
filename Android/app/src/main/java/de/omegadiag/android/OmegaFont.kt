package de.omegadiag.android

import android.content.Context
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily

/**
 * The display typeface for the title and the measured numbers: the first font file in
 * assets/fonts. With no file there, they fall back to the system font.
 */
object OmegaFont {
    private var loaded = false
    private var family: FontFamily? = null

    fun family(context: Context): FontFamily? {
        if (!loaded) {
            loaded = true
            val name = runCatching { context.assets.list("fonts") }.getOrNull().orEmpty()
                .filter { it.lowercase().endsWith(".otf") || it.lowercase().endsWith(".ttf") }
                .minOrNull()
            family = name?.let { file ->
                // A broken file must not take the app down.
                runCatching {
                    android.graphics.Typeface.createFromAsset(context.assets, "fonts/$file")
                    FontFamily(Font("fonts/$file", context.assets))
                }.getOrNull()
            }
        }
        return family
    }
}
