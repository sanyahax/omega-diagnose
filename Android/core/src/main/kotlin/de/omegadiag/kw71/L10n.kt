package de.omegadiag.kw71

import java.math.BigDecimal
import java.math.RoundingMode
import java.util.Locale

/** The languages the texts exist in. German is the language they are written in. */
enum class Language { de, en, ru }

/**
 * Picks the language and holds the translations.
 *
 * The German text is the key. A text without an entry is shown in German.
 */
object L10n {
    /** Follows the system (or per-app) language; anything but German and Russian gets English. */
    @Volatile
    var language: Language = pick(listOf(Locale.getDefault().language))

    /** The first of the preferred language tags that the texts exist in, otherwise English. */
    fun pick(preferred: List<String>): Language {
        for (identifier in preferred) {
            val code = identifier.take(2).lowercase(Locale.ROOT)
            Language.entries.firstOrNull { it.name == code }?.let { return it }
        }
        return Language.en
    }

    /** Ranges are written with a decimal comma; English wants a point. */
    fun decimals(text: String): String = if (language == Language.en) text.replace(",", ".") else text

    internal fun translated(key: String): String {
        if (language == Language.de) return key
        val entry = table[key] ?: return key
        return if (language == Language.en) entry.first else entry.second
    }

    /** The table of the Swift core plus the few texts only the Android app needs. */
    val table: Map<String, Pair<String, String>> = translationTable + androidTable

    /**
     * Fills `%@` and `%.Nf` like Swift's String(format:): numbers with a decimal point,
     * rounded the way C's printf does it (exact value, ties to even).
     */
    internal fun format(text: String, arguments: Array<out Any?>): String {
        val out = StringBuilder()
        var next = 0
        var i = 0
        while (i < text.length) {
            val c = text[i]
            if (c != '%') { out.append(c); i++; continue }
            if (text.startsWith("%@", i)) {
                out.append(arguments.getOrNull(next++)?.toString() ?: "")
                i += 2
                continue
            }
            val match = floatSpec.matchAt(text, i)
            if (match != null) {
                val number = (arguments.getOrNull(next++) as? Number)?.toDouble() ?: 0.0
                out.append(fixed(number, match.groupValues[1].toInt()))
                i += match.value.length
                continue
            }
            out.append(c)
            i++
        }
        return out.toString()
    }

    private val floatSpec = Regex("%\\.(\\d)f")

    /** `%.Nf` of C's printf. */
    fun fixed(value: Double, digits: Int): String {
        if (value.isNaN()) return "nan"
        if (value.isInfinite()) return if (value > 0) "inf" else "-inf"
        val text = BigDecimal(value).setScale(digits, RoundingMode.HALF_EVEN).toPlainString()
        // printf keeps the sign of a small negative number that rounds to zero.
        val negative = value < 0 || (value == 0.0 && 1.0 / value < 0)
        return if (negative && !text.startsWith("-")) "-$text" else text
    }
}

/** The text in the current language; `%@` and `%.0f` in it are filled from `arguments`. */
fun L(key: String, vararg arguments: Any?): String {
    val text = L10n.translated(key)
    return if (arguments.isEmpty()) text else L10n.format(text, arguments)
}
